///|
/// The request of a verb of `command` on `flow`, or on every flow: `fields`
/// are the verb's own.
fn verb_json(
  command : String,
  verb : String,
  flow : String?,
  dir : String,
  fields : Map[String, Json],
) -> Json {
  let object : Map[String, Json] = {
    "command": ToJson::to_json(command),
    "verb": ToJson::to_json(verb),
    "flow": optional_json(flow),
  }
  for key, value in fields {
    object[key] = value
  }
  object["dir"] = ToJson::to_json(dir)
  Json::object(object)
}

///|
/// `{"command": "flow", "verb": "show", "flow": "…", "dir": "…"}`: the
/// command's name in snake case under `command`, its verb under `verb`, its
/// fields beside them.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor(dir~) => { "command": "doctor", "dir": ToJson::to_json(dir) }
    Check(dir~, open~) =>
      {
        "command": "check",
        "open": ToJson::to_json(open),
        "dir": ToJson::to_json(dir),
      }
    Fix(verb=Done(flow~, id~, up_timeout~), dir~) =>
      verb_json("fix", "done", Some(flow), dir, {
        "id": ToJson::to_json(id),
        "up_timeout": ToJson::to_json(up_timeout.get()),
      })
    Fix(verb=Filed(flow~, id~, issue~), dir~) =>
      verb_json("fix", "filed", Some(flow), dir, {
        "id": ToJson::to_json(id),
        "issue": ToJson::to_json(issue),
      })
    Flow(verb=List, dir~) =>
      { "command": "flow", "verb": "list", "dir": ToJson::to_json(dir) }
    Flow(verb=Show(flow~), dir~) =>
      {
        "command": "flow",
        "verb": "show",
        "flow": ToJson::to_json(flow),
        "dir": ToJson::to_json(dir),
      }
    Flow(verb=Import(file~, engine~), dir~) =>
      {
        "command": "flow",
        "verb": "import",
        "file": ToJson::to_json(file),
        "engine": ToJson::to_json(engine),
        "dir": ToJson::to_json(dir),
      }
    LightboxFlows(language~, dir~) =>
      {
        "command": "lightbox",
        "verb": "flows",
        "language": optional_json(language),
        "dir": ToJson::to_json(dir),
      }
    Finding(verb=List(flow~, kind~, open~), dir~) =>
      verb_json("finding", "list", flow, dir, {
        "kind": optional_json(kind),
        "open": ToJson::to_json(open),
      })
    Finding(verb=Add(flow~, id~, kind~, edit~), dir~) =>
      verb_json("finding", "add", Some(flow), dir, {
        "id": ToJson::to_json(id),
        "kind": ToJson::to_json(kind),
        "edit": ToJson::to_json(edit),
      })
    Finding(verb=Update(flow~, id~, edit~), dir~) =>
      verb_json("finding", "update", Some(flow), dir, {
        "id": ToJson::to_json(id),
        "edit": ToJson::to_json(edit),
      })
    Finding(verb=Withdraw(flow~, id~, why~), dir~) =>
      verb_json("finding", "withdraw", Some(flow), dir, {
        "id": ToJson::to_json(id),
        "why": ToJson::to_json(why),
      })
    Explore(verb=Begin(flow~, edit~), dir~) =>
      verb_json("explore", "begin", Some(flow), dir, {
        "edit": ToJson::to_json(edit),
      })
    Explore(verb=Done(flow~, cutoff~, up_timeout~), dir~) =>
      verb_json("explore", "done", Some(flow), dir, {
        "cutoff": optional_json(cutoff.map(c => @help.Table::code(c.0))),
        "basis": optional_json(cutoff.map(c => c.1)),
        "up_timeout": ToJson::to_json(up_timeout.get()),
      })
    Explore(verb=Review(flow~, timeout~, up_timeout~), dir~) =>
      verb_json("explore", "review", Some(flow), dir, {
        "timeout": ToJson::to_json(timeout),
        "up_timeout": ToJson::to_json(up_timeout.get()),
      })
    Explore(verb=Record(flow~, trace~, finding~, session~, substitutes~), dir~) =>
      verb_json("explore", "record", Some(flow), dir, {
        "trace": ToJson::to_json(trace),
        "finding": ToJson::to_json(finding),
        "session": optional_json(session),
        "substitutes": ToJson::to_json(substitutes),
      })
    Explore(
      verb=Recording(flow~, recording~, finding~, edit~, substitutes~),
      dir~,
    ) =>
      verb_json("explore", "record", Some(flow), dir, {
        "recording": ToJson::to_json(recording),
        "finding": ToJson::to_json(finding),
        "edit": ToJson::to_json(edit),
        "substitutes": ToJson::to_json(substitutes),
      })
    Ios(verb=Start(up_timeout~), dir~) =>
      {
        "command": "ios",
        "verb": "session start",
        "up_timeout": ToJson::to_json(up_timeout.get()),
        "dir": ToJson::to_json(dir),
      }
    Ios(verb=Stop, dir~) =>
      { "command": "ios", "verb": "session stop", "dir": ToJson::to_json(dir) }
    Ios(verb=Look(quality~), dir~) =>
      {
        "command": "ios",
        "verb": "screen",
        "quality": Json::string(@help.Table::code(quality)),
        "dir": ToJson::to_json(dir),
      }
    Ios(verb=BuildWda, dir~) =>
      { "command": "ios", "verb": "wda", "dir": ToJson::to_json(dir) }
    Replay(flows~, up_timeout~, lightbox~, dir~) =>
      {
        "command": "replay",
        "flows": ToJson::to_json(flows),
        "up_timeout": ToJson::to_json(up_timeout.get()),
        "lightbox": ToJson::to_json(lightbox),
        "dir": ToJson::to_json(dir),
      }
  }
}

///|
/// The field `key` of a request, which it must have.
fn[T : @json.FromJson] required(
  object : Map[String, Json],
  key : String,
  path : @json.JsonPath,
) -> T raise @json.JsonDecodeError {
  guard object.get(key) is Some(value) else {
    raise path.error("the request has no `\{key}`")
  }
  @json.from_json(value, path~)
}

///|
/// A request's `up_timeout`, within its bound.
fn up_timeout_from(
  object : Map[String, Json],
  path : @json.JsonPath,
) -> UpTimeout raise @json.JsonDecodeError {
  let seconds : Int32 = required(object, "up_timeout", path)
  match up_timeout(seconds.to_string()) {
    Ok(up_timeout) => up_timeout
    Err(why) => raise path.error(why)
  }
}

///|
pub impl ToJson for FlowEdit with fn to_json(self) {
  {
    "title": optional_json(self.title),
    "description": optional_json(self.description),
    "engine": optional_json(self.engine),
    "script": optional_json(self.script),
    "steps": optional_json(self.steps),
    "order": optional_json(self.order),
    "target": optional_json(self.target),
    "accept": optional_json(self.accept),
    "needs": optional_json(self.needs),
  }
}

///|
pub impl @json.FromJson for FlowEdit with fn from_json(json, path) {
  guard json is Object(object) else { raise path.error("not a flow's fields") }
  {
    title: optional_from(object.get("title"), path),
    description: optional_from(object.get("description"), path),
    engine: optional_code(object.get("engine"), @ledger.Engine::all(), path),
    script: optional_from(object.get("script"), path),
    steps: optional_from(object.get("steps"), path),
    order: optional_from(object.get("order"), path),
    target: optional_from(object.get("target"), path),
    accept: optional_from(object.get("accept"), path),
    needs: optional_from(object.get("needs"), path),
  }
}

///|
pub impl ToJson for FindingEdit with fn to_json(self) {
  {
    "severity": optional_json(self.severity),
    "should_hold": optional_json(self.should_hold),
    "seen": optional_json(self.seen),
    "repro": optional_json(self.repro),
  }
}

///|
pub impl @json.FromJson for FindingEdit with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("not a finding's fields")
  }
  {
    severity: optional_code(
      object.get("severity"),
      @ledger.Severity::all(),
      path,
    ),
    should_hold: optional_from(object.get("should_hold"), path),
    seen: optional_from(object.get("seen"), path),
    repro: optional_from(object.get("repro"), path),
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
    ("check", "") => Check(dir~, open=object.get("open") is Some(True))
    ("fix", "done") =>
      Fix(
        verb=Done(
          flow=required(object, "flow", path),
          id=required(object, "id", path),
          up_timeout=up_timeout_from(object, path),
        ),
        dir~,
      )
    ("fix", "filed") =>
      Fix(
        verb=Filed(
          flow=required(object, "flow", path),
          id=required(object, "id", path),
          issue=required(object, "issue", path),
        ),
        dir~,
      )
    ("flow", "list") => Flow(verb=List, dir~)
    ("flow", "show") =>
      match object.get("flow") {
        Some(String(flow)) => Flow(verb=Show(flow~), dir~)
        _ => raise path.error("`flow show` names its `flow`")
      }
    ("flow", "import") =>
      Flow(
        verb=Import(
          file=required(object, "file", path),
          engine=code_from(object.get("engine"), @ledger.Engine::all(), path),
        ),
        dir~,
      )
    ("lightbox", "flows") =>
      LightboxFlows(language=optional_from(object.get("language"), path), dir~)
    ("finding", "list") => {
      let flow = optional_from(object.get("flow"), path)
      let kind = optional_code(object.get("kind"), @ledger.Kind::all(), path)
      Finding(
        verb=List(flow~, kind~, open=object.get("open") is Some(True)),
        dir~,
      )
    }
    ("finding", _) => {
      let flow = required(object, "flow", path)
      let id = required(object, "id", path)
      let verb : FindingVerb = match verb {
        "add" => {
          let kind = code_from(object.get("kind"), @ledger.Kind::all(), path)
          Add(flow~, id~, kind~, edit=required(object, "edit", path))
        }
        "update" => Update(flow~, id~, edit=required(object, "edit", path))
        "withdraw" => Withdraw(flow~, id~, why=required(object, "why", path))
        _ => raise path.error("no verb `\{verb}` of `finding`")
      }
      Finding(verb~, dir~)
    }
    ("explore", "begin") => {
      let flow = required(object, "flow", path)
      Explore(verb=Begin(flow~, edit=required(object, "edit", path)), dir~)
    }
    ("explore", "done") => {
      let flow = required(object, "flow", path)
      let cause = optional_code(object.get("cutoff"), Cause::all(), path)
      let basis : String? = optional_from(object.get("basis"), path)
      let cutoff = match (cause, basis) {
        (Some(cause), Some(basis)) => Some((cause, basis))
        _ => None
      }
      Explore(
        verb=Done(flow~, cutoff~, up_timeout=up_timeout_from(object, path)),
        dir~,
      )
    }
    ("explore", "review") =>
      Explore(
        verb=Review(
          flow=required(object, "flow", path),
          timeout=required(object, "timeout", path),
          up_timeout=up_timeout_from(object, path),
        ),
        dir~,
      )
    ("explore", "record") => {
      let flow = required(object, "flow", path)
      let finding = required(object, "finding", path)
      let substitutes = required(object, "substitutes", path)
      let verb = match object.get("recording") {
        Some(_) =>
          Recording(
            flow~,
            recording=required(object, "recording", path),
            finding~,
            edit=required(object, "edit", path),
            substitutes~,
          )
        None =>
          Record(
            flow~,
            trace=required(object, "trace", path),
            finding~,
            session=optional_from(object.get("session"), path),
            substitutes~,
          )
      }
      Explore(verb~, dir~)
    }
    ("ios", "session start") =>
      Ios(verb=Start(up_timeout=up_timeout_from(object, path)), dir~)
    ("ios", "session stop") => Ios(verb=Stop, dir~)
    ("ios", "screen") => {
      let quality = code_from(object.get("quality"), Quality::all(), path)
      Ios(verb=Look(quality~), dir~)
    }
    ("ios", "wda") => Ios(verb=BuildWda, dir~)
    ("replay", "") =>
      Replay(
        flows=required(object, "flows", path),
        up_timeout=up_timeout_from(object, path),
        lightbox=object.get("lightbox") is Some(True),
        dir~,
      )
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
        "trial": optional_json(entry.trial),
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
    Recorded(finding~) => ToJson::to_json(finding)
    Fixed(finding~, replay~) =>
      {
        "flow": ToJson::to_json(finding.flow),
        "finding": ToJson::to_json(finding.finding),
        "replay": ToJson::to_json(replay),
      }
    Tried(trial~) => { "trial": ToJson::to_json(trial) }
    Scripted(flow~, script~, session~, inputs~, expects~) =>
      {
        "recorded": {
          "flow": ToJson::to_json(flow),
          "script": ToJson::to_json(script),
          "session": ToJson::to_json(session),
          "inputs": ToJson::to_json(inputs),
          "expects": ToJson::to_json(expects),
        },
      }
    Reviewed(review~) =>
      { "review": @json.parse(review) catch { _ => Json::string(review) } }
    Replayed(commit~, replays~, lightbox~) =>
      {
        "commit": ToJson::to_json(commit),
        "replays": ToJson::to_json(replays),
        "lightbox": optional_json(lightbox),
      }
    Session(session~) =>
      {
        "session": optional_json(session),
        "attach": optional_json(session.map(session => session.attach())),
      }
    Screen(screen~) => { "screen": ToJson::to_json(screen) }
    Wda(path~, built~) =>
      { "wda": ToJson::to_json(path), "built": ToJson::to_json(built) }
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
      trial: optional_from(object.get("trial"), path),
    })
  } else if object.get("finding") is Some(_) &&
    object.get("replay") is Some(replay) {
    Fixed(
      finding=@json.from_json(json, path~),
      replay=@json.from_json(replay, path~),
    )
  } else if object.get("finding") is Some(_) {
    Recorded(finding=@json.from_json(json, path~))
  } else if object.get("recorded") is Some(Object(recorded)) {
    Scripted(
      flow=required(recorded, "flow", path),
      script=required(recorded, "script", path),
      session=required(recorded, "session", path),
      inputs=count(recorded, "inputs", path),
      expects=required(recorded, "expects", path),
    )
  } else if object.get("trial") is Some(trial) {
    Tried(trial=@json.from_json(trial, path~))
  } else if object.get("checked") is Some(Object(checked)) {
    Checked(
      flows=count(checked, "flows", path),
      findings=count(checked, "findings", path),
      decisions=count(checked, "decisions", path),
    )
  } else if object.get("replays") is Some(replays) &&
    object.get("commit") is Some(String(commit)) {
    Replayed(
      commit~,
      replays=@json.from_json(replays, path~),
      lightbox=optional_from(object.get("lightbox"), path),
    )
  } else if object.get("session") is Some(_) {
    Session(session=optional_from(object.get("session"), path))
  } else if object.get("screen") is Some(screen) {
    Screen(screen=@json.from_json(screen, path~))
  } else if object.get("wda") is Some(String(wda)) {
    Wda(path=wda, built=object.get("built") is Some(True))
  } else if object.get("review") is Some(review) {
    Reviewed(review=review.stringify())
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
    "target": optional_json(self.target),
    "runtime": optional_json(self.runtime),
    "verdict": ToJson::to_json(self.verdict),
    "findings": ToJson::to_json(self.findings),
    "failures": ToJson::to_json(self.failures),
    "cutoff": optional_json(self.cutoff),
    "log": optional_json(self.log),
    "script_ms": optional_json(self.script_ms),
    "up_ms": optional_json(self.up_ms),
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
    target: optional_from(object.get("target"), path),
    runtime: optional_from(object.get("runtime"), path),
    verdict: code_from(object.get("verdict"), @ledger.Verdict::all(), path),
    findings: @json.from_json(findings, path~),
    failures: @json.from_json(failures, path~),
    cutoff: optional_from(object.get("cutoff"), path),
    log: optional_from(object.get("log"), path),
    script_ms: optional_from(object.get("script_ms"), path),
    up_ms: optional_from(object.get("up_ms"), path),
  }
}
