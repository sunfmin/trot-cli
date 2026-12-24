///|
/// A flow of the web, `checkout`, with a defect and a baseline its script
/// names, and its last replay `last`.
fn checkout(last : @ledger.Replay?) -> @ledger.Entry {
  let open : @ledger.Change = {
    status: Open,
    at: "2026-12-07",
    issue: None,
    reason: None,
  }
  {
    flow: {
      name: "checkout",
      title: "Check out",
      description: "d",
      order: None,
      engine: Playwright,
      script: Some("e2e/checkout.spec.ts"),
      steps: [
        { name: "Open", description: "d", screen: "cart", state: "two", },
        { name: "Pay", description: "d", screen: "pay/card", state: "two", },
        { name: "Back", description: "d", screen: "cart", state: "two", },
      ],
      target: None,
      needs: [],
    },
    findings: [
      {
        id: "cart-total",
        kind: Defect,
        severity: Some(P2),
        should_hold: "s",
        seen: "x",
        repro: ["r"],
        history: [open],
      },
      {
        id: "pay-shown",
        kind: Baseline,
        severity: None,
        should_hold: "s",
        seen: "x",
        repro: ["r"],
        history: [open],
      },
    ],
    decisions: [],
    replay: last,
    trial: None,
  }
}

///|
/// The fields of `json`, an object's.
fn fields(json : Json) -> Map[String, Json] {
  guard json is Object(fields) else { abort("not an object") }
  fields
}

///|
/// The test `title` of the report Playwright was recorded to write of one of
/// each end, a spec of its JSON (testdata/playwright/ends).
fn recorded(title : String) -> Json {
  guard (@json.parse(ends) catch { _ => Json::null() })
    is {
      "suites": [
        {
          "specs": Array(specs),
          "suites": [{ "specs": Array(nested), .. }],
          ..
        },
      ],
      ..
    } &&
    [..specs, ..nested]
    .iter()
    .find_first(spec => spec is { "title": String(t), .. } && t == title)
    is Some(spec) else {
    abort("no test `\{title}` is recorded")
  }
  spec
}

///|
/// The recorded report of `e2e/checkout.spec.ts` with `tests` in place of its
/// own, each `(title, the recorded test it ended as)`.
fn report(tests : Array[(String, Json)]) -> String {
  let report = fields(@json.parse(ends) catch { _ => Json::null() })
  guard report["suites"] is [Object(suite)] else { abort("not one script") }
  suite["suites"] = []
  suite["specs"] = Json::array(
    tests.map(t => {
      let spec = fields(t.1).copy()
      spec["title"] = Json::string(t.0)
      Json::object(spec)
    }),
  )
  Json::object(report).stringify()
}

///|
let passed : Json = recorded("passed")

///|
let asserted : Json = recorded("asserted")

///|
let broke : Json = recorded("broke")

///|
/// The one flow's replay `report` answers, and its record.
fn replay(
  last : @ledger.Replay?,
  report : String,
) -> (@core.FlowReplay, @ledger.Replay) {
  let (answer, writes) = @core.replayed(
    "c2",
    [
      (
        checkout(last),
        @core.Run::Ran(report=Some(report), output="", up_ms=None, runtime=None).report(),
      ),
    ],
    "2026-12-09",
  )
  guard answer is Replayed(commit="c2", replays=[flow], ..) &&
    writes is [("qa/flows/checkout/replay.json", record)] else {
    abort("not one replay")
  }
  (flow, @json.from_json(record) catch { _ => abort("not a record") })
}

///|
test "every assertion held: green, each finding passed" {
  let (flow, record) = replay(
    None,
    report([
      ("[finding:cart-total] the total follows", passed),
      ("[finding:pay-shown] pay is shown", passed),
    ]),
  )
  assert_eq(flow.verdict, Green)
  assert_eq(flow.findings.map(f => (f.id, f.outcome, f.since_last)), [
    ("cart-total", Some(Passed), Unknown),
    ("pay-shown", Some(Passed), Unknown),
  ])
  assert_eq(record, {
    commit: "c2",
    verdict: Green,
    pictures: [],
    findings: [
      { id: "cart-total", outcome: Passed, commit: "c2", red: None, },
      { id: "pay-shown", outcome: Passed, commit: "c2", red: None, },
    ],
    target: None,
    runtime: None,
  })
}

///|
test "an assertion did not hold: red, what it expected and what it got" {
  let (flow, _) = replay(
    None,
    report([
      ("[finding:cart-total] the total follows", asserted),
      ("[finding:pay-shown] pay is shown", passed),
    ]),
  )
  assert_eq(flow.verdict, Red)
  let total = flow.findings[0]
  assert_eq(total.outcome, Some(Failed))
  assert_eq(total.expected, Some("\"$20\""))
  assert_eq(total.actual, Some("\"$10\""))
  assert_eq(
    total.message,
    Some("Error: expect(locator).toHaveText(expected) failed"),
  )
  assert_eq(flow.cutoff, None)
}

///|
test "against the last record: fixed and regressed" {
  let last : @ledger.Replay = {
    commit: "c1",
    verdict: Red,
    pictures: [],
    findings: [
      { id: "cart-total", outcome: Failed, commit: "c1", red: Some("c1"), },
      { id: "pay-shown", outcome: Passed, commit: "c1", red: None, },
    ],
    target: None,
    runtime: None,
  }
  let (flow, _) = replay(
    Some(last),
    report([
      ("[finding:cart-total] the total follows", passed),
      ("[finding:pay-shown] pay is shown", asserted),
    ]),
  )
  assert_eq(flow.findings.map(f => (f.id, f.since_last)), [
    ("cart-total", Fixed),
    ("pay-shown", Regressed),
  ])
}

///|
test "an action failed: cutoff, and the findings it kept from running keep their last result" {
  let last : @ledger.Replay = {
    commit: "c1",
    verdict: Green,
    pictures: [],
    findings: [{ id: "cart-total", outcome: Passed, commit: "c1", red: None, }],
    target: None,
    runtime: None,
  }
  let (flow, record) = replay(
    Some(last),
    report([
      ("[finding:cart-total] the total follows", broke),
      ("[finding:pay-shown] pay is shown", passed),
    ]),
  )
  assert_eq(flow.verdict, Cutoff)
  assert_eq(
    flow.cutoff,
    Some({
      title: "[finding:cart-total] the total follows",
      message: "TimeoutError: locator.click: Timeout 100ms exceeded.",
    }),
  )
  assert_eq(flow.findings[0].outcome, None)
  assert_eq(flow.findings[0].since_last, Unknown)
  assert_eq(record.findings, [
    { id: "cart-total", outcome: Passed, commit: "c1", red: None, },
    { id: "pay-shown", outcome: Passed, commit: "c2", red: None, },
  ])
}

///|
test "a test out of time is cut off too, and a skipped one says nothing of its finding" {
  let (flow, _) = replay(
    None,
    report([
      ("[finding:cart-total] the total follows", recorded("timed out")),
      ("[finding:pay-shown] pay is shown", recorded("skipped")),
    ]),
  )
  assert_eq(flow.verdict, Cutoff)
  assert_eq(
    flow.cutoff.map(c => c.message),
    Some("Test timeout of 1000ms exceeded."),
  )
  assert_eq(flow.findings.map(f => f.outcome), [None, None])
}

///|
test "a failed assertion that names no finding is red, and answered" {
  let (flow, _) = replay(
    None,
    report([
      ("[finding:cart-total] [finding:pay-shown] the cart", passed),
      ("the footer", asserted),
    ]),
  )
  assert_eq(flow.verdict, Red)
  assert_eq(flow.failures.map(f => f.title), ["the footer"])
}

///|
test "a script that ran no test is cut off, with the report's errors" {
  let (flow, _) = replay(None, unloaded)
  assert_eq(flow.verdict, Cutoff)
  assert_eq(
    flow.cutoff.map(c => c.message),
    Some(
      "SyntaxError: e2e/checkout.spec.ts: Unexpected token (1:6)\nError: No tests found",
    ),
  )
}

///|
test "a product that never came up: setup-failed with its log, no result recorded over the last" {
  let last : @ledger.Replay = {
    commit: "c1",
    verdict: Green,
    pictures: [],
    findings: [{ id: "cart-total", outcome: Passed, commit: "c1", red: None, }],
    target: None,
    runtime: None,
  }
  let (answer, writes) = @core.replayed(
    "c2",
    [(checkout(Some(last)), @core.Run::NotUp(log="listen EADDRINUSE").report())],
    "2026-12-09",
  )
  guard answer is Replayed(replays=[flow], ..) else { fail("not one replay") }
  assert_eq(flow.verdict, SetupFailed)
  assert_eq(flow.log, Some("listen EADDRINUSE"))
  let record : @ledger.Replay = {
    commit: "c2",
    verdict: SetupFailed,
    pictures: [],
    findings: last.findings,
    target: None,
    runtime: None,
  }
  assert_eq(writes, [("qa/flows/checkout/replay.json", ToJson::to_json(record))])
  let (none, _) = @core.replayed(
    "c2",
    [
      (
        checkout(None),
        @core.Run::Ran(
          report=None,
          output="Error: no config",
          up_ms=None,
          runtime=None,
        ).report(),
      ),
    ],
    "2026-12-09",
  )
  guard none is Replayed(replays=[flow], ..) else { fail("not one replay") }
  assert_eq(flow.verdict, SetupFailed)
  assert_true(flow.log.unwrap_or("").contains("Error: no config"))
}

///|
test "a replay answer reads back" {
  let (flow, _) = replay(
    None,
    report([("[finding:cart-total] the total follows", asserted)]),
  )
  let answer = @core.Answer::Replayed(
    commit="c2",
    replays=[flow],
    lightbox=None,
  )
  let back : @core.Answer = @json.from_json(
    @json.parse(ToJson::to_json(answer).stringify()),
  )
  assert_eq(back, answer)
}

///|
test "a tree is dirty by every change but a replay record" {
  let status = " M src/app.ts\u{0}?? qa/flows/checkout/replay.json\u{0}?? notes.txt\u{0}"
  assert_eq(@core.dirty(status), ["src/app.ts", "notes.txt"])
  assert_eq(@core.dirty(""), [])
}

///|
test "the tail of a log is its last lines" {
  assert_eq(@core.tail("a\nb\nc\n", 2), "b\nc")
  assert_eq(@core.tail("a", 5), "a")
}

///|
/// `spec`, a recorded test, its last result lasting `ms`.
fn lasting(spec : Json, ms : Int32) -> Json {
  // A copy: the recorded test is shared.
  let spec = @json.parse(spec.stringify()) catch { _ => abort("not JSON") }
  guard spec is { "tests": [{ "results": [.., Object(result)], .. }], .. } else {
    abort("no result recorded")
  }
  result["duration"] = Json::number(ms.to_double())
  spec
}

///|
test "a replay answers how long its script took and the product took to come up" {
  let (answer, _) = @core.replayed(
    "c2",
    [
      (
        checkout(None),
        @core.Run::Ran(
          report=Some(
            report([
              ("[finding:cart-total] the total follows", lasting(passed, 1200)),
              ("[finding:pay-shown] pay is shown", lasting(asserted, 34)),
            ]),
          ),
          output="",
          up_ms=Some(2500),
          runtime=None,
        ).report(),
      ),
    ],
    "2026-12-09",
  )
  guard answer is Replayed(replays=[flow], ..) else { fail("not one replay") }
  assert_eq((flow.script_ms, flow.up_ms), (Some(1234), Some(2500)))
  let (none, _) = @core.replayed(
    "c2",
    [(checkout(None), @core.Run::NotUp(log="listen EADDRINUSE").report())],
    "2026-12-09",
  )
  guard none is Replayed(replays=[flow], ..) else { fail("not one replay") }
  assert_eq((flow.script_ms, flow.up_ms), (None, None))
}

///|
/// A flow `name` with neither a finding nor a step, its script at
/// `e2e/<name>.spec.ts` when `scripted`, tried as it is when `tried`; and
/// that script's file.
fn planned(
  name : String,
  scripted~ : Bool = true,
  tried~ : Bool = true,
) -> (@ledger.Entry, @ledger.File) {
  let path = "e2e/\{name}.spec.ts"
  let text = "test('\{name}')"
  let entry : @ledger.Entry = {
    flow: {
      name,
      title: name,
      description: "d",
      order: None,
      engine: Playwright,
      script: if scripted {
        Some(path)
      } else {
        None
      },
      steps: [],
      target: None,
      needs: [],
    },
    findings: [],
    decisions: [],
    replay: None,
    trial: if tried {
      Some(@ledger.Trial::of(text))
    } else {
      None
    },
  }
  (entry, { path, text: Some(text), })
}

///|
/// What `plan` answers `request` of a ledger of `flows`: the names of the
/// flows it runs, or the codes of its refusal.
fn plan_of(
  request : @core.Request,
  flows : Array[(@ledger.Entry, @ledger.File)],
) -> Result[Array[String], Array[String]] {
  let tree : @ledger.Tree = { exists: true, files: [], flows_file: None, }
  let ledger : @ledger.Ledger = {
    entries: FixedArray::from_array(flows.map(f => f.0)),
    language: None,
    problems: [],
  }
  let scripts = FixedArray::from_array(flows.map(f => f.1))
  match @core.plan(request, tree, ledger, scripts) {
    Ok(entries) => Ok(entries.map(e => e.flow.name))
    Err(answer) => Err(codes(answer))
  }
}

///|
test "a replay runs the flows named, once each, else every flow with a script" {
  let replay = (flows : Array[String]) => {
    @core.Request::Replay(
      flows=FixedArray::from_array(flows),
      up_timeout=@core.UpTimeout::new(60),
      lightbox=false,
      dir=".",
    )
  }
  let ledger = [planned("a"), planned("b"), planned("draft", scripted=false)]
  assert_eq(plan_of(replay([]), ledger), Ok(["a", "b"]))
  assert_eq(plan_of(replay(["b", "a", "b"]), ledger), Ok(["b", "a"]))
  assert_eq(plan_of(replay(["a", "nope"]), ledger), Err(["no_flow"]))
  assert_eq(plan_of(replay(["draft"]), ledger), Err(["no_script"]))
  // A script never tried breaks a rule a replay keeps, and a trial does not.
  let untried = [planned("a"), planned("c", tried=false)]
  assert_eq(plan_of(replay(["a"]), untried), Err(["untried"]))
  let trial = @core.Request::Explore(
    verb=Done(flow="c", cutoff=None, up_timeout=@core.UpTimeout::new(60)),
    dir=".",
  )
  assert_eq(plan_of(trial, untried), Ok(["c"]))
  // Pictures for lightbox go with a `lightbox.flows.json` of the flows.
  let lightbox = @core.Request::Replay(
    flows=["a"],
    up_timeout=@core.UpTimeout::new(60),
    lightbox=true,
    dir=".",
  )
  assert_eq(plan_of(lightbox, ledger), Err(["flows_file"]))
}
