///|
/// The binary's name, as its messages write it.
pub let binary : String = "trot-cli"

///|
/// The exit code of an answer naming a rule the ledger breaks: `check`'s
/// finding, and any command that reads a ledger that does not read.
pub let ledger_exit : Int32 = 3

///|
/// What `flow` does.
#derive(Eq, Debug)
pub(all) enum FlowVerb {
  /// `trot-cli flow list`.
  List
  /// `trot-cli flow show <flow>`.
  Show(flow~ : String)
  /// `trot-cli flow import <file>`: a hand-written `lightbox.flows.json`, its
  /// path from the repository's root, its flows driven by `engine`.
  Import(file~ : String, engine~ : @ledger.Engine)
}

///|
/// What `finding` does.
#derive(Eq, Debug)
pub(all) enum FindingVerb {
  /// `trot-cli finding list`: of one flow, of one kind, only those `open`.
  List(flow~ : String?, kind~ : @ledger.Kind?, open~ : Bool)
  /// `trot-cli finding add <id> --flow <flow> --kind <kind>`.
  Add(flow~ : String, id~ : String, kind~ : @ledger.Kind, edit~ : FindingEdit)
  /// `trot-cli finding update <id> --flow <flow>`.
  Update(flow~ : String, id~ : String, edit~ : FindingEdit)
  /// `trot-cli finding withdraw <id> --flow <flow> --why <why>`.
  Withdraw(flow~ : String, id~ : String, why~ : String)
}

///|
/// A command, as data: what the binary parsed. `dir` is the product's
/// repository, whose `qa/` holds the ledger.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `trot-cli doctor`.
  Doctor(dir~ : String)
  /// `trot-cli check`: with `open`, each defect not ended is a problem too.
  Check(dir~ : String, open~ : Bool)
  /// `trot-cli flow <verb>`.
  Flow(verb~ : FlowVerb, dir~ : String)
  /// `trot-cli finding <verb>`.
  Finding(verb~ : FindingVerb, dir~ : String)
  /// `trot-cli explore <verb>`.
  Explore(verb~ : ExploreVerb, dir~ : String)
  /// `trot-cli ios <verb>`.
  Ios(verb~ : IosVerb, dir~ : String)
  /// `trot-cli replay`: the flows named, every one with a script when `flows` is
  /// empty, waiting `up_timeout` seconds at most for the product to answer;
  /// with `lightbox`, each step's picture is handed to lightbox.
  Replay(
    flows~ : FixedArray[String],
    up_timeout~ : UpTimeout,
    lightbox~ : Bool,
    dir~ : String,
  )
  /// `trot-cli lightbox flows`: with `language`, the ledger's labels are in
  /// it from now on.
  LightboxFlows(language~ : String?, dir~ : String)
  /// `trot-cli fix <verb>`.
  Fix(verb~ : FixVerb, dir~ : String)
}

///|
/// The repository a request reads.
pub fn Request::dir(self : Request) -> String {
  match self {
    Doctor(dir~)
    | Check(dir~, ..)
    | Fix(dir~, ..)
    | Flow(dir~, ..)
    | Finding(dir~, ..)
    | Explore(dir~, ..)
    | LightboxFlows(dir~, ..)
    | Ios(dir~, ..)
    | Replay(dir~, ..) => dir
  }
}

///|
/// What `doctor` found, and the line that fixes it.
#derive(Eq, Debug)
pub(all) struct Finding {
  finding : String
  fix : String
}

///|
/// Why `trot-cli` refused a command.
#derive(Eq, Debug)
pub(all) enum Refusal {
  /// The arguments do not parse.
  Usage
  /// The ledger has no flow of the name given.
  NoFlow
  /// The ledger breaks one of its rules.
  Ledger(@ledger.Rule)
  /// The repository has changes not committed, or no commit.
  NotCommitted
  /// A flow named to run has no script yet.
  NoScript
  /// A flow to import is one the ledger has.
  FlowExists
  /// The file to import is not lightbox's flow file.
  BadFlows
  /// lightbox did not take what it was handed.
  Lightbox
  /// No exploring session of the product runs.
  NoSession
  /// The simulator, Appium, WebDriverAgent or the app did not do its part.
  IosFailed
  /// The flow has no finding of the id given.
  NoFinding
  /// The flow has another finding of the id given.
  FindingExists
  /// The flow's last replay was cut off, and nothing says why.
  CutoffUndecided
  /// The trial run did not end as the findings say.
  TrialFailed
  /// No test asserts a finding.
  NotAsserted
  /// An assertion names no finding.
  AssertionUnnamed
  /// An assertion was never seen red.
  NeverRed
  /// No replay saw the defect red on a commit before this one.
  NoRed
  /// The defect is still red on this commit.
  StillRed
  /// The finding is not a defect waiting for its end.
  NotOpen
  /// The trace to record is not there, or records no flow a script replays.
  BadTrace
  /// The flow to record is not a scene flow.
  NotScene
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  let all = [Usage, NoFlow]
  for rule in @ledger.Rule::all() {
    all.push(Ledger(rule))
  }
  all.push_iter(
    [
      NotCommitted,
      NoScript,
      FlowExists,
      BadFlows,
      Lightbox,
      NoSession,
      IosFailed,
      NoFinding,
      FindingExists,
      CutoffUndecided,
      TrialFailed,
      NotAsserted,
      AssertionUnnamed,
      NeverRed,
      NoRed,
      StillRed,
      NotOpen,
      BadTrace,
      NotScene,
    ].iter(),
  )
  all
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  match self {
    Usage => "usage"
    NoFlow => "no_flow"
    NotCommitted => "not_committed"
    NoScript => "no_script"
    FlowExists => "flow_exists"
    BadFlows => "bad_flows"
    Lightbox => "lightbox"
    NoSession => "no_session"
    IosFailed => "ios_failed"
    NoFinding => "no_finding"
    FindingExists => "finding_exists"
    CutoffUndecided => "cutoff_undecided"
    TrialFailed => "trial_failed"
    NotAsserted => "not_asserted"
    AssertionUnnamed => "assertion_unnamed"
    NeverRed => "never_red"
    NoRed => "no_red"
    StillRed => "still_red"
    NotOpen => "not_open"
    BadTrace => "bad_trace"
    NotScene => "not_scene"
    Ledger(rule) => @help.Table::code(rule)
  }
}

///|
pub impl @help.Table for Refusal with fn help(self) {
  match self {
    Usage =>
      "The arguments do not parse: the message names what is wrong, and the command's `--help` says what it takes."
    NoFlow =>
      "The ledger has no flow of that name: `trot-cli flow list` lists the flows it has."
    NotCommitted =>
      "The repository at `--dir` has changes not committed (a replay record aside), or is not a git repository with a commit: a replay is of a commit, which its record names."
    NoScript =>
      "A flow named to run has no script: it was imported and not explored yet (`trot-cli explore --help`)."
    FlowExists =>
      "`flow import` would define a flow the ledger has: a file is imported once, and from then on generated."
    BadFlows =>
      "The file given to `flow import` is not there, not a flow file as `lightbox add --help` describes it, or in another language than the ledger's flows."
    Lightbox =>
      "lightbox did not run, refused what it was handed, or waited its time for the owner, its own message and fix answered; or the run pictured no step to hand it."
    NoSession =>
      "`ios screen` has no session to look at: none was started for the product at `--dir`, or it ended."
    IosFailed =>
      "An `ios` command's simulator, Appium, WebDriverAgent or app did not do its part; the message says which, with the tail of its log."
    NoFinding =>
      "The flow has no finding of that id: `trot-cli finding list` lists those it has."
    FindingExists =>
      "The flow has a finding of that id that says something else: `finding update` changes it."
    CutoffUndecided =>
      "The flow's last replay was cut off, and `explore done` was not told whether the product was revamped or broke."
    TrialFailed =>
      "The trial run did not end as it must: every defect not fixed red, every other finding green, no action cut off."
    NotAsserted =>
      "No test that names the finding in its title made an assertion (an `expect`) in the trial run."
    AssertionUnnamed =>
      "A test made an assertion in the trial run, and its title names no defect or baseline of the flow that is not withdrawn."
    NeverRed =>
      "An assertion did not fail its test when its expectation was inverted: not awaited, caught, or its matcher never called, it guards nothing."
    NoRed =>
      "`fix done` found no red to prove the fix against: no replay recorded the defect failed on a commit before this one (`trot-cli replay` on the commit before the fix records it)."
    StillRed =>
      "`fix done` saw the defect red on this commit: a replay recorded it failed here, or the one it ran did not see it pass."
    NotOpen =>
      "The finding is no defect waiting for its end: a baseline or a suggestion has none, a withdrawn defect is gone, and a fixed one is not filed."
    BadTrace =>
      "The trace or recording given to `explore record` is not there, or records no flow a script can replay: the message says what it lacks (an action of one session, from one scenario and variant, an inspection after the last for a trace, a semantic ID of each control acted on and of no other, a substitute for each sensitive input)."
    NotScene =>
      "`explore record` writes the script of a scene flow only: `explore begin --engine scene` makes the flow one, and a recording defines a new one so."
    Ledger(rule) => @help.Table::help(rule)
  }
}

///|
/// One reason a command was refused: its code, what happened, its fix.
#derive(Eq, Debug)
pub(all) struct Fault {
  code : Refusal
  message : String
  fix : String
}

///|
/// A finding of a flow, as `finding list` answers it.
#derive(Eq, Debug)
pub(all) struct FlowFinding {
  flow : String
  finding : @ledger.Finding
}

///|
/// What a command answers: the one JSON object it prints. Its lists are
/// `FixedArray`s: `moon prove` 0.1.20261126 cannot read an `Array` in an
/// enum's payload.
#derive(Eq, Debug)
pub(all) enum Answer {
  /// `flow show`'s answer: the flow, its findings and its decisions.
  Flow(entry~ : @ledger.Entry)
  /// `check`'s answer when the ledger keeps every rule: what it checked.
  Checked(flows~ : Int32, findings~ : Int32, decisions~ : Int32)
  /// `flow list`'s answer: every flow's definition; `flow import`'s, those
  /// it defined; `lightbox flows`', those of the file, in its order.
  Flows(flows~ : FixedArray[@ledger.Flow])
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Finding])
  /// `finding list`'s answer: each finding with its flow.
  Findings(findings~ : FixedArray[FlowFinding])
  /// `finding add`, `update` and `withdraw`'s answer, and `fix filed`'s: the
  /// finding as it is.
  Recorded(finding~ : FlowFinding)
  /// `fix done`'s answer: the defect fixed, and the replay that saw it green.
  Fixed(finding~ : FlowFinding, replay~ : FlowReplay)
  /// `explore done`'s answer: the trial run its script passed.
  Tried(trial~ : FlowReplay)
  /// `explore record`'s answer: the flow whose script it wrote, at `script`,
  /// from the trace's provider session `session`: how many inputs it
  /// replays, and the semantic IDs whose state it expects.
  Scripted(
    flow~ : String,
    script~ : String,
    session~ : String,
    inputs~ : Int32,
    expects~ : FixedArray[String],
  )
  /// `explore review`'s answer: the owner's feedback, the JSON lightbox
  /// answered as text: `moon prove` cannot read a `Json` here either.
  Reviewed(review~ : String)
  /// `replay`'s answer: the commit it ran on, each flow's replay, and with
  /// `--lightbox` what lightbox was handed.
  Replayed(
    commit~ : String,
    replays~ : FixedArray[FlowReplay],
    lightbox~ : Handed?,
  )
  /// `ios session start`'s answer: the session; `ios session stop`'s, the one
  /// it stopped, if any.
  Session(session~ : Session?)
  /// `ios screen`'s answer.
  Screen(screen~ : Screen)
  /// `ios wda`'s answer: where WebDriverAgent is built, and whether this run
  /// `built` it.
  Wda(path~ : String, built~ : Bool)
  /// A refusal, naming every fault at once.
  Refused(error~ : String, faults~ : FixedArray[Fault])
}

///|
/// An exit code: 0 for an answer, 1 to 125 for a refusal, so it never reads
/// as a signal or a shell's own code. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct ExitCode {
  code : Int32
}

///|
/// The only way to make an exit code: `moon prove` refuses one past 125.
pub fn ExitCode::new(
  code : Int32,
) -> ExitCode where {
  proof_require: 0 <= code && code <= 125,
} {
  { code, }
}

///|
/// The code, for the process to exit with.
pub fn ExitCode::get(self : ExitCode) -> Int32 {
  self.code
}

///|
/// The exit code a command refused for this reason exits with.
pub fn Refusal::exit_code(
  self : Refusal,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Usage | BadFlows | BadTrace => ExitCode::new(2)
    Ledger(_) => ExitCode::new(3)
    NoFlow => ExitCode::new(4)
    NotCommitted => ExitCode::new(5)
    NoScript | NotScene => ExitCode::new(6)
    NoFinding => ExitCode::new(4)
    FindingExists | FlowExists | NotOpen => ExitCode::new(7)
    CutoffUndecided => ExitCode::new(8)
    TrialFailed | NotAsserted | AssertionUnnamed | NeverRed => ExitCode::new(9)
    NoRed | StillRed => ExitCode::new(10)
    Lightbox => ExitCode::new(11)
    NoSession | IosFailed => ExitCode::new(12)
  }
}

///|
/// The answer when the arguments did not parse: `message` says why.
pub fn Answer::usage(message : String) -> Answer {
  Answer::refuse(
    Usage,
    message,
    "run `\{binary} --help`, then the command with what it takes",
  )
}

///|
/// The answer refusing for `code`: `message` says what happened, `fix` what
/// to do.
pub fn Answer::refuse(code : Refusal, message : String, fix : String) -> Answer {
  Refused(error=message, faults=[{ code, message, fix, }])
}

///|
/// The answer naming every rule the ledger at `dir` breaks.
pub fn Answer::broken(
  dir : String,
  problems : Array[@ledger.Problem],
) -> Answer {
  let faults = problems.map(problem => {
    code: Ledger(problem.rule),
    message: problem.message,
    fix: problem.fix,
  })
  let count = if faults.length() == 1 {
    "1 rule"
  } else {
    "\{faults.length()} rules"
  }
  Refused(
    error="the ledger in `\{dir}` breaks \{count}",
    faults=FixedArray::from_array(faults),
  )
}

///|
/// The exit code: derived here, from the first fault's refusal.
pub fn Answer::exit_code(
  self : Answer,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(1)
      }
    _ => ExitCode::new(0)
  }
}

///|
/// The refusal of a flow the ledger at `dir` has not.
fn no_flow(dir : String, flow : String) -> Answer {
  Answer::refuse(
    NoFlow,
    "the ledger in `\{dir}` has no flow `\{flow}`",
    "run `\{binary} flow list` for the flows it has",
  )
}

///|
/// The answer to a request that reads the ledger, read whole: refused while
/// it does not read; for `check`, refused for every rule it breaks.
/// `scripts` holds each flow's script, its text when it is a file.
pub fn answer(
  request : Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
) -> Answer {
  let dir = request.dir()
  if request is Check(open~, ..) {
    let problems = @ledger.check(tree, ledger, scripts)
    problems.push_iter(@ledger.stale_flows_file(tree, ledger).iter())
    if open {
      problems.push_iter(@ledger.open_defects(ledger).iter())
    }
    if problems.length() > 0 {
      return Answer::broken(dir, problems)
    }
    let mut findings = 0
    let mut decisions = 0
    for entry in ledger.entries {
      findings += entry.findings.length()
      decisions += entry.decisions.length()
    }
    return Checked(flows=ledger.entries.length(), findings~, decisions~)
  }
  if ledger.problems.length() > 0 {
    return Answer::broken(dir, Array::from_fixed_array(ledger.problems))
  }
  match request {
    Flow(verb=List, ..) =>
      Flows(
        flows=FixedArray::from_array(
          ledger.entries.iter().map(e => e.flow).to_array(),
        ),
      )
    Flow(verb=Show(flow~), ..) =>
      match ledger.entry(flow) {
        Some(entry) => Flow(entry~)
        None => no_flow(dir, flow)
      }
    Finding(verb=List(flow~, kind~, open~), ..) => {
      if flow is Some(name) && ledger.entry(name) is None {
        return no_flow(dir, name)
      }
      let found = []
      for entry in ledger.entries {
        if flow is Some(name) && name != entry.flow.name {
          continue
        }
        for finding in entry.findings {
          if (kind is Some(kind) && kind != finding.kind) ||
            (open && finding.status() != Open) {
            continue
          }
          found.push({ flow: entry.flow.name, finding, })
        }
      }
      Findings(findings=FixedArray::from_array(found))
    }
    Doctor(_)
    | Check(..)
    | Flow(..)
    | Finding(..)
    | Explore(..)
    | Replay(..)
    | LightboxFlows(..)
    | Ios(..)
    | Fix(..) => Doctor(findings=[])
  }
}
