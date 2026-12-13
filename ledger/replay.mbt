///|
/// The file of a flow's directory that records its last replay.
pub let replay_file : String = "replay.json"

///|
/// How a replay ended.
#derive(Eq, Debug)
pub(all) enum Verdict {
  Green
  Red
  Cutoff
  SetupFailed
}

///|
/// Every verdict, in the order the manual lists them.
pub fn Verdict::all() -> Array[Verdict] {
  [Green, Red, Cutoff, SetupFailed]
}

///|
pub impl @help.Table for Verdict with fn code(self) {
  match self {
    Green => "green"
    Red => "red"
    Cutoff => "cutoff"
    SetupFailed => "setup-failed"
  }
}

///|
pub impl @help.Table for Verdict with fn help(self) {
  match self {
    Green => "Every assertion held."
    Red =>
      "An assertion did not hold: each finding it names answers what it expected and what it got."
    Cutoff =>
      "An action failed before the assertions after it (a click, a navigation, the script not loading): the flow no longer walks, and what failed is answered."
    SetupFailed =>
      "The product did not come up (or Playwright could not run), so nothing was asserted: the tail of its log is answered."
  }
}

///|
/// What a replay saw of a finding: its assertion held, or did not.
#derive(Eq, Debug)
pub(all) enum Outcome {
  Passed
  Failed
}

///|
/// Every outcome, in the order the manual lists them.
pub fn Outcome::all() -> Array[Outcome] {
  [Passed, Failed]
}

///|
pub impl @help.Table for Outcome with fn code(self) {
  match self {
    Passed => "passed"
    Failed => "failed"
  }
}

///|
pub impl @help.Table for Outcome with fn help(self) {
  match self {
    Passed => "Its assertion held: the defect is gone, the baseline holds."
    Failed =>
      "Its assertion did not hold: the defect is there, the baseline broke."
  }
}

///|
/// A finding's last result: what the last replay that asserted it saw, on
/// which commit, and the commit of the last replay that saw it fail, kept
/// after it passes: the red a fix is proved against.
#derive(Eq, Debug)
pub(all) struct Seen {
  id : String
  outcome : Outcome
  commit : String
  red : String?
}

///|
/// The last picture of a step lightbox was handed: its path and version
/// there, and for a run bound to a target the environment of the runtime
/// that drew it, `device` or `compatibility`, so compatibility evidence is
/// never taken for a device's. The picture itself is lightbox's alone.
#derive(Eq, Debug)
pub(all) struct Pictured {
  step : String
  path : String
  version : Int32
  environment : String?
}

///|
/// A flow's last replay, `qa/flows/<flow>/replay.json`: its verdict, the
/// commit it ran on, each finding's last result and each step's last picture
/// in lightbox. A finding the replay did not assert keeps the result an
/// earlier one saw, and a step it handed no picture of, its last. Where it
/// ran: the target the flow was bound to then, and the runtime its provider
/// observed, `None` when unknown (a record from before, or a run that never
/// reached a host).
#derive(Eq, Debug)
pub(all) struct Replay {
  commit : String
  verdict : Verdict
  findings : FixedArray[Seen]
  pictures : FixedArray[Pictured]
  target : Target?
  runtime : Runtime?
}

///|
/// The record of `self`'s last replay that speaks for its flow as it is now:
/// one run for the target the flow names, or for none when it names none. A
/// pass seen on another host, or where the host is unknown, is no pass of
/// this target: the record stays, with its provenance, and counts for
/// nothing here.
pub fn Entry::last(self : Entry) -> Replay? {
  self.replay.filter(replay => replay.target == self.flow.target)
}

///|
/// The result `replay` holds for the finding `id`.
pub fn Replay::seen(self : Replay, id : String) -> Seen? {
  self.findings.iter().find_first(seen => seen.id == id)
}

///|
/// The commit of the last replay that saw the finding `id` of `entry` fail.
pub fn Entry::red(self : Entry, id : String) -> String? {
  self.last().bind(replay => replay.seen(id)).bind(seen => seen.red)
}

///|
fn seen_from(json : Json, faults : Array[String]) -> Seen {
  guard Fields::new(json, "a finding of `findings`", faults) is Some(fields) else {
    return { id: "", outcome: Passed, commit: "", red: None, }
  }
  let seen = {
    id: fields.name("id"),
    outcome: fields.code("result", Outcome::all(), Passed),
    commit: fields.text("commit"),
    red: fields.optional_text("red"),
  }
  fields.finish()
  seen
}

///|
fn pictured_from(json : Json, faults : Array[String]) -> Pictured {
  guard Fields::new(json, "a picture of `pictures`", faults) is Some(fields) else {
    return { step: "", path: "", version: 0, environment: None, }
  }
  let step = fields.line("step")
  let path = fields.text("path")
  let version = fields.optional_count("version")
  if version is None && faults.is_empty() {
    faults.push("a picture has no `version`")
  }
  // Left out by a picture of a run bound to no host, or from before.
  let environment = fields.optional_text("environment")
  fields.finish()
  { step, path, version: version.unwrap_or(0), environment, }
}

///|
/// A flow's last replay from its JSON; what is wrong with it, in `faults`.
fn replay_from(json : Json, faults : Array[String]) -> Replay {
  guard Fields::new(json, "the file", faults) is Some(fields) else {
    return {
      commit: "",
      verdict: Green,
      findings: [],
      pictures: [],
      target: None,
      runtime: None,
    }
  }
  fields.header("replay")
  let replay = {
    commit: fields.text("commit"),
    verdict: fields.code("verdict", Verdict::all(), Green),
    findings: FixedArray::from_array(
      fields.array("findings").map(seen => seen_from(seen, faults)),
    ),
    // Left out by a record written before there were pictures.
    pictures: if fields.0.contains("pictures") {
      FixedArray::from_array(
        fields.array("pictures").map(p => pictured_from(p, faults)),
      )
    } else {
      []
    },
    // Left out by a record of a run bound to no host, or from before.
    target: fields.optional_object("target", (json, faults) => {
      target_from(json, faults)
    }),
    runtime: fields.optional_object("runtime", (json, faults) => {
      runtime_from(json, faults)
    }),
  }
  fields.finish()
  replay
}

///|
pub impl ToJson for Verdict with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Outcome with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Pictured with fn to_json(self) {
  let object : Map[String, Json] = {
    "step": Json::string(self.step),
    "path": Json::string(self.path),
    "version": Json::number(self.version.to_double()),
  }
  if self.environment is Some(environment) {
    object["environment"] = Json::string(environment)
  }
  Json::object(object)
}

///|
pub impl ToJson for Seen with fn to_json(self) {
  {
    "id": Json::string(self.id),
    "result": ToJson::to_json(self.outcome),
    "commit": Json::string(self.commit),
    "red": optional(self.red),
  }
}

///|
/// A flow's last replay as its file holds it.
pub impl ToJson for Replay with fn to_json(self) {
  let object = header("replay")
  object["commit"] = Json::string(self.commit)
  object["verdict"] = ToJson::to_json(self.verdict)
  object["findings"] = ToJson::to_json(self.findings)
  object["pictures"] = ToJson::to_json(self.pictures)
  if self.target is Some(target) {
    object["target"] = ToJson::to_json(target)
  }
  if self.runtime is Some(runtime) {
    object["runtime"] = ToJson::to_json(runtime)
  }
  Json::object(object)
}

///|
pub impl @json.FromJson for Replay with fn from_json(json, path) {
  strictly(json, path, replay_from)
}

///|
/// Whether `path`, from the repository's root, is a flow's replay record:
/// the one file a replay writes, so not a change that makes a tree dirty.
pub fn is_replay_record(path : String) -> Bool {
  flow_parts(path) is Some([_, file]) && file == replay_file
}
