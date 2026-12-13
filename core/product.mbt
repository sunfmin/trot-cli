///|
/// The script that starts the product, from the repository's root.
pub let up_script : String = "qa/up.sh"

///|
/// The line of `qa/up.sh` by which the product says the script may run several
/// times at once, each on a port of its own, sharing no state a flow changes.
pub let several_line : String = "# trot-cli: several at once"

///|
/// Whether `up`, the text of `qa/up.sh`, says it may run several times at once.
pub fn says_several(up : String) -> Bool {
  up.split("\n").any(line => line.trim() == several_line)
}

///|
/// How many web runs of a product that says so are up at once, at most: ADR
/// 0007 holds the measurement it was chosen by.
pub let runs_at_once : Int32 = 6

///|
/// The major version of Appium trot-cli runs.
pub let appium_major : String = "3"

///|
/// The version `npm install` is told of a package: the latest driver runs on
/// the latest Appium only, so both are held to Appium 3's; the profile's
/// package is on no registry, its source pinned at a commit.
fn installable(name : String) -> String {
  match name {
    "appium" => "appium@\{appium_major}"
    "appium-xcuitest-driver" => "appium-xcuitest-driver@12"
    "moonlight-protocol" => "github:sunfmin/moonlight-protocol#<commit>"
    _ => name
  }
}

///|
/// What the service found at `qa/up.sh`.
#derive(Eq, Debug)
pub(all) enum Up {
  Missing
  NotExecutable
  Ready
}

///|
/// The npm packages the ledger's flows need, each once: those of each of
/// their engines.
pub fn needed(ledger : @ledger.Ledger) -> Array[String] {
  let needed = []
  for engine in ledger.engines() {
    for name in engine.packages() {
      if !needed.contains(name) {
        needed.push(name)
      }
    }
  }
  needed
}

///|
/// Whether `version` is one exact version, `1.2.3` or `1.2.3-beta.1`, not a
/// range.
fn is_exact(version : String) -> Bool {
  let (core, _) = match version.find("-") {
    Some(at) =>
      (version.clamped_view(end=at), version.clamped_view(start=at + 1))
    None => (version[:], ""[:])
  }
  let parts = core.split(".").to_array()
  parts.length() == 3 &&
  parts
  .iter()
  .all(part => {
    part.length() > 0 && part.iter().all(char => char >= '0' && char <= '9')
  })
}

///|
/// The commit a package's source `version` is pinned at: a git or tarball
/// source whose last part, after its `#` or `/`, is a whole commit id, as
/// `github:<owner>/<repo>#<commit>` or a codeload tarball of the commit.
/// `None` for a version, a branch or a short id.
fn pinned_commit(version : String) -> String? {
  let at = match (version.rev_find("#"), version.rev_find("/")) {
    (Some(hash), _) => hash
    (None, Some(slash)) => slash
    (None, None) => return None
  }
  let commit = version.clamped_view(start=at + 1)
  guard commit.length() == 40 &&
    commit
    .iter()
    .all(char => (char >= '0' && char <= '9') || (char >= 'a' && char <= 'f')) else {
    return None
  }
  Some(commit.to_owned())
}

///|
/// The version `package.json` names for `name`, in `dependencies` or
/// `devDependencies`.
fn pinned(package_json : Map[String, Json], name : String) -> String? {
  for key in ["dependencies", "devDependencies"] {
    if package_json.get(key) is Some(Object(deps)) &&
      deps.get(name) is Some(String(version)) {
      return Some(version)
    }
  }
  None
}

///|
/// The `version` of an installed package's own package.json.
pub fn installed_version(text : String) -> String? {
  try @json.parse(text) catch {
    _ => None
  } noraise {
    Object(object) =>
      match object.get("version") {
        Some(String(version)) => Some(version)
        _ => None
      }
    _ => None
  }
}

///|
/// What `doctor` finds of the flows of `ledger` bound to a target when the
/// product's installed profile, `profile`, cannot hold their runs: one
/// before the profile each one's session asks for (`target_profile`). None
/// when no flow is bound, or it holds them all.
fn unbound(
  dir : String,
  ledger : @ledger.Ledger,
  profile : String?,
) -> Finding? {
  let version = profile.bind(installed_version).unwrap_or("unknown")
  let mut needed = binding_profile
  let bound = ledger.entries
    .iter()
    .filter_map(entry => {
      guard entry.flow.target is Some(target) else { None }
      let wanted = target_profile(target)
      guard !at_least(version, wanted) else { None }
      if at_least(wanted, needed) {
        needed = wanted
      }
      Some("`\{entry.flow.name}` (`\{target.code()}`)")
    })
    .to_array()
  if bound.is_empty() {
    return None
  }
  Some({
    finding: "`\{dir}/node_modules/moonlight-protocol` is of the profile `\{version}`, and \{bound.join(", ")} are bound to a target, which a profile before \{needed} cannot hold a run to",
    fix: "pin a commit of the protocol of the profile \{needed} or later: `npm install --save-dev --save-exact \{installable("moonlight-protocol")}` in `\{dir}`",
  })
}

///|
/// What `doctor` finds in the product's repository at `dir`: what keeps its
/// ledger from reading, `qa/up.sh` missing or not executable, and each npm
/// package a flow's engine needs not pinned exactly in its package.json
/// (`package_json`, its text, `None` when there is none) or not installed
/// at that version (`installed`, each package's own package.json in
/// node_modules by the package's name, its text `None` when it is not
/// there); and for an iOS flow (`ios` then says what there is), agent-xcode,
/// whose simulators it runs on, and WebDriverAgent built. For a scene flow
/// bound to a target, the installed `moonlight-protocol`'s profile,
/// `profile` its text (`None` when there is none), must bind a session to a
/// host.
pub fn doctor(
  dir : String,
  ledger : @ledger.Ledger,
  up : Up,
  package_json : String?,
  installed : FixedArray[@ledger.File],
  ios : (Bool, Wda)?,
  profile? : String,
) -> Answer {
  let findings = []
  for problem in ledger.problems {
    findings.push({
      finding: "\{@help.Table::code(problem.rule)}: \{problem.message}",
      fix: problem.fix,
    })
  }
  match up {
    Ready => ()
    Missing =>
      findings.push({
        finding: "`\{dir}/\{up_script}` is missing: nothing starts the product",
        fix: "write `\{up_script}`: it starts the product on 127.0.0.1 at the port given as its first argument, and runs until it is stopped; for an iOS flow (`\{binary} ios --help`) it launches the app too",
      })
    NotExecutable =>
      findings.push({
        finding: "`\{dir}/\{up_script}` is not executable",
        fix: "`chmod +x \{dir}/\{up_script}`, and commit it so",
      })
  }
  if ios is Some((leases, wda)) {
    if !leases {
      findings.push({
        finding: "`agent-xcode` does not run, and an iOS flow runs on a simulator of its pool",
        fix: "`brew install sunfmin/tap/agent-xcode`",
      })
    }
    findings.push_iter(wda.missing(dir).iter())
  }
  if unbound(dir, ledger, profile) is Some(finding) {
    findings.push(finding)
  }
  let needed = needed(ledger)
  if needed.is_empty() {
    return Doctor(findings=FixedArray::from_array(findings))
  }
  let manifest = match package_json {
    None => None
    Some(text) =>
      try @json.parse(text) catch {
        _ => None
      } noraise {
        Object(object) => Some(object)
        _ => None
      }
  }
  guard manifest is Some(manifest) else {
    let what = if package_json is None { "missing" } else { "not JSON" }
    findings.push({
      finding: "`\{dir}/package.json` is \{what}, and the ledger's flows need \{needed.join(", ")}",
      fix: "pin each in the product's package.json: `npm install --save-dev --save-exact \{needed.map(installable).join(" ")}`",
    })
    return Doctor(findings=FixedArray::from_array(findings))
  }
  for name in needed {
    guard pinned(manifest, name) is Some(version) else {
      findings.push({
        finding: "`\{name}` is not in `\{dir}/package.json`, and a flow needs it",
        fix: "`npm install --save-dev --save-exact \{installable(name)}` in `\{dir}`",
      })
      continue
    }
    let commit = pinned_commit(version)
    if !is_exact(version) && commit is None {
      findings.push({
        finding: "`\{name}` is pinned as `\{version}` in `\{dir}/package.json`, a range, not one version",
        fix: "pin it exactly: `npm install --save-dev --save-exact \{name}@<version>`, or its source at a whole commit id, in `\{dir}`",
      })
      continue
    }
    if name == "appium" && !version.has_prefix("\{appium_major}.") {
      findings.push({
        finding: "`appium` is pinned at `\{version}`, and trot-cli runs Appium \{appium_major}",
        fix: "`npm install --save-dev --save-exact appium@\{appium_major}` in `\{dir}`",
      })
      continue
    }
    let have = match installed.iter().find_first(file => file.path == name) {
      Some({ text: Some(text), .. }) => installed_version(text)
      _ => None
    }
    match have {
      // A source at a commit: npm's lock holds it to that commit.
      Some(_) if commit is Some(_) => ()
      Some(have) if have == version => ()
      Some(have) =>
        findings.push({
          finding: "`\{name}` \{have} is installed in `\{dir}/node_modules`, and package.json pins \{version}",
          fix: "`npm ci` in `\{dir}`",
        })
      None =>
        findings.push({
          finding: "`\{name}` is not installed in `\{dir}/node_modules`",
          fix: "`npm ci` in `\{dir}`",
        })
    }
  }
  Doctor(findings=FixedArray::from_array(findings))
}
