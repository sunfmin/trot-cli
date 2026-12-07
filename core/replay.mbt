///|
/// How a finding's result moved since its last recorded one.
#derive(Eq, Debug)
pub(all) enum SinceLast {
  Fixed
  Regressed
  Unchanged
  Unknown
}

///|
/// Every movement, in the order the manual lists them.
pub fn SinceLast::all() -> Array[SinceLast] {
  [Fixed, Regressed, Unchanged, Unknown]
}

///|
pub impl @help.Table for SinceLast with fn code(self) {
  match self {
    Fixed => "fixed"
    Regressed => "regressed"
    Unchanged => "unchanged"
    Unknown => "unknown"
  }
}

///|
pub impl @help.Table for SinceLast with fn help(self) {
  match self {
    Fixed => "It failed when last recorded, and passed now."
    Regressed => "It passed when last recorded, and failed now."
    Unchanged => "It is as it was last recorded."
    Unknown =>
      "Nothing to compare: no replay recorded a result for it, or this one did not assert it."
  }
}

///|
/// What a replay answers of one finding: its type, its result (`None` when
/// the replay did not assert it), how that moved since its last recorded
/// result, and, when it failed, what was expected and what was got.
#derive(Eq, Debug)
pub(all) struct FindingReplay {
  id : String
  kind : @ledger.Kind
  outcome : @ledger.Outcome?
  since_last : SinceLast
  expected : String?
  actual : String?
  message : String?
}

///|
/// A test of a flow's script that failed: its title and what went wrong.
#derive(Eq, Debug)
pub(all) struct TestFailure {
  title : String
  message : String
}

///|
/// What a replay answers of one flow: its verdict, each finding it holds,
/// the failed assertions that name no finding, the action that cut it off,
/// and for `setup-failed` the tail of the log that says why.
#derive(Eq, Debug)
pub(all) struct FlowReplay {
  flow : String
  verdict : @ledger.Verdict
  findings : FixedArray[FindingReplay]
  failures : FixedArray[TestFailure]
  cutoff : TestFailure?
  log : String?
}

///|
/// How the service's run of the flows went.
#derive(Eq, Debug)
pub(all) enum Run {
  /// The product never answered: `log` says why, its log's tail.
  NotUp(log~ : String)
  /// Playwright ran: its JSON report, `None` when it wrote none, and the
  /// tail of what it printed.
  Ran(report~ : String?, output~ : String)
}

///|
/// The flows a replay runs: the web flows named, else every web flow of the
/// ledger; or the refusal of a ledger that breaks a rule, a flow it has
/// not, or one that is not a web flow.
pub fn plan(
  request : Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
) -> Result[Array[@ledger.Entry], Answer] {
  let dir = request.dir()
  let problems = @ledger.check(tree, ledger, scripts)
  if problems.length() > 0 {
    return Err(Answer::broken(dir, problems))
  }
  guard request is Replay(flows~, ..) && flows.length() > 0 else {
    return Ok(
      ledger.entries
      .iter()
      .filter(entry => entry.flow.engine == Playwright)
      .to_array(),
    )
  }
  let entries = []
  for name in flows {
    guard ledger.entry(name) is Some(entry) else {
      return Err(no_flow(dir, name))
    }
    if entry.flow.engine != Playwright {
      return Err(
        Answer::refuse(
          NotWeb,
          "`\{name}` is an `\{@help.Table::code(entry.flow.engine)}` flow, and `replay` runs web flows",
          "name only `playwright` flows in `--flow` (`\{binary} flow list`)",
        ),
      )
    }
    if !entries.contains(entry) {
      entries.push(entry)
    }
  }
  Ok(entries)
}

///|
/// The refusal of a replay of a tree that is not one commit: `why` says
/// what is not committed.
pub fn not_committed(dir : String, why : String) -> Answer {
  Answer::refuse(
    NotCommitted,
    "the repository at `\{dir}` \{why}: a replay is of a commit",
    "commit the changes (or stash them), then replay",
  )
}

///|
/// The paths `git status --porcelain -z` names that make the tree dirty:
/// every change but a flow's replay record, which a replay itself writes.
pub fn dirty(status : String) -> Array[String] {
  let paths = []
  for entry in status.split("\u{0}") {
    if entry.length() <= 3 {
      continue
    }
    let path = entry.clamped_view(start=3).to_owned()
    if !@ledger.is_replay_record(path) {
      paths.push(path)
    }
  }
  paths
}

///|
/// `text` without its terminal colours: Playwright writes its messages with
/// them.
fn plain(text : String) -> String {
  let out = StringBuilder()
  let mut escaped = false
  for char in text {
    if escaped {
      if (char >= 'a' && char <= 'z') || (char >= 'A' && char <= 'Z') {
        escaped = false
      }
    } else if char == '\u{1b}' {
      escaped = true
    } else {
      out.write_char(char)
    }
  }
  out.to_string()
}

///|
/// The last `count` lines of `text`.
pub fn tail(text : String, count : Int32) -> String {
  let lines = text.trim_end(chars="\n").split("\n").to_array()
  let start = if lines.length() > count { lines.length() - count } else { 0 }
  lines[start:].iter().map(line => line.to_owned()).join("\n")
}

///|
/// How one test of a script ended.
priv enum Ending {
  Passed
  /// An assertion did not hold.
  Asserted(message~ : String, expected~ : String?, actual~ : String?)
  /// An action failed, or the test ran out of time, before its assertions.
  Broke(message~ : String)
  /// Skipped: it ran nothing.
  Skipped
}

///|
/// A test of the report: its script, its title (its describes' first), how
/// it ended.
priv struct Test {
  file : String
  title : String
  ending : Ending
}

///|
/// The text after `label`'s `:` on the first line of `lines` that opens with
/// `label`.
fn labelled(lines : Array[String], label : String) -> String? {
  for line in lines {
    let line = line.trim()
    if line.has_prefix(label) && line.find(":") is Some(at) {
      return Some(line.clamped_view(start=at + 1).trim().to_owned())
    }
  }
  None
}

///|
/// How a failed test ended, from its error's message: an assertion is an
/// `expect(…)` that did not hold; anything else broke before it.
fn failed(message : String) -> Ending {
  let message = plain(message)
  let lines = message.split("\n").map(line => line.to_owned()).to_array()
  let first = lines.iter().find_first(line => line.trim() != "").unwrap_or("")
  let first = first.trim().to_owned()
  if message.contains("expect(") {
    Asserted(
      message=first,
      expected=labelled(lines, "Expected"),
      actual=labelled(lines, "Received"),
    )
  } else {
    Broke(message=if first == "" { "the test failed" } else { first })
  }
}

///|
/// The text of `object`'s `key`, when it is one.
fn text_of(object : Map[String, Json], key : String) -> String? {
  match object.get(key) {
    Some(String(text)) => Some(text)
    _ => None
  }
}

///|
/// The array of `object`'s `key`, empty when it is not one.
fn array_of(object : Map[String, Json], key : String) -> Array[Json] {
  match object.get(key) {
    Some(Array(items)) => items
    _ => []
  }
}

///|
/// How a test of the report ended: by its last result.
fn ending(t : Map[String, Json]) -> Ending {
  guard array_of(t, "results").last() is Some(Object(result)) else {
    return Skipped
  }
  match text_of(result, "status") {
    Some("passed") => Passed
    Some("skipped") | None => Skipped
    _ => {
      let error = match result.get("error") {
        Some(Object(error)) => text_of(error, "message")
        _ => None
      }
      failed(error.unwrap_or(""))
    }
  }
}

///|
/// Adds the tests of `suite` and the suites under it to `tests`, each title
/// after its describes' `titles`.
fn collect(
  suite : Map[String, Json],
  titles : Array[String],
  tests : Array[Test],
) -> Unit {
  for spec in array_of(suite, "specs") {
    guard spec is Object(spec) else { continue }
    let file = text_of(spec, "file").unwrap_or("")
    let title = [..titles, text_of(spec, "title").unwrap_or("")].join(" › ")
    for t in array_of(spec, "tests") {
      if t is Object(t) {
        tests.push({ file, title, ending: ending(t), })
      }
    }
  }
  for inner in array_of(suite, "suites") {
    if inner is Object(inner) {
      collect(inner, [..titles, text_of(inner, "title").unwrap_or("")], tests)
    }
  }
}

///|
/// Every test of a Playwright JSON report, and the errors it ran none for
/// (a script that does not load); `None` when it is not one.
fn report_tests(report : String) -> (Array[Test], Array[String])? {
  let parsed = Some(@json.parse(report)) catch { _ => None }
  guard parsed is Some(Object(report)) else { return None }
  let tests = []
  for suite in array_of(report, "suites") {
    if suite is Object(suite) {
      collect(suite, [], tests)
    }
  }
  let errors = array_of(report, "errors").filter_map(error => {
    match error {
      Object(error) => text_of(error, "message").map(plain)
      _ => None
    }
  })
  Some((tests, errors))
}

///|
/// `path` as Playwright names a script: `/`-separated, without a leading
/// `./`.
fn script_path(path : String) -> String {
  path.strip_prefix("./").map(path => path.to_owned()).unwrap_or(path)
}

///|
/// How `outcome` moved from `last`.
fn since(last : @ledger.Seen?, outcome : @ledger.Outcome?) -> SinceLast {
  match (last.map(seen => seen.outcome), outcome) {
    (Some(Failed), Some(Passed)) => Fixed
    (Some(Passed), Some(Failed)) => Regressed
    (Some(was), Some(now)) if was == now => Unchanged
    _ => Unknown
  }
}

///|
/// The findings a flow's replay asserts: each defect or baseline not
/// withdrawn.
fn asserted(entry : @ledger.Entry) -> Array[@ledger.Finding] {
  entry.findings
  .iter()
  .filter(finding => finding.kind != Suggestion && finding.status() != Withdrawn)
  .to_array()
}

///|
/// The replay of `entry` from its script's `tests`: its verdict, each
/// finding's result, and the record of it on `commit`. `errors` are the
/// report's own, for a script that ran no test.
fn flow_replay(
  entry : @ledger.Entry,
  tests : Array[Test],
  errors : Array[String],
  commit : String,
) -> (FlowReplay, @ledger.Replay) {
  let script = script_path(entry.flow.script)
  let tests = tests.filter(t => script_path(t.file) == script)
  let mut cutoff : TestFailure? = None
  let failures = []
  for t in tests {
    match t.ending {
      Broke(message~) if cutoff is None =>
        cutoff = Some({ title: t.title, message, })
      Asserted(message~, ..) if @ledger.named_findings(t.title).is_empty() =>
        failures.push({ title: t.title, message, })
      _ => ()
    }
  }
  if tests.is_empty() {
    let message = if errors.is_empty() {
      "Playwright ran no test of `\{script}`"
    } else {
      errors.join("\n")
    }
    cutoff = Some({ title: script, message, })
  }
  let findings = []
  for finding in asserted(entry) {
    let naming = tests.filter(t => {
      @ledger.named_findings(t.title).contains(finding.id)
    })
    let mut outcome : @ledger.Outcome? = if naming.is_empty() {
      None
    } else {
      Some(Passed)
    }
    let mut expected = None
    let mut actual = None
    let mut message = None
    for t in naming {
      match t.ending {
        Asserted(message=m, expected=e, actual=a) if outcome != Some(Failed) => {
          outcome = Some(Failed)
          expected = e
          actual = a
          message = Some(m)
        }
        Broke(_) | Skipped if outcome == Some(Passed) => outcome = None
        _ => ()
      }
    }
    let last = entry.replay.bind(replay => replay.seen(finding.id))
    findings.push({
      id: finding.id,
      kind: finding.kind,
      outcome,
      since_last: since(last, outcome),
      expected,
      actual,
      message,
    })
  }
  let verdict : @ledger.Verdict = if cutoff is Some(_) {
    Cutoff
  } else if failures.length() > 0 ||
    findings.iter().any(f => f.outcome == Some(Failed)) {
    Red
  } else {
    Green
  }
  let replay = {
    flow: entry.flow.name,
    verdict,
    findings: FixedArray::from_array(findings),
    failures: FixedArray::from_array(failures),
    cutoff,
    log: None,
  }
  (replay, record(entry, replay, commit))
}

///|
/// The record of `replay` on `commit`: each finding's result now, or the
/// one recorded before when this replay did not assert it.
fn record(
  entry : @ledger.Entry,
  replay : FlowReplay,
  commit : String,
) -> @ledger.Replay {
  let seen = []
  for finding in replay.findings {
    match finding.outcome {
      Some(outcome) =>
        seen.push(@ledger.Seen::{ id: finding.id, outcome, commit, })
      None =>
        if entry.replay.bind(replay => replay.seen(finding.id)) is Some(last) {
          seen.push(last)
        }
    }
  }
  { commit, verdict: replay.verdict, findings: FixedArray::from_array(seen), }
}

///|
/// The replay of `entry` that never ran: `setup-failed`, `log` saying why.
fn setup_failed(
  entry : @ledger.Entry,
  log : String,
  commit : String,
) -> (FlowReplay, @ledger.Replay) {
  let findings = asserted(entry).map(finding => {
    id: finding.id,
    kind: finding.kind,
    outcome: None,
    since_last: Unknown,
    expected: None,
    actual: None,
    message: None,
  })
  let replay = {
    flow: entry.flow.name,
    verdict: SetupFailed,
    findings: FixedArray::from_array(findings),
    failures: [],
    cutoff: None,
    log: Some(log),
  }
  (replay, record(entry, replay, commit))
}

///|
/// What the replay of `entries` on `commit` answers, from how its `run`
/// went, and the record each flow's directory gets: `(flow, record)`.
pub fn replayed(
  commit : String,
  entries : Array[@ledger.Entry],
  run : Run,
) -> (Answer, Array[(String, @ledger.Replay)]) {
  let replays = []
  let records = []
  let report = match run {
    NotUp(log~) => Err(log)
    Ran(report~, output~) =>
      match report.bind(report_tests) {
        Some(report) => Ok(report)
        None =>
          Err(
            "Playwright wrote no report; the tail of what it printed:\n\{output}",
          )
      }
  }
  for entry in entries {
    let (replay, record) = match report {
      Err(log) => setup_failed(entry, log, commit)
      Ok((tests, errors)) => flow_replay(entry, tests, errors, commit)
    }
    replays.push(replay)
    records.push((entry.flow.name, record))
  }
  (Replayed(commit~, replays=FixedArray::from_array(replays)), records)
}

///|
/// The Playwright config a replay runs with, trot-cli's own rather than the
/// product's: the product's repository at `dir` (an absolute path) its test
/// directory, only `scripts` run, its base URL the product at `port`, its
/// JSON report written to `report`, its artifacts under `results`.
pub fn playwright_config(
  dir : String,
  scripts : Array[String],
  port : Int32,
  report~ : String,
  results~ : String,
) -> String {
  let text = (value : String) => Json::string(value).stringify()
  let scripts = Json::array(
    scripts.map(script => Json::string(script_path(script))),
  )
  (
    #|// Written by trot-cli for one replay.
    #|const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    #|export default {
  ) +
  "\n  testDir: \{text(dir)},\n  testMatch: \{scripts.stringify()}.map((s) => new RegExp('(^|/)' + escape(s) + '$')),\n  outputDir: \{text(results)},\n  reporter: [['json', { outputFile: \{text(report)} }]],\n  retries: 0,\n  use: { baseURL: \{text("http://127.0.0.1:\{port}")} },\n};\n"
}

///|
/// The seconds `replay` waits for the product to answer when `--up-timeout`
/// is not given.
pub let up_timeout_default : Int32 = 60

///|
/// The most seconds `--up-timeout` takes.
pub let up_timeout_max : Int32 = 3600

///|
/// How long `replay` waits for the product to answer: whole seconds from 1
/// to `up_timeout_max`. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct UpTimeout {
  seconds : Int32
}

///|
/// The only way to make an up-timeout: `moon prove` refuses one out of its
/// bound, `up_timeout_max`.
pub fn UpTimeout::new(
  seconds : Int32,
) -> UpTimeout where {
  proof_require: 1 <= seconds && seconds <= 3600,
} {
  { seconds, }
}

///|
/// The seconds.
pub fn UpTimeout::get(self : UpTimeout) -> Int32 {
  self.seconds
}

///|
/// `--up-timeout`'s seconds from its text: a whole number from 1 to
/// `up_timeout_max`, or why it is not one.
pub fn up_timeout(text : String) -> Result[UpTimeout, String] {
  let refused = Err(
    "`--up-timeout` takes whole seconds from 1 to \{up_timeout_max}, not `\{text}`",
  )
  if text.length() == 0 || text.length() > 4 {
    return refused
  }
  let mut seconds = 0
  for char in text {
    guard char >= '0' && char <= '9' else { return refused }
    seconds = seconds * 10 + (char.to_int() - '0'.to_int())
  }
  if seconds < 1 || seconds > 3600 {
    return refused
  }
  Ok(UpTimeout::new(seconds))
}
