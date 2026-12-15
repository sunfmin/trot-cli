///|
/// The module's root: the first directory up from the test's that holds
/// `moon.mod`.
async fn module_root() -> String {
  let mut dir = @fs.realpath(@env.current_dir().unwrap_or("."))
  for _ in 0..<8 {
    if @fs.exists("\{dir}/moon.mod") {
      return dir
    }
    dir = @fs.realpath("\{dir}/..")
  }
  fail("no moon.mod above the test's directory")
}

///|
/// Runs `command` with `/bin/sh` in `dir`; raises when it fails.
async fn sh(dir : String, command : String) -> String {
  @process.run(
    "/bin/sh",
    ["-c", command],
    cwd=dir,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
  ).stdout_text()
}

///|
/// The fixture shop, testdata/shop: a page, a server on Node, `qa/up.sh`
/// and two flows, `browse` that holds and `checkout` with a defect; its
/// Playwright installed.
async fn shop_source() -> String {
  let data = "\{module_root()}/testdata"
  ignore(sh(data, "./install shop"))
  "\{data}/shop"
}

///|
/// The core's tests read reports recorded of Playwright: a pin of it moved,
/// or a recording edited, is seen here and not only by `truefit contract
/// --real`, which no gate runs.
async test "the recorded reports are what the pinned Playwright writes" {
  let data = "\{module_root()}/testdata/playwright"
  for scripts in ["ends", "unloaded"] {
    let real = sh(data, "./reported playwright \{scripts}")
    assert_eq(@fs.read_text("\{data}/\{scripts}/recorded.json"), real)
  }
}

///|
/// What `testdata/playwright/reported` prints of a report whose one message
/// is a call log that looked `count` times and saw `saw`, its lines indented
/// as the pinned Playwright's `compressCallLog` does: those under the count
/// by its width, the one after them not.
async fn reported_of(count : Int32, saw : String) -> String {
  let dir = @fs.realpath(@fs.tmpdir(prefix="trot-cli-test-"))
  defer @fs.remove(dir, recursive=true)
  ignore(
    sh(
      "\{module_root()}/testdata/playwright",
      "cp reported playwright '\{dir}'",
    ),
  )
  let under = " ".repeat("\{count} × ".length() - 2)
  let dim = "\u{1b}[2m"
  let message = [
    "Call log:",
    "\{dim}  - waiting for locator('#total')",
    "\{dim}    \{count} × locator resolved to <span>",
    "\{dim}    \{under}- unexpected value \"\{saw}\"",
    "\{dim}    - 12 × 3 is in the page",
  ].join("\n")
  let report : Json = { "errors": [{ "message": message }] }
  @fs.mkdir("\{dir}/log")
  @fs.write_text("\{dir}/log/recorded.json", report.stringify())
  sh(dir, "./reported ./playwright log")
}

///|
async test "a recorded report is the same however often Playwright looked, and no other change is" {
  let once = reported_of(9, "$10")
  assert_eq(reported_of(10, "$10"), once)
  assert_eq(reported_of(123, "$10"), once)
  assert_true(once.contains("    N × locator resolved"))
  assert_true(once.contains("    - 12 × 3 is in the page"))
  assert_not_eq(reported_of(10, "$11"), once)
}

///|
/// A git repository of the shop in a new temp directory, `changes` written
/// over its files, all committed; its node_modules the fixture's.
async fn shop(changes : Array[(String, String)]) -> String {
  let source = shop_source()
  let dir = @fs.realpath(@fs.tmpdir(prefix="trot-cli-shop-"))
  ignore(
    sh(
      source,
      "tar cf - --exclude node_modules --exclude .install.lock . | (cd '\{dir}' && tar xf -)",
    ),
  )
  for change in changes {
    @fs.write_text("\{dir}/\{change.0}", change.1)
  }
  @fs.chmod("\{dir}/qa/up.sh", 0o755)
  @fs.symlink(target="\{source}/node_modules", "\{dir}/node_modules")
  ignore(
    sh(
      dir, "git init -q && git add -A && git -c user.name=trot -c user.email=trot@localhost commit -qm shop",
    ),
  )
  dir
}

///|
/// A `qa/up.sh` whose product never answers: it starts a child, writes its
/// own pid (its group's) and the child's to `up.pid`, and waits.
let never_up : String =
  #|#!/bin/sh
  #|sleep 300 &
  #|echo "$$ $!" > up.pid
  #|wait

///|
/// Whether any process of the group `group` is left.
async fn group_alive(group : String) -> Bool {
  let ran = @process.run(
    "/bin/sh",
    ["-c", "kill -0 -- -\{group}"],
    stdin=Empty,
    stdout=Discard,
    stderr=Discard,
    accepted_exit_code=_ => true,
  )
  ran.exit_code == 0
}

///|
/// The group and the child `never_up` wrote in the shop at `dir`.
async fn up_pids(dir : String) -> (String, String) {
  let pids = @fs.read_text("\{dir}/up.pid").trim().split(" ").to_array()
  guard pids is [group, child] else { fail("up.pid: \{pids.join(" ")}") }
  (group.to_owned(), child.to_owned())
}

///|
async test "replay: the fixture shop answers each flow's verdict and records it" {
  let dir = shop([])
  let (code, json) = on(dir, ["replay"], binary())
  let commit = sh(dir, "git rev-parse HEAD").trim().to_owned()
  let record = @fs.read_text("\{dir}/qa/flows/checkout/replay.json")
  let status = sh(dir, "git status --porcelain")
  // Again, on the same commit: its times are the answer's, not the record's.
  let (again, _) = on(dir, ["replay"], binary())
  let record_again = @fs.read_text("\{dir}/qa/flows/checkout/replay.json")
  @fs.remove(dir, recursive=true)
  assert_eq(code, 0)
  assert_eq(again, 0)
  assert_eq(record_again, record)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Replayed(commit=ran_on, replays=[browse, checkout], ..) else {
    fail("not two replays: \{json.stringify()}")
  }
  assert_eq(ran_on, commit)
  for flow in [browse, checkout] {
    assert_true(
      flow.script_ms is Some(ms) && ms > 0L && flow.up_ms is Some(ms) && ms > 0L,
      msg=json.stringify(),
    )
  }
  assert_eq((browse.flow, browse.verdict), ("browse", Green))
  assert_eq(browse.findings.map(f => (f.id, f.kind, f.outcome)), [
    ("title-shown", Baseline, Some(Passed)),
  ])
  assert_eq((checkout.flow, checkout.verdict), ("checkout", Red))
  assert_eq(
    checkout.findings.map(f => (f.id, f.kind, f.outcome, f.expected, f.actual)),
    [("cart-total", Defect, Some(Failed), Some("\"$20\""), Some("\"$10\""))],
  )
  let record : @ledger.Replay = @json.from_json(@json.parse(record))
  assert_eq(record, {
    commit,
    verdict: Red,
    pictures: [],
    findings: [
      { id: "cart-total", outcome: Failed, commit, red: Some(commit), },
    ],
    target: None,
    runtime: None,
  })
  assert_eq(
    status, "?? qa/flows/browse/replay.json\n?? qa/flows/checkout/replay.json\n",
  )
}

///|
async test "replay: a product that never answers ends setup-failed within the bound and its group is gone" {
  let dir = shop([("qa/up.sh", never_up)])
  let started = @async.now()
  let (code, json) = on(dir, ["replay", "--up-timeout", "2"], binary())
  let took = @async.now() - started
  let (group, child) = up_pids(dir)
  @fs.remove(dir, recursive=true)
  assert_eq(code, 0)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Replayed(replays=[browse, checkout], ..) else {
    fail("not two replays: \{json.stringify()}")
  }
  for flow in [browse, checkout] {
    assert_eq(flow.verdict, SetupFailed)
    assert_true(
      flow.log.unwrap_or("").contains("did not answer within 2s"),
      msg=json.stringify(),
    )
  }
  // The bound, building the binary and a slow host's grace: well under the
  // five minutes the product would have run.
  assert_true(took < 30000, msg="took \{took}ms")
  assert_false(group_alive(group))
  assert_false(group_alive(child))
}

///|
async test "replay: an interrupt stops the product's group too" {
  let exe = binary()
  let dir = shop([("qa/up.sh", never_up)])
  let mut code = -1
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
      if @fs.exists("\{dir}/up.pid") {
        break
      }
      @async.sleep(100)
    }
    ignore(sh(dir, "kill -INT \{replay.pid}"))
    code = replay.wait()
  })
  let (group, child) = up_pids(dir)
  @fs.remove(dir, recursive=true)
  assert_true(code != 0)
  assert_false(group_alive(group))
  assert_false(group_alive(child))
}

///|
async test "replay: a tree with changes not committed is refused" {
  let dir = shop([])
  @fs.write_text("\{dir}/notes.txt", "not committed")
  let (code, out, _) = run(["--dir", dir, "replay"])
  let recorded = @fs.exists("\{dir}/qa/flows/checkout/replay.json")
  @fs.remove(dir, recursive=true)
  assert_eq(code, 5)
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults=[fault], ..) else { fail(out) }
  assert_eq(fault.code, NotCommitted)
  assert_true(fault.message.contains("`notes.txt`"), msg=out)
  assert_false(recorded)
}

///|
async test "replay: an up-timeout out of bounds is refused" {
  let (code, why, _) = run(["replay", "--up-timeout", "0"])
  assert_eq(code, 2)
  assert_true(why.contains("`--up-timeout` takes whole seconds"), msg=why)
}

///|
/// A shop that counts the visits made to it: `POST /visit` answers how many
/// there were, this one counted.
let counting_server : String =
  #|import { createServer } from 'node:http';
  #|import { readFileSync } from 'node:fs';
  #|
  #|const page = readFileSync(new URL('./index.html', import.meta.url));
  #|let visits = 0;
  #|createServer((req, res) => {
  #|  if (req.method === 'POST' && req.url === '/visit') {
  #|    visits += 1;
  #|    res.end(String(visits));
  #|    return;
  #|  }
  #|  res.writeHead(200, { 'content-type': 'text/html' });
  #|  res.end(page);
  #|}).listen(Number(process.argv[2]), '127.0.0.1');
  #|

///|
/// A script of the counting shop that asserts `finding` holds on the first
/// visit to it, picturing `steps`: it visits, then asserts it was the first.
fn first_visit(finding : String, steps : Array[String]) -> String {
  let shots = steps
    .map(step => {
      "  await test.info().attach('[step:\{step}]', { body: await page.screenshot(), contentType: 'image/png' });\n"
    })
    .join("")
  (
    $|import { test, expect } from '@playwright/test';
    $|
    $|test('[finding:\{finding}] the shop counts this visit the first', async ({ page, request }) => {
    $|  const visits = await (await request.post('/visit')).text();
    $|  await page.goto('/');
    $|\{shots}  expect(visits).toBe('1');
    $|});
  ) +
  "\n"
}

///|
async test "replay: each flow has a product of its own as its trial had" {
  let exe = binary()
  let changes = [("server.mjs", counting_server)]
  let flows = [
    ("browse", first_visit("title-shown", ["Open the shop"])),
    ("checkout", first_visit("cart-total", ["Open the shop", "Add two mugs"])),
  ]
  for flow_script in flows {
    let (flow, script) = flow_script
    changes.push(("e2e/\{flow}.spec.ts", script))
    changes.push(
      (
        "qa/flows/\{flow}/trial.json",
        ToJson::to_json(@ledger.Trial::of(script)).stringify(),
      ),
    )
  }
  let dir = shop(changes)
  let orders = [["browse", "checkout"], ["checkout", "browse"]]
  let verdicts : Array[Array[(String, @ledger.Verdict)]] = []
  for order in orders {
    let (code, json) = on(dir, ["replay", "--flow", order.join(",")], exe)
    assert_eq(code, 0, msg=json.stringify())
    let answer : @core.Answer = @json.from_json(json)
    guard answer is Replayed(replays~, ..) else { fail(json.stringify()) }
    verdicts.push(replays.iter().map(r => (r.flow, r.verdict)).to_array())
  }
  @fs.remove(dir, recursive=true)
  assert_eq(verdicts, [
    [("browse", Green), ("checkout", Green)],
    [("checkout", Green), ("browse", Green)],
  ])
}
