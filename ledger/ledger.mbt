///|
/// The ledger's directory, in the product's repository.
pub let qa_dir : String = "qa"

///|
/// Where the flows live: one directory per flow, named as the flow.
pub let flows_dir : String = "qa/flows"

///|
/// The file of a flow's directory that holds its definition.
pub let definition_file : String = "flow.json"

///|
/// The file, from the repository's root, that says the one language the
/// flows' labels are written in: beside the flows it speaks for. A ledger may
/// lack it.
pub let labels_path : String = "qa/flows/labels.json"

///|
/// The format of every ledger file: raised when a field is renamed, removed
/// or changes meaning.
pub let format_version : Int32 = 1

///|
/// What drives a flow's script: the browser, the iOS app on a leased
/// simulator, or the app's scene on its provider. Every question
/// whose answer depends on the engine is a method here, or a `match` on it,
/// never a comparison with one engine: a new engine is a compile error
/// wherever it must be answered.
#derive(Eq, Debug)
pub(all) enum Engine {
  /// A web flow: a Playwright Test `.spec.ts`.
  Playwright
  /// An iOS flow: a Playwright Test `.spec.ts` that drives the app through
  /// Appium 3 and its XCUITest driver.
  Appium
  /// A scene flow: a Playwright Test `.spec.ts` that drives the app's scene
  /// through the provider `qa/up.sh` starts, of the Moonlight Protocol's
  /// WebDriver profile; no simulator, Appium or WebDriverAgent.
  Scene
}

///|
/// Every engine, in the order the manual lists them.
pub fn Engine::all() -> Array[Engine] {
  [Playwright, Appium, Scene]
}

///|
/// The npm packages a flow of the engine needs, pinned in the product's
/// package.json and installed in its node_modules: Playwright runs every
/// script.
pub fn Engine::packages(self : Engine) -> Array[String] {
  match self {
    Playwright => ["@playwright/test"]
    Appium =>
      ["@playwright/test", "appium", "appium-xcuitest-driver", "webdriverio"]
    Scene => ["@playwright/test", "webdriverio", "moonlight-protocol"]
  }
}

///|
/// Whether runs of the engine's flows may go beside each other, each on a
/// start of the product of its own, where `qa/up.sh` says it may: an app
/// keeps what the last flow did on its simulator, where a browser context
/// does not.
pub fn Engine::beside(self : Engine) -> Bool {
  match self {
    Playwright | Scene => true
    Appium => false
  }
}

///|
/// Whether a run of the engine's flows leases a simulator from simhangar's
/// pool and drives it through Appium and WebDriverAgent.
pub fn Engine::leases(self : Engine) -> Bool {
  match self {
    Playwright | Scene => false
    Appium => true
  }
}

///|
pub impl @help.Table for Engine with fn code(self) {
  match self {
    Playwright => "playwright"
    Appium => "appium"
    Scene => "scene"
  }
}

///|
pub impl @help.Table for Engine with fn help(self) {
  match self {
    Playwright =>
      "A web flow, its script a Playwright Test `.spec.ts`: the product's package.json pins `@playwright/test`."
    Appium =>
      "An iOS flow, its script a Playwright Test `.spec.ts` that drives the app with WebdriverIO through Appium 3 and its XCUITest driver: the product's package.json pins `@playwright/test`, `appium`, `appium-xcuitest-driver` and `webdriverio`."
    Scene =>
      "A scene flow, its script a Playwright Test `.spec.ts` that drives the app's scene with WebdriverIO through the provider `qa/up.sh` starts, of the Moonlight Protocol's WebDriver profile: no simulator, Appium or WebDriverAgent. The product's package.json pins `@playwright/test`, `webdriverio` and `moonlight-protocol`, the last at a commit."
  }
}

///|
/// One step of a flow: the screen it is on and the state it is in there, with
/// its name, the flow's own, and one line on it, in the product's words.
#derive(Eq, Debug, ToJson)
pub(all) struct Step {
  name : String
  description : String
  screen : String
  state : String
}

///|
/// A flow's definition, `qa/flows/<name>/flow.json`.
#derive(Eq, Debug)
pub(all) struct Flow {
  name : String
  /// Its name in the product's own words, as lightbox shows it.
  title : String
  description : String
  /// Its place among the flows lightbox shows; those without one come after,
  /// by name.
  order : Int32?
  engine : Engine
  /// The executable script that replays it, from the repository's root;
  /// `None` for a flow imported and not explored yet.
  script : String?
  steps : FixedArray[Step]
  /// The platform and device family a scene flow is replayed for, each run
  /// on a host that serves it alone; `None` for a flow bound to no host.
  target : Target?
  /// The features of simhangar its simulator needs turned on, by simhangar's
  /// names, such as `photos`; of an engine that leases one alone.
  needs : FixedArray[String]
}

///|
/// What a finding is: its file's `type`, as `kind` names the file's own.
#derive(Eq, Debug)
pub(all) enum Kind {
  /// What should hold does not.
  Defect
  /// What holds now, kept so a change to it is seen.
  Baseline
  /// What could be better; nothing is broken.
  Suggestion
}

///|
/// Every kind, in the order the manual lists them.
pub fn Kind::all() -> Array[Kind] {
  [Defect, Baseline, Suggestion]
}

///|
pub impl @help.Table for Kind with fn code(self) {
  match self {
    Defect => "defect"
    Baseline => "baseline"
    Suggestion => "suggestion"
  }
}

///|
pub impl @help.Table for Kind with fn help(self) {
  match self {
    Defect => "What should hold does not; its script names it."
    Baseline =>
      "What holds now, kept so a change to it is seen; its script names it."
    Suggestion => "What could be better, nothing broken; no script names it."
  }
}

///|
/// How bad a defect is.
#derive(Eq, Debug)
pub(all) enum Severity {
  P1
  P2
  P3
}

///|
/// Every severity, worst first.
pub fn Severity::all() -> Array[Severity] {
  [P1, P2, P3]
}

///|
pub impl @help.Table for Severity with fn code(self) {
  match self {
    P1 => "P1"
    P2 => "P2"
    P3 => "P3"
  }
}

///|
pub impl @help.Table for Severity with fn help(self) {
  match self {
    P1 =>
      "The flow cannot be finished, or it loses or falsifies the user's data."
    P2 => "The flow finishes, but something in it is wrong."
    P3 => "A blemish: nothing the user came for is wrong."
  }
}

///|
/// Where a finding stands: the last change of its history.
#derive(Eq, Debug)
pub(all) enum Status {
  Open
  Fixed
  Filed
  Withdrawn
}

///|
/// Every status, in the order the manual lists them.
pub fn Status::all() -> Array[Status] {
  [Open, Fixed, Filed, Withdrawn]
}

///|
pub impl @help.Table for Status with fn code(self) {
  match self {
    Open => "open"
    Fixed => "fixed"
    Filed => "filed"
    Withdrawn => "withdrawn"
  }
}

///|
pub impl @help.Table for Status with fn help(self) {
  match self {
    Open => "Seen, not settled: every history starts with it."
    Fixed =>
      "Fixed on the branch, its replay red before the fix and green after: by `fix done`, or by a replay that saw a `filed` defect green."
    Filed => "Filed as an issue: the change carries `issue`."
    Withdrawn => "Not a finding after all: the change carries `reason`."
  }
}

///|
/// One change of a finding's status: when, and what it carries.
#derive(Eq, Debug)
pub(all) struct Change {
  status : Status
  at : String
  /// The issue it was filed as: only when `status` is `filed`.
  issue : String?
  /// Why it was withdrawn: only when `status` is `withdrawn`.
  reason : String?
}

///|
/// A finding, `qa/flows/<flow>/findings/<id>.json`.
#derive(Eq, Debug)
pub(all) struct Finding {
  id : String
  kind : Kind
  /// How bad it is: a defect's, and no other kind's.
  severity : Severity?
  should_hold : String
  seen : String
  repro : FixedArray[String]
  history : FixedArray[Change]
}

///|
/// Where the finding stands now: its history's last status.
pub fn Finding::status(self : Finding) -> Status {
  match self.history.last() {
    Some(change) => change.status
    None => Open
  }
}

///|
/// A decision taken for a flow, `qa/flows/<flow>/decisions/<id>.json`.
#derive(Eq, Debug)
pub(all) struct Decision {
  id : String
  by : String
  what : String
  options : FixedArray[String]
  chose : String
  because : String
  undo : String
}

///|
/// A flow read whole: its definition, its findings and its decisions, each
/// list in the order of its files' names, its last replay, and the trial its
/// script passed.
#derive(Eq, Debug)
pub(all) struct Entry {
  flow : Flow
  findings : FixedArray[Finding]
  decisions : FixedArray[Decision]
  replay : Replay?
  trial : Trial?
}

///|
/// A rule the ledger keeps; `trot-cli check` names the one a file breaks.
#derive(Eq, Debug)
pub(all) enum Rule {
  NoLedger
  BadJson
  Schema
  History
  NameMismatch
  NoDefinition
  ScriptMissing
  FindingUnnamed
  FindingUnregistered
  StepUnnamed
  Untried
  StrayFile
  TitleTwice
  FlowsFile
  OpenDefect
}

///|
/// Every rule, in the order the manual lists them.
pub fn Rule::all() -> Array[Rule] {
  [
    NoLedger,
    BadJson,
    Schema,
    History,
    NameMismatch,
    NoDefinition,
    ScriptMissing,
    FindingUnnamed,
    FindingUnregistered,
    StepUnnamed,
    Untried,
    StrayFile,
    TitleTwice,
    FlowsFile,
    OpenDefect,
  ]
}

///|
pub impl @help.Table for Rule with fn code(self) {
  match self {
    NoLedger => "no_ledger"
    BadJson => "bad_json"
    Schema => "schema"
    History => "history"
    NameMismatch => "name_mismatch"
    NoDefinition => "no_definition"
    ScriptMissing => "script_missing"
    FindingUnnamed => "finding_unnamed"
    FindingUnregistered => "finding_unregistered"
    StepUnnamed => "step_unnamed"
    Untried => "untried"
    StrayFile => "stray_file"
    TitleTwice => "title_twice"
    FlowsFile => "flows_file"
    OpenDefect => "open_defect"
  }
}

///|
pub impl @help.Table for Rule with fn help(self) {
  match self {
    NoLedger => "The repository has no `qa/` directory: there is no ledger."
    BadJson => "A ledger file cannot be read, or is not JSON."
    Schema =>
      "A ledger file is not its kind's shape: a field missing, empty, of the wrong type or unknown, a name not lowercase letters, digits and `-`, or an unknown `kind` or `version`."
    History =>
      "A finding's history does not start `open`, or a change lacks what its status carries: `filed` its `issue`, `withdrawn` its `reason`; neither is carried by another status."
    NameMismatch =>
      "A flow's `name` is not its directory's, or a finding's or decision's `id` is not its file's name."
    NoDefinition => "A directory of `qa/flows/` has no `flow.json`."
    ScriptMissing => "A flow's `script` is not a file of the repository."
    FindingUnnamed =>
      "A defect or baseline, not withdrawn, is not named in its flow's script as `[finding:<id>]`."
    FindingUnregistered =>
      "A flow's script names `[finding:<id>]`, and the flow has no finding of that id."
    StepUnnamed =>
      "A flow's script does not name one of the flow's steps as `[step:<name>]`, so no replay pictures it."
    Untried =>
      "A flow's script is not the one that passed its trial run: it was never tried, or was changed since."
    StrayFile =>
      "A file the ledger does not hold: a screenshot anywhere under `qa/` (lightbox holds them), or a file of `findings/` or `decisions/` that is not a finding's or decision's JSON."
    TitleTwice => "Two flows have the same `title`: lightbox tells flows by it."
    FlowsFile =>
      "`lightbox.flows.json` is not what `trot-cli lightbox flows` writes from the ledger's flows: it was edited by hand, a flow changed since, or it is missing. A ledger without flows has none."
    OpenDefect =>
      "Only with `check --open`: a defect that has not ended, neither `fixed`, `filed` nor `withdrawn`."
  }
}

///|
/// What breaks a rule: which rule, in which file, what is wrong, its fix.
#derive(Eq, Debug)
pub(all) struct Problem {
  rule : Rule
  /// The file, from the repository's root.
  file : String
  message : String
  fix : String
}

///|
/// A file of the repository the service read: its path from the
/// repository's root, `/`-separated, and its text when it was read.
#derive(Eq, Debug)
pub(all) struct File {
  path : String
  text : String?
}

///|
/// What the service read of the repository: whether `qa/` is there, and
/// every file under it, the text of each JSON file under `qa/flows/` read;
/// and the text of `lightbox.flows.json` at its root, when it is there.
#derive(Debug)
pub(all) struct Tree {
  exists : Bool
  files : FixedArray[File]
  flows_file : String?
}

///|
/// The path, from the repository's root, of `file` of `flow`'s directory.
pub fn flow_path(flow : String, file : String) -> String {
  "\{flows_dir}/\{flow}/\{file}"
}

///|
/// Whether the tree has a file at `path`.
fn Tree::has(self : Tree, path : String) -> Bool {
  self.files.iter().any(file => file.path == path)
}

///|
/// The ledger as read: every flow whose definition reads, with the findings
/// and decisions that read, and what keeps the rest from reading.
#derive(Debug)
pub(all) struct Ledger {
  entries : FixedArray[Entry]
  /// The tag of the language the flows' labels are written in, such as
  /// `zh-Hans`: `None` when the ledger does not say.
  language : String?
  problems : FixedArray[Problem]
}

///|
/// The engines the ledger's flows are driven by, each once, in the order
/// `Engine::all` lists them.
pub fn Ledger::engines(self : Ledger) -> Array[Engine] {
  Engine::all().filter(engine => {
    self.entries.iter().any(entry => entry.flow.engine == engine)
  })
}

///|
/// What the ledger's flows need of a simulator, each once: an exploring
/// session is the repository's, for whichever of them is explored.
pub fn Ledger::needs(self : Ledger) -> FixedArray[String] {
  let needs = []
  for entry in self.entries {
    for need in entry.flow.needs {
      if !needs.contains(need) {
        needs.push(need)
      }
    }
  }
  FixedArray::from_array(needs)
}

///|
/// The flow named `name`, if the ledger has it.
pub fn Ledger::entry(self : Ledger, name : String) -> Entry? {
  for entry in self.entries {
    if entry.flow.name == name {
      return Some(entry)
    }
  }
  None
}
