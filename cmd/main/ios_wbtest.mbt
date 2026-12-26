///|
/// The fixture iOS app's product, testdata/counter, committed in a new temp
/// directory with `up` as its `qa/up.sh`; its node_modules the shop's
/// Playwright and the stubs of testdata/ios-stubs, and beside it a home with
/// WebDriverAgent built. Answers the product, and the environment in which
/// the binary finds that home and the stubs of simhangar and Xcode. Its flow
/// names `needs`, as its `flow.json` writes them, when given.
async fn counter(up : String, needs? : String) -> (String, Map[String, String]) {
  let playwright = "\{shop_source()}/node_modules"
  let data = "\{module_root()}/testdata"
  let root = @fs.realpath(@fs.tmpdir(prefix="trot-cli-counter-"))
  let dir = "\{root}/counter"
  @fs.mkdir(dir)
  @fs.mkdir("\{root}/home/.cache/trot-cli/wda/16.17.7-STUB", recursive=true)
  ignore(
    sh(
      "\{data}/counter",
      "tar cf - --exclude node_modules --exclude .install.lock . | (cd '\{dir}' && tar xf -)",
    ),
  )
  @fs.write_text("\{dir}/qa/up.sh", up)
  if needs is Some(needs) {
    let flow = "\{dir}/qa/flows/count/flow.json"
    let engine = "\"engine\": \"appium\""
    let text = @fs.read_text(flow)
    @fs.write_text(
      flow,
      text.replace(old=engine, new="\{engine}, \"needs\": \{needs}"),
    )
  }
  ignore(
    sh(
      dir,
      (
        $|mkdir -p node_modules/.bin node_modules/@playwright
        $|ln -s '\{playwright}/@playwright/test' node_modules/@playwright/test
        $|ln -s '\{playwright}/@playwright/test/cli.js' node_modules/.bin/playwright
        $|for module in '\{data}'/ios-stubs/modules/*; do ln -s "$module" node_modules/; done
        $|ln -s ../appium/main.mjs node_modules/.bin/appium
      ),
    ),
  )
  ignore(sh(dir, "git init -q"))
  commit(dir)
  let path = @env.get_env_var("PATH").unwrap_or("")
  (dir, { "HOME": "\{root}/home", "PATH": "\{data}/ios-stubs/bin:\{path}" })
}

///|
/// A `qa/up.sh` that starts the counter's server: the stub Appium has its app
/// in front.
let server_up : String =
  #|#!/bin/sh
  #|echo "$2 $3" > up.args
  #|exec node server.mjs "$1"
  #|

///|
/// What the binary answers `args` on the product at `dir` in `env`.
async fn in_env(
  dir : String,
  env : Map[String, String],
  args : Array[String],
  exe : String,
) -> (Int32, @core.Answer) {
  let ran = @process.run(
    exe,
    ["--dir", dir, ..args],
    extra_env=env,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
  )
  (ran.exit_code, @json.from_json(@json.parse(ran.stdout_text())))
}

///|
/// Asserts the pool of `env`'s home leased its simulator once, and has it
/// back, and Appium ended; then removes the product at `dir` and that home.
async fn given_back(dir : String, env : Map[String, String]) -> Unit {
  let home = env["HOME"]
  let log = @fs.read_text("\{home}/pool.log")
  let held = @fs.exists("\{home}/pool")
  let appium = @fs.read_text("\{home}/appium.pid")
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  assert_eq(log, "lease\nrelease STUB\n")
  assert_false(held)
  assert_false(group_alive(appium))
}

///|
async test "ios replay: the script drives the leased simulator and it is given back" {
  let (dir, env) = counter(server_up)
  // What `up.sh` writes must not make the tree dirty.
  @fs.write_text("\{dir}/.git/info/exclude", "up.args\nnode_modules\n")
  let (code, answer) = in_env(dir, env, ["replay"], binary())
  let args = @fs.read_text("\{dir}/up.args")
  let pool = sh(env["HOME"], "cat .cache/trot-cli/replays/*/simhangar.log")
  given_back(dir, env)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq((code, count.verdict, count.log), (0, Green, None))
  assert_eq(count.findings.map(f => (f.id, f.outcome)), [
    ("add-counts", Some(Passed)),
    ("price-shown", Some(Passed)),
  ])
  assert_eq(args, "ios STUB\n")
  // The run's lease and release, as simhangar answered them.
  let lines = pool.split("\n").map(line => line.to_owned()).to_array()
  assert_true(
    lines[0].has_prefix("simhangar lease: {\"udid\": \"STUB\""),
    msg=pool,
  )
  // A flow that names no need asks for none.
  assert_true(lines[0].contains("\"needs\": []"), msg=pool)
  assert_true(
    lines[1].has_prefix("simhangar release STUB: {\"released\""),
    msg=pool,
  )
}

///|
async test "ios replay: a flow's needs are turned on in its lease" {
  let (dir, env) = counter(server_up, needs="[\"photos\", \"push\"]")
  @fs.write_text("\{dir}/.git/info/exclude", "up.args\nnode_modules\n")
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  let pool = sh(env["HOME"], "cat .cache/trot-cli/replays/*/simhangar.log")
  given_back(dir, env)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(count.verdict, Green)
  assert_true(
    pool.contains(
      "\"needs\": [{\"feature\": \"photos\", \"on\": true, \"off\": []}, {\"feature\": \"push\"",
    ),
    msg=pool,
  )
}

///|
async test "ios replay: a need simhangar does not know is setup-failed with its refusal" {
  let (dir, env) = counter(server_up, needs="[\"fotos\"]")
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(count.verdict, SetupFailed)
  let log = count.log.unwrap_or("")
  assert_true(log.contains("unknown_need"), msg=log)
  assert_true(log.contains("no feature is named `fotos`"), msg=log)
}

///|
async test "ios session: its simulator has what the ledger's iOS flows need" {
  let exe = binary()
  let (dir, env) = counter(server_up, needs="[\"photos\"]")
  let (_, started) = in_env(dir, env, ["ios", "session", "start"], exe)
  ignore(in_env(dir, env, ["ios", "session", "stop"], exe))
  let pool = sh(env["HOME"], "cat .cache/trot-cli/sessions/*/simhangar.log")
  given_back(dir, env)
  assert_true(started is Session(session=Some(_)))
  assert_true(pool.contains("{\"feature\": \"photos\""), msg=pool)
}

///|
async test "ios replay: the simulator is given back when the product fails" {
  let (dir, env) = counter("#!/bin/sh\necho no app here\nexit 1\n")
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  given_back(dir, env)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(count.verdict, SetupFailed)
  assert_true(count.log.unwrap_or("").contains("no app here"))
}

///|
async test "ios replay: a lease refused is setup-failed and Appium is stopped" {
  let (dir, env) = counter(server_up)
  env["TRUEFIT_FAULT"] = "lease-refused"
  // Refused once Appium runs, however long it takes to start.
  env["STUB_AWAITS"] = "\{env["HOME"]}/appium.pid"
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  let home = env["HOME"]
  let appium = @fs.read_text("\{home}/appium.pid")
  let touched = @fs.exists("\{home}/pool.log")
  let started = @fs.exists("\{dir}/up.args")
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(count.verdict, SetupFailed)
  assert_true(
    count.log.unwrap_or("").contains("the stub has no simulator"),
    msg=count.log.unwrap_or(""),
  )
  assert_eq((touched, started), (false, false))
  assert_false(group_alive(appium))
}

///|
async test "ios replay: a release refused keeps the verdict and says why in its cache" {
  let (dir, env) = counter(server_up)
  env["TRUEFIT_FAULT"] = "release-refused"
  let (code, answer) = in_env(dir, env, ["replay"], binary())
  let home = env["HOME"]
  let appium = @fs.read_text("\{home}/appium.pid")
  let why = sh(home, "cat .cache/trot-cli/replays/*/simhangar.log")
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq((code, count.verdict), (0, Green))
  assert_true(why.contains("the stub holds no lease of STUB"), msg=why)
  // simhangar's refusal, trimmed of its last line break, is kept as a line.
  assert_true(why.has_suffix("\n"), msg=why)
  assert_false(group_alive(appium))
}

///|
async test "ios replay: a session refused is setup-failed and the simulator is given back" {
  let (dir, env) = counter(server_up)
  env["TRUEFIT_FAULT"] = "session-refused"
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  let started = @fs.exists("\{dir}/up.args")
  given_back(dir, env)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq((count.verdict, started), (SetupFailed, false))
  assert_true(
    count.log.unwrap_or("").contains("Appium: the stub starts no session"),
    msg=count.log.unwrap_or(""),
  )
}

///|
async test "ios replay: an element not on the screen cuts the flow off and the simulator is given back" {
  let (dir, env) = counter(server_up)
  env["TRUEFIT_FAULT"] = "no-element"
  let (_, answer) = in_env(dir, env, ["replay"], binary())
  given_back(dir, env)
  guard answer is Replayed(replays=[count], ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(count.verdict, Cutoff)
  let why = count.cutoff.map(cutoff => cutoff.message).unwrap_or("")
  assert_true(
    why.contains("selector \"~add\" because element wasn't found"),
    msg=why,
  )
  assert_eq(count.findings.map(f => (f.id, f.outcome)), [
    ("add-counts", None),
    ("price-shown", Some(Passed)),
  ])
}

///|
async test "ios replay: the simulator is given back on an interrupt" {
  let exe = binary()
  let (dir, env) = counter(never_up)
  let mut code = 0
  @async.with_task_group(tasks => {
    let replay = @process.spawn(
      tasks,
      exe,
      ["--dir", dir, "replay"],
      extra_env=env,
      stdin=Empty,
      stdout=Discard,
      stderr=Discard,
      accepted_exit_code=_ => true,
    )
    for _ in 0..<200 {
      if @fs.exists("\{dir}/up.pid") {
        break
      }
      @async.sleep(100)
    }
    ignore(sh(dir, "kill -INT \{replay.pid}"))
    code = replay.wait()
  })
  let (group, _) = up_pids(dir)
  given_back(dir, env)
  assert_true(code != 0)
  assert_false(group_alive(group))
}

///|
async test "ios session: started once then looked at and stopped and given back" {
  let exe = binary()
  let (dir, env) = counter(server_up)
  let (none, refused) = in_env(dir, env, ["ios", "screen"], exe)
  let (_, started) = in_env(dir, env, ["ios", "session", "start"], exe)
  let (_, again) = in_env(dir, env, ["ios", "session", "start"], exe)
  let (_, looked) = in_env(dir, env, ["ios", "screen"], exe)
  let pictured = looked is Screen(screen~) && @fs.exists(screen.picture)
  let (_, stopped) = in_env(dir, env, ["ios", "session", "stop"], exe)
  let (_, nothing) = in_env(dir, env, ["ios", "session", "stop"], exe)
  given_back(dir, env)
  assert_eq(none, 12)
  assert_true(refused is Refused(faults=[{ code: NoSession, .. }], ..))
  guard started is Session(session=Some({ udid: "STUB", .. })) else {
    fail(ToJson::to_json(started).stringify())
  }
  assert_eq(again, started)
  assert_eq(stopped, started)
  assert_eq(nothing, Session(session=None))
  guard looked is Screen(screen~) else {
    fail(ToJson::to_json(looked).stringify())
  }
  assert_eq(screen.app, "dev.trot-cli.counter")
  assert_true(pictured)
  assert_true(screen.elements.iter().any(e => e.find == Some("~add")))
}

///|
/// The stub of WebdriverIO has no waits: this is the one testdata/counter
/// pins, attached as `ios session start` answers and a script's `driver` is.
async test "ios session: a wait on the attached driver looks until its condition holds" {
  let data = "\{module_root()}/testdata"
  ignore(sh(data, "./install counter"))
  let session : @core.Session = {
    id: "stub",
    udid: "STUB",
    holder: 1,
    appium: 1,
    appium_port: 1,
    product: 1,
    product_port: 1,
    cache: "",
  }
  let answer = ToJson::to_json(@core.Answer::Session(session=Some(session)))
  guard answer is { "attach": attach, .. } else { fail(answer.stringify()) }
  let script =
    #|import { attach } from 'webdriverio';
    #|const driver = await attach(JSON.parse(process.argv[1]));
    #|let looks = 0;
    #|await driver.waitUntil(async () => ++looks === 3);
    #|console.log(looks, driver.options.waitforInterval, driver.options.waitforTimeout);
  let ran = @process.run(
    "node",
    ["--input-type=module", "-e", script, attach.stringify()],
    cwd="\{data}/counter",
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(ran.stdout_text(), "3 100 5000\n", msg=ran.stderr_text())
}

///|
async test "doctor names WebDriverAgent not built and ios wda builds it once" {
  let exe = binary()
  let (dir, env) = counter(server_up)
  let wda = "\{env["HOME"]}/.cache/trot-cli/wda/16.17.7-STUB"
  @fs.remove(wda, recursive=true)
  let (_, missing) = in_env(dir, env, ["doctor"], exe)
  let (_, built) = in_env(dir, env, ["ios", "wda"], exe)
  let (_, again) = in_env(dir, env, ["ios", "wda"], exe)
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  guard missing is Doctor(findings~) else { fail("not doctor's") }
  guard findings.iter().find_first(f => f.finding.contains("WebDriverAgent"))
    is Some(found) else {
    fail(ToJson::to_json(missing).stringify())
  }
  assert_true(found.fix.contains("ios wda"), msg=found.fix)
  assert_eq(built, Wda(path=wda, built=true))
  assert_eq(again, Wda(path=wda, built=false))
}

///|
async test "ios wda: a build that fails leaves nothing a session would take" {
  let exe = binary()
  let (dir, env) = counter(server_up)
  let builds = "\{env["HOME"]}/.cache/trot-cli/wda"
  let wda = "\{builds}/16.17.7-STUB"
  @fs.remove(wda, recursive=true)
  let failing = env.copy()
  failing["TRUEFIT_FAULT"] = "build-failed"
  let (code, failed) = in_env(dir, failing, ["ios", "wda"], exe)
  let left = @fs.readdir(builds)
  let (_, built) = in_env(dir, env, ["ios", "wda"], exe)
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  guard failed is Refused(faults=[fault], ..) else {
    fail(ToJson::to_json(failed).stringify())
  }
  assert_true(code != 0)
  assert_true(
    fault.message.contains("** TEST BUILD FAILED **"),
    msg=fault.message,
  )
  assert_eq(left.length(), 0)
  assert_eq(built, Wda(path=wda, built=true))
}

///|
async test "ios session: a simulator leased to another since is not released" {
  let exe = binary()
  let (dir, env) = counter(server_up)
  let pool = "\{env["HOME"]}/pool"
  let (_, started) = in_env(dir, env, ["ios", "session", "start"], exe)
  @fs.write_text(pool, "1\n")
  let (_, stopped) = in_env(dir, env, ["ios", "session", "stop"], exe)
  let (holder, log) = (@fs.read_text(pool), @fs.read_text("\{pool}.log"))
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  assert_true(started is Session(session=Some(_)))
  assert_eq(stopped, started)
  assert_eq((holder, log), ("1\n", "lease\n"))
}

///|
async test "ios session: a simulator whose holder simhangar cannot say is not released" {
  let exe = binary()
  let (dir, env) = counter(server_up)
  let pool = "\{env["HOME"]}/pool"
  let (_, started) = in_env(dir, env, ["ios", "session", "start"], exe)
  // A simhangar in front of the stub whose `status` fails.
  let bin = "\{env["HOME"]}/bin"
  @fs.mkdir(bin)
  @fs.write_text(
    "\{bin}/simhangar",
    "#!/bin/sh\n[ \"$1\" = status ] && exit 3\nexec '\{module_root()}/testdata/ios-stubs/bin/simhangar' \"$@\"\n",
  )
  ignore(sh(bin, "chmod +x simhangar"))
  let failing = env.copy()
  failing["PATH"] = "\{bin}:\{env["PATH"]}"
  let (_, stopped) = in_env(dir, failing, ["ios", "session", "stop"], exe)
  let log = @fs.read_text("\{pool}.log")
  @fs.remove(@fs.realpath("\{dir}/.."), recursive=true)
  assert_true(started is Session(session=Some(_)))
  assert_eq(stopped, started)
  assert_eq(log, "lease\n")
}

///|
async test "check: an iOS flow's script is held to its steps and its trial too" {
  let flow = checkout_flow.replace(old="playwright", new="appium")
  let script = "e2e/checkout.spec.ts"
  let ios = ("qa/flows/checkout/flow.json", Some(flow))
  breaks(
    [ios, (script, Some(checkout_spec + "// changed\n"))],
    "untried",
    script,
  )
  let unpictured = checkout_spec.replace(old="[step:", new="[")
  breaks([ios, (script, Some(unpictured))], "step_unnamed", script)
}
