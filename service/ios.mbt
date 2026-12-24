///|
/// This process's id.
extern "c" fn own_pid() -> Int32 = "trot_pid"

///|
/// What Appium at `port` of 127.0.0.1 answers: a POST of `body`, or without one
/// `verb`, its `value`; or why not, `seconds` at most.
async fn appium(
  port : Int32,
  path : String,
  body? : Json,
  verb~ : @http.RequestMethod = Get,
  seconds~ : Int32 = 30,
) -> Result[Json, String] {
  let url = "http://127.0.0.1:\{port}\{path}"
  let answered = @async.with_timeout_opt(seconds * 1000, () => {
    let (_, answer) = match body {
      Some(body) => @http.post_json(url, body)
      None => @http.request_text(verb, url, "")
    }
    answer.json()
  }) catch {
    error if @async.is_being_cancelled() => raise error
    error => return Err("Appium did not answer `\{path}`: \{error}")
  }
  match answered {
    None => Err("Appium did not answer `\{path}` within \{seconds}s")
    Some({ "value": { "error": _, "message": String(why), .. }, .. }) =>
      Err("Appium: \{why}")
    Some({ "value": value, .. }) => Ok(value)
    Some(_) => Err("Appium answered `\{path}` with no value")
  }
}

///|
/// What the XCUITest driver answers its command `name` in `session`.
async fn mobile(
  session : @core.Session,
  name : String,
  args : Json,
) -> Result[Json, String] {
  appium(session.appium_port, "/session/\{session.id}/execute/sync", body={
    "script": Json::string("mobile: \{name}"),
    "args": [args],
  })
}

///|
/// The bundle id of the app in front in `session`: `None` when it is the home
/// screen or WebDriverAgent, or the session does not answer.
async fn front(session : @core.Session) -> String? {
  match mobile(session, "activeAppInfo", {}) {
    Ok({ "bundleId": String(app), .. }) if app != "com.apple.springboard" &&
      !app.contains("WebDriverAgentRunner") => Some(app)
    _ => None
  }
}

///|
/// WebDriverAgent of the product at `dir`: whether it is built for this
/// Xcode, and where its source is.
async fn wda(dir : String) -> (@core.Wda, String) {
  let nested = "\{dir}/node_modules/appium-xcuitest-driver/node_modules/appium-webdriveragent"
  for source in [nested, "\{dir}/node_modules/appium-webdriveragent"] {
    guard text("\{source}/package.json") is Some(manifest) &&
      @core.installed_version(manifest) is Some(version) else {
      continue
    }
    guard output("xcodebuild", ["-version"]) is Ok(xcode) else {
      return (NoXcode, source)
    }
    let path = "\{cache_home()}/\{@core.wda_dir(version, xcode)}"
    let built = if @fs.exists(path) {
      @core.Wda::Built(path)
    } else {
      NotBuilt(path)
    }
    return (built, source)
  }
  (NoSource, "")
}

///|
/// What `command` prints on stdout, or why it did not end well.
async fn output(
  command : String,
  args : Array[String],
) -> Result[String, String] {
  let ran = @process.run(
    command,
    args,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
  ) catch {
    error if @async.is_being_cancelled() => raise error
    error => return Err("`\{command}` could not be run: \{error}")
  }
  if ran.exit_code == 0 {
    Ok(ran.stdout_text())
  } else {
    let said = "\{ran.stdout_text()}\{ran.stderr_text()}"
    Err(
      "`\{command} \{args.join(" ")}` ended with \{ran.exit_code}: \{@core.tail(said, log_lines)}",
    )
  }
}

///|
/// Takes what an iOS run needs before the product starts, each noted in
/// `held` as it is taken: the product's own Appium, a simulator leased from
/// simhangar's pool with `needs` turned on, and a session on it, on the
/// WebDriverAgent built before; the run's `simhangar.log` keeps simhangar's answer to the lease.
/// The lease is this process's, or Appium's when the session
/// `outlives` it: the pool takes back a device whose holder died.
async fn open_session(
  dir : String,
  held : Ref[@core.Session],
  needs : FixedArray[String],
  outlives : Bool,
) -> Result[Unit, String] {
  let wda = match wda(dir).0 {
    Built(path) => path
    other => {
      let missing = other.missing(dir)
      return Err(missing.map(m => "\{m.finding}; \{m.fix}").unwrap_or(""))
    }
  }
  let cache = held.val.cache
  let ports = free_ports(3)
  let log = "\{cache}/appium.log"
  let group = match
    start_group(
      "Appium",
      dir,
      "exec ./node_modules/.bin/appium server --address 127.0.0.1 --port \{ports[0]} --use-drivers xcuitest",
      log,
    ) {
    Ok(group) => group
    Err(why) => return Err(why)
  }
  let holder = if outlives { group } else { own_pid() }
  held.val = { ..held.val, appium: group, appium_port: ports[0], holder, }
  let lease = ["lease", "--holder", "\{holder}"]
  for need in needs {
    lease.push("--needs")
    lease.push(need)
  }
  let udid = match output("simhangar", lease) {
    Ok(leased) => {
      @fs.write_text(
        "\{cache}/simhangar.log",
        line("simhangar lease: \{leased}"),
      )
      match (@json.parse(leased) catch { _ => Json::null() }) {
        { "udid": String(udid), .. } => udid
        _ => return Err("`simhangar lease` answered no udid")
      }
    }
    Err(why) => return Err(why)
  }
  held.val = { ..held.val, udid, }
  let tail = () => {
    "; the tail of its log, \{log}:\n\{@core.tail(log_text(log), log_lines)}"
  }
  match wait_up(group, 60, () => answers(ports[0])) {
    Up => ()
    Exited => return Err("Appium ended before it answered\{tail()}")
    TimedOut => return Err("Appium did not answer within 60s\{tail()}")
  }
  // A clone: the build's bytes are shared until one is written.
  let own_wda = "\{cache}/wda"
  if output("cp", ["-Rc", wda, own_wda]) is Err(why) {
    return Err(why)
  }
  let window = output("pgrep", [
    "-f", "/(DeviceHub|Simulator)[.]app/Contents/MacOS/",
  ])
  let headless = window is Err(_)
  let body = @core.new_session(udid, ports[1], ports[2], own_wda, headless)
  match appium(ports[0], "/session", body~, seconds=240) {
    Ok({ "sessionId": String(id), .. }) => {
      held.val = { ..held.val, id, }
      Ok(())
    }
    Ok(_) => Err("Appium answered no session\{tail()}")
    Err(why) => Err("\{why}\{tail()}")
  }
}

///|
/// Gives back all `held` has: the product and the Appium session stopped, the
/// simulator released while the lease is still its holder's (another's since,
/// it is not ours to reset) and simhangar's answer added to the run's
/// `simhangar.log`, Appium stopped, its WebDriverAgent removed.
async fn give_back(held : @core.Session) -> Unit {
  if held.product > 0 {
    stop(held.product)
  }
  if held.id != "" {
    let path = "/session/\{held.id}"
    ignore(appium(held.appium_port, path, verb=Delete, seconds=10))
  }
  if held.udid != "" && leased(held) {
    let said = match output("simhangar", ["release", held.udid]) {
      Ok(released) => released
      Err(why) => why
    }
    let log = "\{held.cache}/simhangar.log"
    let leased = @fs.read_text(log) catch { _ => "" }
    @fs.write_text(
      log,
      "\{leased}\{line("simhangar release \{held.udid}: \{said}")}",
    )
  }
  if held.appium > 0 {
    stop(held.appium)
  }
  // Xcode may still write its diagnostics there for a moment; what is left
  // after that is a clone in the cache, no reason to fail what ran.
  for _ in 0..<10 {
    try
      @fs.remove("\{held.cache}/wda", recursive=true, allow_missing=true)
    catch {
      _ => @async.sleep(500)
    } noraise {
      _ => break
    }
  }
}

///|
/// `text` ending in one line break.
fn line(text : String) -> String {
  if text.has_suffix("\n") {
    text
  } else {
    "\{text}\n"
  }
}

///|
/// Whether the pool says the simulator of `held` is leased to its holder.
async fn leased(held : @core.Session) -> Bool {
  guard output("simhangar", ["status"]) is Ok(status) else { return false }
  match (@json.parse(status) catch { _ => Json::null() }) {
    { "devices": Array(devices), .. } =>
      devices
      .iter()
      .any(device => {
        device is { "udid": String(udid), "holder": Number(by, ..), .. } &&
        udid == held.udid &&
        by.to_int() == held.holder
      })
    _ => false
  }
}

///|
/// Where the session of the product at `dir` is written while it runs: one
/// per repository, so each worktree has its own.
async fn session_file(dir : String) -> String {
  let key = @ledger.fingerprint(@fs.realpath(dir))
  "\{cache_home()}/sessions/\{key}.json"
}

///|
/// The session written at `file`, if any.
async fn written(file : String) -> @core.Session? {
  text(file).bind(text => {
    Some(@json.from_json(@json.parse(text))) catch {
      _ => None
    }
  })
}

///|
/// Gives back the session written at `file`, if any, and answers it.
async fn end_session(file : String) -> @core.Session? {
  let session = written(file)
  if session is Some(session) {
    @async.protect_from_cancel(() => give_back(session))
    @fs.remove(file, allow_missing=true)
  }
  session
}

///|
/// Answers `ios` on the product at `dir`, whose flows are `ledger`'s.
async fn ios(
  dir : String,
  ledger : @ledger.Ledger,
  verb : @core.IosVerb,
) -> @core.Answer {
  match verb {
    Start(up_timeout~) => start_session(dir, ledger.needs(), up_timeout.get())
    Stop => Session(session=end_session(session_file(dir)))
    Look(quality~) => look(dir, quality)
    BuildWda => build_wda(dir)
  }
}

///|
/// Answers `ios session start`: the session that runs, or a new one, its
/// simulator with `needs` turned on, in place of one that ended, everything
/// given back when it does not start.
async fn start_session(
  dir : String,
  needs : FixedArray[String],
  up_timeout : Int32,
) -> @core.Answer {
  let file = session_file(dir)
  if written(file) is Some(session) && front(session) is Some(_) {
    return Session(session=Some(session))
  }
  ignore(end_session(file))
  let held = Ref(nothing_held(cache_dir("sessions/run")))
  let mut started = false
  defer (if !started { @async.protect_from_cancel(() => give_back(held.val)) })
  match start(dir, Appium, up_timeout, held, needs~, outlives=true) {
    Ok(_) => {
      @fs.write_text(file, ToJson::to_json(held.val).stringify())
      started = true
      Session(session=Some(held.val))
    }
    Err(why) => @core.ios_failed(why)
  }
}

///|
/// Answers `ios screen`: the elements on the screen of the product's session
/// and a picture of it with each boxed, of `quality`.
async fn look(dir : String, quality : @core.Quality) -> @core.Answer {
  guard written(session_file(dir)) is Some(session) else {
    return @core.no_session(dir)
  }
  let app = match mobile(session, "activeAppInfo", {}) {
    Ok({ "bundleId": String(app), .. }) => app
    _ => return @core.no_session(dir)
  }
  let source = match mobile(session, "source", { "format": "json" }) {
    // The driver answers the tree as JSON, or as its text.
    Ok(String(text)) => @json.parse(text) catch { _ => Json::null() }
    Ok(source) => source
    Err(why) => return @core.ios_failed(why)
  }
  let path = "/session/\{session.id}/screenshot"
  let shot = match appium(session.appium_port, path) {
    Ok(String(shot)) => shot
    Ok(_) => return @core.ios_failed("Appium answered no screenshot")
    Err(why) => return @core.ios_failed(why)
  }
  let elements = @core.elements(source)
  let base = "\{session.cache}/screen-\{@async.now()}"
  @fs.write_binary("\{base}.png", @base64.decode(shot))
  defer @fs.remove("\{base}.png", allow_missing=true)
  let script = "\{session.cache}/boxes.js"
  @fs.write_text(script, @core.boxes_script)
  let picture = "\{base}.jpg"
  match
    output("osascript", [
      "-l",
      "JavaScript",
      script,
      "\{base}.png",
      picture,
      quality.height().to_string(),
      @core.screen_width(source).to_string(),
      ToJson::to_json(elements).stringify(),
    ]) {
    Ok(_) => Screen(screen={ app, picture, elements, })
    Err(why) => @core.ios_failed(why)
  }
}

///|
/// Answers `ios wda`: builds WebDriverAgent where every session of this
/// driver and Xcode takes it from, unless it is there. It is built beside its
/// place and renamed to it, so no session takes half a build.
async fn build_wda(dir : String) -> @core.Answer {
  let (wda, source) = wda(dir)
  let path = match wda {
    Built(path) => return Wda(path~, built=false)
    NotBuilt(path) => path
    NoSource | NoXcode => {
      let missing = wda.missing(dir)
      return @core.ios_failed(missing.map(m => m.finding).unwrap_or(""))
    }
  }
  let building = "\{path}.building-\{own_pid()}"
  defer @async.protect_from_cancel(() => {
    @fs.remove(building, recursive=true, allow_missing=true) catch {
      _ => ()
    }
  })
  let built = output("xcodebuild", [
    "build-for-testing",
    "-quiet",
    "-project",
    "\{source}/WebDriverAgent.xcodeproj",
    "-scheme",
    "WebDriverAgentRunner",
    "-destination",
    "generic/platform=iOS Simulator",
    "-derivedDataPath",
    building,
    "CODE_SIGNING_ALLOWED=NO",
    "ARCHS=arm64",
    "GCC_TREAT_WARNINGS_AS_ERRORS=0",
    "COMPILER_INDEX_STORE_ENABLE=NO",
  ])
  if built is Err(why) {
    return @core.ios_failed(why)
  }
  // Two that built it at once: the first one's stays.
  if !@fs.exists(path) {
    @fs.rename(building, path)
  }
  Wda(path~, built=true)
}
