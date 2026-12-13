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
/// for `setup-failed` the tail of the log that says why, and how long, in
/// milliseconds, its script's tests took and the product took to come up
/// (`None` when no test ran, or the product did not come up). The times are
/// the answer's alone: the flow's replay record keeps none. Where it ran,
/// as its record keeps it: the flow's target, and the runtime its provider
/// observed, `None` when it reached none.
#derive(Eq, Debug)
pub(all) struct FlowReplay {
  flow : String
  target : @ledger.Target?
  runtime : @ledger.Runtime?
  verdict : @ledger.Verdict
  findings : FixedArray[FindingReplay]
  failures : FixedArray[TestFailure]
  cutoff : TestFailure?
  log : String?
  script_ms : Int64?
  up_ms : Int64?
}

///|
/// How the service's run of the flows went.
#derive(Eq, Debug)
pub(all) enum Run {
  /// The product, or the simulator it runs on, never got ready: `log` says
  /// why, its log's tail.
  NotUp(log~ : String)
  /// Playwright ran: its JSON report, `None` when it wrote none, the tail of
  /// what it printed, and the milliseconds the product took to come up
  /// (`None` when none was started); for a scene run, the runtime its
  /// provider session was bound to.
  Ran(
    report~ : String?,
    output~ : String,
    up_ms~ : Int64?,
    runtime~ : @ledger.Runtime?,
  )
}

///|
/// The flows `request` runs, a replay or a trial: those named, else every
/// flow of the ledger with a script; or the refusal of a ledger that breaks a
/// rule, a flow it has not, or one with no script. A trial is what an
/// untried script is run for, so that rule does not refuse one. A run whose
/// pictures go to lightbox is refused while `lightbox.flows.json`, which goes
/// with them, is not the ledger's flows.
pub fn plan(
  request : Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
) -> Result[Array[@ledger.Entry], Answer] {
  let dir = request.dir()
  let problems = @ledger.check(tree, ledger, scripts).filter(problem => {
    !(problem.rule is Untried && request is Explore(_))
  })
  if request is (Replay(lightbox=true, ..) | Explore(verb=Review(..), ..)) {
    problems.push_iter(@ledger.stale_flows_file(tree, ledger).iter())
  }
  if problems.length() > 0 {
    return Err(Answer::broken(dir, problems))
  }
  let flows : FixedArray[String] = match request {
    Replay(flows~, ..) => flows
    Explore(verb=Done(flow~, ..) | Review(flow~, ..), ..)
    | Fix(verb=Done(flow~, ..), ..) => [flow]
    _ => []
  }
  if flows.length() == 0 {
    return Ok(
      ledger.entries
      .iter()
      .filter(entry => entry.flow.script is Some(_))
      .to_array(),
    )
  }
  let entries = []
  for name in flows {
    guard ledger.entry(name) is Some(entry) else {
      return Err(no_flow(dir, name))
    }
    if entry.flow.script is None {
      return Err(
        Answer::refuse(
          NoScript,
          "`\{name}` has no script yet, so nothing to run",
          "explore it: `\{binary} explore begin --flow \{name} --script <path>`, then write the script there",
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
/// The script of `entry`, a flow `plan` let run: it has one.
pub fn script_of(entry : @ledger.Entry) -> String {
  entry.flow.script.unwrap_or("")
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
/// it ended and the milliseconds its last result took, the steps it
/// pictured, and in a trial the places of the assertions it made and of
/// those that failed it.
struct Test {
  file : String
  title : String
  ending : Ending
  ms : Int64
  shots : Array[Shot]
  expects : Array[String]
  red : Array[String]
}

///|
/// Whether the test's title names `finding`.
fn Test::names(self : Test, finding : @ledger.Finding) -> Bool {
  @ledger.named_findings(self.title).contains(finding.id)
}

///|
/// What an error's message `text` says without the marks a trial puts in it,
/// and the places they name.
fn unmarked(text : String) -> (String, Array[String]) {
  let out = StringBuilder()
  let places = []
  let mut rest = text[:]
  while rest.split_once("[\{expect_mark} ") is Some((before, marked)) &&
        marked.split_once("]") is Some((at, after)) {
    out.write_view(before)
    places.push(at.to_owned())
    rest = after.strip_prefix("\n\n").unwrap_or(after)
  }
  out.write_view(rest)
  (out.to_string(), places)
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
  let (message, _) = unmarked(plain(message))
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
        let expects = array_of(t, "annotations").filter_map(note => {
          match note {
            Object(note) if text_of(note, "type") == Some(expect_mark) =>
              text_of(note, "description")
            _ => None
          }
        })
        let red = []
        let shots = []
        let mut ms = 0L
        if array_of(t, "results").last() is Some(Object(result)) {
          if result.get("duration") is Some(Number(duration, ..)) {
            ms = duration.to_int64()
          }
          shots.push_iter(shots_of(result).iter())
          for error in array_of(result, "errors") {
            if error is Object(error) && text_of(error, "message") is Some(text) {
              red.push_iter(unmarked(plain(text)).1.iter())
            }
          }
        }
        tests.push({ file, title, ending: ending(t), ms, shots, expects, red, })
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
/// What a finding's tests say of it: the first that failed its assertion,
/// else passed when every one passed, else nothing (cut off, skipped, none).
fn judged(
  finding : @ledger.Finding,
  tests : Array[Test],
  last : @ledger.Seen?,
) -> FindingReplay {
  let naming = tests.filter(t => t.names(finding))
  let failed = naming.filter_map(t => {
    match t.ending {
      Asserted(message~, expected~, actual~) =>
        Some((Some(message), expected, actual))
      _ => None
    }
  })
  let (outcome, (message, expected, actual)) : (
    @ledger.Outcome?,
    (String?, String?, String?),
  ) = match failed {
    [first, ..] => (Some(Failed), first)
    [] if naming.length() > 0 && naming.iter().all(t => t.ending is Passed) =>
      (Some(Passed), (None, None, None))
    [] => (None, (None, None, None))
  }
  {
    id: finding.id,
    kind: finding.kind,
    outcome,
    since_last: since(last, outcome),
    expected,
    actual,
    message,
  }
}

///|
/// What a run's Playwright reported. An enum of its own, not a `Result`:
/// `moon prove` reads no `Result` in a struct's field.
priv enum Reported {
  /// Its tests, and the errors it ran none for.
  Tests(Array[Test], Array[String])
  /// The log of why it has no report.
  Unreported(String)
}

///|
/// What a run says, the milliseconds the product took to come up, and the
/// runtime it ran on.
pub struct Report {
  priv ran : Reported
  priv up_ms : Int64?
  priv runtime : @ledger.Runtime?
}

///|
/// What a run says: its report's tests and errors, or the log of why it has
/// none.
pub fn Run::report(self : Run) -> Report {
  match self {
    NotUp(log~) => { ran: Unreported(log), up_ms: None, runtime: None, }
    Ran(report~, output~, up_ms~, runtime~) => {
      let ran = match report.bind(report_tests) {
        Some((tests, errors)) => Tests(tests, errors)
        None =>
          Unreported(
            "Playwright wrote no report; the tail of what it printed:\n\{output}",
          )
      }
      { ran, up_ms, runtime, }
    }
  }
}

///|
/// The tests of `entry`'s script in `report`; none when it has no report.
fn script_tests(entry : @ledger.Entry, report : Report) -> Array[Test] {
  match report.ran {
    Tests(all, _) =>
      all.filter(t => script_path(t.file) == script_path(script_of(entry)))
    Unreported(_) => []
  }
}

///|
/// The replay of `entry` on `commit`, and its record: from the report's
/// tests and errors (the errors for a script that ran no test), or `setup-
/// failed` with the log that says why. A finding this replay did not assert
/// keeps its last recorded result, and a step `handed` holds no picture of,
/// its last.
fn flow_replay(
  entry : @ledger.Entry,
  report : Report,
  commit : String,
  handed? : Handed,
) -> (FlowReplay, @ledger.Replay) {
  let script = script_path(script_of(entry))
  let (tests, cutoff, log) : (Array[Test], TestFailure?, String?) = match
    report.ran {
    Unreported(log) => ([], None, Some(log))
    Tests(_, errors) => {
      let tests = script_tests(entry, report)
      let broke = tests.filter_map(t => {
        match t.ending {
          Broke(message~) => Some({ title: t.title, message, })
          _ => None
        }
      })
      let cutoff = match (tests, errors) {
        ([], []) =>
          Some({
            title: script,
            message: "Playwright ran no test of `\{script}`",
          })
        ([], errors) => Some({ title: script, message: errors.join("\n"), })
        _ => broke.get(0)
      }
      (tests, cutoff, None)
    }
  }
  let failures = tests.filter_map(t => {
    match t.ending {
      Asserted(message~, ..) if @ledger.named_findings(t.title).is_empty() =>
        Some({ title: t.title, message, })
      _ => None
    }
  })
  let findings = []
  let seen = []
  for finding in asserted(entry) {
    let last = entry.last().bind(replay => replay.seen(finding.id))
    let judged = judged(finding, tests, last)
    findings.push(judged)
    match (judged.outcome, last) {
      (Some(outcome), _) => {
        let red = if outcome is Failed {
          Some(commit)
        } else {
          last.bind(last => last.red)
        }
        seen.push(@ledger.Seen::{ id: finding.id, outcome, commit, red, })
      }
      (None, Some(last)) => seen.push(last)
      (None, None) => ()
    }
  }
  let verdict : @ledger.Verdict = if log is Some(_) {
    SetupFailed
  } else if cutoff is Some(_) {
    Cutoff
  } else if failures.length() > 0 ||
    findings.iter().any(f => f.outcome == Some(Failed)) {
    Red
  } else {
    Green
  }
  (
    {
      flow: entry.flow.name,
      target: entry.flow.target,
      runtime: report.runtime,
      verdict,
      findings: FixedArray::from_array(findings),
      failures: FixedArray::from_array(failures),
      cutoff,
      log,
      script_ms: if tests.is_empty() {
        None
      } else {
        Some(tests.fold(init=0L, (sum, t) => sum + t.ms))
      },
      up_ms: report.up_ms,
    },
    {
      commit,
      verdict,
      findings: FixedArray::from_array(seen),
      pictures: last_pictures(entry, report, handed),
      target: entry.flow.target,
      runtime: report.runtime,
    },
  )
}

///|
/// What the replay on `commit` answers, from each flow's report, and the files
/// it writes: each flow's replay record, and each
/// `filed` defect it saw pass, `fixed` as of `today`. `handed` is what
/// lightbox took of it, when it was handed anything.
pub fn replayed(
  commit : String,
  reports : Array[(@ledger.Entry, Report)],
  today : String,
  handed? : Handed,
) -> (Answer, Array[Write]) {
  let replays = []
  let writes = []
  for item in reports {
    let (entry, report) = item
    let (replay, written, _) = replay_writes(
      entry,
      report,
      commit,
      today,
      handed?,
    )
    replays.push(replay)
    writes.push_iter(written.iter())
  }
  (
    Replayed(commit~, replays=FixedArray::from_array(replays), lightbox=handed),
    writes,
  )
}

///|
/// The Playwright config a run has, trot-cli's own rather than the
/// product's: the product's repository at `dir` (an absolute path) its test
/// directory, only `script` run, its base URL the product at `port`, its
/// JSON report written to `report`, its artifacts under `results`. A trial
/// run gives `inverting`: which assertion of each test to invert, from 1, or
/// 0 for none. A run whose engine drives the app through WebdriverIO gives
/// `driver`, what WebdriverIO's `attach` takes to join the run's session:
/// each test is handed it as `driver`, and the tests of the script run one
/// after another on that one session. A scene run bound to a target gives
/// `bound`, what `SceneSession::bound` answers: the driver handed then holds
/// every state and picture to that target and runtime.
pub fn playwright_config(
  dir : String,
  script : String,
  port : Int32,
  report~ : String,
  results~ : String,
  inverting~ : Int32?,
  driver~ : Json?,
  bound? : Json,
) -> String {
  let text = (value : String) => Json::string(value).stringify()
  let watched = match inverting {
    Some(nth) => watched_expect(dir, nth)
    None => ""
  }
  let (driver, one_device) = match driver {
    Some(attach) =>
      (
        driver_fixture(dir, attach, bound),
        "  workers: 1,\n  timeout: 120000,\n",
      )
    None => ("", "")
  }
  watched +
  driver +
  (
    #|// Written by trot-cli for one run.
    #|const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    #|export default {
  ) +
  "\n  testDir: \{text(dir)},\n  testMatch: new RegExp('(^|/)' + escape(\{text(script_path(script))}) + '$'),\n  outputDir: \{text(results)},\n  reporter: [['json', { outputFile: \{text(report)} }]],\n  retries: 0,\n\{one_device}  use: { baseURL: \{text("http://127.0.0.1:\{port}")} },\n};\n"
}

///|
/// What a config adds for a run that gives `driver`: each test's `driver`,
/// WebdriverIO of the product at `dir` attached with `attach`; for a run
/// `bound` to a target, guarded by `bound_guard`.
fn driver_fixture(dir : String, attach : Json, bound : Json?) -> String {
  let (guard_code, guarded) = match bound {
    Some(bound) =>
      (
        "  const bound = \{bound.stringify()};\n" + bound_guard,
        "await guard(await attach(session))",
      )
    None => ("", "await attach(session)")
  }
  "{\n  const { createRequire } = await import('node:module');\n  const { pathToFileURL } = await import('node:url');\n  const product = createRequire(\{Json::string(dir + "/package.json").stringify()});\n  const session = \{attach.stringify()};\n" +
  guard_code +
  (
    #|  const pw = product('@playwright/test');
    #|  pw.test = pw.test.extend({
    #|    driver: [async ({}, use) => {
    #|      const { attach } = await import(pathToFileURL(product.resolve('webdriverio')).href);
  ) +
  "\n      const driver = \{guarded};\n" +
  (
    #|      await use(driver);
    #|      if (driver.settle) await driver.settle();
    #|    }, { scope: 'worker' }],
    #|  });
    #|}
    #|
  )
}

///|
/// The guard of a driver bound to a target, `bound`: `{"target", "runtime",
/// "file"}`. It hands the script a driver whose every scene state (of Select,
/// Reset, Reload, Get State and Inspect) must carry the observation of that
/// target and runtime, and whose `takeScreenshot` is the profile's Capture,
/// judged by the product's `moonlight-protocol` (`verify`, which answers
/// `{ environment }` or `{ reason }` from profile 1.3, `null` or the reason
/// before) against the latest state, drawn in the runtime's environment,
/// and its digest checked; after the tests, the state once more. What
/// does not hold first is written to `file`, and each thrown: the run is no
/// product's verdict but a host's, and the service answers it
/// `setup-failed`.
let bound_guard : String =
  #|  const guard = async (browser) => {
  #|    const { verify, addExtensionCommands } = await import(pathToFileURL(product.resolve('moonlight-protocol/conformance/profile.mjs')).href);
  #|    const { writeFileSync } = await import('node:fs');
  #|    const { createHash } = await import('node:crypto');
  #|    const { target, runtime } = bound;
  #|    const fields = { target: ['platform', 'deviceFamily'], runtime: ['platform', 'deviceFamily', 'environment', 'osVersion'] };
  #|    const same = (kind, a, b) => !!a && !!b && fields[kind].every((f) => a[f] === b[f]);
  #|    const named = (r) => (r ? fields.runtime.map((f) => r[f]).join(' ') : 'no runtime');
  #|    const off = (why) => {
  #|      const message = `the host changed under the run: ${why}; the session was bound to ${target.platform}/${target.deviceFamily} on ${named(runtime)}, and nothing it showed after is evidence of that target`;
  #|      try { writeFileSync(bound.file, message, { flag: 'wx' }); } catch {}
  #|      throw new Error(`trot-cli: ${message}`);
  #|    };
  #|    const held = (state, what) => {
  #|      const o = state?.observation;
  #|      if (!o) off(`${what} carries no observation, so its host is unknown`);
  #|      if (!same('target', o.target, target)) off(`${what} was rendered for ${o.target ? `${o.target.platform}/${o.target.deviceFamily}` : 'no target'}`);
  #|      if (!same('runtime', o.runtime, runtime)) off(`${what} was rendered on ${named(o.runtime)}`);
  #|      return state;
  #|    };
  #|    addExtensionCommands(browser);
  #|    const states = { moonlightSelect: (r) => r, moonlightReset: (r) => r, moonlightReload: (r) => r, moonlightGetState: (r) => r, moonlightInspect: (r) => r.state };
  #|    const picture = async () => {
  #|      const capture = await browser.moonlightCapture();
  #|      const verdict = verify(target, capture, held(await browser.moonlightGetState(), 'the state after a picture'));
  #|      const why = verdict === null || typeof verdict === 'string' ? verdict : verdict.reason;
  #|      if (why) off(`a picture's capture is ${why}`);
  #|      if (verdict?.environment && verdict.environment !== runtime.environment) off(`a picture was verified as drawn in ${verdict.environment}`);
  #|      held(capture.state, 'a picture');
  #|      const digest = `sha256:${createHash('sha256').update(Buffer.from(capture.image, 'base64')).digest('hex')}`;
  #|      if (digest !== capture.digest) off(`a picture's bytes are not the digest its capture names`);
  #|      return capture.image;
  #|    };
  #|    const settle = async () => { held(await browser.moonlightGetState(), 'the state after the tests'); };
  #|    return new Proxy(browser, {
  #|      get(on, key) {
  #|        if (key === 'takeScreenshot') return picture;
  #|        if (key === 'settle') return settle;
  #|        if (key in states) return async (...args) => { const result = await on[key](...args); held(states[key](result), key); return result; };
  #|        const value = Reflect.get(on, key);
  #|        return typeof value === 'function' ? value.bind(on) : value;
  #|      },
  #|    });
  #|  };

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
  guard whole(text) is Some(seconds) && seconds >= 1 && seconds <= 3600 else {
    return refused
  }
  Ok(UpTimeout::new(seconds))
}

///|
/// The whole number `text` writes in at most four digits; `None` for any
/// other text.
fn whole(text : String) -> Int32? {
  if text.length() == 0 || text.length() > 4 {
    return None
  }
  let mut n = 0
  for char in text {
    guard char >= '0' && char <= '9' else { return None }
    n = n * 10 + (char.to_int() - '0'.to_int())
  }
  Some(n)
}
