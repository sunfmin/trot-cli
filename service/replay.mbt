///|
/// Runs the shell's `command` in `dir`, in a process group of its own, its
/// output to `log`: the group's id, or a negative errno.
#borrow(dir, command, log)
extern "c" fn spawn_group(dir : Bytes, command : Bytes, log : Bytes) -> Int32 = "trot_spawn_group"

///|
/// Sends `signal` to every process of the group; 0 checks it has one.
/// Answers 0, or the errno.
extern "c" fn kill_group(group : Int32, signal : Int32) -> Int32 = "trot_kill_group"

///|
/// Reaps the group's leader if it has ended: 1 when it has, 0 while it runs.
extern "c" fn reap(pid : Int32) -> Int32 = "trot_reap"

///|
let sigterm : Int32 = 15

///|
let sigkill : Int32 = 9

///|
/// `text` as C reads a string: UTF-8, NUL-terminated.
fn c_string(text : String) -> Bytes {
  let bytes = @utf8.encode(text)
  Bytes::makei(bytes.length() + 1, i => {
    if i < bytes.length() {
      bytes[i]
    } else {
      0
    }
  })
}

///|
/// Runs `command`, which must `exec` what it starts, as `spawn_group` does,
/// for `session_hours` at most: one its trot-cli never stopped (an exploring
/// session forgotten, a kill) ends by itself. Answers the group, or why
/// `what` could not start.
fn start_group(
  what : String,
  dir : String,
  command : String,
  log : String,
) -> Result[Int32, String] {
  let group = spawn_group(
    c_string(dir),
    c_string("(sleep \{@core.session_hours * 3600}; kill -TERM 0) & \{command}"),
    c_string(log),
  )
  if group > 0 {
    Ok(group)
  } else if group == 0 {
    Err(
      "\{what} could not start: trot-cli starts it in a process group of its own, which it has only on macOS and Linux",
    )
  } else {
    Err("\{what} could not start: errno \{-group}")
  }
}

///|
/// Stops the group: SIGTERM, then SIGKILL to what is left after a grace of
/// five seconds, until no process of it is left (two seconds more at most).
async fn stop(group : Int32) -> Unit {
  for signal in [sigterm, sigkill] {
    ignore(kill_group(group, signal))
    for _ in 0..<50 {
      ignore(reap(group))
      if kill_group(group, 0) != 0 {
        return
      }
      @async.sleep(100)
    }
  }
}

///|
/// Every port `free_ports` gave: whoever got one listens on it only later, and
/// until then the system would pick it again.
let given_ports : Set[Int32] = Set([])

///|
/// `count` ports of 127.0.0.1 nothing listens on, the system's pick, each
/// given once by this process.
async fn free_ports(count : Int32) -> Array[Int32] {
  let servers : Array[@socket.TcpServer] = []
  defer servers.each(server => server.close())
  let ports = []
  while ports.length() < count {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    // Open until all are picked, so none is picked twice here.
    servers.push(server)
    let port = server.local_addr().port.to_int()
    if given_ports.insert_and_check(port) {
      ports.push(port)
    }
  }
  ports
}

///|
/// Whether the product at `port` answers HTTP: a request to `/` gets any
/// answer within a second.
async fn answers(port : Int32) -> Bool {
  try (
    @async.with_timeout_opt(1000, () => {
      let tcp = @socket.Tcp::connect(@socket.Addr::parse("127.0.0.1:\{port}"))
      defer tcp.close()
      tcp.write(b"GET / HTTP/1.0\r\nHost: 127.0.0.1\r\n\r\n")
      tcp.read() is Some(_)
    })
    is Some(true)
  ) catch {
    _ => false
  }
}

///|
/// How waiting for the product ended.
priv enum Waited {
  Up
  Exited
  TimedOut
}

///|
/// Waits until `ready`, the leader of `group` ends, or `seconds` pass.
async fn wait_up(
  group : Int32,
  seconds : Int32,
  ready : async () -> Bool,
) -> Waited {
  let deadline = @async.now() + seconds.to_int64() * 1000
  while @async.now() < deadline {
    if reap(group) == 1 {
      return Exited
    }
    if ready() {
      return Up
    }
    @async.sleep(200)
  }
  TimedOut
}

///|
/// The text of `path`, or empty.
async fn log_text(path : String) -> String {
  text(path).unwrap_or("")
}

///|
/// How many lines of a log a replay answers.
let log_lines : Int32 = 30

///|
/// A session that holds nothing yet, its files under `cache`.
fn nothing_held(cache : String) -> @core.Session {
  {
    id: "",
    udid: "",
    holder: 0,
    appium: 0,
    appium_port: 0,
    product: 0,
    product_port: 0,
    cache,
  }
}

///|
/// Starts the product at `dir` with `qa/up.sh` and waits until it is up,
/// `up_timeout` seconds at most; for an iOS flow on a simulator it leases
/// with `needs` turned on, with the app in front; for a scene flow, with a
/// provider session opened on it, bound to `target` when the flow names one, noted in `scene`, and
/// `qa/up.sh` told that target. What it
/// does for each engine is its `match` here.
/// Whatever it takes is noted in `held` and `scene` at once, for the caller
/// to give back, also when this ends early. Answers why it is not up.
async fn start(
  dir : String,
  engine : @ledger.Engine,
  up_timeout : Int32,
  held : Ref[@core.Session],
  scene~ : Ref[@core.SceneSession?] = Ref(None),
  target~ : @ledger.Target? = None,
  needs~ : FixedArray[String],
  outlives~ : Bool = false,
) -> Result[Unit, String] {
  match up(dir) {
    Ready => ()
    Missing =>
      return Err(
        "`\{@core.up_script}` is missing: `trot-cli doctor` says what to write",
      )
    NotExecutable => return Err("`\{@core.up_script}` is not executable")
  }
  let leases = engine.leases()
  if leases && open_session(dir, held, needs, outlives) is Err(why) {
    return Err(why)
  }
  let port = free_ports(1)[0]
  // What the product is started for: the simulator it runs on, or the
  // target whose host its provider must serve.
  let on = match target {
    _ if leases => " ios \{held.val.udid}"
    Some(target) => " scene \{target.code()}"
    None => ""
  }
  let command = "\{@core.up_script} \{port}\{on}"
  let log = "\{held.val.cache}/up.log"
  let group = match
    start_group("`\{@core.up_script}`", dir, "exec ./\{command}", log) {
    Ok(group) => group
    Err(why) => return Err(why)
  }
  held.val = { ..held.val, product: group, product_port: port, }
  let up = wait_up(group, up_timeout, () => {
    answers(port) && (!leases || front(held.val) is Some(_))
  })
  let why = match up {
    Up =>
      match engine {
        Playwright | Appium => return Ok(())
        Scene =>
          match open_scene(port, target) {
            Ok(opened) => {
              scene.val = Some(opened)
              return Ok(())
            }
            Err(why) => why
          }
      }
    Exited => "`\{command}` ended before 127.0.0.1:\{port} answered"
    TimedOut if leases && answers(port) =>
      "no app came to the front of the simulator within \{up_timeout}s of `\{command}`"
    TimedOut =>
      "127.0.0.1:\{port} did not answer within \{up_timeout}s of `\{command}`"
  }
  Err(
    "\{why}; the tail of its log, \{log}:\n\{@core.tail(log_text(log), log_lines)}",
  )
}

///|
/// Runs the script of `entry`, one flow, with the product's own Playwright
/// against a product `start` starts for it alone, and gives back all it took
/// after, whatever happens; its logs, config and report go under `cache`. A
/// trial's run gives `inverting`, as the config takes it.
async fn run(
  dir : String,
  entry : @ledger.Entry,
  up_timeout : Int32,
  cache : String,
  inverting? : Int32,
) -> @core.Run {
  // Playwright runs in the product: a relative path would be read from there.
  let dir = @fs.realpath(dir)
  let playwright = "\{dir}/node_modules/.bin/playwright"
  if !(@fs.exists(playwright) catch { _ => false }) {
    return Ran(
      report=None,
      output="`node_modules/.bin/playwright` is not in the product: `trot-cli doctor` says what to install",
      up_ms=None,
      runtime=None,
    )
  }
  let held = Ref(nothing_held(cache))
  let scene = Ref(None)
  defer @async.protect_from_cancel(() => {
    // The provider session while its provider runs, then the provider.
    if scene.val is Some(opened) {
      close_scene(opened)
    }
    give_back(held.val)
  })
  let starting = @async.now()
  let { engine, target, needs, .. } = entry.flow
  match start(dir, engine, up_timeout, held, scene~, target~, needs~) {
    Ok(_) => {
      // Where the guard of a bound run says how the host changed under it.
      let moved = "\{cache}/host-changed.txt"
      let ran = playwright_run(
        dir,
        @core.script_of(entry),
        held.val,
        playwright,
        inverting,
        @async.now() - starting,
        driver=match engine {
          Playwright => None
          Appium => Some(held.val.attach())
          Scene => scene.val.map(opened => opened.attach())
        },
        bound?=scene.val.bind(opened => opened.bound(moved)),
        runtime=scene.val.bind(opened => opened.runtime),
      )
      match text(moved) {
        Some(why) =>
          NotUp(
            log=@core.provider_refused(
              scene.val.map(opened => opened.port).unwrap_or(0),
              why,
              target?,
            ),
          )
        None => ran
      }
    }
    Err(log) => NotUp(log~)
  }
}

///|
/// One run of a flow's script: where its files go, as `cache_dir` takes it,
/// and for a trial's the assertion it inverts.
priv struct Wanted {
  entry : @ledger.Entry
  cache : String
  inverting : Int32?
}

///|
/// Each of `wanted` run, on a product of its own, answered in their order. Where
/// the product says its up script may run several times at once, the web ones
/// go beside each other, `runs_at_once` at most, of an engine that may
/// (`Engine::beside`); the others one after another, after them.
async fn run_each(
  dir : String,
  wanted : Array[Wanted],
  up_timeout : Int32,
) -> Array[@core.Run] {
  let up = text("\{dir}/\{@core.up_script}").unwrap_or("")
  let several = @core.says_several(up)
  let runs : Array[@core.Run?] = Array::make(wanted.length(), None)
  let beside : Array[async () -> Unit] = []
  let alone : Array[async () -> Unit] = []
  for i, one in wanted {
    let { entry, cache, inverting, } = one
    let group = if several && entry.flow.engine.beside() {
      beside
    } else {
      alone
    }
    group.push(() => {
      runs[i] = Some(run(dir, entry, up_timeout, cache_dir(cache), inverting?))
    })
  }
  ignore(@async.all(beside, max_concurrency=@core.runs_at_once))
  ignore(@async.all(alone, max_concurrency=1))
  runs.filter_map(run => run)
}

///|
/// Runs `script` with the product's `playwright` against the product `held`
/// runs, which took `up_ms` to come up, with trot-cli's own config, its
/// report and output in its cache; each test handed `driver` attached so,
/// when given.
async fn playwright_run(
  dir : String,
  script : String,
  held : @core.Session,
  playwright : String,
  inverting : Int32?,
  up_ms : Int64,
  driver~ : Json?,
  bound? : Json,
  runtime~ : @ledger.Runtime?,
) -> @core.Run {
  let cache = held.cache
  let report = "\{cache}/report.json"
  let config = "\{cache}/playwright.config.mjs"
  @fs.write_text(
    config,
    @core.playwright_config(
      dir,
      script,
      held.product_port,
      report~,
      results="\{cache}/results",
      inverting~,
      driver~,
      bound?,
    ),
  )
  let output = "\{cache}/playwright.log"
  ignore(
    @process.run(
      playwright,
      ["test", "--config", config],
      cwd=dir,
      stdin=Empty,
      stdout=ToFile(output),
      stderr=DuplicateStdout,
      accepted_exit_code=_ => true,
    ),
  )
  Ran(
    report=text(report),
    output=@core.tail(log_text(output), log_lines),
    up_ms=Some(up_ms),
    runtime~,
  )
}

///|
/// What `git` answers `args` in `dir`: its exit code and stdout.
async fn git(dir : String, args : Array[String]) -> (Int32, String) {
  let ran = @process.run(
    "git",
    ["-C", dir, ..args],
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text())
}

///|
/// Where everything trot-cli keeps outside the repository goes.
fn cache_home() -> String {
  "\{@env.get_env_var("HOME").unwrap_or("/tmp")}/.cache/trot-cli"
}

///|
/// Where a run's artifacts go: a new directory of `~/.cache/trot-cli/`, its
/// path opening with `what`.
/// Each run claims a directory no other has: two runs that start in the
/// same millisecond (tests, workers) get `-1`, `-2`, … after it.
async fn cache_dir(what : String) -> String {
  let base = "\{cache_home()}/\{what}-\{@async.now()}"
  if base.rev_find("/") is Some(at) {
    @fs.mkdir(base.clamped_view(end=at), recursive=true, allow_existing=true)
  }
  for n in 0..<1000 {
    let dir = if n == 0 { base } else { "\{base}-\{n}" }
    // Without `allow_existing`, a directory another run made is refused.
    if (try @fs.mkdir(dir) catch {
        _ => false
      } noraise {
        _ => true
      }) {
      return dir
    }
  }
  @fs.mkdir(base, allow_existing=true)
  base
}

///|
/// Answers `replay`: refuses a ledger that breaks a rule and a tree that is
/// not one commit, runs each flow on a product of its own, hands lightbox each step's picture when
/// `lightbox` says so, and records each flow's verdict in its directory,
/// also when lightbox did not take the pictures.
async fn replay(
  request : @core.Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
  up_timeout : Int32,
  lightbox : Bool,
) -> @core.Answer {
  let dir = request.dir()
  let entries = match @core.plan(request, tree, ledger, scripts) {
    Ok(entries) => entries
    Err(refused) => return refused
  }
  let commit = match head(dir) {
    Ok(commit) => commit
    Err(refused) => return refused
  }
  // Each flow on a product of its own, started anew: what its trial gave it,
  // so one flow's changes to the product reach no other.
  let wanted = entries.map(entry => {
    let cache = "replays/\{commit.clamped_view(end=12)}-\{entry.flow.name}"
    Wanted::{ entry, cache, inverting: None, }
  })
  let reports = []
  for i, run in run_each(dir, wanted, up_timeout) {
    reports.push((entries[i], run.report()))
  }
  let mut handed = None
  let mut refused = None
  if lightbox {
    let (pictures, missing) = @core.pictures(reports)
    if pictures.is_empty() {
      handed = Some(@core.handed(pictures, missing, None))
    } else {
      match hand(dir, pictures, ["add", "--submitter", "trot-cli replay"]) {
        Ok(added) => handed = Some(@core.handed(pictures, missing, Some(added)))
        Err(answer) => refused = Some(answer)
      }
    }
  }
  let answer = write(dir, @core.replayed(commit, reports, today(), handed?))
  refused.unwrap_or(answer)
}

///|
/// Writes `pictures` and their manifest in the product at `dir`, where
/// lightbox reads them, runs `lightbox` with `args` on them, and removes them:
/// lightbox alone keeps them. Answers what lightbox answered, or its refusal.
async fn hand(
  dir : String,
  pictures : Array[@core.Picture],
  args : Array[String],
) -> Result[Json, @core.Answer] {
  let dir = "\{@fs.realpath(dir)}/\{@core.pictures_dir}"
  @fs.remove(dir, recursive=true, allow_missing=true)
  defer @fs.remove(dir, recursive=true, allow_missing=true)
  @fs.mkdir(dir, recursive=true, allow_existing=true)
  // Ignored by git, so what an interrupted run leaves refuses no replay.
  @fs.write_text("\{dir}/.gitignore", "*\n")
  for picture in pictures {
    let path = "\{dir}/\{picture.path}"
    if path.rev_find("/") is Some(at) {
      @fs.mkdir(path.clamped_view(end=at), recursive=true, allow_existing=true)
    }
    @fs.write_binary(path, @base64.decode(picture.body))
  }
  @fs.write_text(
    "\{dir}/lightbox.json",
    @ledger.file_text(@core.manifest(pictures)),
  )
  let ran = @process.run(
    "lightbox",
    [..args, dir],
    stdin=Empty,
    stdout=Collect,
    accepted_exit_code=_ => true,
  ) catch {
    error if @async.is_being_cancelled() => raise error
    error =>
      return Err(
        @core.lightbox_refusal(
          "it could not be run: \{error}",
          "install it: `brew install sunfmin/tap/lightbox`",
        ),
      )
  }
  @core.lightbox_answer(ran.exit_code, ran.stdout_text())
}

///|
/// Answers `explore review`: runs the flow's script as it is, tried or not,
/// hands what it pictured to the owner with `lightbox review`, and waits for
/// what they say, `timeout` at most.
async fn review(
  request : @core.Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
  timeout : String,
  up_timeout : Int32,
) -> @core.Answer {
  let dir = request.dir()
  let entry = match @core.plan(request, tree, ledger, scripts) {
    Ok(entries) => entries[0]
    Err(refused) => return refused
  }
  let cache = cache_dir("reviews/\{entry.flow.name}")
  let run = run(dir, entry, up_timeout, cache)
  let (pictures, _) = @core.pictures([(entry, run.report())])
  if pictures.is_empty() {
    return @core.nothing_pictured(entry, run)
  }
  let args = ["review", "--submitter", "trot-cli explore", "--timeout", timeout]
  match hand(dir, pictures, args) {
    Ok(review) => Reviewed(review=review.stringify())
    Err(refused) => refused
  }
}

///|
/// The commit the repository at `dir` is at, or the refusal of a tree that
/// is not one commit: no commit, or changes not committed but a replay
/// record.
async fn head(dir : String) -> Result[String, @core.Answer] {
  let (code, head) = git(dir, ["rev-parse", "--verify", "HEAD"])
  if code != 0 {
    return Err(
      @core.not_committed(dir, "is not a git repository with a commit"),
    )
  }
  let (_, status) = git(dir, [
    "status", "--porcelain", "-z", "--untracked-files=all",
  ])
  let dirty = @core.dirty(status)
  if dirty.length() > 0 {
    let paths = dirty.map(path => "`\{path}`").join(", ")
    return Err(@core.not_committed(dir, "has changes not committed: \{paths}"))
  }
  Ok(head.trim().to_owned())
}

///|
/// Answers `fix done`: refuses as `replay` does, and a defect with no red
/// recorded on a commit before this one; replays its flow, and records the
/// defect fixed when the replay sees it green.
async fn fix(
  request : @core.Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
  up_timeout : Int32,
) -> @core.Answer {
  let dir = request.dir()
  let (entry, finding) = match @core.fixing(request, tree, ledger, scripts) {
    Ok(target) => target
    Err(answer) => return answer
  }
  let commit = match head(dir) {
    Ok(commit) => commit
    Err(refused) => return refused
  }
  let red = entry.red(finding.id)
  let earlier = match red {
    Some(red) if red != commit =>
      git(dir, ["merge-base", "--is-ancestor", red, commit]).0 == 0
    _ => false
  }
  if @core.unproven(entry.flow.name, finding, red, commit, earlier)
    is Some(refused) {
    return refused
  }
  let run = run(
    dir,
    entry,
    up_timeout,
    cache_dir("fixes/\{entry.flow.name}-\{commit.clamped_view(end=12)}"),
  )
  write(dir, @core.fix_done(entry, finding, commit, run, today()))
}

///|
/// Answers `explore done`: refuses as `replay` does but for what is not
/// committed or not tried, runs the flow's script plain, then once per
/// assertion to invert, the product started anew for each run, and records
/// the trial when it passed.
async fn trial(
  request : @core.Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
  cutoff : (@core.Cause, String)?,
  up_timeout : Int32,
) -> @core.Answer {
  let dir = request.dir()
  let entry = match @core.plan(request, tree, ledger, scripts) {
    Ok(entries) => entries[0]
    Err(refused) => return refused
  }
  let decision = match @core.cutoff_decision(entry, cutoff) {
    Ok(decision) => decision
    Err(refused) => return refused
  }
  let script = @core.script_of(entry)
  let nth = (nth : Int32) => {
    let cache = "trials/\{entry.flow.name}-\{nth}"
    Wanted::{ entry, cache, inverting: Some(nth), }
  }
  // Alone and first: it says how many inversions there are.
  let plain = @core.PlainRun::new(entry, run_each(dir, [nth(0)], up_timeout)[0])
  let inverted = run_each(
    dir,
    Array::makei(plain.inversions(), i => nth(i + 1)),
    up_timeout,
  )
  let text = scripts
    .iter()
    .find_first(file => file.path == script)
    .bind(file => file.text)
    .unwrap_or("")
  write(dir, @core.tried(entry, text, plain, inverted, decision))
}
