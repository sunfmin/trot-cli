///|
/// The files of a flow `name` bound to `target`: the fixture's sign-in
/// recorded live, its one semantic script and its finding, for that target.
/// With `accept`, the target's `accept` as that JSON array.
async fn bound_flow(
  name : String,
  target : String,
  accept? : String,
) -> Array[(String, String)] {
  let from = "qa/flows/sign-in-live"
  let flow = fixture("\{from}/flow.json")
    .replace(old="\"sign-in-live\"", new="\"\{name}\"")
    .replace(
      old="as recorded live",
      new="on \{target}" +
        (if accept is Some(_) { ", or compatible" } else { "" }),
    )
  let (platform, family) = match target.split("/").to_array() {
    [platform, family] => (platform.to_owned(), family.to_owned())
    _ => fail("no target: \{target}")
  }
  let accepting = match accept {
    Some(accept) => ", \"accept\": \{accept}"
    None => ""
  }
  let bound = flow.replace(
    old="  \"steps\": [",
    new="  \"target\": {\"platform\": \"\{platform}\", \"deviceFamily\": \"\{family}\"\{accepting}},\n  \"steps\": [",
  )
  [
    ("qa/flows/\{name}/flow.json", bound),
    (
      "qa/flows/\{name}/findings/as-recorded.json",
      fixture("\{from}/findings/as-recorded.json"),
    ),
    ("qa/flows/\{name}/trial.json", fixture("\{from}/trial.json")),
  ]
}

///|
/// A `qa/up.sh` that starts the protocol's reference provider with
/// `options`, JavaScript of `startReferenceProvider`'s options beside the
/// port, `m` the provider's module: `{ hosts: m.MAC_ONLY_HOSTS }`.
fn reference_up(options : String) -> String {
  counted_up(
    true,
    "node --input-type=module -e \"const m = await import('./node_modules/moonlight-protocol/conformance/provider.mjs'); await m.startReferenceProvider({ port: Number(process.argv[1]), ...\{options} })\" \"$1\"",
  )
}

///|
/// A provider whose host changes under its sessions: the reference provider
/// behind a proxy at the port that, once it has passed `after` captures,
/// answers every observation's runtime as a Mac's. Its pixels are the
/// reference provider's, whoever is said to draw them.
let drifting : String = (
    #|const [port, after] = process.argv.slice(2).map(Number)
    #|const mac = { platform: 'macos', deviceFamily: 'mac', environment: 'device', osVersion: '26.2' }
    #|let captures = 0
    #|const moved = (v) => {
    #|  if (Array.isArray(v)) return v.map(moved)
    #|  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, k === 'observation' && x ? { ...x, runtime: mac } : moved(x)]))
    #|  return v
    #|}
    #|const asked = (req, body) => body
    #|const answered = (req, body) => {
    #|  if (captures >= after) body = JSON.stringify(moved(JSON.parse(body)))
    #|  if (req.url.endsWith('/moonlight/capture')) captures += 1
    #|  return body
    #|}
    #|
  ) +
  forwarding

///|
/// The proxy at the port in front of the reference provider: each request's
/// body as `asked(req, body)` answers it, and each answer's as
/// `answered(req, body)` does; `asked` may answer `{ refused }` instead, a
/// 400 of that message.
let forwarding : String =
  #|import http from 'node:http'
  #|import { startReferenceProvider } from './node_modules/moonlight-protocol/conformance/provider.mjs'
  #|const { url } = await startReferenceProvider()
  #|http.createServer(async (req, res) => {
  #|  const chunks = []
  #|  for await (const c of req) chunks.push(c)
  #|  const body = asked(req, chunks.length ? Buffer.concat(chunks).toString() : undefined)
  #|  if (body?.refused) {
  #|    res.writeHead(400, { 'content-type': 'application/json' })
  #|    return res.end(JSON.stringify({ value: { error: 'invalid argument', message: body.refused } }))
  #|  }
  #|  const answer = await fetch(url + req.url, { method: req.method, headers: { 'content-type': 'application/json' }, body })
  #|  res.writeHead(answer.status, { 'content-type': 'application/json' })
  #|  res.end(answered(req, await answer.text()))
  #|}).listen(port, '127.0.0.1')

///|
/// A provider that lists the reference scenario's variants at an iPad's size,
/// 820×1180, as an iPad host does: the reference provider behind a proxy at
/// the port, which selects the reference's own variant for one of that size
/// and refuses one of any other, the recorded 390×844 among them.
let resized : String = (
    #|const [port] = process.argv.slice(2).map(Number)
    #|const listed = (v) => ({ ...v, width: 820, height: 1180 })
    #|const original = new Map()
    #|const asked = (req, body) => {
    #|  if (!req.url.endsWith('/moonlight/select') || !body) return body
    #|  const select = JSON.parse(body)
    #|  if (!select.variant) return body
    #|  const variant = original.get(JSON.stringify(select.variant))
    #|  if (!variant) return { refused: `the scenario offers no such variant: ${JSON.stringify(select.variant)}` }
    #|  return JSON.stringify({ ...select, variant })
    #|}
    #|const answered = (req, body) => {
    #|  if (!req.url.endsWith('/moonlight/scenarios')) return body
    #|  const json = JSON.parse(body)
    #|  for (const s of json.value.scenarios) s.variants = s.variants.map((v) => { original.set(JSON.stringify(listed(v)), v); return listed(v) })
    #|  return JSON.stringify(json)
    #|}
    #|
  ) +
  forwarding

///|
async test "bound scene replay: a script recorded at an iPhone's size replays on a host that lists its variant only at an iPad's" {
  let dir = scenes(
    [
      ("qa/up.sh", counted_up(true, "node resized.mjs \"$1\"")),
      ("resized.mjs", resized),
      ..bound_flow("sign-in-ipad", "ipados/ipad"),
    ],
  )
  let env = away(dir)
  let (code, answer) = in_env(
    dir,
    env,
    ["replay", "--flow", "sign-in-ipad"],
    binary(),
  )
  let recording = @fs.read_text("\{dir}/recordings/sign-in-live.json")
  clean(dir)
  assert_true(recording.contains("\"width\": 390"), msg=recording)
  assert_eq(code, 0, msg=ToJson::to_json(answer).stringify())
  assert_eq(where_ran(answer), [("sign-in-ipad", "green", "ipados/ipad/device")])
}

///|
/// A provider that lists the reference scenario's variants twice, in two text
/// sizes of one display that only their `id` tells apart, `<display>-large`
/// first, the display its session's device family; it notes each id selected
/// in `.git/selected`.
let two_sizes : String = (
    #|import { appendFileSync } from 'node:fs'
    #|const [port] = process.argv.slice(2).map(Number)
    #|const families = new Map()
    #|const session = (req) => req.url.split('/')[2]
    #|const asked = (req, body) => {
    #|  if (!req.url.endsWith('/moonlight/select') || !body) return body
    #|  const select = JSON.parse(body)
    #|  if (!select.variant) return body
    #|  const { id, ...variant } = select.variant
    #|  appendFileSync('.git/selected', `${id}\n`)
    #|  return JSON.stringify({ ...select, variant })
    #|}
    #|const answered = (req, body) => {
    #|  const json = JSON.parse(body)
    #|  if (req.url === '/session') families.set(json.value.sessionId, json.value.capabilities?.['moonlight:target']?.deviceFamily)
    #|  if (!req.url.endsWith('/moonlight/scenarios')) return body
    #|  for (const s of json.value.scenarios) s.variants = s.variants.flatMap((v) => ['large', 'accessibility3'].map((size) => ({ ...v, id: `${families.get(session(req))}-${size}` })))
    #|  return JSON.stringify(json)
    #|}
    #|
  ) +
  forwarding

///|
async test "bound scene trial: one script recorded on two targets starts each in the text size recorded there, the only one told by its id" {
  let recorded = fixture("recordings/sign-in-live.json")
  let of = (id : String) => {
    recorded.replace_all(
      old="\"appearance\": \"light\"",
      new="\"appearance\": \"light\", \"id\": \"\{id}\"",
    )
  }
  let dir = scenes([
    ("qa/up.sh", counted_up(true, "node sizes.mjs \"$1\"")),
    ("sizes.mjs", two_sizes),
    ("iphone.json", of("iphone-accessibility3")),
    ("ipad.json", of("ipad-large")),
  ])
  for one in [("iphone", "ios/iphone"), ("ipad", "ipados/ipad")] {
    let (name, target) = one
    let (code, answer) = record_stdin(dir, "sized-\{name}", "\{name}.json", [
      "--target", target, "--finding", "as-recorded", "--title", name, "--description",
      "Signs in", "--script", "e2e/sized.spec.ts", "--substitute", "secret=fixture-password",
    ])
    assert_eq(code, 0, msg=answer.stringify())
  }
  let env = away(dir)
  let selected = []
  for name in ["sized-iphone", "sized-ipad"] {
    let (code, answer) = in_env(
      dir,
      env,
      ["explore", "done", "--flow", name],
      binary(),
    )
    assert_eq(code, 0, msg=ToJson::to_json(answer).stringify())
    // A trial selects once in each of its runs, always the same.
    selected.push(sh(dir, "sort -u .git/selected; rm .git/selected").trim())
  }
  clean(dir)
  assert_eq(selected, ["iphone-accessibility3", "ipad-large"])
}

///|
/// The replays of `answer`, each `(flow, verdict, runtime)`, the runtime as
/// `<platform>/<family>/<environment>` or `-`.
fn where_ran(answer : @core.Answer) -> Array[(String, String, String)] {
  guard answer is Replayed(replays~, ..) else { return [] }
  replays
  .iter()
  .map(r => {
    let runtime = match r.runtime {
      Some(r) => "\{r.platform}/\{r.device_family}/\{r.environment}"
      None => "-"
    }
    (r.flow, @help.Table::code(r.verdict), runtime)
  })
  .to_array()
}

///|
async test "bound scene replay: one semantic flow green on an iPhone, an iPad and a Mac, each where it ran, beside each other" {
  let start = "node node_modules/moonlight-protocol/conformance/run.mjs --serve \"$1\""
  let flows = [
    ..bound_flow("sign-in-iphone", "ios/iphone"),
    ..bound_flow("sign-in-ipad", "ipados/ipad"),
    ..bound_flow("sign-in-mac", "macos/mac"),
  ]
  let dir = scenes([("qa/up.sh", counted_up(true, start)), ..flows])
  let env = away(dir)
  let (code, answer) = in_env(
    dir,
    env,
    ["replay", "--flow", "sign-in-iphone,sign-in-ipad,sign-in-mac"],
    binary(),
  )
  guard code == 0 else {
    clean(dir)
    fail(ToJson::to_json(answer).stringify())
  }
  let most = most_up(dir)
  let called = touched(dir)
  let record : @ledger.Replay = @json.from_json(
    @json.parse(@fs.read_text("\{dir}/qa/flows/sign-in-ipad/replay.json")),
  )
  clean(dir)
  assert_eq(code, 0, msg=ToJson::to_json(answer).stringify())
  assert_eq(where_ran(answer), [
    ("sign-in-iphone", "green", "ios/iphone/device"),
    ("sign-in-ipad", "green", "ipados/ipad/device"),
    ("sign-in-mac", "green", "macos/mac/device"),
  ])
  assert_eq(
    record.target,
    Some({ platform: "ipados", device_family: "ipad", compatibility: false, }),
  )
  assert_eq(record.runtime.map(r => r.device_family), Some("ipad"))
  assert_eq(called, "")
  assert_true(most > 1, msg="the bound runs went one after another")
}

///|
/// A `qa/up.sh` that serves the host of the target it is started for, as a
/// product of one host per provider does: `qa/up.sh <port> scene
/// <platform>/<family>` the reference host of that target alone, plain
/// `qa/up.sh <port>` a Mac. Each start's arguments after the port go to
/// `.git/targets`, a line each: how many it was given, and the two after the
/// port.
fn host_up() -> String {
  counted_up(
    true, "echo \"$# [$2] [$3]\" >> .git/targets; node --input-type=module -e \"const m = await import('./node_modules/moonlight-protocol/conformance/provider.mjs'); const t = process.argv[2] || 'macos/mac'; await m.startReferenceProvider({ port: Number(process.argv[1]), hosts: m.REFERENCE_HOSTS.filter(h => h.runtime.platform + '/' + h.runtime.deviceFamily === t) })\" \"$1\" \"$3\"",
  )
}

///|
async test "bound scene replay: each bound flow's qa/up.sh is told its target, an unbound one's is not, and one run replays both hosts" {
  let flows = [
    ..bound_flow("sign-in-iphone", "ios/iphone"),
    ..bound_flow("sign-in-mac", "macos/mac"),
  ]
  let dir = scenes([("qa/up.sh", host_up()), ..flows])
  let env = away(dir)
  let (code, answer) = in_env(
    dir,
    env,
    ["replay", "--flow", "sign-in-iphone,sign-in-mac,sign-in-live"],
    binary(),
  )
  let targets = @fs.read_text("\{dir}/.git/targets")
  clean(dir)
  assert_eq(code, 0, msg=ToJson::to_json(answer).stringify())
  assert_eq(where_ran(answer), [
    ("sign-in-iphone", "green", "ios/iphone/device"),
    ("sign-in-mac", "green", "macos/mac/device"),
    ("sign-in-live", "green", "macos/mac/device"),
  ])
  let started = targets.trim().split("\n").map(s => s.to_owned()).to_array()
  // The runs go beside each other: their starts in any order.
  let wanted = ["1 [] []", "3 [scene] [ios/iphone]", "3 [scene] [macos/mac]"]
  started.sort()
  wanted.sort()
  assert_eq(started, wanted)
}

///|
async test "bound scene replay: no host of the target, an older provider, or a host that changes is setup-failed, says why, writes no result" {
  let cases = [
    // A Mac whose iOS runs in compatibility mode and a simulator, drawing
    // at an iPhone's scale: the provider refuses, listing what it has.
    (
      reference_up("{ hosts: m.MAC_ONLY_HOSTS }"),
      "has no runtime that serves `ios/iphone`; it has macos on mac (device, 26.2), ios on mac (compatibility, 26.2), ios on iphone (simulator, 26.2)",
    ),
    // A peer from before a session could be bound to a host.
    (
      reference_up("{ legacy: true }"),
      "serves the profile `1.1`, from before a session could be bound to a host",
    ),
    // A provider that says an iPhone and draws on a Mac from the first state.
    (
      counted_up(true, "node drifting.mjs \"$1\" 0"),
      "the host changed under the run: moonlightSelect was rendered on macos mac device 26.2",
    ),
    // One whose host changes after the first picture.
    (
      counted_up(true, "node drifting.mjs \"$1\" 1"),
      "the host changed under the run: the state after a picture was rendered on macos mac device 26.2",
    ),
  ]
  for one in cases {
    let (up, said) = one
    let dir = scenes(
      [
        ("qa/up.sh", up),
        ("drifting.mjs", drifting),
        ..bound_flow("sign-in-iphone", "ios/iphone"),
      ],
    )
    let env = away(dir)
    let (_, answer) = in_env(
      dir,
      env,
      ["replay", "--flow", "sign-in-iphone"],
      binary(),
    )
    let called = touched(dir)
    let record = @fs.read_text("\{dir}/qa/flows/sign-in-iphone/replay.json")
    clean(dir)
    guard answer is Replayed(replays=[replay], ..) else {
      fail("not replayed: \{ToJson::to_json(answer).stringify()}")
    }
    assert_eq(@help.Table::code(replay.verdict), "setup-failed", msg=said)
    let log = replay.log.unwrap_or("")
    assert_true(log.contains(said), msg=log)
    assert_true(log.contains("never on a simulator"), msg=log)
    // No product's verdict: the finding has no result, the record none.
    assert_eq(replay.findings.map(f => f.outcome), [None])
    assert_false(record.contains("\"result\""), msg=record)
    assert_eq(called, "")
  }
}

///|
async test "scene replay: a flow bound to no host runs on an older provider as before" {
  let dir = scenes([("qa/up.sh", reference_up("{ legacy: true }"))])
  let env = away(dir)
  let (code, answer) = in_env(
    dir,
    env,
    ["replay", "--flow", "sign-in-live"],
    binary(),
  )
  clean(dir)
  assert_eq(code, 0)
  assert_eq(where_ran(answer), [("sign-in-live", "green", "-")])
}

///|
async test "a host serves a target by the profile's own rule, its verifications" {
  let source = scenes_source()
  let profile = @json.parse(
    @fs.read_text(
      "\{source}/node_modules/moonlight-protocol/profile/moonlight.profile.json",
    ),
  )
  guard profile is { "verifications": Array(verifications), .. } else {
    fail("the pinned profile has no verifications")
  }
  let mut judged = 0
  let unheld = []
  for v in verifications {
    guard v
      is {
        "name": String(name),
        "target": target,
        "capture": { "state": state, .. },
        ..
      } else {
      fail("a verification of another shape")
    }
    // A provider's reading: a verification's target may accept what no
    // flow of trot-cli's does, a simulator among them. One without its
    // device trot-cli never holds a run to, and reads as none.
    let faults = []
    let target = @ledger.target_from(target, faults, strict=false)
    if !faults.is_empty() {
      unheld.push(name)
      continue
    }
    // What trot-cli judges of a frame by itself: an observation, of the
    // target, on a host that serves it. The rest is the guard's, the
    // product's own `verify`.
    let ours = match state {
      { "observation": { "runtime": runtime, "target": t, .. }, .. } => {
        let runtime : @ledger.Runtime = @json.from_json(runtime)
        let t = @ledger.target_from(t, [], strict=false)
        if t == target && runtime.satisfies(target) {
          "held"
        } else {
          "target-mismatch"
        }
      }
      { "observation": _, .. } => "target-mismatch"
      _ => "unknown-provenance"
    }
    // `expect` a reason, or `satisfied` the environment (profile 1.3).
    let theirs = match v {
      { "expect": String("unknown-provenance"), .. } => "unknown-provenance"
      { "expect": String("target-mismatch"), .. } => "target-mismatch"
      _ => "held"
    }
    assert_eq(ours, theirs, msg=name)
    judged += 1
  }
  assert_true(judged >= 10, msg="\{judged} verifications")
  assert_eq(unheld, [
    "a device does not satisfy a target whose accept omits device",
  ])
}

///|
async test "bound scene doctor: a protocol whose profile binds no host is a finding of the bound flows" {
  let dir = scenes(bound_flow("sign-in-iphone", "ios/iphone"))
  let env = away(dir)
  let (_, fine) = in_env(dir, env, ["doctor"], binary())
  // The product's protocol as an older pin installed it: profile 1.1.
  let source = scenes_source()
  @fs.remove("\{dir}/node_modules")
  let protocol = "\{dir}/node_modules/moonlight-protocol"
  @fs.mkdir("\{protocol}/profile", recursive=true)
  @fs.symlink(
    target="\{source}/node_modules/@playwright",
    "\{dir}/node_modules/@playwright",
  )
  @fs.symlink(
    target="\{source}/node_modules/webdriverio",
    "\{dir}/node_modules/webdriverio",
  )
  @fs.write_text(
    "\{protocol}/package.json",
    @fs.read_text("\{source}/node_modules/moonlight-protocol/package.json"),
  )
  @fs.write_text(
    "\{protocol}/profile/moonlight.profile.json",
    "{\"profile\": \"moonlight\", \"version\": \"1.1\"}",
  )
  let (_, old) = in_env(dir, env, ["doctor"], binary())
  clean(dir)
  assert_eq(fine, Doctor(findings=[]))
  guard old is Doctor(findings=[finding]) else {
    fail(ToJson::to_json(old).stringify())
  }
  assert_true(
    finding.finding.contains(
      "is of the profile `1.1`, and `sign-in-iphone` (`ios/iphone`) are bound to a target",
    ),
    msg=finding.finding,
  )
  assert_true(finding.fix.contains("1.2 or later"), msg=finding.fix)
}

///|
async test "bound scene replay with the opt-in: an iPhone flow runs on a Mac's iOS compatibility mode, each picture kept as compatibility's; without it, setup-failed" {
  let compatible = "[\"device\", \"compatibility\"]"
  let dir = scenes(
    [
      ("qa/up.sh", reference_up("{ hosts: m.MAC_ONLY_HOSTS }")),
      ..bound_flow("sign-in-iphone", "ios/iphone"),
      ..bound_flow("sign-in-mac-ios", "ios/iphone", accept=compatible),
    ],
  )
  let env = away(dir)
  let exe = @fs.realpath(binary())
  // lightbox takes the pictures of a repository with an origin and the
  // flows file its ledger writes.
  ignore(
    sh(
      dir,
      "git remote add origin https://localhost/trot/scenes && '\{exe}' --dir . lightbox flows >/dev/null && git add -A && git -c user.name=trot -c user.email=trot@localhost commit -qm flows",
    ),
  )
  let env = env.iter().map(kv => "\{kv.0}='\{kv.1}'").join(" ")
  let (_, answer) = with_lightbox(
    dir,
    "\{env} LIGHTBOX_DB='\{dir}/.git/lightbox.db'",
    "replay --lightbox --flow sign-in-iphone,sign-in-mac-ios",
    exe,
  )
  let answer : @core.Answer = @json.from_json(answer)
  let file = "\{dir}/qa/flows/sign-in-mac-ios/replay.json"
  guard @fs.exists(file) else {
    clean(dir)
    fail(ToJson::to_json(answer).stringify())
  }
  let record : @ledger.Replay = @json.from_json(
    @json.parse(@fs.read_text(file)),
  )
  let variants = sh(
    dir, "sqlite3 .git/lightbox.db \"SELECT DISTINCT i.path, bi.variants FROM batch_images bi JOIN images i ON i.id = bi.image ORDER BY i.path\"",
  )
  let called = touched(dir)
  clean(dir)
  assert_eq(where_ran(answer), [
    ("sign-in-iphone", "setup-failed", "-"),
    ("sign-in-mac-ios", "green", "ios/mac/compatibility"),
  ])
  assert_eq(
    record.target,
    Some({ platform: "ios", device_family: "iphone", compatibility: true, }),
  )
  assert_eq(record.runtime.map(r => r.environment), Some("compatibility"))
  assert_eq(record.pictures.length(), 3)
  assert_true(
    record.pictures.iter().all(p => p.environment == Some("compatibility")),
    msg=ToJson::to_json(record).stringify(),
  )
  // lightbox keeps each as a variant of its own, never a device's.
  assert_eq(variants.trim().split("\n").count(), 3, msg=variants)
  assert_true(
    variants
    .trim()
    .split("\n")
    .all(line => {
      line.contains("sign-in-mac-ios/") && line.contains("compatibility")
    }),
    msg=variants,
  )
  assert_eq(called, "")
}

///|
async test "bound scene replay with the opt-in never runs on a simulator" {
  let dir = scenes(
    [
      ("qa/up.sh", reference_up("{ hosts: [m.MAC_ONLY_HOSTS[2]] }")),
      ..bound_flow(
        "sign-in-iphone",
        "ios/iphone",
        accept="[\"device\", \"compatibility\"]",
      ),
    ],
  )
  let env = away(dir)
  let (_, answer) = in_env(
    dir,
    env,
    ["replay", "--flow", "sign-in-iphone"],
    binary(),
  )
  let called = touched(dir)
  clean(dir)
  guard answer is Replayed(replays=[replay], ..) else {
    fail("not replayed: \{ToJson::to_json(answer).stringify()}")
  }
  assert_eq(@help.Table::code(replay.verdict), "setup-failed")
  let log = replay.log.unwrap_or("")
  assert_true(
    log.contains(
      "has no runtime that serves `ios/iphone`; it has ios on iphone (simulator, 26.2)",
    ),
    msg=log,
  )
  assert_true(log.contains("never on a simulator"), msg=log)
  assert_eq(replay.findings.map(f => f.outcome), [None])
  assert_eq(called, "")
}
