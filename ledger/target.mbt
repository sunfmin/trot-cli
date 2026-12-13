///|
/// The platform and device family a scene flow is replayed for, the
/// Moonlight Protocol's `Target`: `ios` on an `iphone`, `ipados` on an
/// `ipad`, `macos` on a `mac`. Both are open sets, lower case, as their
/// vendor names them.
#derive(Eq, Debug)
pub(all) struct Target {
  platform : String
  device_family : String
}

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
  Some({ platform, device_family, })
}

///|
/// `self` in words: `macos on mac (device, 26.2)`.
pub fn Runtime::describe(self : Runtime) -> String {
  "\{self.platform} on \{self.device_family} (\{self.environment}, \{self.os_version})"
}

///|
/// Whether `self` serves `target`, the profile's rule: the same platform and
/// device family, running on device. A simulator, a virtual machine, another
/// family's compatibility mode or another host never stands in.
pub fn Runtime::satisfies(self : Runtime, target : Target) -> Bool {
  self.platform == target.platform &&
  self.device_family == target.device_family &&
  self.environment == "device"
}

///|
pub impl ToJson for Target with fn to_json(self) {
  {
    "platform": Json::string(self.platform),
    "deviceFamily": Json::string(self.device_family),
  }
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
/// `faults`. A provider's answer may carry fields of a later profile; a
/// ledger file, `strict`, none.
pub fn target_from(
  json : Json,
  faults : Array[String],
  strict~ : Bool = true,
) -> Target {
  guard Fields::new(json, "a target", faults) is Some(fields) else {
    return { platform: "", device_family: "", }
  }
  let target = {
    platform: fields.name("platform"),
    device_family: fields.name("deviceFamily"),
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
