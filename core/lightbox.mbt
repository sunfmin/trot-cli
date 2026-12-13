///|
/// Where a run's pictures wait for lightbox, from the repository's root:
/// lightbox knows a picture by its path in the repository, so they cannot
/// wait in the cache. Removed once handed over.
pub let pictures_dir : String = ".trot-cli/lightbox"

///|
/// A step as a test of the report pictured it: its name, and the picture's
/// bytes in base64.
priv struct Shot {
  step : String
  body : String
}

///|
/// The steps a test's `result` pictured: each png attached under a name that
/// holds `[step:<name>]`.
fn shots_of(result : Map[String, Json]) -> Array[Shot] {
  let shots = []
  for item in array_of(result, "attachments") {
    if item is Object(item) &&
      text_of(item, "contentType") == Some("image/png") &&
      text_of(item, "name") is Some(name) &&
      text_of(item, "body") is Some(body) &&
      @ledger.named_steps(name) is [step, ..] {
      shots.push({ step, body, })
    }
  }
  shots
}

///|
/// A step's picture to hand to lightbox: its flow and step, its path from
/// `pictures_dir`, its bytes in base64, and for a run bound to a target the
/// environment of the runtime that drew it (`drawn_in`).
pub struct Picture {
  flow : String
  step : @ledger.Step
  path : String
  body : String
  environment : String?
}

///|
/// The environment a run of `entry` drew its pictures in, `device` or
/// `compatibility`, as its provider observed it: for a run bound to a
/// target alone, as only such a run is held to its host.
fn drawn_in(entry : @ledger.Entry, report : Report) -> String? {
  guard entry.flow.target is Some(_) else { return None }
  report.runtime.map(runtime => runtime.environment)
}

///|
/// The pictures the runs of `reports` took of the steps of their flows, one per step: the first
/// when its script took several, none for a step it did not reach. Each is
/// named by the step's screen and state, in its flow's directory. With them,
/// the steps it has no picture of.
pub fn pictures(
  reports : Array[(@ledger.Entry, Report)],
) -> (Array[Picture], Array[FlowStep]) {
  let pictures = []
  let missing = []
  for item in reports {
    let (entry, report) = item
    let shots = script_tests(entry, report).iter().flat_map(t => t.shots.iter())
    let shots = shots.to_array()
    let names : Map[String, Int32] = Map([])
    for step in entry.flow.steps {
      // Counted for a step not pictured too, so a path stays its step's.
      let name = file_name("\{step.screen}-\{step.state}")
      let nth = names.get_or_default(name, 0) + 1
      names[name] = nth
      if shots.iter().find_first(shot => shot.step == step.name) is Some(shot) {
        let name = if nth == 1 { name } else { "\{name}~\{nth}" }
        pictures.push({
          flow: entry.flow.name,
          step,
          path: "\{entry.flow.name}/\{name}.png",
          body: shot.body,
          environment: drawn_in(entry, report),
        })
      } else {
        missing.push({ flow: entry.flow.name, step: step.name, })
      }
    }
  }
  (pictures, missing)
}

///|
/// `text` as a file's name: a `-` for each space and slash.
fn file_name(text : String) -> String {
  text.replace_all(old="/", new="-").replace_all(old=" ", new="-")
}

///|
/// The manifest that tells lightbox the screen and state each picture shows,
/// `lightbox.json` beside them.
pub fn manifest(pictures : Array[Picture]) -> Json {
  let images : Map[String, Json] = Map([])
  for picture in pictures {
    let image : Map[String, Json] = {
      "screen": Json::string(picture.step.screen),
      "state": Json::string(picture.step.state),
    }
    // A compatibility mode's picture is of another variant than a device's,
    // so lightbox never shows it as one; a device's names none, as before.
    if picture.environment is Some(environment) && environment != "device" {
      image["variants"] = { "environment": Json::string(environment) }
    }
    images[picture.path] = Json::object(image)
  }
  { "kind": "lightbox.manifest", "version": 1, "images": Json::object(images) }
}

///|
/// A step of a flow, by their names.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct FlowStep {
  flow : String
  step : String
}

///|
/// A step's picture as lightbox took it: its path there, its version, and
/// what became of it (`new`, `changed`, `unchanged`, `clash`).
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct HandedPicture {
  flow : String
  step : String
  path : String
  version : Int32
  outcome : String
}

///|
/// What lightbox was handed of a replay: the batch it made of the pictures,
/// `None` when there was none to hand, each picture, and the steps the replay
/// did not picture.
#derive(Eq, Debug)
pub(all) struct Handed {
  batch : Int32?
  pictures : FixedArray[HandedPicture]
  missing : FixedArray[FlowStep]
}

///|
pub impl ToJson for Handed with fn to_json(self) {
  {
    "batch": optional_json(self.batch),
    "pictures": ToJson::to_json(self.pictures),
    "missing": ToJson::to_json(self.missing),
  }
}

///|
pub impl @json.FromJson for Handed with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("what lightbox was handed is an object")
  }
  {
    batch: optional_from(object.get("batch"), path),
    pictures: required(object, "pictures", path),
    missing: required(object, "missing", path),
  }
}

///|
/// What lightbox took of `pictures`, from `added`, what `lightbox add`
/// answered: `None` when there was no picture to add. `missing` are the steps
/// the replay did not picture.
pub fn handed(
  pictures : Array[Picture],
  missing : Array[FlowStep],
  added : Json?,
) -> Handed {
  let (batch, images) = match added {
    Some(Object(answer)) => {
      let batch = match answer.get("batch") {
        Some(Number(batch, ..)) => Some(batch.to_int())
        _ => None
      }
      (batch, array_of(answer, "images"))
    }
    _ => (None, [])
  }
  let took = []
  for picture in pictures {
    let path = "\{pictures_dir}/\{picture.path}"
    for image in images {
      if image is Object(image) &&
        text_of(image, "path") == Some(path) &&
        text_of(image, "outcome") is Some(outcome) &&
        image.get("version") is Some(Number(version, ..)) {
        took.push({
          flow: picture.flow,
          step: picture.step.name,
          path,
          version: version.to_int(),
          outcome,
        })
      }
    }
  }
  {
    batch,
    pictures: FixedArray::from_array(took),
    missing: FixedArray::from_array(missing),
  }
}

///|
/// Each step's last picture in lightbox, for `entry`'s replay record: the one
/// `handed` holds, else the one recorded before.
fn last_pictures(
  entry : @ledger.Entry,
  report : Report,
  handed : Handed?,
) -> FixedArray[@ledger.Pictured] {
  let environment = drawn_in(entry, report)
  let before = entry.last().map(replay => replay.pictures).unwrap_or([])
  let now = handed.map(handed => handed.pictures).unwrap_or([])
  let pictures = []
  for step in entry.flow.steps {
    let step = step.name
    if now.iter().find_first(p => p.flow == entry.flow.name && p.step == step)
      is Some({ path, version, .. }) {
      pictures.push(@ledger.Pictured::{ step, path, version, environment, })
    } else if before.iter().find_first(p => p.step == step) is Some(last) {
      pictures.push(last)
    }
  }
  FixedArray::from_array(pictures)
}

///|
/// What lightbox answered, from its exit `code` and its stdout `out`, or its
/// refusal, with the fix it gives.
pub fn lightbox_answer(code : Int32, out : String) -> Result[Json, Answer] {
  let answer = @json.parse(out) catch { _ => Json::null() }
  match answer {
    Object(object) =>
      if code == 0 {
        Ok(answer)
      } else {
        let why = text_of(object, "error").unwrap_or("exit \{code}")
        let fix = match array_of(object, "faults") {
          [Object(fault), ..] => text_of(fault, "fix")
          _ => None
        }
        Err(lightbox_refusal(why, fix.unwrap_or("run `lightbox doctor`")))
      }
    _ =>
      Err(
        lightbox_refusal(
          "exit \{code}, and no JSON object on its stdout",
          "run `lightbox doctor`",
        ),
      )
  }
}

///|
/// The refusal of what lightbox did not take: `why`, and its `fix`.
pub fn lightbox_refusal(why : String, fix : String) -> Answer {
  Answer::refuse(Lightbox, "lightbox: \{why}", fix)
}

///|
/// The refusal of a review of `entry` whose `run` pictured no step: how the
/// run went says why.
pub fn nothing_pictured(entry : @ledger.Entry, run : Run) -> Answer {
  let (replay, _) = flow_replay(entry, run.report(), "")
  let why = match replay {
    { log: Some(log), .. } => log
    { cutoff: Some({ title, message, }), .. } =>
      "cut off in `\{title}`: \{message}"
    _ => "no test attached a picture named `[step:<name>]`"
  }
  lightbox_refusal(
    "the run of `\{script_of(entry)}` pictured no step to review: \{why}",
    "let the script reach and picture a step (`\{binary} explore --help`)",
  )
}

///|
/// What `lightbox flows` answers and writes: the ledger's flows as
/// `lightbox.flows.json`, and `language`, when given, as their labels' one.
pub fn lightbox_flows(
  dir : String,
  ledger : @ledger.Ledger,
  language : String?,
) -> (Answer, Array[Write]) {
  let problems = [..ledger.problems, ..@ledger.titles_twice(ledger)]
  if problems.length() > 0 {
    return (Answer::broken(dir, problems), [])
  }
  if ledger.entries.is_empty() {
    let refused = Answer::refuse(
      NoFlow,
      "the ledger in `\{dir}` has no flow to write",
      "import a hand-written file with `\{binary} flow import \{@ledger.flows_file}`, or define a flow with `\{binary} explore begin`",
    )
    return (refused, [])
  }
  let kept = if language is None { ledger.language } else { language }
  let ledger = { ..ledger, language: kept, }
  (
    Flows(flows=FixedArray::from_array(ledger.ordered())),
    [..labels_write(language), (@ledger.flows_file, ledger.lightbox_flows())],
  )
}

///|
/// The write that keeps `language` as the labels'; none for `None`.
fn labels_write(language : String?) -> Array[Write] {
  match language {
    Some(language) => [(@ledger.labels_path, @ledger.labels_json(language))]
    None => []
  }
}

///|
/// What `flow import` answers and writes: the definition of each flow of
/// `file`, of text `text` (`None` when it is not a file), driven by `engine`,
/// and the language of their labels, when the file says it. All or none.
pub fn import_flows(
  dir : String,
  ledger : @ledger.Ledger,
  file : String,
  text : String?,
  engine : @ledger.Engine,
) -> (Answer, Array[Write]) {
  let problems = ledger.problems
    .iter()
    .filter(problem => !(problem.rule is NoLedger))
    .to_array()
  if problems.length() > 0 {
    return (Answer::broken(dir, problems), [])
  }
  let read = match text {
    Some(text) => @ledger.import_flows(text, engine)
    None => Err(["it is not a file of `\{dir}`"])
  }
  let (flows, language) = match read {
    Ok(read) => read
    Err(faults) => {
      let refused = Answer::refuse(
        BadFlows,
        "`\{file}` cannot be imported: \{faults.join("; ")}",
        "write it as `lightbox add --help` describes `\{@ledger.flows_file}`, then import it",
      )
      return (refused, [])
    }
  }
  if !ledger.entries.is_empty() &&
    (ledger.language, language) is (Some(ours), Some(theirs)) &&
    ours != theirs {
    let refused = Answer::refuse(
      BadFlows,
      "`\{file}` cannot be imported: its `language` is `\{theirs}`, and the ledger's labels are in `\{ours}`",
      "write its names and descriptions in `\{ours}`, then import it",
    )
    return (refused, [])
  }
  let had = flows.filter(flow => ledger.entry(flow.name) is Some(_))
  if had.length() > 0 {
    let names = had.map(flow => "`\{flow.name}`").join(", ")
    let refused = Answer::refuse(
      FlowExists,
      "the ledger in `\{dir}` has \{names} already",
      "change a flow with `\{binary} explore begin --flow <flow>`; `\{binary} lightbox flows` writes `\{@ledger.flows_file}` from the ledger",
    )
    return (refused, [])
  }
  let writes = flows.map(flow => {
    (
      @ledger.flow_path(flow.name, @ledger.definition_file),
      ToJson::to_json(flow),
    )
  })
  (
    Flows(flows=FixedArray::from_array(flows)),
    [..labels_write(language), ..writes],
  )
}
