///|
/// What `explore` does.
#derive(Eq, Debug)
pub(all) enum ExploreVerb {
  /// `trot-cli explore begin --flow <flow>`.
  Begin(flow~ : String, edit~ : FlowEdit)
  /// `trot-cli explore done --flow <flow>`: `cutoff` is why its last replay
  /// was cut off, and the basis of saying so.
  Done(flow~ : String, cutoff~ : (Cause, String)?, up_timeout~ : UpTimeout)
  /// `trot-cli explore review --flow <flow>`: `timeout` is how long lightbox
  /// waits for the owner, as it takes it.
  Review(flow~ : String, timeout~ : String, up_timeout~ : UpTimeout)
  /// `trot-cli explore record --flow <flow> --trace <trace> --finding <id>`:
  /// writes the scene flow's script from the trace at `trace`, from the
  /// repository's root unless absolute, of its provider session `session`,
  /// its expectations asserting `finding`, each sensitive input typed as
  /// `substitutes` says.
  Record(
    flow~ : String,
    trace~ : String,
    finding~ : String,
    session~ : String?,
    substitutes~ : FixedArray[Substitute],
  )
  /// `trot-cli explore record --flow <flow> --recording <recording>
  /// --finding <id>`: defines the scene flow from Moonlight's recording at
  /// `recording` (from the repository's root unless absolute, `-` for
  /// stdin), one step per action, and writes its script, each step's
  /// outcome asserting `finding`; `edit` sets its title, description and
  /// script.
  Recording(
    flow~ : String,
    recording~ : String,
    finding~ : String,
    edit~ : FlowEdit,
    substitutes~ : FixedArray[Substitute],
  )
}

///|
/// The fixture's own text a recorded script types into the control of the
/// semantic ID `target`, for an input the trace redacted.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Substitute {
  target : String
  text : String
}

///|
/// The fields of a flow a command sets; `None` leaves one as it is.
#derive(Eq, Debug)
pub(all) struct FlowEdit {
  title : String?
  description : String?
  engine : @ledger.Engine?
  script : String?
  steps : FixedArray[@ledger.Step]?
  /// Its place in lightbox's list, from 1: the flows from there on move one
  /// down, and the list is numbered anew.
  order : Int32?
  /// The target a scene flow is replayed for.
  target : @ledger.Target?
  /// Whether its target accepts its platform's compatibility mode beside
  /// its device (`true`), or its device alone (`false`).
  accept : Bool?
  /// The features its leased simulator needs; empty takes them back.
  needs : FixedArray[String]?
}

///|
/// The fields of a finding a command sets; `None` leaves one as it is.
#derive(Eq, Debug)
pub(all) struct FindingEdit {
  severity : @ledger.Severity?
  should_hold : String?
  seen : String?
  repro : FixedArray[String]?
}

///|
/// Why a flow no longer walks: what re-exploring a cut-off flow decides.
#derive(Eq, Debug)
pub(all) enum Cause {
  Revamp
  Broken
}

///|
/// Every cause, in the order the manual lists them.
pub fn Cause::all() -> Array[Cause] {
  [Revamp, Broken]
}

///|
pub impl @help.Table for Cause with fn code(self) {
  match self {
    Revamp => "revamp"
    Broken => "broken"
  }
}

///|
pub impl @help.Table for Cause with fn help(self) {
  match self {
    Revamp =>
      "The product changed on purpose: the script and the findings follow it."
    Broken =>
      "The product broke: the flow should still walk as it did, and a defect says so."
  }
}

///|
/// A file of the ledger to write: its path from the repository's root, and
/// what it holds.
pub type Write = (String, Json)

///|
/// `value`, or the refusal naming every fault of its shape: what is written
/// is read by the ledger's own reader first.
fn[T : ToJson + @json.FromJson] shaped(
  value : T,
  what : String,
) -> Result[T, Answer] {
  try @json.from_json(ToJson::to_json(value)) catch {
    @json.JsonDecodeError((_, why)) =>
      Err(Answer::usage("\{what} cannot be written: \{why}"))
  } noraise {
    value => Ok(value)
  }
}

///|
/// `target` as a flow is bound to it: accepting compatibility mode as
/// `accept` says, else as the flow's target before, `kept`, did, else as
/// `target` itself does; or why not, when `accept` is given and the flow is
/// bound to no target.
fn accepted(
  target : @ledger.Target?,
  kept : @ledger.Target?,
  accept : Bool?,
) -> Result[@ledger.Target?, String] {
  guard target is Some(target) else {
    guard accept is None else {
      return Err(
        "`--accept` says which environments a flow's target accepts, and the flow is bound to none: give `--target <platform>/<device family>` with it",
      )
    }
    return Ok(None)
  }
  let compatibility = accept.unwrap_or(kept.unwrap_or(target).compatibility)
  Ok(Some({ ..target, compatibility, }))
}

///|
/// What `explore begin` answers and writes: the flow's definition with
/// `edit` applied, a new flow's made of it alone.
fn begin(
  ledger : @ledger.Ledger,
  name : String,
  edit : FlowEdit,
) -> Result[(Answer, Array[Write]), Answer] {
  let entry = ledger
    .entry(name)
    .unwrap_or({
      flow: {
        name,
        title: "",
        description: "",
        order: None,
        engine: Playwright,
        script: Some(""),
        steps: [],
        target: None,
        needs: [],
      },
      findings: [],
      decisions: [],
      replay: None,
      trial: None,
    })
  let old = entry.flow
  let target = if edit.target is None { old.target } else { edit.target }
  let target = match accepted(target, old.target, edit.accept) {
    Ok(target) => target
    Err(why) => return Err(Answer::usage(why))
  }
  let flow = shaped(
    @ledger.Flow::{
      ..old,
      title: edit.title.unwrap_or(old.title),
      description: edit.description.unwrap_or(old.description),
      engine: edit.engine.unwrap_or(old.engine),
      script: if edit.script is None {
        old.script
      } else {
        edit.script
      },
      steps: edit.steps.unwrap_or(old.steps),
      target,
      needs: edit.needs.unwrap_or(old.needs),
    },
    "the flow `\{name}`",
  )
  flow.map(flow => {
    let flows = match edit.order {
      None => [flow]
      Some(order) => placed(ledger, flow, order)
    }
    let writes = []
    for flow in flows {
      if ledger.entry(flow.name).map(entry => entry.flow) != Some(flow) {
        let path = @ledger.flow_path(flow.name, @ledger.definition_file)
        writes.push((path, ToJson::to_json(flow)))
      }
    }
    let flow = flows.iter().find_first(f => f.name == name).unwrap_or(flow)
    (Flow(entry={ ..entry, flow, }), writes)
  })
}

///|
/// The ledger's flows in lightbox's order, `flow` among them at `order`
/// (from 1; past the last, last), each numbered by its place.
fn placed(
  ledger : @ledger.Ledger,
  flow : @ledger.Flow,
  order : Int32,
) -> Array[@ledger.Flow] {
  let flows = ledger.ordered().filter(f => f.name != flow.name)
  let at = if order < 1 {
    0
  } else if order - 1 > flows.length() {
    flows.length()
  } else {
    order - 1
  }
  flows.insert(at, flow)
  flows.mapi((i, f) => { ..f, order: Some(i + 1), })
}

///|
/// `--order`'s place from its text: a whole number from 1, or why it is not
/// one.
pub fn flow_order(text : String) -> Result[Int32, String] {
  let refused = Err(
    "`--order` takes a flow's place in the list, a whole number from 1, not `\{text}`",
  )
  guard whole(text) is Some(order) && order >= 1 else { return refused }
  Ok(order)
}

///|
/// `finding` with `edit` applied.
fn FindingEdit::apply(
  self : FindingEdit,
  finding : @ledger.Finding,
) -> @ledger.Finding {
  {
    ..finding,
    severity: if self.severity is None {
      finding.severity
    } else {
      self.severity
    },
    should_hold: self.should_hold.unwrap_or(finding.should_hold),
    seen: self.seen.unwrap_or(finding.seen),
    repro: self.repro.unwrap_or(finding.repro),
  }
}

///|
/// What a command that records answers, and the files it writes: `explore
/// begin`, `finding`'s `add`, `update` and `withdraw`, and `fix filed`,
/// `today` the date a
/// change of status carries. Done again, each writes nothing more.
pub fn record(
  request : Request,
  ledger : @ledger.Ledger,
  today : String,
) -> (Answer, Array[Write]) {
  let dir = request.dir()
  let problems = ledger.problems
    .iter()
    .filter(p => !(p.rule is NoLedger && request is Explore(_)))
    .to_array()
  if problems.length() > 0 {
    return (Answer::broken(dir, problems), [])
  }
  let recorded = match request {
    Explore(verb=Begin(flow~, edit~), ..) => begin(ledger, flow, edit)
    Finding(verb=List(..), ..) =>
      Err(Answer::usage("`finding list` records nothing"))
    Finding(verb=Add(flow~, id~, ..) as verb, ..)
    | Finding(verb=Update(flow~, id~, ..) as verb, ..)
    | Finding(verb=Withdraw(flow~, id~, ..) as verb, ..) =>
      record_finding(dir, ledger, flow, id, old => {
        edited(flow, id, verb, old, today)
      })
    Fix(verb=Filed(flow~, id~, issue~), ..) =>
      record_finding(dir, ledger, flow, id, old => {
        filing(flow, id, old, issue, today)
      })
    _ => Ok((Answer::usage("not a command that records"), []))
  }
  match recorded {
    Ok(recorded) => recorded
    Err(refused) => (refused, [])
  }
}

///|
/// What a command that records a finding answers and writes: the finding
/// `id` of `flow` as `change` makes it of the one there (if any), written
/// when it changed.
fn record_finding(
  dir : String,
  ledger : @ledger.Ledger,
  flow : String,
  id : String,
  change : (@ledger.Finding?) -> Result[@ledger.Finding, Answer],
) -> Result[(Answer, Array[Write]), Answer] {
  guard ledger.entry(flow) is Some(entry) else {
    return Err(no_flow(dir, flow))
  }
  let old = entry.findings.iter().find_first(finding => finding.id == id)
  let finding = match change(old) {
    Ok(finding) => finding
    Err(refused) => return Err(refused)
  }
  shaped(finding, "the finding `\{id}`").map(finding => {
    let path = @ledger.flow_path(flow, "findings/\{id}.json")
    let writes = if old == Some(finding) {
      []
    } else {
      [(path, ToJson::to_json(finding))]
    }
    (Recorded(finding={ flow, finding, }), writes)
  })
}

///|
/// The finding `id` of `flow` as `finding add`, `update` or `withdraw`
/// makes it of `old`, the one there.
fn edited(
  flow : String,
  id : String,
  verb : FindingVerb,
  old : @ledger.Finding?,
  today : String,
) -> Result[@ledger.Finding, Answer] {
  let finding : @ledger.Finding = match (verb, old) {
    (Add(kind~, edit~, ..), _) => {
      let history = match old {
        Some(old) => old.history
        None => [{ status: Open, at: today, issue: None, reason: None, }]
      }
      let blank : @ledger.Finding = {
        id,
        kind,
        severity: None,
        should_hold: "",
        seen: "",
        repro: [],
        history,
      }
      let added = edit.apply(blank)
      if old is Some(old) && old != added {
        return Err(
          Answer::refuse(
            FindingExists,
            "`\{flow}` has a finding `\{id}` already, and it says something else",
            "change it with `\{binary} finding update \{id} --flow \{flow}`, or add this one under another id",
          ),
        )
      }
      added
    }
    (_, None) => return Err(no_finding(flow, id))
    (Update(edit~, ..), Some(old)) => edit.apply(old)
    (Withdraw(why~, ..), Some(old)) =>
      if old.history.last() is Some({ status: Withdrawn, reason, .. }) &&
        reason == Some(why) {
        old
      } else {
        changed(old, Withdrawn, today, reason=why)
      }
    (List(..), Some(old)) => old
  }
  Ok(finding)
}

///|
/// The refusal of an id `flow` has no finding of.
fn no_finding(flow : String, id : String) -> Answer {
  Answer::refuse(
    NoFinding,
    "`\{flow}` has no finding `\{id}`",
    "run `\{binary} finding list --flow \{flow}` for the findings it has",
  )
}

///|
/// The decision `explore done` records of `entry`, whose last replay of its
/// target may have been cut off, `given` why: none when it was not, or when
/// the ledger holds one for that replay already; refused when it lacks one.
pub fn cutoff_decision(
  entry : @ledger.Entry,
  given : (Cause, String)?,
) -> Result[@ledger.Decision?, Answer] {
  let flow = entry.flow.name
  guard entry.last() is Some({ verdict: Cutoff, commit, .. }) else {
    if given is None {
      return Ok(None)
    }
    return Err(
      Answer::usage(
        "`--cutoff` says why the last replay was cut off, and that of `\{flow}` was not",
      ),
    )
  }
  let id = "cutoff-\{commit.clamped_view(end=12)}"
  guard given is Some((cause, basis)) else {
    if entry.decisions.iter().any(decision => decision.id == id) {
      return Ok(None)
    }
    return Err(
      Answer::refuse(
        CutoffUndecided,
        "the last replay of `\{flow}`, on \{commit}, was cut off, and nothing says whether the product was revamped or broke",
        "give `--cutoff revamp` or `--cutoff broken`, and `--basis` with what you decide it by",
      ),
    )
  }
  let options = Cause::all().map(cause => {
    "\{@help.Table::code(cause)}: \{@help.Table::help(cause)}"
  })
  shaped(
    @ledger.Decision::{
      id,
      by: "the worker who explored the flow again, for the owner",
      what: "why the replay of `\{flow}` on \{commit} was cut off",
      options: FixedArray::from_array(options),
      chose: @help.Table::code(cause),
      because: basis,
      undo: "explore the flow again, and give `explore done` the other `--cutoff`",
    },
    "the decision `\{id}`",
  ).map(decision => Some(decision))
}

///|
/// What keeps the plain trial run `report` of `entry` from passing: a flow
/// that did not walk, or every finding not asserted or not as it was
/// registered, and every assertion that names none.
fn trial_faults(
  entry : @ledger.Entry,
  trial : FlowReplay,
  tests : Array[Test],
) -> Array[Fault] {
  let script = script_of(entry)
  let again = "then run `\{binary} explore done --flow \{entry.flow.name}` again"
  if trial.log is Some(log) {
    return [not_run(log)]
  }
  if trial.cutoff is Some({ title, message, }) {
    return [
      {
        code: TrialFailed,
        message: "the trial run of `\{script}` was cut off in `\{title}`: \{message}",
        fix: "fix the script until the flow walks, \{again}",
      },
    ]
  }
  let faults = []
  let asserting = tests.filter(t => t.expects.length() > 0)
  let live = asserted(entry)
  for i, finding in live {
    let outcome = trial.findings[i].outcome
    let wanted : @ledger.Outcome = if finding.kind == Defect &&
      finding.status() != Fixed {
      Failed
    } else {
      Passed
    }
    if outcome is None || !asserting.iter().any(t => t.names(finding)) {
      faults.push({
        code: NotAsserted,
        message: "no test of `\{script}` asserts the finding `\{finding.id}`",
        fix: "assert it with `expect` in a test whose title names `[finding:\{finding.id}]`, or withdraw it with its reason, \{again}",
      })
    } else if outcome != Some(wanted) {
      let kind = @help.Table::code(finding.kind)
      let (did, should) = if wanted is Failed {
        ("passed", "fails until it is fixed: assert what should hold")
      } else {
        ("failed", "passes: assert what holds now")
      }
      let got = trial.findings[i].message
        .map(message => " (\{message})")
        .unwrap_or("")
      faults.push({
        code: TrialFailed,
        message: "the \{kind} `\{finding.id}` \{did} in the trial run of `\{script}`\{got}",
        fix: "a \{kind} \{should}, or register the finding as what it is, \{again}",
      })
    }
  }
  for t in asserting {
    if !live.iter().any(finding => t.names(finding)) {
      faults.push({
        code: AssertionUnnamed,
        message: "the assertion at `\{t.expects[0]}`, in `\{t.title}`, names no finding of `\{entry.flow.name}`",
        fix: "name the finding it asserts in the test's title as `[finding:<id>]` (`\{binary} finding add` registers one), or take it out, \{again}",
      })
    }
  }
  faults
}

///|
/// The fault of a trial whose product or Playwright did not run.
fn not_run(log : String) -> Fault {
  {
    code: TrialFailed,
    message: "the trial run asserted nothing: \{log}",
    fix: "run `\{binary} doctor`, and fix what the log says",
  }
}

///|
/// A trial's plain run, judged: the flow's replay, its script's tests, and
/// what keeps it from passing.
struct PlainRun {
  trial : FlowReplay
  tests : Array[Test]
  faults : Array[Fault]
}

///|
/// The plain run of `entry`'s trial, `run`, judged.
pub fn PlainRun::new(entry : @ledger.Entry, run : Run) -> PlainRun {
  let report = run.report()
  let (trial, _) = flow_replay(entry, report, "")
  let tests = script_tests(entry, report)
  { trial, tests, faults: trial_faults(entry, trial, tests), }
}

///|
/// How many runs the trial takes after its plain one: the n-th inverts the
/// n-th assertion of each test. None when the plain run already fails it.
pub fn PlainRun::inversions(self : PlainRun) -> Int32 {
  if self.faults.length() > 0 {
    return 0
  }
  let mut most = 0
  for t in self.tests {
    if t.expects.length() > most {
      most = t.expects.length()
    }
  }
  most
}

///|
/// What `explore done` answers of `entry`, its script's text `script`, from
/// its trial's `plain` run and its `inverted` ones, and the files it writes:
/// the trial, and `decision` when there is one. A trial that did not pass is
/// refused with every fault, and writes nothing.
pub fn tried(
  entry : @ledger.Entry,
  script : String,
  plain : PlainRun,
  inverted : Array[Run],
  decision : @ledger.Decision?,
) -> (Answer, Array[Write]) {
  let flow = entry.flow.name
  let { trial, tests, faults, } = plain
  let faults = faults.copy()
  let all = tests.copy()
  for run in inverted {
    let report = run.report()
    if report.ran is Unreported(log) {
      faults.push(not_run(log))
    }
    all.push_iter(script_tests(entry, report).iter())
  }
  if faults.is_empty() {
    for t in tests {
      for at in t.expects {
        if !all.iter().any(o => o.title == t.title && o.red.contains(at)) {
          faults.push({
            code: NeverRed,
            message: "the assertion at `\{at}`, in `\{t.title}`, was never seen red: with its expectation inverted, the test did not fail at it",
            fix: "let it fail the test (await it, call its matcher, catch nothing around it), or take it out, then run `\{binary} explore done --flow \{flow}` again",
          })
        }
      }
    }
  }
  if faults.length() > 0 {
    let error = "the script of `\{flow}` did not pass its trial run"
    return (Refused(error~, faults=FixedArray::from_array(faults)), [])
  }
  let writes = [
    (
      @ledger.flow_path(flow, @ledger.trial_file),
      ToJson::to_json(@ledger.Trial::of(script)),
    ),
  ]
  if decision is Some(decision) {
    writes.push(
      (
        @ledger.flow_path(flow, "decisions/\{decision.id}.json"),
        ToJson::to_json(decision),
      ),
    )
  }
  (Tried(trial~), writes)
}

///|
/// How the trial's config marks an assertion: the type of the annotation
/// naming its place, and what opens the mark in its error's message.
let expect_mark : String = "trot-cli.expect"

///|
/// What a trial's config runs before the script loads: `expect` of the
/// product's Playwright, wrapped. Each assertion is told by its place in the
/// source; the test is annotated with it, and its error's message carries it.
/// The `nth` assertion of each test (from 1; 0 for none) is inverted: once it
/// held, its opposite is asserted, for a second at most.
fn watched_expect(dir : String, nth : Int32) -> String {
  let text = (value : String) => Json::string(value).stringify()
  (
    #|import { createRequire } from 'node:module';
  ) +
  "\nconst dir = \{text(dir)}, nth = \{nth}, mark = \{text(expect_mark)};\n" +
  (
    #|const pw = createRequire(dir + '/package.json')('@playwright/test');
    #|const places = new WeakMap();
    #|const place = () => {
    #|  const frame = new Error().stack.split('\n')
    #|    .find((f) => f.includes(dir + '/') && !f.includes('/node_modules/'));
    #|  const at = frame?.slice(frame.indexOf(dir + '/') + dir.length + 1);
    #|  return at?.match(/^.*:\d+:\d+/)?.[0] ?? 'a place outside the repository';
    #|};
    #|const opposite = (matchers) => new Proxy(matchers, {
    #|  get: (m, name) => name === 'not' ? m
    #|    : name === 'resolves' || name === 'rejects' ? opposite(m[name]) : m.not[name],
    #|});
    #|const inverted = (held, opposed) => new Proxy(held, {
    #|  get: (_, name) => ['not', 'resolves', 'rejects'].includes(name)
    #|    ? inverted(held[name], () => opposed()[name])
    #|    : (...args) => {
    #|      const first = held[name](...args);
    #|      const then = () => opposed()[name](...args);
    #|      return typeof first?.then === 'function' ? first.then(then) : then();
    #|    },
    #|});
    #|const watch = (real, brief) => (actual, given) => {
    #|  let info;
    #|  try { info = pw.test.info(); } catch { return real(actual, given); }
    #|  const at = place();
    #|  if (!places.has(info)) places.set(info, []);
    #|  const seen = places.get(info);
    #|  if (!seen.includes(at)) {
    #|    seen.push(at);
    #|    info.annotations.push({ type: mark, description: at });
    #|  }
    #|  const options = typeof given === 'string' ? { message: given } : { ...given };
    #|  options.message = (options.message ? options.message + '\n' : '') + `[${mark} ${at}]`;
    #|  const held = real(actual, options);
    #|  return seen.indexOf(at) + 1 === nth
    #|    ? inverted(held, () => opposite(brief(actual, options))) : held;
    #|};
    #|const wrap = (real) => new Proxy(real, {
    #|  apply: (_, __, args) => watch(real, real.configure({ timeout: 1000 }))(...args),
    #|  get: (_, name) => name === 'soft' ? watch(real.soft, real.configure({ timeout: 1000, soft: true }))
    #|    : name === 'poll' ? watch(real.poll, (f, o) => real.poll(f, { ...o, timeout: 1000 }))
    #|    : name === 'configure' || name === 'extend' ? (...args) => wrap(real[name](...args))
    #|    : real[name],
    #|});
    #|pw.expect = wrap(pw.expect);
    #|
  )
}
