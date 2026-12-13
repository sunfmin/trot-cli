///|
/// The major version of the Moonlight Protocol's WebDriver profile trot-cli
/// asks a provider for: a provider serving `1.<minor>` takes it.
pub let profile_major : String = "1"

///|
/// A provider session of a scene run: `id` at 127.0.0.1:`port`, opened by
/// trot-cli before the script joins it, and the capabilities the provider
/// answered, as JSON text: `moon prove` cannot read a `Json` in a struct.
#derive(Eq, Debug)
pub(all) struct SceneSession {
  id : String
  port : Int32
  capabilities : String
}

///|
/// The body of New Session that opens a scene run's provider session: the
/// profile's major version, nothing else; the script selects its scenario.
pub fn scene_session_request() -> Json {
  {
    "capabilities": {
      "alwaysMatch": { "moonlight:profile": Json::string(profile_major) },
      "firstMatch": [{}],
    },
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
/// What to tell of the provider at `port` that did not take a scene session,
/// `why`: the message of a run that ends `setup-failed`, with its fix.
pub fn provider_refused(port : Int32, why : String) -> String {
  "the provider at 127.0.0.1:\{port} \{why}: a scene flow runs on a provider of the Moonlight Protocol's WebDriver profile \{profile_major}, never on a simulator; `\{up_script} <port>` must start one that serves it (`\{binary} help ledger`)"
}

///|
/// Whether the value of a provider's Status, `status`, says it is ready and
/// serves the profile's major version: `Ok`, or why not, as
/// `provider_refused` takes it.
pub fn provider_status(status : Json) -> Result[Unit, String] {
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
  Ok(())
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
        "capabilities": Object(_) as capabilities,
        ..
      },
      ..
    } => Ok({ id, port, capabilities: capabilities.stringify(), })
    { "value": { "error": String(error), "message": String(message), .. }, .. } =>
      Err("refused a session: \{error}, \{message}")
    _ => Err("answered New Session with no session")
  }
}
