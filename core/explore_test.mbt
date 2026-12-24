///|
/// What recording `verb` on a ledger of `entry` answers and writes.
fn record(
  verb : @core.FindingVerb,
  entry : @ledger.Entry,
) -> (@core.Answer, Array[@core.Write]) {
  @core.record(
    Finding(verb~, dir="."),
    { entries: [entry], language: None, problems: [], },
    "2026-12-08",
  )
}

///|
/// The codes `answer` refuses with; none when it does not.
fn codes(answer : @core.Answer) -> Array[String] {
  match answer {
    Refused(faults~, ..) =>
      faults.iter().map(f => @help.Table::code(f.code)).to_array()
    _ => []
  }
}

///|
let no_edit : @core.FindingEdit = {
  severity: None,
  should_hold: None,
  seen: None,
  repro: None,
}

///|
test "a finding added again as it is writes nothing, otherwise it is refused" {
  let same : @core.FindingEdit = {
    severity: Some(P2),
    should_hold: Some("s"),
    seen: Some("x"),
    repro: Some(["r"]),
  }
  let add = (edit : @core.FindingEdit, id : String) => {
    record(Add(flow="checkout", id~, kind=Defect, edit~), checkout(None))
  }
  let (answer, writes) = add(same, "cart-total")
  assert_true(answer is Recorded(_))
  assert_eq(writes, [])
  let (answer, writes) = add({ ..same, seen: Some("y"), }, "cart-total")
  assert_eq((codes(answer), writes), (["finding_exists"], []))
  let (answer, writes) = add({ ..same, severity: None, seen: None, }, "new")
  assert_eq((codes(answer), writes), (["usage"], []))
  guard answer is Refused(error~, ..) else { fail("not refused") }
  assert_true(
    error.contains("`seen` is empty; a defect has no `severity`"),
    msg=error,
  )
}

///|
test "a finding is updated field by field, and withdrawn once with its reason" {
  let entry = checkout(None)
  let edit = { ..no_edit, severity: Some(P1), }
  let (answer, writes) = record(
    Update(flow="checkout", id="cart-total", edit~),
    entry,
  )
  guard answer is Recorded(finding={ finding, .. }) else { fail("refused") }
  assert_eq(finding, { ..entry.findings[0], severity: Some(P1), })
  assert_eq(writes.map(w => w.0), ["qa/flows/checkout/findings/cart-total.json"])
  let withdraw : @core.FindingVerb = Withdraw(
    flow="checkout",
    id="cart-total",
    why="a test price",
  )
  let (answer, _) = record(withdraw, entry)
  guard answer is Recorded(finding={ finding, .. }) else { fail("refused") }
  assert_eq(
    finding.history.last(),
    Some({
      status: Withdrawn,
      at: "2026-12-08",
      issue: None,
      reason: Some("a test price"),
    }),
  )
  let (_, again) = record(withdraw, { ..entry, findings: [finding], })
  assert_eq(again, [])
  let (missing, _) = record(
    Update(flow="checkout", id="ghost", edit=no_edit),
    entry,
  )
  assert_eq(codes(missing), ["no_finding"])
}

///|
test "a flow cut off in its last replay is done only with why, kept as a decision" {
  let cut = checkout(
    Some({
      commit: "0123456789abcdef",
      verdict: Cutoff,
      findings: [],
      pictures: [],
      target: None,
      runtime: None,
    }),
  )
  guard @core.cutoff_decision(cut, None) is Err(refused) else {
    fail("not refused")
  }
  assert_eq(codes(refused), ["cutoff_undecided"])
  let given = Some((@core.Cause::Revamp, "the cart was redesigned"))
  guard @core.cutoff_decision(cut, given) is Ok(Some(decision)) else {
    fail("no decision")
  }
  assert_eq(
    (decision.id, decision.chose, decision.because),
    ("cutoff-0123456789ab", "revamp", "the cart was redesigned"),
  )
  assert_eq(
    @core.cutoff_decision({ ..cut, decisions: [decision], }, None),
    Ok(None),
  )
  assert_eq(@core.cutoff_decision(checkout(None), None), Ok(None))
  guard @core.cutoff_decision(checkout(None), given) is Err(refused) else {
    fail("not refused")
  }
  assert_eq(codes(refused), ["usage"])
}

///|
test "a trial cut off or whose product did not run is refused with why" {
  let cut : @core.Run = Ran(
    report=Some(report([("[finding:cart-total] the total follows", broke)])),
    output="",
    up_ms=None,
    runtime=None,
  )
  let entry = checkout(None)
  for
    run in [
      (cut, "locator.click: Timeout"),
      (@core.Run::NotUp(log="EADDRINUSE"), "EADDRINUSE"),
    ] {
    let plain = @core.PlainRun::new(entry, run.0)
    assert_eq(plain.inversions(), 0)
    let (answer, writes) = @core.tried(entry, "", plain, [], None)
    assert_eq((codes(answer), writes), (["trial_failed"], []))
    guard answer is Refused(faults=[fault], ..) else { fail("not one fault") }
    assert_true(fault.message.contains(run.1), msg=fault.message)
  }
}

///|
test "a trial passed is written, and the decision of its cutoff beside it" {
  let entry = { ..checkout(None), findings: [], }
  let ran : @core.Run = Ran(
    report=Some(report([("the shop opens", passed)])),
    output="",
    up_ms=None,
    runtime=None,
  )
  let decision : @ledger.Decision = {
    id: "cutoff-0123456789ab",
    by: "b",
    what: "w",
    options: ["revamp", "broken"],
    chose: "revamp",
    because: "the cart was redesigned",
    undo: "u",
  }
  let plain = @core.PlainRun::new(entry, ran)
  let (answer, writes) = @core.tried(entry, "s", plain, [], Some(decision))
  assert_true(answer is Tried(_), msg=codes(answer).join(","))
  let trial = (
    "qa/flows/checkout/trial.json",
    ToJson::to_json(@ledger.Trial::of("s")),
  )
  assert_eq(writes, [
    trial,
    (
      "qa/flows/checkout/decisions/cutoff-0123456789ab.json",
      ToJson::to_json(decision),
    ),
  ])
  let (_, writes) = @core.tried(entry, "s", plain, [], None)
  assert_eq(writes, [trial])
}

///|
/// A ledger of the flows `a` to `d`, numbered 1 to 4 in lightbox's list.
fn four_flows() -> @ledger.Ledger {
  let entry = checkout(None)
  let entries = ["a", "b", "c", "d"].mapi((i, name) => {
    ..entry,
    flow: { ..entry.flow, name, title: name, order: Some(i + 1), },
  })
  { entries: FixedArray::from_array(entries), language: None, problems: [], }
}

///|
/// The titles lightbox lists of `ledger` after `explore begin` of `flow`
/// with `edit`, its writes applied; and the paths written.
fn begun(
  ledger : @ledger.Ledger,
  flow : String,
  edit : @core.FlowEdit,
) -> (Array[String], Array[String]) raise {
  let (answer, writes) = @core.record(
    Explore(verb=Begin(flow~, edit~), dir="."),
    ledger,
    "2026-12-08",
  )
  assert_true(answer is Flow(_), msg=codes(answer).join(","))
  let entries = ledger.entries.iter().to_array()
  for write in writes {
    let flow : @ledger.Flow = @json.from_json(write.1)
    assert_eq(write.0, "qa/flows/\{flow.name}/flow.json")
    match entries.search_by(entry => entry.flow.name == flow.name) {
      Some(i) => entries[i] = { ..entries[i], flow, }
      None => entries.push({ ..checkout(None), flow, })
    }
  }
  let ledger = { ..ledger, entries: FixedArray::from_array(entries), }
  guard ledger.lightbox_flows() is { "flows": Array(flows), .. } else {
    fail("no flows")
  }
  let titles = flows.map(flow => {
    guard flow is { "name": String(title), .. } else { "" }
    title
  })
  (titles, writes.map(write => write.0))
}

///|
let new_flow : @core.FlowEdit = {
  title: Some("new"),
  description: Some("d"),
  engine: None,
  script: Some("e2e/new.spec.ts"),
  steps: Some([{ name: "n", description: "d", screen: "cart", state: "s", }]),
  order: None,
  target: None,
  accept: None,
  needs: None,
}

///|
test "explore begin places a flow in lightbox's list, moving the others" {
  let path = (name : String) => "qa/flows/\{name}/flow.json"
  // A new flow placed third: those from the third on move one down.
  assert_eq(
    begun(four_flows(), "new", { ..new_flow, order: Some(3), }),
    (["a", "b", "new", "c", "d"], [path("new"), path("c"), path("d")]),
  )
  // A flow the ledger has, moved the same way.
  let moved : @core.FlowEdit = {
    title: None,
    description: None,
    engine: None,
    script: None,
    steps: None,
    order: Some(2),
    target: None,
    accept: None,
    needs: None,
  }
  assert_eq(
    begun(four_flows(), "d", moved),
    (["a", "d", "b", "c"], [path("d"), path("b"), path("c")]),
  )
  // Given no place, a new flow comes last, and no other is written.
  assert_eq(
    begun(four_flows(), "new", new_flow),
    (["a", "b", "c", "d", "new"], [path("new")]),
  )
  // Past the last, last.
  assert_eq(
    begun(four_flows(), "new", { ..new_flow, order: Some(9), }),
    (["a", "b", "c", "d", "new"], [path("new")]),
  )
}

///|
test "--order takes a whole number from 1; a place before the first is first" {
  assert_eq(@core.flow_order("3"), Ok(3))
  for text in ["0", "x", "", "12345"] {
    assert_true(@core.flow_order(text) is Err(_), msg=text)
  }
  assert_eq(
    begun(four_flows(), "c", {
      title: None,
      description: None,
      engine: None,
      script: None,
      steps: None,
      order: Some(0),
      target: None,
      accept: None,
      needs: None,
    }).0,
    ["c", "a", "b", "d"],
  )
}

///|
test "explore begin of a bound flow, given no target, keeps its binding" {
  let ios : @ledger.Target = {
    platform: "ios",
    device_family: "iphone",
    compatibility: false,
  }
  let entry = checkout(None)
  let bound = {
    ..entry,
    flow: { ..entry.flow, engine: Scene, target: Some(ios), },
  }
  let ledger : @ledger.Ledger = {
    entries: FixedArray::from_array([bound]),
    language: None,
    problems: [],
  }
  let (_, writes) = @core.record(
    Explore(
      verb=Begin(flow="checkout", edit={ ..new_flow, steps: None, }),
      dir=".",
    ),
    ledger,
    "2026-12-08",
  )
  guard writes is [(_, written)] else { fail("not one write") }
  let flow : @ledger.Flow = @json.from_json(written)
  assert_eq(flow.target, Some(ios))
  // Given one, the flow is bound to it in place of the old.
  let ipad : @ledger.Target = {
    ..ios,
    platform: "ipados",
    device_family: "ipad",
  }
  let (_, rebound) = @core.record(
    Explore(
      verb=Begin(flow="checkout", edit={
        ..new_flow,
        steps: None,
        target: Some(ipad),
      }),
      dir=".",
    ),
    ledger,
    "2026-12-08",
  )
  guard rebound is [(_, written)] else { fail("not one write") }
  let flow : @ledger.Flow = @json.from_json(written)
  assert_eq(flow.target, Some(ipad))
}

///|
test "explore begin --needs sets what an iOS flow's simulator needs, kept when not given" {
  // What the flow, needing `old`, needs once begun on with `given`.
  let begun = (old : FixedArray[String], given : FixedArray[String]?) => {
    let entry = checkout(None)
    let flow = { ..entry.flow, engine: Appium, needs: old, }
    let edit = { ..new_flow, steps: None, needs: given, }
    @core.record(
      Explore(verb=Begin(flow="checkout", edit~), dir="."),
      { entries: [{ ..entry, flow, }], language: None, problems: [], },
      "2026-12-25",
    ).0
  }
  let photos : FixedArray[String] = ["photos"]
  let cases : Array[
    (FixedArray[String], FixedArray[String]?, FixedArray[String]),
  ] = [
    ([], Some(photos), photos),
    (photos, None, photos),
    (photos, Some([]), []),
  ]
  for c in cases {
    guard begun(c.0, c.1) is Flow(entry~) else { fail("refused") }
    assert_eq(entry.flow.needs, c.2)
  }
  // A list with an empty name in it is refused, not written.
  assert_eq(codes(begun([], Some(["photos", ""]))), ["usage"])
}

///|
test "explore begin --accept opts a bound flow in to compatibility mode, kept when not given; refused without a target" {
  let ios : @ledger.Target = {
    platform: "ios",
    device_family: "iphone",
    compatibility: false,
  }
  let opted = { ..ios, compatibility: true, }
  // What `explore begin` answers of a scene flow bound to `old`.
  let begin = (old : @ledger.Target?, target : @ledger.Target?, accept : Bool?) => {
    let entry = checkout(None)
    let flow = { ..entry.flow, engine: Scene, target: old, }
    @core.record(
      Explore(
        verb=Begin(flow="checkout", edit={
          ..new_flow,
          steps: None,
          target,
          accept,
          needs: None,
        }),
        dir=".",
      ),
      { entries: [{ ..entry, flow, }], language: None, problems: [], },
      "2026-12-08",
    )
  }
  for
    c in [
      (Some(ios), None, Some(true), Some(opted)),
      (Some(opted), None, Some(false), Some(ios)),
      // Kept when not given, a new `--target` among them.
      (Some(opted), Some(ios), None, Some(opted)),
      (None, Some(opted), None, Some(opted)),
      (None, None, None, None),
    ] {
    guard begin(c.0, c.1, c.2).0 is Flow(entry~) else { fail("refused") }
    assert_eq(entry.flow.target, c.3)
  }
  let (refused, writes) = begin(None, None, Some(true))
  assert_eq((codes(refused), writes), (["usage"], []))
  guard refused is Refused(error~, ..) else { fail("not refused") }
  assert_true(error.contains("give `--target"), msg=error)
}
