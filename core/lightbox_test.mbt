///|
/// The recorded test that attached a picture, with one of each of `steps`.
fn pictured(steps : Array[String]) -> Json {
  let spec = recorded("pictured")
  guard spec is { "tests": [{ "results": [Object(result)], .. }], .. } &&
    result["attachments"] is [Object(shot)] else {
    abort("not one picture")
  }
  result["attachments"] = Json::array(
    steps.map(step => {
      let shot = shot.copy()
      shot["name"] = Json::string("[step:\{step}]")
      Json::object(shot)
    }),
  )
  spec
}

///|
test "a replay hands one picture per step reached and records its path and version" {
  let before : @ledger.Pictured = {
    step: "Pay",
    path: "old.png",
    version: 4,
    environment: None,
  }
  let entry = checkout(
    Some({
      commit: "c1",
      verdict: Green,
      findings: [],
      pictures: [
        before,
        { step: "Gone", path: "gone.png", version: 1, environment: None, },
      ],
      target: None,
      runtime: None,
    }),
  )
  let run = @core.Run::Ran(
    report=Some(
      report([
        ("a", pictured(["Open", "Nope"])),
        ("b", pictured(["Open", "Back"])),
      ]),
    ),
    output="",
    up_ms=None,
    runtime=None,
  )
  let (pictures, missing) = @core.pictures([(entry, run.report())])
  // `Open` and `Back` are one screen state: each has a path of its own.
  assert_eq(pictures.map(p => (p.step.name, p.path)), [
    ("Open", "checkout/cart-two.png"),
    ("Back", "checkout/cart-two~2.png"),
  ])
  let added : Json = {
    "batch": 7,
    "images": [
      {
        "path": ".trot-cli/lightbox/checkout/cart-two.png",
        "outcome": "changed",
        "version": 3,
      },
      {
        "path": ".trot-cli/lightbox/checkout/cart-two~2.png",
        "outcome": "new",
        "version": 1,
      },
    ],
  }
  let handed = @core.handed(pictures, missing, Some(added))
  assert_eq(handed.batch, Some(7))
  assert_eq(handed.pictures.map(p => (p.step, p.version, p.outcome)), [
    ("Open", 3, "changed"),
    ("Back", 1, "new"),
  ])
  assert_eq(handed.missing, [{ flow: "checkout", step: "Pay", }])
  let (_, writes) = @core.replayed(
    "c2",
    [(entry, run.report())],
    "2026-12-09",
    handed~,
  )
  guard writes is [(_, record)] else { fail("not one record") }
  let record : @ledger.Replay = @json.from_json(record)
  assert_eq(record.pictures, [
    {
      step: "Open",
      path: ".trot-cli/lightbox/checkout/cart-two.png",
      version: 3,
      environment: None,
    },
    before,
    {
      step: "Back",
      path: ".trot-cli/lightbox/checkout/cart-two~2.png",
      version: 1,
      environment: None,
    },
  ])
}

///|
test "what lightbox refuses is answered with its own message and fix" {
  let refused =
    #|{"error": "no remote", "faults": [{"code": "no_origin", "message": "no remote", "fix": "add one"}]}
  guard @core.lightbox_answer(1, refused) is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_eq(fault, {
    code: Lightbox,
    message: "lightbox: no remote",
    fix: "add one",
  })
  assert_true(@core.lightbox_answer(0, "") is Err(_))
}

///|
test "a review whose run pictured no step is refused with why it pictured none" {
  let entry = checkout(None)
  let why = run => {
    guard @core.nothing_pictured(entry, run) is Refused(faults=[fault], ..) else {
      fail("not one fault")
    }
    assert_eq(fault.code, Lightbox)
    let said = "lightbox: the run of `e2e/checkout.spec.ts` pictured no step to review: "
    guard fault.message.strip_prefix(said) is Some(why) else {
      fail(fault.message)
    }
    why.to_owned()
  }
  // The product never came up: its log says why.
  assert_eq(
    why(@core.Run::NotUp(log="port 3000 is taken")),
    "port 3000 is taken",
  )
  // A test broke before it pictured anything: where it was cut off.
  let cut = why(
    @core.Run::Ran(
      report=Some(report([("a", broke)])),
      output="",
      up_ms=None,
      runtime=None,
    ),
  )
  assert_true(cut.has_prefix("cut off in `a`: "), msg=cut)
  // Every test passed, and none attached a picture.
  assert_eq(
    why(
      @core.Run::Ran(
        report=Some(report([("a", passed)])),
        output="",
        up_ms=None,
        runtime=None,
      ),
    ),
    "no test attached a picture named `[step:<name>]`",
  )
}

///|
test "the flow file is neither written from a ledger without a flow nor imported into one that does not read" {
  let empty : @ledger.Ledger = { entries: [], language: None, problems: [], }
  guard @core.lightbox_flows("shop", empty, Some("de"))
    is (Refused(faults=[fault], ..), []) else {
    fail("written")
  }
  assert_eq(fault.code, NoFlow)
  let broken = {
    ..empty,
    problems: [
      { rule: StrayFile, file: "qa/a.png", message: "stray", fix: "delete it", },
    ],
  }
  let file = "{\"kind\": \"lightbox.flows\", \"version\": 1, \"flows\": [{\"name\": \"Pay\", \"description\": \"d\", \"steps\": [{\"name\": \"n\", \"description\": \"d\", \"screen\": \"s\", \"state\": \"t\"}]}]}"
  let imported = (ledger : @ledger.Ledger) => {
    @core.import_flows("shop", ledger, "flows.json", Some(file), Playwright)
  }
  guard imported(broken) is (Refused(faults=[fault], ..), []) else {
    fail("imported")
  }
  assert_eq(fault.code, Ledger(StrayFile))
  // No ledger yet is none broken: the import makes it.
  let none = {
    ..empty,
    problems: [
      { rule: NoLedger, file: "qa/", message: "none", fix: "explore", },
    ],
  }
  guard imported(none) is (Flows(flows=[flow]), [_]) else {
    fail("not imported")
  }
  assert_eq(flow.title, "Pay")
}
