///|
/// An object's fields, read strictly: each read records the key, and a
/// missing, empty or mistyped field a fault; `finish` faults every key no
/// read asked for.
/// Its parts are the object, the keys asked and the faults: a tuple, as
/// `moon prove` 0.1.20261126 cannot read a named field of type `Map` or
/// `Array`.
priv struct Fields(Map[String, Json], Array[String], Array[String])

///|
fn Fields::new(json : Json, what : String, faults : Array[String]) -> Fields? {
  guard json is Object(object) else {
    faults.push("\{what} is not an object")
    None
  }
  Some(Fields(object, [], faults))
}

///|
fn Fields::text(self : Fields, key : String) -> String {
  self.1.push(key)
  match self.0.get(key) {
    Some(String(text)) => {
      if text.trim() == "" {
        self.2.push("`\{key}` is empty")
      }
      text
    }
    Some(_) => {
      self.2.push("`\{key}` is not a string")
      ""
    }
    None => {
      self.2.push("`\{key}` is missing")
      ""
    }
  }
}

///|
/// A text of one line.
fn Fields::line(self : Fields, key : String) -> String {
  let line = self.text(key)
  if line.contains("\n") {
    self.2.push("`\{key}` is more than one line")
  }
  line
}

///|
/// A whole number of 1 or more that may be `null` or left out.
fn Fields::optional_count(self : Fields, key : String) -> Int32? {
  self.1.push(key)
  match self.0.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) if n >= 1 && n.to_int().to_double() == n =>
      Some(n.to_int())
    Some(_) => {
      self.2.push("`\{key}` is not a whole number of 1 or more")
      None
    }
  }
}

///|
/// What `read` makes of `key`, or `None` when it is `null` or left out.
fn[T] Fields::optional(self : Fields, key : String, read : () -> T) -> T? {
  match self.0.get(key) {
    None | Some(Null) => {
      self.1.push(key)
      None
    }
    Some(_) => Some(read())
  }
}

///|
/// One of the profile's objects that may be `null` or left out, read by
/// `read` into the faults.
fn[T] Fields::optional_object(
  self : Fields,
  key : String,
  read : (Json, Array[String]) -> T,
) -> T? {
  self.optional(key, () => {
    self.1.push(key)
    read(self.0.get(key).unwrap_or(Json::null()), self.2)
  })
}

///|
/// A text that may be `null` or left out.
fn Fields::optional_text(self : Fields, key : String) -> String? {
  self.optional(key, () => self.text(key))
}

///|
/// A name: lowercase letters, digits and `-`, a letter or digit first.
fn Fields::name(self : Fields, key : String) -> String {
  let name = self.text(key)
  if name != "" && !is_name(name) {
    self.2.push(
      "`\{key}` `\{name}` is not lowercase letters, digits and `-`, a letter or digit first",
    )
  }
  name
}

///|
fn Fields::array(self : Fields, key : String) -> Array[Json] {
  self.1.push(key)
  match self.0.get(key) {
    Some(Array(items)) => items
    Some(_) => {
      self.2.push("`\{key}` is not an array")
      []
    }
    None => {
      self.2.push("`\{key}` is missing")
      []
    }
  }
}

///|
fn Fields::texts(self : Fields, key : String) -> Array[String] {
  let texts = []
  for item in self.array(key) {
    match item {
      String(text) if text.trim() != "" => texts.push(text)
      _ => self.2.push("`\{key}` holds a value that is not a text")
    }
  }
  texts
}

///|
/// One of a table's codes: the variant it names.
fn[T : @help.Table] Fields::code(
  self : Fields,
  key : String,
  all : Array[T],
  default : T,
) -> T {
  let code = self.text(key)
  for value in all {
    if @help.Table::code(value) == code {
      return value
    }
  }
  if code != "" {
    let codes = all.map(value => "`\{@help.Table::code(value)}`").join(", ")
    self.2.push("`\{key}` `\{code}` is none of \{codes}")
  }
  default
}

///|
/// One of a table's codes, or `None` when it is `null` or left out.
fn[T : @help.Table] Fields::optional_code(
  self : Fields,
  key : String,
  all : Array[T],
  default : T,
) -> T? {
  self.optional(key, () => self.code(key, all, default))
}

///|
/// The file's `kind` and `version`: `trot-cli.<kind>`, at this format.
fn Fields::header(self : Fields, kind : String) -> Unit {
  self.opens("trot-cli.\{kind}", format_version)
}

///|
/// The file's `kind` and `version`: `want`, at `format`.
fn Fields::opens(self : Fields, want : String, format : Int32) -> Unit {
  let have = self.text("kind")
  if have != "" && have != want {
    self.2.push("`kind` is `\{have}`, not `\{want}`")
  }
  self.1.push("version")
  match self.0.get("version") {
    Some(Number(version, ..)) if version == format.to_double() => ()
    Some(Number(version, ..)) =>
      self.2.push(
        "`version` \{version} is unknown: this trot-cli reads \{format}",
      )
    _ => self.2.push("`version` is missing, or not a number")
  }
}

///|
/// Faults each key nothing asked for.
fn Fields::finish(self : Fields) -> Unit {
  let unknown = self.0.keys().filter(key => !self.1.contains(key)).to_array()
  unknown.sort()
  for key in unknown {
    self.2.push("`\{key}` is not a field of it")
  }
}

///|
/// Whether `text` is a name: lowercase letters, digits and `-`, a letter or
/// digit first.
fn is_name(text : String) -> Bool {
  let mut first = true
  for char in text {
    let ok = (char >= 'a' && char <= 'z') ||
      (char >= '0' && char <= '9') ||
      (char == '-' && !first)
    if !ok {
      return false
    }
    first = false
  }
  !first
}

///|
/// Whether `text` is a language tag as lightbox takes one: letters and digits,
/// `-` between its parts.
pub fn is_language(text : String) -> Bool {
  text
  .split("-")
  .all(part => {
    !part.is_empty() &&
    part
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
    })
  })
}

///|
/// The `language` of labels: a tag.
fn Fields::language(self : Fields) -> String {
  let language = self.text("language")
  if language != "" && !is_language(language) {
    self.2.push(
      "`language` `\{language}` is no language tag, such as `en` or `zh-Hans`",
    )
  }
  language
}

///|
/// The language `labels.json` holds; what is wrong with it, in `faults`.
fn labels_from(json : Json, faults : Array[String]) -> String {
  guard Fields::new(json, "the file", faults) is Some(fields) else { return "" }
  fields.header("labels")
  let language = fields.language()
  fields.finish()
  language
}

///|
fn step_from(json : Json, faults : Array[String]) -> Step {
  guard Fields::new(json, "a step", faults) is Some(fields) else {
    return { name: "", description: "", screen: "", state: "", }
  }
  let step = {
    name: fields.line("name"),
    description: fields.line("description"),
    screen: fields.line("screen"),
    state: fields.line("state"),
  }
  if step.name.contains("]") {
    faults.push("a step's `name` holds `]`, which ends it in a script")
  }
  fields.finish()
  step
}

///|
/// The steps of a flow, at least one, each name once.
fn Fields::steps(self : Fields) -> FixedArray[Step] {
  let steps = self.array("steps").map(step => step_from(step, self.2))
  if self.0.get("steps") is Some(Array([])) {
    self.2.push("`steps` is empty: a flow has at least one step")
  }
  for i, step in steps {
    if step.name != "" && steps[:i].iter().any(s => s.name == step.name) {
      self.2.push("two steps are named `\{step.name}`")
    }
  }
  FixedArray::from_array(steps)
}

///|
/// The features a flow needs, each a name; simhangar alone knows which there
/// are, and refuses another.
fn Fields::needs(self : Fields) -> FixedArray[String] {
  let needs = self.texts("needs")
  for need in needs {
    if !is_name(need) {
      self.2.push(
        "`needs` holds `\{need}`, which is not lowercase letters, digits and `-`, a letter or digit first",
      )
    }
  }
  FixedArray::from_array(needs)
}

///|
/// A flow's definition from its JSON; what is wrong with it, in `faults`.
fn flow_from(json : Json, faults : Array[String]) -> Flow {
  guard Fields::new(json, "the file", faults) is Some(fields) else {
    return {
      name: "",
      title: "",
      description: "",
      order: None,
      engine: Playwright,
      script: None,
      steps: [],
      target: None,
      needs: [],
    }
  }
  fields.header("flow")
  let name = fields.name("name")
  let title = fields.line("title")
  let description = fields.line("description")
  let order = fields.optional_count("order")
  let engine = fields.code("engine", Engine::all(), Playwright)
  let script = fields.optional_text("script")
  let steps = fields.steps()
  let target = fields.optional_object("target", (json, faults) => {
    target_from(json, faults)
  })
  // Only a provider observes the host a run is on.
  let binds = match engine {
    Scene => true
    Playwright | Appium => false
  }
  if target is Some(_) && !binds {
    fields.2.push(
      "`target` binds a scene flow to its host; a flow of `\{@help.Table::code(engine)}` names none",
    )
  }
  let needs = fields.optional("needs", () => fields.needs()).unwrap_or([])
  if !needs.is_empty() && !engine.leases() {
    fields.2.push(
      "`needs` are what a leased simulator turns on; a flow of `\{@help.Table::code(engine)}` runs on none",
    )
  }
  fields.finish()
  { name, title, description, order, engine, script, steps, target, needs, }
}

///|
fn change_from(json : Json, faults : Array[String]) -> Change {
  guard Fields::new(json, "a change of `history`", faults) is Some(fields) else {
    return { status: Open, at: "", issue: None, reason: None, }
  }
  let change = {
    status: fields.code("status", Status::all(), Open),
    at: fields.text("at"),
    issue: fields.optional_text("issue"),
    reason: fields.optional_text("reason"),
  }
  fields.finish()
  change
}

///|
/// A finding from its JSON; what is wrong with it, in `faults`.
fn finding_from(json : Json, faults : Array[String]) -> Finding {
  guard Fields::new(json, "the file", faults) is Some(fields) else {
    return {
      id: "",
      kind: Defect,
      severity: None,
      should_hold: "",
      seen: "",
      repro: [],
      history: [],
    }
  }
  fields.header("finding")
  let finding = {
    id: fields.name("id"),
    kind: fields.code("type", Kind::all(), Defect),
    severity: fields.optional_code("severity", Severity::all(), P3),
    should_hold: fields.text("should_hold"),
    seen: fields.text("seen"),
    repro: FixedArray::from_array(fields.texts("repro")),
    history: FixedArray::from_array(
      fields.array("history").map(change => change_from(change, faults)),
    ),
  }
  match (finding.kind, finding.severity) {
    (Defect, None) => faults.push("a defect has no `severity`")
    (Baseline | Suggestion, Some(_)) =>
      faults.push("`severity` is a defect's, and it is none")
    _ => ()
  }
  if fields.0.get("repro") is Some(Array([])) {
    faults.push("`repro` is empty: a finding has at least one step")
  }
  fields.finish()
  finding
}

///|
/// A decision from its JSON; what is wrong with it, in `faults`.
fn decision_from(json : Json, faults : Array[String]) -> Decision {
  guard Fields::new(json, "the file", faults) is Some(fields) else {
    return {
      id: "",
      by: "",
      what: "",
      options: [],
      chose: "",
      because: "",
      undo: "",
    }
  }
  fields.header("decision")
  let decision = {
    id: fields.name("id"),
    by: fields.text("by"),
    what: fields.text("what"),
    options: FixedArray::from_array(fields.texts("options")),
    chose: fields.text("chose"),
    because: fields.text("because"),
    undo: fields.text("undo"),
  }
  fields.finish()
  decision
}

///|
/// What is wrong with a finding's history: it starts `open`, and each change
/// carries what its status does and nothing another status does.
fn history_faults(history : FixedArray[Change]) -> Array[String] {
  let faults = []
  match history {
    [] => faults.push("`history` is empty: it starts with `open`")
    [first, ..] if first.status != Open =>
      faults.push(
        "`history` starts `\{@help.Table::code(first.status)}`, not `open`",
      )
    _ => ()
  }
  for change in history {
    let status = @help.Table::code(change.status)
    match (change.status, change.issue) {
      (Filed, None) => faults.push("a `filed` change has no `issue`")
      (Filed, _) | (_, None) => ()
      (_, Some(_)) => faults.push("a `\{status}` change carries `issue`")
    }
    match (change.status, change.reason) {
      (Withdrawn, None) => faults.push("a `withdrawn` change has no `reason`")
      (Withdrawn, _) | (_, None) => ()
      (_, Some(_)) => faults.push("a `\{status}` change carries `reason`")
    }
  }
  faults
}

///|
/// The fix each rule's problem names.
fn Rule::fix(self : Rule) -> String {
  match self {
    NoLedger =>
      "run `trot-cli explore begin --flow <flow>` for the product's first flow, or point `--dir` at the product's repository"
    BadJson =>
      "write the file as JSON, its kind's shape (`trot-cli help ledger`)"
    Schema => "write the file in its kind's shape (`trot-cli help ledger`)"
    History =>
      "start the history with `open`; give a `filed` change its `issue` and a `withdrawn` one its `reason`, and no other change either"
    NameMismatch =>
      "name the directory or file as the `name` or `id` it holds, or the other way round"
    NoDefinition => "write the flow's `flow.json`, or remove the directory"
    ScriptMissing =>
      "write the script at that path, or point `script` at the one that replays the flow"
    FindingUnnamed =>
      "name it in the script as `[finding:<id>]` (in the title of the test that asserts it), or withdraw it with its reason"
    FindingUnregistered =>
      "register it with `trot-cli finding add`, or take the name out of the script"
    StepUnnamed =>
      "where the script is at the step, picture it: `await test.info().attach('[step:<name>]', { body: await page.screenshot(), contentType: 'image/png' })`"
    Untried =>
      "run `trot-cli explore done --flow <flow>`: it tries the script, and records the one that passed"
    StrayFile =>
      "remove it from the ledger: screenshots belong to lightbox, run artifacts under `~/.cache/trot-cli/`"
    TitleTwice =>
      "give one of them another: `trot-cli explore begin --flow <flow> --title <title>`"
    FlowsFile =>
      "run `trot-cli lightbox flows` and commit the file; to change a flow, change its `flow.json` (`trot-cli explore begin`), never this file"
    OpenDefect =>
      "end it: fix it and run `trot-cli fix done <id> --flow <flow>`, file it with `trot-cli fix filed <id> --flow <flow> --issue <checkout>#<n>`, or `trot-cli finding withdraw <id> --flow <flow> --why <reason>`"
  }
}

///|
fn problem(rule : Rule, file : String, message : String) -> Problem {
  { rule, file, message, fix: rule.fix(), }
}

///|
/// The JSON of `file`, or the problem why it does not read.
fn parse_file(tree : Tree, file : String) -> Result[Json, Problem] {
  guard tree.files.iter().find_first(f => f.path == file)
    is Some({ text: Some(text), .. }) else {
    return Err(problem(BadJson, file, "`\{file}` cannot be read"))
  }
  try @json.parse(text) catch {
    error => Err(problem(BadJson, file, "`\{file}` is not JSON: \{error}"))
  } noraise {
    json => Ok(json)
  }
}

///|
/// The name of the file at `path`, its `.json` taken off: `None` for a file
/// that is not JSON.
fn json_stem(path : String) -> String? {
  let name = match path.rev_find("/") {
    Some(at) => path.clamped_view(start=at + 1).to_owned()
    None => path
  }
  match name.strip_suffix(".json") {
    Some(stem) if stem.length() > 0 => Some(stem.to_owned())
    _ => None
  }
}

///|
/// The path of `file` under a flow's directory: `[flow, rest…]`, or `None`
/// for a file not under `qa/flows/<flow>/`.
fn flow_parts(file : String) -> Array[String]? {
  guard file.strip_prefix(flows_dir + "/") is Some(rest) else { return None }
  let parts = rest.split("/").map(part => part.to_owned()).to_array()
  if parts.length() < 2 {
    None
  } else {
    Some(parts)
  }
}

///|
/// The flows' directories, sorted: each named by a file under it.
fn flow_dirs(tree : Tree) -> Array[String] {
  let dirs = []
  for file in tree.files {
    if flow_parts(file.path) is Some(parts) && !dirs.contains(parts[0]) {
      dirs.push(parts[0])
    }
  }
  dirs.sort_by(lexical)
  dirs
}

///|
/// The JSON files directly in `<flow>/<sub>/`, sorted, each with its stem.
fn sub_files(
  tree : Tree,
  flow : String,
  sub : String,
) -> Array[(String, String)] {
  let found = []
  for file in tree.files {
    if flow_parts(file.path) is Some(parts) &&
      parts.length() == 3 &&
      parts[0] == flow &&
      parts[1] == sub &&
      json_stem(file.path) is Some(stem) {
      found.push((file.path, stem))
    }
  }
  found.sort_by((a, b) => lexical(a.0, b.0))
  found
}

///|
/// `a` against `b`, character by character: `String`'s own order puts the
/// shorter first.
fn lexical(a : String, b : String) -> Int32 {
  let a = a.iter().collect()
  let b = b.iter().collect()
  for i in 0..<@cmp.minimum(a.length(), b.length()) {
    if a[i] != b[i] {
      return a[i].compare(b[i])
    }
  }
  a.length().compare(b.length())
}

///|
/// The value `read` makes of `file`, or `None` with its problems pushed:
/// not JSON, not its kind's shape, or (by `name`) not named as it holds.
/// `extra` adds the faults of a rule of its own, `History` for a finding.
fn[T] read_file(
  tree : Tree,
  file : String,
  problems : Array[Problem],
  read : (Json, Array[String]) -> T,
  name : (T) -> String?,
  extra~ : (T) -> Array[String] = _ => [],
) -> T? {
  let json = match parse_file(tree, file) {
    Err(why) => {
      problems.push(why)
      return None
    }
    Ok(json) => json
  }
  let faults = []
  let value = read(json, faults)
  for fault in faults {
    problems.push(problem(Schema, file, "`\{file}`: \{fault}"))
  }
  let wrong = if faults.length() > 0 { [] } else { extra(value) }
  for fault in wrong {
    problems.push(problem(History, file, "`\{file}`: \{fault}"))
  }
  if faults.length() > 0 || wrong.length() > 0 {
    return None
  }
  match name(value) {
    Some(why) => {
      problems.push(problem(NameMismatch, file, "`\{file}` \{why}"))
      None
    }
    None => Some(value)
  }
}

///|
/// `read_file` of a file the ledger may lack, that names nothing.
fn[T] read_optional(
  tree : Tree,
  file : String,
  problems : Array[Problem],
  read : (Json, Array[String]) -> T,
) -> T? {
  if tree.has(file) {
    read_file(tree, file, problems, read, _ => None)
  } else {
    None
  }
}

///|
/// Reads the ledger: each flow, its findings and decisions, checked against
/// their schema and the rules a single file keeps. What does not read is a
/// problem, and is left out of `entries`.
pub fn read(tree : Tree) -> Ledger {
  let problems = []
  if !tree.exists {
    problems.push(
      problem(NoLedger, qa_dir + "/", "there is no `\{qa_dir}/` directory"),
    )
    return {
      entries: [],
      language: None,
      problems: FixedArray::from_array(problems),
    }
  }
  let language = read_optional(tree, labels_path, problems, labels_from)
  let entries = []
  for dir in flow_dirs(tree) {
    let file = "\{flows_dir}/\{dir}/\{definition_file}"
    if !tree.has(file) {
      problems.push(
        problem(
          NoDefinition,
          "\{flows_dir}/\{dir}/",
          "`\{flows_dir}/\{dir}/` has no `\{definition_file}`",
        ),
      )
      continue
    }
    let named = (flow : Flow) => {
      if flow.name == dir {
        None
      } else {
        Some("names the flow `\{flow.name}`, its directory is `\{dir}`")
      }
    }
    guard read_file(tree, file, problems, flow_from, named) is Some(flow) else {
      continue
    }
    let findings = []
    for found in sub_files(tree, dir, "findings") {
      let (file, stem) = found
      let named = (finding : Finding) => {
        if finding.id == stem {
          None
        } else {
          Some("holds the finding `\{finding.id}`, its file is named `\{stem}`")
        }
      }
      if read_file(tree, file, problems, finding_from, named, extra=f => {
          history_faults(f.history)
        })
        is Some(finding) {
        findings.push(finding)
      }
    }
    let decisions = []
    for found in sub_files(tree, dir, "decisions") {
      let (file, stem) = found
      let named = (decision : Decision) => {
        if decision.id == stem {
          None
        } else {
          Some(
            "holds the decision `\{decision.id}`, its file is named `\{stem}`",
          )
        }
      }
      if read_file(tree, file, problems, decision_from, named) is Some(decision) {
        decisions.push(decision)
      }
    }
    let replay = read_optional(
      tree,
      flow_path(dir, replay_file),
      problems,
      replay_from,
    )
    let trial = read_optional(
      tree,
      flow_path(dir, trial_file),
      problems,
      trial_from,
    )
    entries.push({
      flow,
      findings: FixedArray::from_array(findings),
      decisions: FixedArray::from_array(decisions),
      replay,
      trial,
    })
  }
  {
    entries: FixedArray::from_array(entries),
    language,
    problems: FixedArray::from_array(problems),
  }
}

///|
/// The finding ids a script names, each as `[finding:<id>]`, in order, once.
pub fn named_findings(script : String) -> Array[String] {
  named(script, "finding")
}

///|
/// The steps a script, or a picture of its report, names, each as
/// `[step:<name>]`, in order, once.
pub fn named_steps(text : String) -> Array[String] {
  named(text, "step")
}

///|
/// What `text` names as `[<what>:<name>]`, in order, once.
fn named(text : String, what : String) -> Array[String] {
  let names = []
  let mut first = true
  for piece in text.split("[\{what}:") {
    if first {
      first = false
      continue
    }
    if piece.find("]") is Some(end) {
      let name = piece.clamped_view(end~).trim().to_owned()
      if name != "" && !names.contains(name) {
        names.push(name)
      }
    }
  }
  names
}

///|
/// Whether `file` is a picture: a screenshot has no place in the ledger.
fn is_picture(file : String) -> Bool {
  let lower = file.to_lower()
  [".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic"]
  .iter()
  .any(suffix => lower.has_suffix(suffix))
}

///|
/// Every rule the ledger breaks: what keeps it from reading, then the rules
/// between files. `scripts` holds each flow's script, its text when it is a
/// file of the repository.
pub fn check(
  tree : Tree,
  ledger : Ledger,
  scripts : FixedArray[File],
) -> Array[Problem] {
  let problems = Array::from_fixed_array(ledger.problems)
  for entry in ledger.entries {
    let flow = entry.flow
    let definition = "\{flows_dir}/\{flow.name}/\{definition_file}"
    // A flow not explored yet has no script, and nothing for one to assert.
    if flow.script is None && entry.findings.is_empty() {
      continue
    }
    let path = flow.script.unwrap_or("")
    guard scripts.iter().find_first(file => file.path == path)
      is Some({ text: Some(script), .. }) else {
      let why = if flow.script is None {
        "names no script, and the flow has findings"
      } else {
        "names the script `\{path}`, which is not a file"
      }
      problems.push(
        problem(ScriptMissing, definition, "`\{definition}` \{why}"),
      )
      continue
    }
    let before = problems.length()
    let named = named_findings(script)
    for finding in entry.findings {
      if finding.kind != Suggestion &&
        finding.status() != Withdrawn &&
        !named.contains(finding.id) {
        let file = "\{flows_dir}/\{flow.name}/findings/\{finding.id}.json"
        problems.push(
          problem(
            FindingUnnamed,
            file,
            "`\{file}` is not named in `\{path}` as `[finding:\{finding.id}]`",
          ),
        )
      }
    }
    let registered = sub_files(tree, flow.name, "findings").map(found => found.1)
    for name in named {
      if !registered.contains(name) {
        problems.push(
          problem(
            FindingUnregistered,
            path,
            "`\{path}` names `[finding:\{name}]`, and `\{flow.name}` has no finding `\{name}`",
          ),
        )
      }
    }
    let pictured = named_steps(script)
    for step in flow.steps {
      if !pictured.contains(step.name) {
        problems.push(
          problem(
            StepUnnamed,
            path,
            "`\{path}` does not name the step `\{step.name}` of `\{flow.name}` as `[step:\{step.name}]`",
          ),
        )
      }
    }
    // A script that must change for a problem above is tried after that.
    if problems.length() == before && entry.trial != Some(Trial::of(script)) {
      let why = if entry.trial is None {
        "never passed a trial run"
      } else {
        "was changed since its trial run"
      }
      problems.push(
        problem(
          Untried,
          path,
          "`\{path}`, the script of `\{flow.name}`, \{why}",
        ),
      )
    }
  }
  problems.push_iter(titles_twice(ledger).iter())
  for file in tree.files {
    let file = file.path
    let stray = is_picture(file) ||
      (
        flow_parts(file) is Some(parts) &&
        (parts[1] == "findings" || parts[1] == "decisions") &&
        (parts.length() != 3 || json_stem(file) is None)
      )
    if stray {
      problems.push(
        problem(StrayFile, file, "`\{file}` is not a file the ledger holds"),
      )
    }
  }
  problems
}

///|
/// The defects of `ledger` that have not ended: `check --open`'s problems.
pub fn open_defects(ledger : Ledger) -> Array[Problem] {
  let problems = []
  for entry in ledger.entries {
    for finding in entry.findings {
      if finding.kind == Defect && finding.status() == Open {
        let file = flow_path(entry.flow.name, "findings/\{finding.id}.json")
        problems.push(
          problem(
            OpenDefect,
            file,
            "`\{file}`, the defect `\{finding.id}` of `\{entry.flow.name}`, is open: neither fixed, filed nor withdrawn",
          ),
        )
      }
    }
  }
  problems
}
