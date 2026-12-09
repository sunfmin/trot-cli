///|
/// The app's flows as lightbox reads them, at the repository's root:
/// generated from the ledger's flows, which are their one home.
pub let flows_file : String = "lightbox.flows.json"

///|
/// The file's `kind`, lightbox's.
let flows_kind : String = "lightbox.flows"

///|
/// The version of its format trot-cli reads and writes.
let flows_version : Int32 = 1

///|
/// `json` as trot-cli writes a file of the product.
pub fn file_text(json : Json) -> String {
  json.stringify(indent=2) + "\n"
}

///|
/// The ledger's flows in the order lightbox shows them: by `order`, then
/// those without one, by name.
pub fn Ledger::ordered(self : Ledger) -> Array[Flow] {
  let flows = self.entries.iter().map(entry => entry.flow).to_array()
  let place = (flow : Flow) => (flow.order is None, flow.order.unwrap_or(0))
  flows.sort_by((a, b) => {
    match place(a).compare(place(b)) {
      0 => lexical(a.name, b.name)
      other => other
    }
  })
  flows
}

///|
/// What `lightbox.flows.json` holds for the ledger's flows. lightbox refuses
/// a field it does not know, so nothing in it can say who wrote it.
pub fn Ledger::lightbox_flows(self : Ledger) -> Json {
  let flows = self
    .ordered()
    .map(flow => {
      Json::object({
        "name": Json::string(flow.title),
        "description": Json::string(flow.description),
        "steps": ToJson::to_json(flow.steps),
      })
    })
  let file = {
    "kind": Json::string(flows_kind),
    "version": Json::number(flows_version.to_double()),
  }
  if self.language is Some(language) {
    file["language"] = Json::string(language)
  }
  file["flows"] = Json::array(flows)
  Json::object(file)
}

///|
/// The problem of a `lightbox.flows.json` that is not the one the ledger's
/// flows generate; a ledger without flows has none.
pub fn stale_flows_file(tree : Tree, ledger : Ledger) -> Problem? {
  if ledger.entries.is_empty() ||
    tree.flows_file == Some(file_text(ledger.lightbox_flows())) {
    return None
  }
  let why = if tree.flows_file is None {
    "is missing"
  } else {
    "is not what the ledger's flows generate"
  }
  Some(problem(FlowsFile, flows_file, "`\{flows_file}` \{why}"))
}

///|
/// The flows whose title an earlier one has: lightbox refuses such a file.
pub fn titles_twice(ledger : Ledger) -> Array[Problem] {
  let problems = []
  let titles : Map[String, String] = Map([])
  for entry in ledger.entries {
    let { name, title, .. } = entry.flow
    if titles.get(title) is Some(other) {
      let file = flow_path(name, definition_file)
      problems.push(
        problem(
          TitleTwice,
          file,
          "`\{file}` has the title `\{title}`, which `\{other}` has",
        ),
      )
    } else {
      titles[title] = name
    }
  }
  problems
}

///|
/// The flow name a title makes: its letters and digits, lowercase, a `-` for
/// whatever is between them.
fn name_of(title : String) -> String {
  let name = StringBuilder()
  let mut gap = false
  for char in title.to_lower() {
    if (char >= 'a' && char <= 'z') || (char >= '0' && char <= '9') {
      if gap && !name.is_empty() {
        name.write_char('-')
      }
      name.write_char(char)
      gap = false
    } else {
      gap = true
    }
  }
  name.to_string()
}

///|
/// The flows a `lightbox.flows.json` of text `text` holds, in its order, each
/// driven by `engine` and without a script yet, and the language it says their
/// labels are in; or everything wrong with it. A flow whose title makes no
/// name, or one an earlier flow has, is named by its place: `flow-3`.
pub fn import_flows(
  text : String,
  engine : Engine,
) -> Result[(Array[Flow], String?), Array[String]] {
  let json = @json.parse(text) catch {
    error => return Err(["it is not JSON: \{error}"])
  }
  let faults = []
  guard Fields::new(json, "the file", faults) is Some(file) else {
    return Err(faults)
  }
  file.opens(flows_kind, flows_version)
  let language = match file.0.get("language") {
    None | Some(Null) => {
      file.1.push("language")
      None
    }
    Some(_) => Some(file.language())
  }
  let flows : Array[Flow] = []
  for i, item in file.array("flows") {
    guard Fields::new(item, "a flow", faults) is Some(fields) else { continue }
    let title = fields.line("name")
    let taken = (name : String) => flows.iter().any(flow => flow.name == name)
    let made = name_of(title)
    let name = if made == "" || taken(made) { "flow-\{i + 1}" } else { made }
    if flows.iter().any(flow => flow.title == title) {
      faults.push("two flows are named `\{title}`")
    } else if taken(name) {
      faults.push("two flows would be named `\{name}`")
    }
    flows.push({
      name,
      title,
      description: fields.line("description"),
      order: Some(i + 1),
      engine,
      script: None,
      steps: fields.steps(),
    })
    fields.finish()
  }
  file.finish()
  if faults.is_empty() {
    Ok((flows, language))
  } else {
    Err(faults)
  }
}
