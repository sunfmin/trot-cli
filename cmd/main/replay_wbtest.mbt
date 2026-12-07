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
/// and two flows, `browse` that holds and `checkout` with a defect. Its
/// Playwright is installed in its node_modules once, by `npm ci`, under a
/// lock: the tests run at once, and `npm ci` empties node_modules first.
async fn shop_source() -> String {
  let source = "\{module_root()}/testdata/shop"
  ignore(
    sh(
      source,
      (
        #|until mkdir .install.lock 2>/dev/null; do sleep 0.2; done
        #|trap 'rmdir .install.lock' EXIT
        #|[ -x node_modules/.bin/playwright ] || npm ci --no-audit --no-fund >&2
      ),
    ),
  )
  source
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
  @fs.remove(dir, recursive=true)
  assert_eq(code, 0)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Replayed(commit=ran_on, replays=[browse, checkout], ..) else {
    fail("not two replays: \{json.stringify()}")
  }
  assert_eq(ran_on, commit)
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
async test "replay: a flow that is not a web flow, or an up-timeout out of bounds, is refused" {
  let exe = binary()
  let dir = product([
    (
      "qa/flows/checkout/flow.json",
      Some(checkout_flow.replace(old="playwright", new="appium")),
    ),
  ])
  let (code, out, _) = run(["--dir", dir, "replay", "--flow", "checkout"], exe~)
  let (zero, why, _) = run(["--dir", dir, "replay", "--up-timeout", "0"], exe~)
  @fs.remove(dir, recursive=true)
  assert_eq(code, 6)
  assert_true(out.contains("not_web"), msg=out)
  assert_eq(zero, 2)
  assert_true(why.contains("`--up-timeout` takes whole seconds"), msg=why)
}
