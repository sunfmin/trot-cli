///|
/// The platform and device family a scene flow is replayed for, the
/// Moonlight Protocol's `Target`: `ios` on an `iphone`, `ipados` on an
/// `ipad`, `macos` on a `mac`. Both are open sets, lower case, as their
/// vendor names them. `compatibility` is the opt-in of profile 1.3: the
/// target accepts its platform in another family's compatibility mode (an
/// iOS app on an Apple silicon Mac) beside its device, its JSON's `accept`
/// `["device", "compatibility"]`; without it, device alone.
#derive(Eq, Debug)
pub(all) struct Target {
  platform : String
  device_family : String
  compatibility : Bool
}

///|
/// The `accept` of a target that opts in to compatibility mode, the only
/// one trot-cli writes.
pub let compatibility_accept : Array[String] = ["device", "compatibility"]

///|
/// The environments a runtime may run in, the profile's `Environment`.
let environments : Array[String] = [
  "device", "compatibility", "simulator", "virtual-machine",
]

///|
/// The host a scene actually ran on, as its provider observed it, the
/// Moonlight Protocol's `Runtime`: never inferred from a picture's size, a
/// label or a User-Agent. `environment` is `device`, `compatibility`,
/// `simulator` or `virtual-machine`, an open set to trot-cli.
#derive(Eq, Debug)
pub(all) struct Runtime {
  platform : String
  device_family : String
  environment : String
  os_version : String
}

///|
/// `self` as the manual and the command line write it,
/// `<platform>/<device family>`.
pub fn Target::code(self : Target) -> String {
  "\{self.platform}/\{self.device_family}"
}

///|
/// The target `text` writes as `<platform>/<device family>`, each a name;
/// `None` when it is none.
pub fn Target::parse(text : String) -> Target? {
  guard text.split("/").to_array() is [platform, device_family] else {
    return None
  }
  let platform = platform.to_owned()
  let device_family = device_family.to_owned()
  guard is_name(platform) && is_name(device_family) else { return None }
  Some({ platform, device_family, compatibility: false, })
}

///|
/// `self` in words: `macos on mac (device, 26.2)`.
pub fn Runtime::describe(self : Runtime) -> String {
  "\{self.platform} on \{self.device_family} (\{self.environment}, \{self.os_version})"
}

///|
/// Whether `self` serves `target`, the profile's rule: the same platform and
/// device family, running on device; or, for a target that opts in to
/// compatibility, the same platform in another family's compatibility mode.
/// A simulator, a virtual machine or another host never stands in.
pub fn Runtime::satisfies(self : Runtime, target : Target) -> Bool {
  self.platform == target.platform &&
  (
    (self.environment == "device" && self.device_family == target.device_family) ||
    (self.environment == "compatibility" && target.compatibility)
  )
}

///|
pub impl ToJson for Target with fn to_json(self) {
  let object : Map[String, Json] = {
    "platform": Json::string(self.platform),
    "deviceFamily": Json::string(self.device_family),
  }
  // Left out without the opt-in, so a target reads as in profile 1.2.
  if self.compatibility {
    object["accept"] = ToJson::to_json(compatibility_accept)
  }
  Json::object(object)
}

///|
pub impl ToJson for Runtime with fn to_json(self) {
  {
    "platform": Json::string(self.platform),
    "deviceFamily": Json::string(self.device_family),
    "environment": Json::string(self.environment),
    "osVersion": Json::string(self.os_version),
  }
}

///|
/// A target from its JSON, the profile's own; what is wrong with it, in
/// `faults`. A provider's answer may carry fields of a later profile, and
/// any `accept`, which opts in to compatibility when it lists it; a ledger
/// file, `strict`, no other field, and of `accept` only trot-cli's own.
pub fn target_from(
  json : Json,
  faults : Array[String],
  strict~ : Bool = true,
) -> Target {
  guard Fields::new(json, "a target", faults) is Some(fields) else {
    return { platform: "", device_family: "", compatibility: false, }
  }
  let target = {
    platform: fields.name("platform"),
    device_family: fields.name("deviceFamily"),
    compatibility: fields.accept(strict),
  }
  if strict {
    fields.finish()
  }
  target
}

///|
/// A runtime from its JSON, the profile's own; what is wrong with it, in
/// `faults`, as `target_from` reads.
pub fn runtime_from(
  json : Json,
  faults : Array[String],
  strict~ : Bool = true,
) -> Runtime {
  guard Fields::new(json, "a runtime", faults) is Some(fields) else {
    return { platform: "", device_family: "", environment: "", os_version: "", }
  }
  let runtime = {
    platform: fields.text("platform"),
    device_family: fields.text("deviceFamily"),
    environment: fields.text("environment"),
    os_version: fields.text("osVersion"),
  }
  if strict {
    fields.finish()
  }
  runtime
}

///|
pub impl @json.FromJson for Target with fn from_json(json, path) {
  strictly(json, path, (json, faults) => target_from(json, faults))
}

///|
pub impl @json.FromJson for Runtime with fn from_json(json, path) {
  strictly(json, path, (json, faults) => runtime_from(json, faults))
}

///|
/// Whether a target's `accept` opts in to compatibility mode: it lists it.
/// Left out, `null` or not, device alone. Each is an environment of the
/// profile, `device` among them; `strict`, the list is
/// `compatibility_accept` itself.
fn Fields::accept(self : Fields, strict : Bool) -> Bool {
  self
  .optional("accept", () => {
    let accept = self.texts("accept")
    if accept.iter().any(e => !environments.contains(e)) {
      self.2.push(
        "`accept` lists an environment that is none of \{environments.map(e => "`\{e}`").join(", ")}",
      )
    } else if !accept.contains("device") {
      self.2.push(
        "`accept` leaves out `device`: a target trot-cli holds a run to always accepts its device",
      )
    } else if strict && accept != compatibility_accept {
      self.2.push(
        "`accept` is `[\"device\", \"compatibility\"]` or left out: a flow opts in to its platform's compatibility mode beside its device, and to nothing else",
      )
    }
    accept.contains("compatibility")
  })
  .unwrap_or(false)
}
