///|
/// The fixture of scene flows, testdata/scenes: `qa/up.sh` starts the
/// Moonlight Protocol's reference provider, the profile's fixture, whose
/// conformance scenario stands in for an app's scenes; three flows recorded
/// from traces, their scripts as `explore record` wrote them; its Playwright,
/// WebdriverIO and the protocol's package installed.
async fn scenes_source() -> String {
  let data = "\{module_root()}/testdata"
  ignore(sh(data, "./install scenes"))
  "\{data}/scenes"
}

///|
/// A git repository of the scenes in a new temp directory, `changes` written
/// over its files, all committed; its node_modules the fixture's.
async fn scenes(changes : Array[(String, String)]) -> String {
  let source = scenes_source()
  let dir = @fs.realpath(@fs.tmpdir(prefix="trot-cli-scenes-"))
  ignore(
    sh(
      source,
      "tar cf - --exclude node_modules --exclude .install.lock . | (cd '\{dir}' && tar xf -)",
    ),
  )
  for change in changes {
    let path = "\{dir}/\{change.0}"
    if path.rev_find("/") is Some(at) {
      @fs.mkdir(path.clamped_view(end=at), recursive=true, allow_existing=true)
    }
    @fs.write_text(path, change.1)
  }
  @fs.chmod("\{dir}/qa/up.sh", 0o755)
  @fs.symlink(target="\{source}/node_modules", "\{dir}/node_modules")
  ignore(
    sh(
      dir, "git init -q && git add -A && git -c user.name=trot -c user.email=trot@localhost commit -qm scenes",
    ),
  )
  dir
}

///|
/// The home of a run of the scenes at `dir`: beside them, outside the product
/// as a home is, its name ending as theirs does in the pid of the test run
/// that made it, which scripts/scratch-left.sh reads.
fn home_of(dir : String) -> String {
  dir.replace(old="trot-cli-scenes-", new="trot-cli-scenes-home-")
}

///|
/// What a leased iOS run calls, and a scene run must not: each, on `PATH`
/// first in the environment `away` answers, notes its call in
/// `<dir>/.git/touched` and fails. `HOME` is `home_of`'s; `clean` removes
/// both.
async fn away(dir : String) -> Map[String, String] {
  let stubs = "\{dir}/.git/stubs"
  @fs.mkdir(stubs, recursive=true, allow_existing=true)
  for name in ["agent-xcode", "xcrun", "xcodebuild", "simctl", "appium"] {
    @fs.write_text(
      "\{stubs}/\{name}",
      "#!/bin/sh\necho \"\{name} $*\" >> '\{dir}/.git/touched'\nexit 1\n",
    )
    @fs.chmod("\{stubs}/\{name}", 0o755)
  }
  let home = home_of(dir)
  @fs.mkdir(home, recursive=true, allow_existing=true)
  let path = @env.get_env_var("PATH").unwrap_or("")
  { "HOME": home, "PATH": "\{stubs}:\{path}" }
}

///|
/// Removes the scenes at `dir` and the home `away` gave them.
async fn clean(dir : String) -> Unit {
  @fs.remove(dir, recursive=true)
  @fs.remove(home_of(dir), recursive=true, allow_missing=true)
}

///|
/// What a run called of a leased iOS run's commands in the product at `dir`:
/// empty when nothing.
async fn touched(dir : String) -> String {
  let file = "\{dir}/.git/touched"
  if @fs.exists(file) {
    @fs.read_text(file)
  } else {
    ""
  }
}

///|
/// Each flow `answer` replayed, with its verdict.
fn verdicts(answer : @core.Answer) -> Array[String] {
  guard answer is Replayed(replays~, ..) else { return [] }
  replays
  .iter()
  .map(r => "\{r.flow} \{@help.Table::code(r.verdict)}")
  .to_array()
}

///|
async test "scene replay: every flow green on the provider, beside each other, nothing of a simulator called" {
  let start = "node node_modules/moonlight-protocol/conformance/run.mjs --serve \"$1\""
  let dir = scenes([("qa/up.sh", counted_up(true, start))])
  let env = away(dir)
  let (code, answer) = in_env(dir, env, ["replay"], binary())
  let most = most_up(dir)
  let called = touched(dir)
  clean(dir)
  assert_eq(code, 0)
  assert_eq(verdicts(answer), [
    "pick-row green", "sign-in green", "sign-in-live green", "sign-in-zh green",
  ])
  assert_eq(called, "")
  assert_true(most > 1, msg="the scene runs went one after another")
}

///|
async test "scene doctor: a scene ledger needs no agent-xcode, Appium or WebDriverAgent" {
  let dir = scenes([])
  let env = away(dir)
  let (code, answer) = in_env(dir, env, ["doctor"], binary())
  let called = touched(dir)
  clean(dir)
  assert_eq(code, 0)
  assert_eq(answer, Doctor(findings=[]))
  assert_eq(called, "")
}

///|
/// A `qa/up.sh` that starts a provider whose Status says what `status` is.
fn provider_up(status : String) -> String {
  "#!/bin/sh\nexec node -e \"require('http').createServer((q, s) => s.end(JSON.stringify({ value: \{status} }))).listen(Number(process.argv[1]), '127.0.0.1')\" \"$1\"\n"
}

///|
async test "scene replay: a provider off the profile is setup-failed, named, and never falls back" {
  let cases = [
    (
      "{ ready: true, 'moonlight:profiles': ['2.0'] }", "serves the profile `2.0`, not 1",
    ),
    ("{ ready: true }", "answered a Status without `moonlight:profiles`"),
    ("{ ready: false, 'moonlight:profiles': ['1.0'] }", "is not ready"),
  ]
  for one in cases {
    let (status, said) = one
    let dir = scenes([("qa/up.sh", provider_up(status))])
    let env = away(dir)
    let (_, answer) = in_env(
      dir,
      env,
      ["replay", "--flow", "sign-in"],
      binary(),
    )
    let called = touched(dir)
    clean(dir)
    guard answer is Replayed(replays=[replay], ..) else {
      fail("not replayed: \{ToJson::to_json(answer).stringify()}")
    }
    assert_eq(@help.Table::code(replay.verdict), "setup-failed")
    let log = replay.log.unwrap_or("")
    assert_true(log.contains(said), msg=log)
    assert_true(log.contains("never on a simulator"), msg=log)
    assert_eq(called, "")
  }
}

///|
/// The text of the fixture's `path`.
async fn fixture(path : String) -> String {
  @fs.read_text("\{scenes_source()}/\{path}")
}

///|
/// The answer of `explore record` of `flow` in the scenes at `dir`.
async fn record_in(
  dir : String,
  flow : String,
  args : Array[String],
) -> (Int32, @core.Answer) {
  let (code, json) = on(
    dir,
    ["explore", "record", "--flow", flow, ..args],
    binary(),
  )
  (code, @json.from_json(json))
}

///|
/// The protocol's own recorded run, its trace: the sign-in is its session
/// `s6`.
let interop_trace : String = "node_modules/moonlight-protocol/conformance/interop-trace.jsonl"

///|
async test "scene record: the fixture's scripts are what recording their traces writes" {
  let dir = scenes([])
  let recorded = [
    (
      "sign-in",
      [
        "--trace", interop_trace, "--session", "s6", "--finding", "signed-in", "--substitute",
        "secret=fixture-password",
      ],
    ),
    (
      "sign-in-zh",
      [
        "--trace", "traces/sign-in-zh.jsonl", "--finding", "greeted-in-chinese",
        "--substitute", "secret=fixture-password",
      ],
    ),
    // A trace by its absolute path, as the others are by the repository's.
    (
      "pick-row",
      ["--trace", "\{dir}/traces/pick-row.jsonl", "--finding", "invoice-picked"],
    ),
  ]
  let answers = []
  for one in recorded {
    @fs.remove("\{dir}/e2e/\{one.0}.spec.ts")
    answers.push(record_in(dir, one.0, one.1))
  }
  let status = sh(dir, "git status --porcelain")
  let wire = @fs.read_text("\{dir}/\{interop_trace}")
  let zh = @fs.read_text("\{dir}/traces/sign-in-zh.jsonl")
  let script = @fs.read_text("\{dir}/e2e/sign-in.spec.ts")
  let row_script = @fs.read_text("\{dir}/e2e/pick-row.spec.ts")
  clean(dir)
  assert_eq(status, "")
  assert_true(
    answers[0]
    is (
      0,
      Scripted(
        session="s6",
        inputs=3,
        expects=["name", "secret", "status", "submit"],
        ..
      ),
    ),
  )
  assert_true(answers[2] is (0, Scripted(inputs=1, expects=["row:7"], ..)))
  // The wire typed a password; the action records redacted it, and the
  // script types the fixture's own.
  assert_true(wire.contains("\"text\":\"hunter2\""))
  assert_false(script.contains("hunter2"))
  assert_true(script.contains("\"fixture-password\""))
  assert_false(zh.contains("fixture-password"))
  // A press recorded where the row was is replayed by the row's own ID.
  assert_true(zh.contains("\"redacted\":true"))
  assert_true(row_script.contains("control(driver, \"row:7\")"))
  assert_false(row_script.contains("performActions"))
}

///|
async test "scene record: the same IDs in either language, the outcome in the recorded one" {
  let en = fixture("e2e/sign-in.spec.ts")
  let zh = fixture("e2e/sign-in-zh.spec.ts")
  let ids = (script : String) => {
    script
    .split("\n")
    .filter(line => line.contains("control(driver, \""))
    .map(line => line.trim().to_owned())
    .to_array()
  }
  assert_eq(ids(en), ids(zh))
  assert_true(zh.contains("\"locale\":\"zh-Hans\""))
  assert_true(zh.contains("已登录：alice"))
  assert_true(en.contains("Signed in as alice"))
}

///|
/// `trace`, the fixture's trace of picking a row, with each `"row:7"` its
/// action and the inspection name made `target`.
async fn pick(target : String) -> String {
  fixture("traces/pick-row.jsonl").replace_all(
    old="\"semanticId\":\"row:7\"",
    new="\"semanticId\":\"\{target}\"",
  )
}

///|
async test "scene record: what no script can replay is refused, naming what it lacks" {
  let inspection_only = fixture("traces/pick-row.jsonl").split("\n").to_array()[1].to_owned()
  let dir = scenes([
    ("traces/twin.jsonl", pick("twin")),
    (
      "traces/uninspected.jsonl",
      fixture("traces/pick-row.jsonl").split("\n").to_array()[0].to_owned(),
    ),
    ("traces/no-action.jsonl", inspection_only),
  ])
  let cases : Array[(String, Array[String], String, String)] = [
    (
      "sign-in",
      ["--trace", interop_trace, "--finding", "signed-in"],
      "bad_trace",
      "actions of several sessions",
    ),
    (
      "sign-in",
      ["--trace", interop_trace, "--session", "s6", "--finding", "signed-in"],
      "bad_trace",
      "`--substitute secret=<text>`",
    ),
    (
      "sign-in",
      [
        "--trace", interop_trace, "--session", "s6", "--finding", "signed-in", "--substitute",
        "secret=x", "--substitute", "name=bob",
      ],
      "bad_trace",
      "`--substitute name=…` names no sensitive input",
    ),
    (
      "pick-row",
      ["--trace", "traces/twin.jsonl", "--finding", "invoice-picked"],
      "bad_trace",
      "`twin` is ambiguous: 3 controls carry it",
    ),
    (
      "pick-row",
      ["--trace", "traces/uninspected.jsonl", "--finding", "invoice-picked"],
      "bad_trace",
      "no inspection",
    ),
    (
      "pick-row",
      ["--trace", "traces/no-action.jsonl", "--finding", "invoice-picked"],
      "bad_trace",
      "no `moonlight:scene.action` event",
    ),
    (
      "pick-row",
      ["--trace", "traces/missing.jsonl", "--finding", "invoice-picked"],
      "bad_trace",
      "no such file",
    ),
    (
      "pick-row",
      ["--trace", "traces/pick-row.jsonl", "--finding", "no-such"],
      "no_finding",
      "no-such",
    ),
  ]
  let got = []
  for one in cases {
    got.push(record_in(dir, one.0, one.1))
  }
  let script = @fs.read_text("\{dir}/e2e/pick-row.spec.ts")
  clean(dir)
  for i, one in cases {
    guard got[i] is (code, Refused(faults=[fault], ..)) else {
      fail("not refused: \{one.1.join(" ")}")
    }
    assert_eq(@help.Table::code(fault.code), one.2)
    assert_true(code != 0)
    assert_true(fault.message.contains(one.3), msg=fault.message)
  }
  assert_eq(script, fixture("e2e/pick-row.spec.ts"))
}

///|
async test "scene record: only a scene flow is recorded" {
  let dir = shop([])
  let (code, json) = on(
    dir,
    [
      "explore", "record", "--flow", "browse", "--trace", "x.jsonl", "--finding",
      "title-shown",
    ],
    binary(),
  )
  clean(dir)
  assert_eq(code, 6)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Refused(faults=[fault], ..) else { fail(json.stringify()) }
  assert_eq(fault.code, NotScene)
}

///|
/// Records `trace` as the script of `flow` in the scenes at `dir` and tries
/// it: what `explore done` answers.
async fn tried(
  dir : String,
  env : Map[String, String],
  flow : String,
  finding : String,
  trace : String,
  substitutes~ : Array[String] = [],
) -> @core.Answer {
  @fs.write_text("\{dir}/traces/changed.jsonl", trace)
  let (code, _) = record_in(
    dir,
    flow,
    ["--trace", "traces/changed.jsonl", "--finding", finding, ..substitutes],
  )
  assert_eq(code, 0)
  in_env(dir, env, ["explore", "done", "--flow", flow], binary()).1
}

///|
async test "scene trial: a control gone or doubled cuts the flow off, naming its ID" {
  let dir = scenes([])
  let env = away(dir)
  // Recorded of a row the scene no longer has, and of a control the
  // recording saw once where the scene now has two.
  let gone = tried(dir, env, "pick-row", "invoice-picked", pick("row:99"))
  let twin = fixture("traces/pick-row.jsonl")
    .replace_all(
      old="\"semanticId\":\"twin\"",
      new="\"semanticId\":\"was-twin\"",
    )
    .replace(old="\"semanticId\":\"row:7\"", new="\"semanticId\":\"twin\"")
  let doubled = tried(dir, env, "pick-row", "invoice-picked", twin)
  let called = touched(dir)
  clean(dir)
  for
    one in [
      (gone, "no control carries the semantic ID row:99"),
      (doubled, "2 controls carry semantic ID twin"),
    ] {
    guard one.0 is Refused(faults~, ..) else {
      fail("tried: \{ToJson::to_json(one.0).stringify()}")
    }
    let said = faults.iter().map(f => f.message).to_array().join("\n")
    assert_eq(@help.Table::code(faults[0].code), "trial_failed")
    assert_true(said.contains("cut"), msg=said)
    assert_true(said.contains(one.1), msg=said)
  }
  assert_eq(called, "")
}

///|
/// The base64 of the picture of `step` in each report of a trial's plain
/// run of `flow` under `home`, oldest first.
async fn pictures_of(home : String, flow : String, step : String) -> String {
  sh(
    home,
    "for r in $(ls -tr -d .cache/trot-cli/trials/\{flow}-0-*); do node -e \"const r = require(process.argv[1]); const all = []; const walk = (x) => { if (x && typeof x === 'object') { if (x.name === process.argv[2] && x.body) all.push(x.body); Object.values(x).forEach(walk) } }; walk(r); console.log(all[0] ?? 'none')\" \"$PWD/$r/report.json\" '[step:\{step}]'; done",
  )
}

///|
async test "scene trial: an outcome other than recorded is red, though its picture is the same" {
  let dir = scenes([])
  let env = away(dir)
  let right = tried(
    dir,
    env,
    "sign-in-zh",
    "greeted-in-chinese",
    fixture("traces/sign-in-zh.jsonl"),
    substitutes=["--substitute", "secret=fixture-password"],
  )
  // As if the app had greeted another name when it was recorded: the scene
  // looks the same, its state does not.
  let other = fixture("traces/sign-in-zh.jsonl").replace(
    old="已登录：alice",
    new="已登录：bob",
  )
  let wrong = tried(dir, env, "sign-in-zh", "greeted-in-chinese", other, substitutes=[
    "--substitute", "secret=fixture-password",
  ])
  let pictures = pictures_of(env["HOME"], "sign-in-zh", "Signed in in Chinese")
    .trim()
    .split("\n")
    .to_array()
  clean(dir)
  assert_true(
    right is Tried(trial={ verdict: Green, .. }),
    msg=ToJson::to_json(right).stringify(),
  )
  guard wrong is Refused(faults~, ..) else {
    fail("tried: \{ToJson::to_json(wrong).stringify()}")
  }
  let said = faults.iter().map(f => f.message).to_array().join("\n")
  assert_eq(@help.Table::code(faults[0].code), "trial_failed")
  assert_true(said.contains("greeted-in-chinese"), msg=said)
  guard pictures is [first, second] else { fail(pictures.join(" | ")) }
  assert_true(first != "none")
  assert_eq(first, second)
}

///|
/// A `qa/up.sh` that writes its group to `up.pid` and starts the reference
/// provider, its wire exchange written to `wire.log` as it goes.
let logged_up : String =
  #|#!/bin/sh
  #|echo $$ > up.pid
  #|exec node --input-type=module -e "
  #|import { appendFileSync } from 'node:fs'
  #|import { startReferenceProvider } from 'moonlight-protocol/conformance/provider.mjs'
  #|const trace = []
  #|trace.push = (entry) => appendFileSync('wire.log', JSON.stringify(entry) + '\n')
  #|await startReferenceProvider({ port: Number(process.argv[1]), trace })
  #|" "$1"
  #|

///|
/// A scene script that joins its session, says so in `joined`, and waits.
let waiting_script : String =
  #|import { test } from '@playwright/test';
  #|import { writeFileSync } from 'node:fs';
  #|
  #|// Never reaches '[step:Open the form]' nor '[step:Signed in]'.
  #|test('[finding:signed-in] waits', async ({ driver }) => {
  #|  await driver.getWindowHandle();
  #|  writeFileSync('joined', '');
  #|  await new Promise(() => {});
  #|});
  #|

///|
async test "scene trial: an interrupt deletes the provider session, then stops the provider" {
  let exe = binary()
  let dir = scenes([
    ("qa/up.sh", logged_up),
    ("e2e/sign-in.spec.ts", waiting_script),
  ])
  let env = away(dir)
  let mut code = -1
  @async.with_task_group(tasks => {
    let trial = @process.spawn(
      tasks,
      exe,
      ["--dir", dir, "explore", "done", "--flow", "sign-in"],
      extra_env=env,
      stdin=Empty,
      stdout=Discard,
      stderr=Discard,
      accepted_exit_code=_ => true,
    )
    for _ in 0..<200 {
      if @fs.exists("\{dir}/joined") {
        break
      }
      @async.sleep(100)
    }
    ignore(sh(dir, "kill -INT \{trial.pid}"))
    code = trial.wait()
  })
  let joined = @fs.exists("\{dir}/joined")
  let group = @fs.read_text("\{dir}/up.pid").trim().to_owned()
  let wire = @fs.read_text("\{dir}/wire.log")
  let called = touched(dir)
  clean(dir)
  assert_true(joined)
  assert_true(code != 0)
  assert_true(
    wire.contains("\"method\":\"DELETE\",\"path\":\"/session/s1\""),
    msg=wire,
  )
  assert_false(group_alive(group))
  assert_eq(called, "")
}

///|
async test "scene doctor: the profile's package is pinned at a whole commit" {
  let pinned = (source : String) => {
    "{\"devDependencies\": {\"@playwright/test\": \"1.65.2\", \"webdriverio\": \"10.2.0\", \"moonlight-protocol\": \"\{source}\"}}"
  }
  one(
    doctor(
      scenes([
        ("package.json", pinned("github:sunfmin/moonlight-protocol#main")),
      ]),
    ),
    "pinned as `github:sunfmin/moonlight-protocol#main`",
    "a whole commit id",
  )
  let commit = "bf44861614f01033207007c5431979b83cb92a91"
  assert_eq(
    doctor(
      scenes([
        ("package.json", pinned("github:sunfmin/moonlight-protocol#\{commit}")),
      ]),
    ),
    [],
  )
}

///|
/// The answer of `explore record` of `flow` in the scenes at `dir`, the
/// recording given on stdin from the file `recording` there.
async fn record_stdin(
  dir : String,
  flow : String,
  recording : String,
  args : Array[String],
) -> (Int32, Json) {
  let quoted = args.map(arg => "'\{arg}'").join(" ")
  let code = sh(
    dir,
    "'\{binary()}' --dir . explore record --flow \{flow} --recording - \{quoted} < '\{recording}' > .git/answer.json; echo $?",
  )
  let answer = @json.parse(@fs.read_text("\{dir}/.git/answer.json"))
  (if code.trim() == "0" { 0 } else { 1 }, answer)
}

///|
/// What recording Moonlight's own recording of the sign-in as the flow
/// `sign-in-live` takes: recordings/sign-in-live.json is what Moonlight's
/// `GET /live/<id>/recording` answered after the actions its
/// `tests/live.mjs` takes, against the reference provider.
let live_args : Array[String] = [
  "--finding", "as-recorded", "--title", "Sign in, as recorded live", "--description",
  "A user signs in with a name and password, recorded in Moonlight", "--script",
  "e2e/sign-in-live.spec.ts", "--substitute", "secret=fixture-password",
]

///|
async test "scene record: a Moonlight recording is the fixture's flow, a step per action, the redacted text nowhere" {
  let dir = scenes([])
  let finding = "qa/flows/sign-in-live/findings/as-recorded.json"
  let kept = @fs.read_text("\{dir}/\{finding}")
  let trial = "qa/flows/sign-in-live/trial.json"
  let tried = @fs.read_text("\{dir}/\{trial}")
  ignore(sh(dir, "rm -r qa/flows/sign-in-live e2e/sign-in-live.spec.ts"))
  let (code, answer) = record_stdin(
    dir, "sign-in-live", "recordings/sign-in-live.json", live_args,
  )
  // The finding is registered today; the fixture's on its own day.
  let today = @fs.read_text("\{dir}/\{finding}")
  @fs.write_text("\{dir}/\{finding}", kept)
  // The trial is `explore done`'s, which the fixture passed.
  @fs.write_text("\{dir}/\{trial}", tried)
  let status = sh(dir, "git status --porcelain")
  let recording = @fs.read_text("\{dir}/recordings/sign-in-live.json")
  let ledger = sh(dir, "cat $(find qa -type f) lightbox.flows.json")
  clean(dir)
  assert_eq(code, 0, msg=answer.stringify())
  assert_eq(status, "")
  assert_true(today.contains("\"type\": \"baseline\""), msg=today)
  guard answer is Object(o) &&
    o.get("flow") is Some(Object(flow)) &&
    flow.get("steps") is Some(Array(steps)) else {
    fail(answer.stringify())
  }
  assert_eq(steps.length(), 3)
  // Moonlight redacted the password it was typed; the ledger has neither
  // it nor the fixture's own, which only the script types.
  assert_true(recording.contains("\"redacted\": true"))
  assert_false(recording.contains("hunter2"))
  assert_false(ledger.contains("fixture-password"))
  assert_true(
    fixture("e2e/sign-in-live.spec.ts").contains("\"fixture-password\""),
  )
}

///|
async test "scene record: a recording that defines no flow a script replays is refused, writing nothing" {
  let recording = fixture("recordings/sign-in-live.json")
  let dir = scenes([
    (
      "recordings/no-id.json",
      recording.replace(
        old="\"semanticId\": \"submit\"",
        new="\"semanticId\": \"\"",
      ),
    ),
    (
      "recordings/moved.json",
      recording.replace(
        old="\"appearance\": \"light\"\n        }",
        new="\"appearance\": \"dark\"\n        }",
      ),
    ),
    ("recordings/trace.json", fixture("traces/pick-row.jsonl")),
  ])
  let new_flow = [
    "--finding", "as-recorded", "--title", "A new one", "--description", "New", "--script",
    "e2e/new.spec.ts",
  ]
  let cases : Array[(String, String, Array[String], String, String)] = [
    (
      "new",
      "recordings/sign-in-live.json",
      ["--finding", "as-recorded", "--title", "A new one"],
      "usage",
      "takes its `--title`, `--description` and `--script`",
    ),
    (
      "new", "recordings/sign-in-live.json", new_flow, "bad_trace", "`--substitute secret=<text>`",
    ),
    (
      "new",
      "recordings/sign-in-live.json",
      [..new_flow, "--substitute", "secret=x", "--substitute", "name=x"],
      "bad_trace",
      "`--substitute name=…` names no redacted input",
    ),
    (
      "new",
      "recordings/no-id.json",
      [..new_flow, "--substitute", "secret=x"],
      "bad_trace",
      "action 3 of the recording, a `click`, names no control",
    ),
    (
      "new",
      "recordings/moved.json",
      [..new_flow, "--substitute", "secret=x"],
      "bad_trace",
      "of another scenario or variant",
    ),
    ("new", "recordings/trace.json", new_flow, "bad_trace", "not JSON"),
    ("new", "recordings/missing.json", new_flow, "bad_trace", "no such file"),
    (
      "sign-in",
      "recordings/sign-in-live.json",
      ["--finding", "signed-in", "--session", "s1"],
      "usage",
      "`--session`",
    ),
  ]
  let got = []
  for one in cases {
    let (code, json) = on(
      dir,
      ["explore", "record", "--flow", one.0, "--recording", one.1, ..one.2],
      binary(),
    )
    got.push((code, json))
  }
  let status = sh(dir, "git status --porcelain")
  clean(dir)
  for i, one in cases {
    let (code, json) = got[i]
    let answer : @core.Answer = @json.from_json(json)
    guard answer is Refused(faults=[fault], ..) else {
      fail("not refused: \{one.2.join(" ")}: \{json.stringify()}")
    }
    assert_eq(@help.Table::code(fault.code), one.3)
    assert_true(code != 0)
    assert_true(fault.message.contains(one.4), msg=fault.message)
  }
  assert_eq(status, "")
}

///|
async test "scene record: only a scene flow is recorded from a recording" {
  let dir = shop([])
  @fs.write_text(
    "\{dir}/rec.json",
    @fs.read_text("\{scenes_source()}/recordings/sign-in-live.json"),
  )
  let (code, json) = on(
    dir,
    [
      "explore", "record", "--flow", "browse", "--recording", "rec.json", "--finding",
      "title-shown",
    ],
    binary(),
  )
  clean(dir)
  assert_eq(code, 6)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Refused(faults=[fault], ..) else { fail(json.stringify()) }
  assert_eq(fault.code, NotScene)
}

///|
async test "scene trial: a step whose outcome is other than recorded is red" {
  let dir = scenes([])
  let env = away(dir)
  // As if submitting had once also changed the name.
  @fs.write_text(
    "\{dir}/recordings/other.json",
    fixture("recordings/sign-in-live.json").replace(
      old="\"status\",\n          \"submit\"",
      new="\"name\",\n          \"status\",\n          \"submit\"",
    ),
  )
  let (code, json) = on(
    dir,
    [
      "explore", "record", "--flow", "sign-in-live", "--recording", "recordings/other.json",
      ..live_args,
    ],
    binary(),
  )
  let (_, tried) = in_env(
    dir,
    env,
    ["explore", "done", "--flow", "sign-in-live"],
    binary(),
  )
  let called = touched(dir)
  clean(dir)
  assert_eq(code, 0, msg=json.stringify())
  guard tried is Refused(faults~, ..) else {
    fail("tried: \{ToJson::to_json(tried).stringify()}")
  }
  let said = faults.iter().map(f => f.message).to_array().join("\n")
  assert_eq(@help.Table::code(faults[0].code), "trial_failed")
  assert_true(said.contains("as-recorded"), msg=said)
  assert_eq(called, "")
}
