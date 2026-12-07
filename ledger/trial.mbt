///|
/// The file of a flow's directory that says which script passed its trial
/// run.
pub let trial_file : String = "trial.json"

///|
/// A flow's passed trial run, `qa/flows/<flow>/trial.json`: the fingerprint
/// of its script as tried. A script of another fingerprint is not replayed.
#derive(Eq, Debug)
pub(all) struct Trial {
  script : String
}

///|
/// The trial that `script`, a script's text, passed.
pub fn Trial::of(script : String) -> Trial {
  { script: "fnv1a64:\{fingerprint(script)}", }
}

///|
/// What tells `text` from another, in hexadecimal.
pub fn fingerprint(text : String) -> String {
  // FNV-1a, 64 bits: it tells an edit, it is no defence against a forger.
  let mut hash = 0xcbf29ce484222325UL
  for char in text {
    hash = (hash ^ char.to_int().to_uint64()) * 0x100000001b3UL
  }
  hash.to_string(radix=16)
}

///|
/// A flow's trial from its JSON; what is wrong with it, in `faults`.
fn trial_from(json : Json, faults : Array[String]) -> Trial {
  guard Fields::new(json, "the file", faults) is Some(fields) else {
    return { script: "", }
  }
  fields.header("trial")
  let trial = { script: fields.text("script"), }
  fields.finish()
  trial
}

///|
/// A flow's trial as its file holds it.
pub impl ToJson for Trial with fn to_json(self) {
  let object = header("trial")
  object["script"] = Json::string(self.script)
  Json::object(object)
}

///|
pub impl @json.FromJson for Trial with fn from_json(json, path) {
  strictly(json, path, trial_from)
}
