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
/// A Playwright JSON report of `e2e/checkout.spec.ts`, its tests each
/// `(title, result)`, a result's JSON as Playwright writes it.
fn report(tests : Array[(String, String)]) -> String {
  let specs = tests.map(t => {
    "{\"title\": \"\{t.0}\", \"file\": \"e2e/checkout.spec.ts\", \"tests\": [{\"results\": [\{t.1}]}]}"
  })
  "{\"suites\": [{\"title\": \"e2e/checkout.spec.ts\", \"file\": \"e2e/checkout.spec.ts\", \"specs\": [\{specs.join(", ")}]}], \"errors\": []}"
}

///|
let passed : String = "{\"status\": \"passed\"}"

///|
/// A result whose `expect` did not hold, coloured as Playwright writes it.
let asserted : String =
  #|{"status": "failed", "error": {"message": "Error: \u001b[2mexpect(\u001b[22mlocator).toHaveText(expected) failed\n\nLocator:  locator('#total')\nExpected: \u001b[32m\"$20\"\u001b[39m\nReceived: \u001b[31m\"$10\"\u001b[39m\n"}}

///|
let broke : String =
  #|{"status": "timedOut", "error": {"message": "TimeoutError: locator.click: Timeout 1000ms exceeded.\nCall log: …"}}

///|
/// The one flow's replay `report` answers, and its record.
fn replay(
  last : @ledger.Replay?,
  report : String,
) -> (@core.FlowReplay, @ledger.Replay) {
  let (answer, writes) = @core.replayed(
    "c2",
    @core.reports(
      [checkout(last)],
      @core.Run::Ran(report=Some(report), output=""),
    ),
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
      message: "TimeoutError: locator.click: Timeout 1000ms exceeded.",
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
  let report =
    #|{"suites": [], "errors": [{"message": "SyntaxError: e2e/checkout.spec.ts: Unexpected token"}]}
  let (flow, _) = replay(None, report)
  assert_eq(flow.verdict, Cutoff)
  assert_eq(
    flow.cutoff.map(c => c.message),
    Some("SyntaxError: e2e/checkout.spec.ts: Unexpected token"),
  )
}

///|
test "a product that never came up: setup-failed with its log, no result recorded over the last" {
  let last : @ledger.Replay = {
    commit: "c1",
    verdict: Green,
    pictures: [],
    findings: [{ id: "cart-total", outcome: Passed, commit: "c1", red: None, }],
  }
  let (answer, writes) = @core.replayed(
    "c2",
    @core.reports(
      [checkout(Some(last))],
      @core.Run::NotUp(log="listen EADDRINUSE"),
    ),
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
  }
  assert_eq(writes, [("qa/flows/checkout/replay.json", ToJson::to_json(record))])
  let (none, _) = @core.replayed(
    "c2",
    @core.reports(
      [checkout(None)],
      @core.Run::Ran(report=None, output="Error: no config"),
    ),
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
