///|
/// The major version of the Moonlight Protocol's WebDriver profile trot-cli
/// asks a provider for: a provider serving `1.<minor>` takes it.
pub let profile_major : String = "1"

///|
/// The version of the profile a session bound to a target asks for: the
/// first that binds a session to a host and tells which host renders it.
pub let binding_profile : String = "1.2"

///|
/// The version of the profile a session bound to a target that opts in to
/// compatibility mode asks for: the first whose target carries `accept`.
/// An older provider would ignore the opt-in.
pub let compatibility_profile : String = "1.3"

///|
/// The version of the profile a session bound to `target` asks for, and a
/// provider must serve to take it.
pub fn target_profile(target : @ledger.Target) -> String {
  if target.compatibility {
    compatibility_profile
  } else {
    binding_profile
  }
}

///|
/// A provider session of a scene run: `id` at 127.0.0.1:`port`, opened by
/// trot-cli before the script joins it, and the capabilities the provider
/// answered, as JSON text: `moon prove` cannot read a `Json` in a struct.
/// Of those, the target it was bound to and the runtime it renders on, when
/// the provider answered them.
#derive(Eq, Debug)
pub(all) struct SceneSession {
  id : String
  port : Int32
  capabilities : String
  target : @ledger.Target?
  runtime : @ledger.Runtime?
}

///|
/// The body of New Session that opens a scene run's provider session: the
/// profile's major version, or for a flow bound to `target`, the version
/// that binds it (`target_profile`) and the target; the script selects its
/// scenario.
pub fn scene_session_request(target : @ledger.Target?) -> Json {
  let always : Map[String, Json] = match target {
    None => { "moonlight:profile": Json::string(profile_major) }
    Some(target) =>
      {
        "moonlight:profile": Json::string(target_profile(target)),
        "moonlight:target": ToJson::to_json(target),
      }
  }
  {
    "capabilities": { "alwaysMatch": Json::object(always), "firstMatch": [{}] },
  }
}

///|
/// What WebdriverIO's `attach` takes to join `self`.
pub fn SceneSession::attach(self : SceneSession) -> Json {
  attach_options(
    self.id,
    self.port,
    @json.parse(self.capabilities) catch {
      _ => Json::object(Map([]))
    },
  )
}

///|
/// What the run's driver is held to, when `self` is bound to a target: the
/// target, the runtime it renders on, and `file`, where the guard writes how
/// the host changed under the run (`playwright_config`'s `bound`).
pub fn SceneSession::bound(self : SceneSession, file : String) -> Json? {
  guard self.target is Some(target) && self.runtime is Some(runtime) else {
    return None
  }
  Some({
    "target": ToJson::to_json(target),
    "runtime": ToJson::to_json(runtime),
    "file": Json::string(file),
  })
}

///|
/// What WebdriverIO's `attach` takes to join the session `id` at
/// 127.0.0.1:`port` of `capabilities`, for a replayed script and the agent
/// exploring alike. `attach` gives a wait no defaults, and one without an
/// interval gives up at its first look: these are WebdriverIO's own for a
/// session it makes.
fn attach_options(id : String, port : Int32, capabilities : Json) -> Json {
  {
    "sessionId": Json::string(id),
    "hostname": "127.0.0.1",
    "port": ToJson::to_json(port),
    "path": "/",
    "logLevel": "error",
    "waitforInterval": 100,
    "waitforTimeout": 5000,
    "capabilities": capabilities,
  }
}

///|
/// What to tell of the provider at `port` that did not take a scene session
/// for a flow bound to `target`, `why`: the message of a run that ends
/// `setup-failed`, with its fix.
pub fn provider_refused(
  port : Int32,
  why : String,
  target? : @ledger.Target,
) -> String {
  let fix = match target {
    None =>
      "a scene flow runs on a provider of the Moonlight Protocol's WebDriver profile \{profile_major}, never on a simulator; `\{up_script} <port>` must start one that serves it"
    Some(target) if target.compatibility =>
      "a flow bound to `\{target.code()}` that accepts compatibility mode runs only on a provider of the profile \{compatibility_profile} or later whose runtime is \{target.platform} on a \{target.device_family} device, or \{target.platform} in another family's compatibility mode: `\{up_script} <port>` must start one on such a host, or the flow waits for one; never on a simulator, a virtual machine or another platform's host"
    Some(target) =>
      "a flow bound to `\{target.code()}` runs only on a provider of the profile \{binding_profile} or later whose runtime is \{target.platform} on a \{target.device_family} device: `\{up_script} <port>` must start one on such a host, or the flow waits for one; never on a simulator, a virtual machine, a compatibility mode or another family's host"
  }
  "the provider at 127.0.0.1:\{port} \{why}: \{fix} (`\{binary} help ledger`)"
}

///|
/// Whether the value of a provider's Status, `status`, says it is ready and
/// serves the profile's major version, and for a flow bound to `target` a
/// version that binds and a runtime that serves the target: `Ok`, or why
/// not, as `provider_refused` takes it.
pub fn provider_status(
  status : Json,
  target? : @ledger.Target,
) -> Result[Unit, String] {
  guard status is Object(status) else {
    return Err("answered no Status of the profile")
  }
  let profiles = match status.get("moonlight:profiles") {
    Some(Array(profiles)) =>
      profiles.filter_map(profile => {
        guard profile is String(profile) else { None }
        Some(profile)
      })
    _ => return Err("answered a Status without `moonlight:profiles`")
  }
  if !profiles.iter().any(profile => profile.has_prefix("\{profile_major}.")) {
    return Err(
      "serves the profile \{profiles.map(p => "`\{p}`").join(", ")}, not \{profile_major}",
    )
  }
  guard status.get("ready") is Some(True) else { return Err("is not ready") }
  guard target is Some(target) else { return Ok(()) }
  if !profiles.iter().any(binds) {
    return Err(
      "serves the profile \{profiles.map(p => "`\{p}`").join(", ")}, from before a session could be bound to a host",
    )
  }
  let wanted = target_profile(target)
  if !profiles.iter().any(p => at_least(p, wanted)) {
    return Err(
      "serves the profile \{profiles.map(p => "`\{p}`").join(", ")}, from before a target could accept compatibility mode (\{wanted})",
    )
  }
  let runtimes = match status.get("moonlight:runtimes") {
    Some(Array(runtimes)) => runtimes.filter_map(runtime_of)
    _ => return Err("answered a Status without `moonlight:runtimes`")
  }
  if !runtimes.iter().any(r => r.satisfies(target)) {
    return Err(
      "has no runtime that serves `\{target.code()}`; \{has(runtimes)}",
    )
  }
  Ok(())
}

///|
/// Whether the profile version `version` binds a session to a host: 1.2 or a
/// later 1.x.
fn binds(version : String) -> Bool {
  at_least(version, binding_profile)
}

///|
/// Whether the profile version `version` is `wanted`, a 1.x, or a later 1.x.
fn at_least(version : String, wanted : String) -> Bool {
  match (minor_of(version), minor_of(wanted)) {
    (Some(have), Some(want)) => have >= want
    _ => false
  }
}

///|
/// The minor of a profile version of this major, `1.<minor>`; `None` when
/// it is none.
fn minor_of(version : String) -> Double? {
  guard version.split(".").to_array() is [major, minor] &&
    major == profile_major else {
    return None
  }
  // A JSON number of the minor: digits alone, as the profile writes it.
  guard !minor.is_empty() &&
    minor.iter().all(c => c >= '0' && c <= '9') &&
    (@json.parse(minor.to_owned()) catch { _ => Json::null() })
    is Number(minor, ..) else {
    return None
  }
  Some(minor)
}

///|
/// A runtime of a provider's answer, which may carry fields of a later
/// profile; `None` when it is none.
fn runtime_of(json : Json) -> @ledger.Runtime? {
  let faults = []
  let runtime = @ledger.runtime_from(json, faults, strict=false)
  if faults.is_empty() {
    Some(runtime)
  } else {
    None
  }
}

///|
/// The runtimes a provider listed, in words.
fn has(runtimes : Array[@ledger.Runtime]) -> String {
  if runtimes.is_empty() {
    "it lists none"
  } else {
    "it has \{runtimes.map(r => r.describe()).join(", ")}"
  }
}

///|
/// The provider session New Session answered at `port`, `answer` its whole
/// body: or why there is none, as `provider_refused` takes it.
pub fn scene_session(
  answer : Json,
  port : Int32,
) -> Result[SceneSession, String] {
  match answer {
    {
      "value": {
        "sessionId": String(id),
        "capabilities": Object(answered) as capabilities,
        ..
      },
      ..
    } =>
      Ok({
        id,
        port,
        capabilities: capabilities.stringify(),
        target: match answered.get("moonlight:target") {
          Some(target) => {
            let faults = []
            let target = @ledger.target_from(target, faults, strict=false)
            if faults.is_empty() {
              Some(target)
            } else {
              None
            }
          }
          None => None
        },
        runtime: answered.get("moonlight:runtime").bind(runtime_of),
      })
    {
      "value": {
        "error": String(error),
        "message": String(message),
        "data": {
          "reason": "target-unavailable",
          "runtimes": Array(runtimes),
          ..
        },
        ..
      },
      ..
    } =>
      Err(
        "refused a session: \{error}, \{message}; \{has(runtimes.filter_map(runtime_of))}",
      )
    { "value": { "error": String(error), "message": String(message), .. }, .. } =>
      Err("refused a session: \{error}, \{message}")
    _ => Err("answered New Session with no session")
  }
}

///|
/// Whether the session `self` serves a flow bound to `target`: the provider
/// answered that target, and a runtime that serves it. `Ok` for a flow bound
/// to none; or why not, as `provider_refused` takes it. The caller deletes a
/// session that does not.
pub fn SceneSession::serves(
  self : SceneSession,
  target : @ledger.Target?,
) -> Result[Unit, String] {
  guard target is Some(target) else { return Ok(()) }
  guard self.target == Some(target) else {
    if self.target.map(t => t.code()) == Some(target.code()) {
      return Err(
        "bound the session to `\{target.code()}` \{if target.compatibility { "without" } else { "with" }} the compatibility opt-in the flow \{if target.compatibility { "gives" } else { "does not give" }}",
      )
    }
    let answered = self.target.map(t => "`\{t.code()}`").unwrap_or("none")
    return Err(
      "bound the session to the target \{answered}, not `\{target.code()}`",
    )
  }
  guard self.runtime is Some(runtime) else {
    return Err("answered no runtime for the session, so no host is known")
  }
  guard runtime.satisfies(target) else {
    return Err(
      "bound the session to `\{target.code()}` on \{runtime.describe()}, a host that does not serve it",
    )
  }
  Ok(())
}
