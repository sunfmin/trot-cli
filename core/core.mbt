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
}

///|
/// What `finding` does.
#derive(Eq, Debug)
pub(all) enum FindingVerb {
  /// `trot-cli finding list [--flow <flow>]`.
  List(flow~ : String?)
}

///|
/// A command, as data: what the binary parsed. `dir` is the product's
/// repository, whose `qa/` holds the ledger.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `trot-cli doctor`.
  Doctor(dir~ : String)
  /// `trot-cli check`.
  Check(dir~ : String)
  /// `trot-cli flow <verb>`.
  Flow(verb~ : FlowVerb, dir~ : String)
  /// `trot-cli finding <verb>`.
  Finding(verb~ : FindingVerb, dir~ : String)
  /// `trot-cli replay`: the web flows named, every one when `flows` is
  /// empty, waiting `up_timeout` seconds at most for the product to answer.
  Replay(flows~ : FixedArray[String], up_timeout~ : UpTimeout, dir~ : String)
}

///|
/// The repository a request reads.
pub fn Request::dir(self : Request) -> String {
  match self {
    Doctor(dir~)
    | Check(dir~)
    | Flow(dir~, ..)
    | Finding(dir~, ..)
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
  /// A flow named to replay is not a web flow.
  NotWeb
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  let all = [Usage, NoFlow]
  for rule in @ledger.Rule::all() {
    all.push(Ledger(rule))
  }
  all.push(NotCommitted)
  all.push(NotWeb)
  all
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  match self {
    Usage => "usage"
    NoFlow => "no_flow"
    NotCommitted => "not_committed"
    NotWeb => "not_web"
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
    NotWeb =>
      "A flow named to replay is not a web flow: `replay` runs the flows whose engine is `playwright`."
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
  /// `flow list`'s answer: every flow's definition.
  Flows(flows~ : FixedArray[@ledger.Flow])
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Finding])
  /// `finding list`'s answer: each finding with its flow.
  Findings(findings~ : FixedArray[FlowFinding])
  /// `replay`'s answer: the commit it ran on, and each flow's replay.
  Replayed(commit~ : String, replays~ : FixedArray[FlowReplay])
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
    Usage => ExitCode::new(2)
    Ledger(_) => ExitCode::new(3)
    NoFlow => ExitCode::new(4)
    NotCommitted => ExitCode::new(5)
    NotWeb => ExitCode::new(6)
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
  if request is Check(_) {
    let problems = @ledger.check(tree, ledger, scripts)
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
    Finding(verb=List(flow~), ..) => {
      if flow is Some(name) && ledger.entry(name) is None {
        return no_flow(dir, name)
      }
      let found = []
      for entry in ledger.entries {
        if flow is Some(name) && name != entry.flow.name {
          continue
        }
        for finding in entry.findings {
          found.push({ flow: entry.flow.name, finding, })
        }
      }
      Findings(findings=FixedArray::from_array(found))
    }
    Doctor(_) | Check(_) | Replay(..) => Doctor(findings=[])
  }
}
