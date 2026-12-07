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
    Replay(flows~, up_timeout~, dir~) =>
      {
        "command": "replay",
        "flows": ToJson::to_json(flows),
        "up_timeout": ToJson::to_json(up_timeout.get()),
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
    ("replay", "") =>
      match (object.get("flows"), object.get("up_timeout")) {
        (Some(flows), Some(Number(seconds, ..))) =>
          match up_timeout(seconds.to_int().to_string()) {
            Ok(up_timeout) =>
              Replay(flows=@json.from_json(flows, path~), up_timeout~, dir~)
            Err(why) => raise path.error(why)
          }
        _ => raise path.error("`replay` names its `flows` and `up_timeout`")
      }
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
        "replay": optional_json(entry.replay),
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
    Replayed(commit~, replays~) =>
      { "commit": ToJson::to_json(commit), "replays": ToJson::to_json(replays) }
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
      replay: optional_from(object.get("replay"), path),
    })
  } else if object.get("checked") is Some(Object(checked)) {
    Checked(
      flows=count(checked, "flows", path),
      findings=count(checked, "findings", path),
      decisions=count(checked, "decisions", path),
    )
  } else if object.get("replays") is Some(replays) &&
    object.get("commit") is Some(String(commit)) {
    Replayed(commit~, replays=@json.from_json(replays, path~))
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

///|
pub impl ToJson for SinceLast with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for SinceLast with fn from_json(json, path) {
  guard json is String(code) &&
    SinceLast::all().iter().find_first(s => @help.Table::code(s) == code)
    is Some(since) else {
    raise path.error("not a `since_last`")
  }
  since
}

///|
pub impl ToJson for FindingReplay with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "type": ToJson::to_json(self.kind),
    "result": optional_json(self.outcome),
    "since_last": ToJson::to_json(self.since_last),
    "expected": optional_json(self.expected),
    "actual": optional_json(self.actual),
    "message": optional_json(self.message),
  }
}

///|
/// A code of `table` read back: the variant it names.
fn[T : @help.Table] code_from(
  json : Json?,
  all : Array[T],
  path : @json.JsonPath,
) -> T raise @json.JsonDecodeError {
  guard json is Some(String(code)) &&
    all.iter().find_first(value => @help.Table::code(value) == code)
    is Some(value) else {
    raise path.error("not one of its codes")
  }
  value
}

///|
/// An optional code of `table` read back: `null` is `None`.
fn[T : @help.Table] optional_code(
  json : Json?,
  all : Array[T],
  path : @json.JsonPath,
) -> T? raise @json.JsonDecodeError {
  match json {
    None | Some(Null) => None
    json => Some(code_from(json, all, path))
  }
}

///|
pub impl @json.FromJson for FindingReplay with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("id") is Some(String(id)) &&
    object.get("since_last") is Some(since_last) else {
    raise path.error(
      "a finding's replay is `{\"id\", \"type\", \"result\", …}`",
    )
  }
  {
    id,
    kind: code_from(object.get("type"), @ledger.Kind::all(), path),
    outcome: optional_code(object.get("result"), @ledger.Outcome::all(), path),
    since_last: @json.from_json(since_last, path~),
    expected: optional_from(object.get("expected"), path),
    actual: optional_from(object.get("actual"), path),
    message: optional_from(object.get("message"), path),
  }
}

///|
pub impl ToJson for TestFailure with fn to_json(self) {
  {
    "test": ToJson::to_json(self.title),
    "message": ToJson::to_json(self.message),
  }
}

///|
pub impl @json.FromJson for TestFailure with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("test") is Some(String(title)) &&
    object.get("message") is Some(String(message)) else {
    raise path.error("a failure is `{\"test\", \"message\"}`")
  }
  { title, message, }
}

///|
pub impl ToJson for FlowReplay with fn to_json(self) {
  {
    "flow": ToJson::to_json(self.flow),
    "verdict": ToJson::to_json(self.verdict),
    "findings": ToJson::to_json(self.findings),
    "failures": ToJson::to_json(self.failures),
    "cutoff": optional_json(self.cutoff),
    "log": optional_json(self.log),
  }
}

///|
pub impl @json.FromJson for FlowReplay with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("flow") is Some(String(flow)) &&
    object.get("findings") is Some(findings) &&
    object.get("failures") is Some(failures) else {
    raise path.error("a flow's replay is `{\"flow\", \"verdict\", …}`")
  }
  {
    flow,
    verdict: code_from(object.get("verdict"), @ledger.Verdict::all(), path),
    findings: @json.from_json(findings, path~),
    failures: @json.from_json(failures, path~),
    cutoff: optional_from(object.get("cutoff"), path),
    log: optional_from(object.get("log"), path),
  }
}
