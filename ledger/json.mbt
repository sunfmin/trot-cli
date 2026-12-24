///|
/// A file's `kind` and `version`, as every ledger file opens.
fn header(kind : String) -> Map[String, Json] {
  {
    "kind": Json::string("trot-cli.\{kind}"),
    "version": Json::number(format_version.to_double()),
  }
}

///|
/// An optional text: its value, or `null`.
fn optional(value : String?) -> Json {
  match value {
    Some(value) => Json::string(value)
    None => Json::null()
  }
}

///|
/// Reads `json` with `read`, raising every fault it found at once.
fn[T] strictly(
  json : Json,
  path : @json.JsonPath,
  read : (Json, Array[String]) -> T,
) -> T raise @json.JsonDecodeError {
  let faults = []
  let value = read(json, faults)
  if faults.length() > 0 {
    raise path.error(faults.join("; "))
  }
  value
}

///|
pub impl ToJson for Engine with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Kind with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Severity with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Status with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl ToJson for Rule with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Step with fn from_json(json, path) {
  strictly(json, path, step_from)
}

///|
/// A flow as its `flow.json` holds it.
pub impl ToJson for Flow with fn to_json(self) {
  let object = header("flow")
  object["name"] = Json::string(self.name)
  object["title"] = Json::string(self.title)
  object["description"] = Json::string(self.description)
  object["order"] = match self.order {
    Some(order) => Json::number(order.to_double())
    None => Json::null()
  }
  object["engine"] = ToJson::to_json(self.engine)
  object["script"] = optional(self.script)
  object["steps"] = ToJson::to_json(self.steps)
  // Left out when none, so a flow bound to no host reads as before.
  if self.target is Some(target) {
    object["target"] = ToJson::to_json(target)
  }
  // Left out when none, as `target`.
  if !self.needs.is_empty() {
    object["needs"] = ToJson::to_json(self.needs)
  }
  Json::object(object)
}

///|
pub impl @json.FromJson for Flow with fn from_json(json, path) {
  strictly(json, path, flow_from)
}

///|
/// `labels.json` of a ledger whose labels are in `language`.
pub fn labels_json(language : String) -> Json {
  let object = header("labels")
  object["language"] = Json::string(language)
  Json::object(object)
}

///|
pub impl ToJson for Change with fn to_json(self) {
  {
    "status": ToJson::to_json(self.status),
    "at": Json::string(self.at),
    "issue": optional(self.issue),
    "reason": optional(self.reason),
  }
}

///|
/// A finding as its file holds it.
pub impl ToJson for Finding with fn to_json(self) {
  let object = header("finding")
  object["id"] = Json::string(self.id)
  object["type"] = ToJson::to_json(self.kind)
  object["severity"] = optional(self.severity.map(s => @help.Table::code(s)))
  object["should_hold"] = Json::string(self.should_hold)
  object["seen"] = Json::string(self.seen)
  object["repro"] = ToJson::to_json(self.repro)
  object["history"] = ToJson::to_json(self.history)
  Json::object(object)
}

///|
pub impl @json.FromJson for Finding with fn from_json(json, path) {
  let finding = strictly(json, path, finding_from)
  let faults = history_faults(finding.history)
  if faults.length() > 0 {
    raise path.error(faults.join("; "))
  }
  finding
}

///|
/// A decision as its file holds it.
pub impl ToJson for Decision with fn to_json(self) {
  let object = header("decision")
  object["id"] = Json::string(self.id)
  object["by"] = Json::string(self.by)
  object["what"] = Json::string(self.what)
  object["options"] = ToJson::to_json(self.options)
  object["chose"] = Json::string(self.chose)
  object["because"] = Json::string(self.because)
  object["undo"] = Json::string(self.undo)
  Json::object(object)
}

///|
pub impl @json.FromJson for Decision with fn from_json(json, path) {
  strictly(json, path, decision_from)
}
