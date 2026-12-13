///|
/// `checkout` whose defect `cart-total` was last seen red on `red`, and
/// whose history is `history` after its `open`.
fn seen_red(
  red : String?,
  history~ : Array[@ledger.Change] = [],
) -> @ledger.Entry {
  let entry = checkout(
    red.map(red => {
      commit: red,
      verdict: Red,
      findings: [
        { id: "cart-total", outcome: Failed, commit: red, red: Some(red), },
      ],
      pictures: [],
      target: None,
      runtime: None,
    }),
  )
  let total = entry.findings[0]
  let findings = entry.findings.copy()
  findings[0] = {
    ..total,
    history: FixedArray::from_array([..total.history, ..history]),
  }
  { ..entry, findings, }
}

///|
/// What `fix done` judges of `entry`'s defect from a replay on `c2` that
/// saw `result` for it.
fn fix_done(
  entry : @ledger.Entry,
  result : Json,
) -> (@core.Answer, Array[@core.Write]) {
  @core.fix_done(
    entry,
    entry.findings[0],
    "c2",
    Ran(
      report=Some(
        report([
          ("[finding:cart-total] the total follows", result),
          ("[finding:pay-shown] pay is shown", passed),
        ]),
      ),
      output="",
      up_ms=None,
      runtime=None,
    ),
    "2026-12-09",
  )
}

///|
/// The file of `writes` at `path`, read back.
fn[T : @json.FromJson] written(
  writes : Array[@core.Write],
  path : String,
) -> T? raise {
  match writes.iter().find_first(w => w.0 == path) {
    Some((_, json)) => Some(@json.from_json(json))
    None => None
  }
}

///|
let filed : @ledger.Change = {
  status: Filed,
  at: "2026-12-08",
  issue: Some("shop#3"),
  reason: None,
}

///|
test "fix done is refused without a red on an earlier commit or while still red" {
  let unproven = (entry : @ledger.Entry, earlier : Bool) => {
    codes(
      @core.unproven(
        "checkout",
        entry.findings[0],
        entry.red("cart-total"),
        "c2",
        earlier,
      ).unwrap_or(Doctor(findings=[])),
    )
  }
  assert_eq(unproven(seen_red(None), false), ["no_red"])
  assert_eq(unproven(seen_red(Some("c2")), false), ["still_red"])
  assert_eq(unproven(seen_red(Some("c9")), false), ["no_red"])
  assert_eq(unproven(seen_red(Some("c1")), true), [])
  let (answer, writes) = fix_done(seen_red(Some("c1")), asserted)
  assert_eq(codes(answer), ["still_red"])
  assert_eq(writes.map(w => w.0), ["qa/flows/checkout/replay.json"])
  let record : @ledger.Replay? = written(
    writes, "qa/flows/checkout/replay.json",
  )
  assert_eq(
    record.map(r => r.findings[0]),
    Some({ id: "cart-total", outcome: Failed, commit: "c2", red: Some("c2"), }),
  )
}

///|
test "fix done is accepted on red then green: fixed and its replay recorded" {
  let (answer, writes) = fix_done(seen_red(Some("c1"), history=[filed]), passed)
  guard answer is Fixed(finding~, replay~) else { fail("not fixed") }
  assert_eq((finding.flow, finding.finding.status()), ("checkout", Fixed))
  assert_eq(replay.findings[0].since_last, Fixed)
  assert_eq(writes.map(w => w.0), [
    "qa/flows/checkout/replay.json", "qa/flows/checkout/findings/cart-total.json",
  ])
  let fixed : @ledger.Finding? = written(
    writes, "qa/flows/checkout/findings/cart-total.json",
  )
  assert_eq(
    fixed.map(f => f.history.last()),
    Some(Some({ status: Fixed, at: "2026-12-09", issue: None, reason: None, })),
  )
  let record : @ledger.Replay? = written(
    writes, "qa/flows/checkout/replay.json",
  )
  assert_eq(
    record.map(r => r.findings[0]),
    Some({ id: "cart-total", outcome: Passed, commit: "c2", red: Some("c1"), }),
  )
  let back : @core.Answer = @json.from_json(
    @json.parse(ToJson::to_json(answer).stringify()),
  )
  assert_eq(back, answer)
}

///|
test "a filed defect turns fixed when a replay sees it green" {
  let replayed = (result : Json) => {
    @core.replayed(
      "c2",
      [
        (
          seen_red(Some("c1"), history=[filed]),
          @core.Run::Ran(
            report=Some(
              report([
                ("[finding:cart-total] the total follows", result),
                ("[finding:pay-shown] pay is shown", passed),
              ]),
            ),
            output="",
            up_ms=None,
            runtime=None,
          ).report(),
        ),
      ],
      "2026-12-09",
    ).1
  }
  let green = replayed(passed)
  let fixed : @ledger.Finding? = written(
    green, "qa/flows/checkout/findings/cart-total.json",
  )
  assert_eq(fixed.map(f => f.status()), Some(Fixed))
  assert_eq(replayed(asserted).map(w => w.0), ["qa/flows/checkout/replay.json"])
  // An open defect seen green is not fixed by a replay: `fix done` says so.
  let open = @core.replayed(
      "c2",
      [
        (
          seen_red(Some("c1")),
          @core.Run::Ran(
            report=Some(
              report([("[finding:cart-total] the total follows", passed)]),
            ),
            output="",
            up_ms=None,
            runtime=None,
          ).report(),
        ),
      ],
      "2026-12-09",
    ).1
  assert_eq(open.map(w => w.0), ["qa/flows/checkout/replay.json"])
}

///|
test "fix filed records its issue once; only an open defect is filed" {
  let file = (entry : @ledger.Entry, id : String, issue : String) => {
    @core.record(
      Fix(verb=Filed(flow="checkout", id~, issue~), dir="."),
      { entries: [entry], language: None, problems: [], },
      "2026-12-08",
    )
  }
  let (answer, writes) = file(seen_red(None), "cart-total", "shop#3")
  guard answer is Recorded(finding~) else { fail("not recorded") }
  assert_eq(finding.finding.history.last(), Some(filed))
  assert_eq(writes.length(), 1)
  let (again, writes) = file(
    seen_red(None, history=[filed]),
    "cart-total",
    "shop#3",
  )
  assert_true(again is Recorded(_))
  assert_eq(writes, [])
  let fixed : @ledger.Change = { ..filed, status: Fixed, issue: None, }
  let (answer, writes) = file(
    seen_red(None, history=[fixed]),
    "cart-total",
    "shop#3",
  )
  assert_eq((codes(answer), writes), (["not_open"], []))
  let (answer, _) = file(seen_red(None), "pay-shown", "shop#3")
  assert_eq(codes(answer), ["not_open"])
  assert_eq(@core.issue("shop#3"), Ok("shop#3"))
  assert_true(@core.issue("#3") is Err(_))
  assert_true(@core.issue("shop#") is Err(_))
  assert_true(@core.issue("shop 3") is Err(_))
}

///|
test "a replay record keeps the last commit that saw each finding red" {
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
  let (_, record) = replay(
    Some(last),
    report([
      ("[finding:cart-total] the total follows", passed),
      ("[finding:pay-shown] pay is shown", asserted),
    ]),
  )
  assert_eq(record.findings, [
    { id: "cart-total", outcome: Passed, commit: "c2", red: Some("c1"), },
    { id: "pay-shown", outcome: Failed, commit: "c2", red: Some("c2"), },
  ])
}
