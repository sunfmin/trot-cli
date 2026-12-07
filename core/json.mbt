///|
/// `{"command": "flow", "verb": "show", "flow": "…", "dir": "…"}`: the
/// command's name in snake case under `command`, its verb under `verb`, its
/// fields beside them.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor(dir~) => { "command": "doctor", "dir": ToJson::to_json(dir) }
    Check(dir~) => { "command": "check", "dir": ToJson::to_json(dir) }
    Flow(verb=List, dir~) =>
      { "command": "flow", "verb": "list", "dir": ToJson::to_json(dir) }
    Flow(verb=Show(flow~), dir~) =>
      {
        "command": "flow",
        "verb": "show",
        "flow": ToJson::to_json(flow),
        "dir": ToJson::to_json(dir),
      }
    Finding(verb=List(flow~), dir~) =>
      {
        "command": "finding",
        "verb": "list",
        "flow": optional_json(flow),
        "dir": ToJson::to_json(dir),
      }
  }
}

///|
pub impl @json.FromJson for Request with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("command") is Some(String(command)) &&
    object.get("dir") is Some(String(dir)) else {
    raise path.error("a request is an object naming its `command` and `dir`")
  }
  let verb = match object.get("verb") {
    Some(String(verb)) => verb
    _ => ""
  }
  match (command, verb) {
    ("doctor", "") => Doctor(dir~)
    ("check", "") => Check(dir~)
    ("flow", "list") => Flow(verb=List, dir~)
    ("flow", "show") =>
      match object.get("flow") {
        Some(String(flow)) => Flow(verb=Show(flow~), dir~)
        _ => raise path.error("`flow show` names its `flow`")
      }
    ("finding", "list") =>
      Finding(verb=List(flow=optional_from(object.get("flow"), path)), dir~)
    _ => raise path.error("no command `\{command}` with verb `\{verb}`")
  }
}

///|
pub impl ToJson for Finding with fn to_json(self) {
  { "finding": ToJson::to_json(self.finding), "fix": ToJson::to_json(self.fix) }
}

///|
pub impl @json.FromJson for Finding with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("finding") is Some(String(finding)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a finding is `{\"finding\", \"fix\"}`")
  }
  { finding, fix, }
}

///|
pub impl ToJson for FlowFinding with fn to_json(self) {
  {
    "flow": ToJson::to_json(self.flow),
    "finding": ToJson::to_json(self.finding),
  }
}

///|
pub impl @json.FromJson for FlowFinding with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("flow") is Some(String(flow)) &&
    object.get("finding") is Some(finding) else {
    raise path.error("a flow's finding is `{\"flow\", \"finding\"}`")
  }
  { flow, finding: @json.from_json(finding, path~), }
}

///|
pub impl ToJson for Refusal with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Refusal with fn from_json(json, path) {
  guard json is String(code) else { raise path.error("a code is a string") }
  match
    Refusal::all().search_by(refusal => @help.Table::code(refusal) == code) {
    Some(i) => Refusal::all()[i]
    None => raise path.error("no refusal `\{code}`")
  }
}

///|
pub impl ToJson for Fault with fn to_json(self) {
  {
    "code": ToJson::to_json(self.code),
    "message": ToJson::to_json(self.message),
    "fix": ToJson::to_json(self.fix),
  }
}

///|
pub impl @json.FromJson for Fault with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("code") is Some(code) &&
    object.get("message") is Some(String(message)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a fault is `{\"code\", \"message\", \"fix\"}`")
  }
  { code: @json.from_json(code, path~), message, fix, }
}

///|
/// An answer prints its fields alone, with no tag naming it.
pub impl ToJson for Answer with fn to_json(self) {
  match self {
    Flow(entry~) =>
      {
        "flow": ToJson::to_json(entry.flow),
        "findings": ToJson::to_json(entry.findings),
        "decisions": ToJson::to_json(entry.decisions),
      }
    Checked(flows~, findings~, decisions~) =>
      {
        "checked": {
          "flows": ToJson::to_json(flows),
          "findings": ToJson::to_json(findings),
          "decisions": ToJson::to_json(decisions),
        },
      }
    Flows(flows~) => { "flows": ToJson::to_json(flows) }
    Doctor(findings~) => { "findings": ToJson::to_json(findings) }
    Findings(findings~) => { "findings": ToJson::to_json(findings) }
    Refused(error~, faults~) =>
      { "error": ToJson::to_json(error), "faults": ToJson::to_json(faults) }
  }
}

///|
/// A count of `checked`.
fn count(
  object : Map[String, Json],
  key : String,
  path : @json.JsonPath,
) -> Int32 raise @json.JsonDecodeError {
  match object.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => raise path.error("`checked` has no count `\{key}`")
  }
}

///|
/// Reads the first variant whose fields fit: an empty `findings` reads as
/// `doctor`'s.
pub impl @json.FromJson for Answer with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("an answer is an object")
  }
  if object.get("flow") is Some(flow) &&
    object.get("findings") is Some(findings) &&
    object.get("decisions") is Some(decisions) {
    Flow(entry={
      flow: @json.from_json(flow, path~),
      findings: @json.from_json(findings, path~),
      decisions: @json.from_json(decisions, path~),
    })
  } else if object.get("checked") is Some(Object(checked)) {
    Checked(
      flows=count(checked, "flows", path),
      findings=count(checked, "findings", path),
      decisions=count(checked, "decisions", path),
    )
  } else if object.get("flows") is Some(flows) {
    Flows(flows=@json.from_json(flows, path~))
  } else if object.get("findings") is Some(findings) {
    let doctor : FixedArray[Finding]? = Some(@json.from_json(findings, path~)) catch {
      _ => None
    }
    match doctor {
      Some(findings) => Doctor(findings~)
      None => Findings(findings=@json.from_json(findings, path~))
    }
  } else if object.get("error") is Some(String(error)) &&
    object.get("faults") is Some(faults) {
    Refused(error~, faults=@json.from_json(faults, path~))
  } else {
    raise path.error("no answer has these fields")
  }
}

///|
/// An optional field, as JSON: its value, or `null`. `ToJson::to_json` on
/// the option itself writes MoonBit's own form, an array: `[4]`, `[]`.
pub fn[T : ToJson] optional_json(value : T?) -> Json {
  match value {
    Some(value) => ToJson::to_json(value)
    None => Json::null()
  }
}

///|
/// An optional field read back from `optional_json`: its value, or `None`
/// for `null` or no field at all. `json` is the object's field, as `get`
/// answers it.
pub fn[T : @json.FromJson] optional_from(
  json : Json?,
  path : @json.JsonPath,
) -> T? raise @json.JsonDecodeError {
  match json {
    None | Some(Null) => None
    Some(json) => Some(@json.from_json(json, path~))
  }
}
