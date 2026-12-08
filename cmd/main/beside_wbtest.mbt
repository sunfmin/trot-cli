///|
/// A `qa/up.sh` that runs `start`, the product, and writes to `.git/ups`
/// when it starts, `+` and `ios` for an iOS flow, and `-` when it ends.
/// With `several`, it says it may run several times at once.
fn counted_up(several : Bool, start : String) -> String {
  let says = if several { @core.several_line } else { "# one at a time" }
  (
    $|#!/bin/sh
    $|\{says}
    $|echo "+$2" >> .git/ups
    $|trap 'echo - >> .git/ups' EXIT
    $|trap exit TERM
    $|\{start} &
    $|wait
  ) +
  "\n"
}

///|
/// The most products `counted_up` had up at once in the repository at `dir`;
/// each must have been stopped, and an iOS flow's up alone.
async fn most_up(dir : String) -> Int32 {
  let mut up = 0
  let mut most = 0
  let mut ios = false
  for line in @fs.read_text("\{dir}/.git/ups").trim().split("\n") {
    if line == "-" {
      up -= 1
      ios = false
    } else {
      assert_false(ios, msg="a product started beside an iOS flow's")
      up += 1
      ios = line == "+ios"
      assert_true(!ios || up == 1, msg="an iOS flow started beside a product")
    }
    if up > most {
      most = up
    }
  }
  assert_eq(up, 0)
  most
}

///|
/// `answer` without what differs between two runs of one thing: times, the
/// port, the paths of the product at `dir` and of the cache, the commit.
async fn steady(dir : String, answer : Json) -> String {
  let file = "\{dir}/.git/answer"
  @fs.write_text(file, answer.stringify())
  let strip =
    #|s/"(up|script)_ms":"[0-9]+"/"\1_ms":0/g
    #|s/(127[.]0[.]0[.]1:|up[.]sh )[0-9]+/\1PORT/g
    #|s/-[0-9]{13}(-[0-9]+)?/-AT/g
    #|s/[0-9a-f]{40}/COMMIT/g
  sh(dir, "sed -E 's#\{dir}#DIR#g\n\{strip}' .git/answer")
}

///|
/// A script of the flow `exploring` begins that needs no browser: `count` in
/// the test of its baseline, the defect's red after it.
fn plain_spec(count : String) -> String {
  (
    $|import { test, expect } from '@playwright/test';
    $|// [step:Open the shop] [step:Fill the cart]
    $|test('[finding:count-shown] the cart counts the mugs', async () => {
    $|\{count}
    $|});
    $|test('[finding:total-follows] the total follows the quantity', async () => {
    $|  expect(10).toBe(20);
    $|});
  ) +
  "\n"
}

///|
/// What `explore done` answers of the flow whose script is `spec`, on a
/// product started by `start`: its exit code and answer, the same whether the
/// product says it may run several times at once or not, and the most up at
/// once when it says so; never two when it does not.
async fn tried_either_way(
  spec : String,
  start~ : String = "node server.mjs \"$1\"",
) -> (Int32, String, Int32) {
  let exe = binary()
  let answered = []
  for several in [false, true] {
    let dir = exploring(spec, exe)
    @fs.write_text("\{dir}/qa/up.sh", counted_up(several, start))
    let (code, json) = on(dir, ["explore", "done", "--flow", "cart"], exe)
    let answer = steady(dir, json)
    let recorded = @fs.exists("\{dir}/qa/flows/cart/trial.json")
    let most = most_up(dir)
    @fs.remove(dir, recursive=true)
    assert_eq(recorded, code == 0)
    answered.push((code, answer, most))
  }
  guard answered is [alone, beside] else { fail("not two trials") }
  assert_eq((beside.0, beside.1), (alone.0, alone.1))
  assert_eq(alone.2, 1)
  beside
}

///|
async test "explore done: inverted runs go beside each other only where the product says so" {
  let expects = Array::makei(@core.runs_at_once + 2, n => {
    "  expect(\{n}).toBe(\{n});"
  })
  let (code, answer, most) = tried_either_way(plain_spec(expects.join("\n")))
  assert_eq(code, 0, msg=answer)
  assert_true(most >= 2 && most <= @core.runs_at_once, msg="\{most} at once")
}

///|
async test "explore done: a refused trial answers the same with its runs beside each other" {
  let caught = [1, 2, 3].map(n => "  try { expect(\{n}).toBe(\{n}); } catch {}")
  let (_, never_red, most) = tried_either_way(plain_spec(caught.join("\n")))
  assert_true(never_red.contains("\"never_red\""), msg=never_red)
  assert_true(most >= 2, msg="\{most} at once")
  let (_, not_asserted, _) = tried_either_way(plain_spec(""))
  assert_true(not_asserted.contains("\"not_asserted\""), msg=not_asserted)
  // Up for the plain run alone: each inverted run's product ends at once.
  let (_, failed, _) = tried_either_way(
    plain_spec("  expect(1).toBe(1);\n  expect(2).toBe(2);"),
    start="mkdir .git/started && node server.mjs \"$1\"",
  )
  assert_true(failed.contains("\"trial_failed\""), msg=failed)
}

///|
/// Adds to the product at `dir` the web flow `name`, whose script takes `ms`
/// and needs no browser, its baseline green or not.
async fn add_flow(
  dir : String,
  name : String,
  ms : Int32,
  green : Bool,
) -> Unit {
  let flow = "\{dir}/qa/flows/\{name}"
  let got = if green { 1 } else { 2 }
  let script =
    $|import { test, expect } from '@playwright/test';
    $|// [step:Open]
    $|test('[finding:holds] it holds', async () => {
    $|  await new Promise((done) => setTimeout(done, \{ms}));
    $|  expect(\{got}).toBe(1);
    $|});
  @fs.mkdir("\{flow}/findings", recursive=true)
  @fs.write_text("\{dir}/e2e/\{name}.spec.ts", script)
  @fs.write_text(
    "\{flow}/trial.json",
    ToJson::to_json(@ledger.Trial::of(script)).stringify(),
  )
  @fs.write_text(
    "\{flow}/flow.json",
    (
      $|{"kind": "trot-cli.flow", "version": 1, "name": "\{name}", "title": "Flow \{name}", "description": "d", "engine": "playwright", "script": "e2e/\{name}.spec.ts", "steps": [{"name": "Open", "description": "d", "screen": "\{name}", "state": "open"}]}
    ),
  )
  @fs.write_text(
    "\{flow}/findings/holds.json",
    (
      #|{"kind": "trot-cli.finding", "version": 1, "id": "holds", "type": "baseline", "should_hold": "It holds", "seen": "It holds", "repro": ["open it"], "history": [{"status": "open", "at": "2026-12-08"}]}
    ),
  )
}

///|
async test "replay: flows go beside each other only where the product says so" {
  let exe = binary()
  // The first takes longest, so beside each other they end in another order.
  let names = Array::makei(@core.runs_at_once + 2, n => "flow-\{n}")
  let answered = []
  for several in [false, true] {
    let dir = shop([("qa/up.sh", counted_up(several, "node server.mjs \"$1\""))])
    for n, name in names {
      add_flow(dir, name, if n == 0 { 1500 } else { 0 }, n != 1)
    }
    ignore(done(dir, ["lightbox", "flows"], exe))
    commit(dir)
    let json = done(dir, ["replay", "--flow", names.join(",")], exe)
    guard (@json.from_json(json) : @core.Answer) is Replayed(replays~, ..) else {
      fail(json.stringify())
    }
    assert_eq(replays.iter().map(r => r.flow).to_array(), names)
    let records = []
    for name in names {
      records.push(
        @json.parse(@fs.read_text("\{dir}/qa/flows/\{name}/replay.json")),
      )
    }
    let records = steady(dir, Json::array(records))
    answered.push((steady(dir, json), records, most_up(dir)))
    @fs.remove(dir, recursive=true)
  }
  guard answered is [alone, beside] else { fail("not two replays") }
  assert_eq((beside.0, beside.1), (alone.0, alone.1))
  assert_eq(alone.2, 1)
  assert_true(
    beside.2 >= 2 && beside.2 <= @core.runs_at_once,
    msg="\{beside.2} at once",
  )
}

///|
async test "replay: an iOS flow runs alone also where web flows go beside each other" {
  let exe = binary()
  let (dir, env) = counter(counted_up(true, "node server.mjs \"$1\""))
  @fs.write_text("\{dir}/.git/info/exclude", "node_modules\n")
  // One before the iOS flow `count` by name, two after it.
  let web = ["a-web", "x-web", "y-web"]
  for name in web {
    add_flow(dir, name, 300, true)
  }
  ignore(done(dir, ["lightbox", "flows"], exe))
  commit(dir)
  let (code, answer) = in_env(dir, env, ["replay"], exe)
  let most = most_up(dir)
  given_back(dir, env)
  guard answer is Replayed(replays~, ..) else {
    fail(ToJson::to_json(answer).stringify())
  }
  assert_eq(code, 0)
  assert_eq(replays.iter().map(r => (r.flow, r.verdict)).to_array(), [
    ("a-web", @ledger.Verdict::Green),
    ("count", Green),
    ("x-web", Green),
    ("y-web", Green),
  ])
  assert_true(most >= 2, msg="\{most} at once")
}

///|
async test "replay: an interrupt stops every product that is up" {
  let exe = binary()
  // Never answers; each start leaves its group's id in a file of its own.
  let up =
    $|#!/bin/sh
    $|\{@core.several_line}
    $|mkdir -p .git/groups
    $|sleep 300 &
    $|touch ".git/groups/$$"
    $|wait
  let dir = shop([("qa/up.sh", up)])
  let mut code = -1
  let groups = []
  @async.with_task_group(tasks => {
    let replay = @process.spawn(
      tasks,
      exe,
      ["--dir", dir, "replay", "--up-timeout", "60"],
      stdin=Empty,
      stdout=Discard,
      stderr=Discard,
      accepted_exit_code=_ => true,
    )
    for _ in 0..<100 {
      groups.clear()
      groups.push_iter(
        (@fs.readdir("\{dir}/.git/groups") catch { _ => [] }).iter(),
      )
      if groups.length() == 2 {
        break
      }
      @async.sleep(100)
    }
    ignore(sh(dir, "kill -INT \{replay.pid}"))
    code = replay.wait()
  })
  @fs.remove(dir, recursive=true)
  assert_true(code != 0)
  // The shop's two flows, each on a product of its own.
  assert_eq(groups.length(), 2)
  for group in groups {
    assert_false(group_alive(group))
  }
}
