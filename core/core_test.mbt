///|
/// `value` written as JSON, then read back.
fn[T : ToJson + @json.FromJson] round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(ToJson::to_json(value).stringify()))
}

///|
test "a request is its command under `command`, its verb under `verb`" {
  let doctor = @core.Request::Doctor(dir=".")
  assert_eq(
    ToJson::to_json(doctor).stringify(),
    "{\"command\":\"doctor\",\"dir\":\".\"}",
  )
  let show = @core.Request::Flow(verb=Show(flow="checkout"), dir="p")
  assert_eq(
    ToJson::to_json(show).stringify(),
    "{\"command\":\"flow\",\"verb\":\"show\",\"flow\":\"checkout\",\"dir\":\"p\"}",
  )
  let all = @core.Request::Finding(
    verb=List(flow=None, kind=None, open=false),
    dir="p",
  )
  assert_eq(
    ToJson::to_json(all).stringify(),
    "{\"command\":\"finding\",\"verb\":\"list\",\"flow\":null,\"kind\":null,\"open\":false,\"dir\":\"p\"}",
  )
  for
    request in [
      doctor,
      show,
      all,
      @core.Request::Check(dir=".", open=false),
      @core.Request::Check(dir=".", open=true),
      @core.Request::Fix(
        verb=Done(flow="checkout", id="a", up_timeout=@core.UpTimeout::new(60)),
        dir=".",
      ),
      @core.Request::Fix(
        verb=Filed(flow="checkout", id="a", issue="shop#3"),
        dir=".",
      ),
      @core.Request::Flow(verb=List, dir="."),
      @core.Request::Finding(
        verb=List(flow=Some("checkout"), kind=Some(Suggestion), open=true),
        dir=".",
      ),
      @core.Request::Finding(
        verb=Add(flow="checkout", id="a", kind=Defect, edit=finding_edit),
        dir=".",
      ),
      @core.Request::Finding(
        verb=Update(flow="checkout", id="a", edit=finding_edit),
        dir=".",
      ),
      @core.Request::Finding(
        verb=Withdraw(flow="checkout", id="a", why="w"),
        dir=".",
      ),
      @core.Request::Explore(
        verb=Begin(flow="checkout", edit={
          title: Some("t"),
          description: None,
          engine: Some(Appium),
          script: Some("e2e/a.ts"),
          steps: Some([
            { name: "n", description: "d", screen: "cart", state: "empty", },
          ]),
          order: Some(3),
          target: None,
          accept: None,
          needs: None,
        }),
        dir=".",
      ),
      @core.Request::Explore(
        verb=Done(
          flow="checkout",
          cutoff=Some((Revamp, "b")),
          up_timeout=@core.UpTimeout::new(60),
        ),
        dir=".",
      ),
      @core.Request::Replay(
        flows=["checkout"],
        up_timeout=@core.UpTimeout::new(60),
        lightbox=true,
        dir=".",
      ),
      @core.Request::Explore(
        verb=Review(
          flow="checkout",
          timeout="2h",
          up_timeout=@core.UpTimeout::new(60),
        ),
        dir=".",
      ),
      @core.Request::Explore(
        verb=Record(
          flow="checkout",
          trace="trace.json",
          finding="a",
          session=Some("s"),
          substitutes=[{ target: "name", text: "Ada", }],
        ),
        dir=".",
      ),
      @core.Request::Explore(
        verb=Recording(
          flow="checkout",
          recording="-",
          finding="a",
          edit={
            title: Some("t"),
            description: None,
            engine: None,
            script: None,
            steps: None,
            order: None,
            target: None,
            accept: None,
            needs: None,
          },
          substitutes=[],
        ),
        dir=".",
      ),
      @core.Request::Flow(
        verb=Import(file="lightbox.flows.json", engine=Appium),
        dir=".",
      ),
      @core.Request::LightboxFlows(language=None, dir="."),
      @core.Request::LightboxFlows(language=Some("zh-Hans"), dir="."),
      @core.Request::Ios(
        verb=Start(up_timeout=@core.UpTimeout::new(60)),
        dir=".",
      ),
      @core.Request::Ios(verb=Stop, dir="."),
      @core.Request::Ios(verb=Look(quality=Medium), dir="."),
      @core.Request::Ios(verb=BuildWda, dir="."),
    ] {
    assert_eq(round_trip(request), request)
  }
}

///|
let session : @core.Session = {
  id: "s1",
  udid: "U1",
  holder: 7,
  appium: 8,
  appium_port: 4723,
  product: 9,
  product_port: 8080,
  cache: "/c",
}

///|
let finding_edit : @core.FindingEdit = {
  severity: Some(P1),
  should_hold: None,
  seen: Some("s"),
  repro: Some(["r"]),
}

///|
let flow : @ledger.Flow = {
  name: "checkout",
  title: "Check out",
  order: Some(2),
  description: "A shopper buys what is in the cart",
  engine: Playwright,
  script: Some("e2e/checkout.spec.ts"),
  steps: [
    {
      name: "Open the cart",
      description: "Two items",
      screen: "cart",
      state: "two items",
    },
  ],
  target: None,
  needs: [],
}

///|
let finding : @ledger.Finding = {
  id: "cart-total",
  kind: Defect,
  severity: Some(P2),
  should_hold: "The total follows the quantity",
  seen: "It does not",
  repro: ["add two items"],
  history: [
    { status: Open, at: "2026-12-07", issue: None, reason: None, },
    { status: Filed, at: "2026-12-08", issue: Some("shop#3"), reason: None, },
  ],
}

///|
test "an answer is its fields alone, and reads back" {
  let found = @core.Answer::Doctor(findings=[{ finding: "f", fix: "x", }])
  assert_eq(
    ToJson::to_json(found).stringify(),
    "{\"findings\":[{\"finding\":\"f\",\"fix\":\"x\"}]}",
  )
  let refused = @core.Answer::usage("no command `x`")
  assert_eq(
    ToJson::to_json(refused).stringify(),
    "{\"error\":\"no command `x`\",\"faults\":[{\"code\":\"usage\",\"message\":\"no command `x`\",\"fix\":\"run `trot-cli --help`, then the command with what it takes\"}]}",
  )
  let checked = @core.Answer::Checked(flows=1, findings=2, decisions=0)
  assert_eq(
    ToJson::to_json(checked).stringify(),
    "{\"checked\":{\"flows\":1,\"findings\":2,\"decisions\":0}}",
  )
  for
    answer in [
      found,
      refused,
      checked,
      @core.Answer::Flows(flows=[flow]),
      @core.Answer::Flow(entry={
        flow,
        findings: [finding],
        decisions: [],
        replay: Some({
          commit: "c1",
          verdict: Red,
          findings: [
            {
              id: "cart-total",
              outcome: Failed,
              commit: "c1",
              red: Some("c1"),
            },
          ],
          pictures: [
            {
              step: "Open the cart",
              path: "p.png",
              version: 2,
              environment: None,
            },
          ],
          target: None,
          runtime: None,
        }),
        trial: Some({ script: "fnv1a64:1", }),
      }),
      @core.Answer::Reviewed(review="{\"feedback\":[],\"summaries\":[]}"),
      @core.Answer::Replayed(
        commit="c1",
        replays=[],
        lightbox=Some({
          batch: Some(3),
          pictures: [
            {
              flow: "checkout",
              step: "Open the cart",
              path: "p.png",
              version: 2,
              outcome: "changed",
            },
          ],
          missing: [{ flow: "checkout", step: "Pay", }],
        }),
      ),
      @core.Answer::Recorded(finding={ flow: "checkout", finding, }),
      @core.Answer::Session(session=Some(session)),
      @core.Answer::Session(session=None),
      @core.Answer::Screen(screen={
        app: "dev.counter",
        picture: "/c/screen.jpg",
        elements: [
          {
            n: 1,
            kind: "Button",
            id: None,
            label: Some("Add"),
            value: None,
            inside: None,
            rect: { x: 1, y: 2, width: 3, height: 4, },
            find: None,
            tap: Some([2, 4]),
          },
        ],
      }),
      @core.Answer::Wda(path="/c/wda/1-27B52", built=true),
      @core.Answer::Findings(findings=[{ flow: "checkout", finding, }]),
      @core.Answer::broken(".", [
        { rule: StrayFile, file: "qa/x.png", message: "m", fix: "f", },
      ]),
    ] {
    assert_eq(round_trip(answer), answer)
  }
}

///|
test "a refusal exits with its code, an answer 0" {
  assert_eq(@core.Answer::usage("x").exit_code().get(), 2)
  assert_eq(
    @core.Answer::broken(".", [
      { rule: Schema, file: "f", message: "m", fix: "x", },
    ])
    .exit_code()
    .get(),
    @core.ledger_exit,
  )
  assert_eq(@core.Refusal::NoFlow.exit_code().get(), 4)
  assert_eq(@core.Refusal::NotCommitted.exit_code().get(), 5)
  assert_eq(@core.Refusal::NoScript.exit_code().get(), 6)
  let codes = [
    (@core.Refusal::NoFinding, 4),
    (FindingExists, 7),
    (FlowExists, 7),
    (NotOpen, 7),
    (CutoffUndecided, 8),
    (TrialFailed, 9),
    (NotAsserted, 9),
    (AssertionUnnamed, 9),
    (NeverRed, 9),
    (NoRed, 10),
    (StillRed, 10),
    (Lightbox, 11),
  ]
  for code in codes {
    assert_eq(code.0.exit_code().get(), code.1, msg=@help.Table::code(code.0))
  }
  assert_eq(@core.Answer::Doctor(findings=[]).exit_code().get(), 0)
}

///|
test "every rule of the ledger is a refusal code" {
  let codes = @core.Refusal::all().map(r => @help.Table::code(r))
  assert_eq(codes[:2].to_owned(), ["usage", "no_flow"])
  for rule in @ledger.Rule::all() {
    assert_true(codes.contains(@help.Table::code(rule)))
  }
}
