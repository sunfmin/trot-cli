///|
/// The request `argv` asks for, or why it is refused, as `main` reads it: no
/// process started.
fn asked(argv : Array[String]) -> Result[@core.Request, String] {
  match manual().parse(argv) {
    Run(command, args) => request(command, args)
    Refused(why) => Err(why)
    Answer(_) => Err("help")
  }
}

///|
test "a command's argument missing or another verb's is refused with what it takes" {
  let refusals : Array[(String, String)] = [
    ("explore begin", "`explore` takes `--flow`, the flow it is about"),
    (
      "explore begin --flow cart --basis b --timeout 5m", "`explore begin` takes no `--basis`, `--timeout`",
    ),
    (
      "explore begin --flow cart --steps home|Open|shop", "a step of `--steps` is `<screen>: <state> | <name> | <description>`, not `home|Open|shop`",
    ),
    (
      "explore begin --flow cart --order 0", "`--order` takes a flow's place in the list, a whole number from 1, not `0`",
    ),
    (
      "explore review --flow cart --title t", "`explore review` takes no `--title`",
    ),
    (
      "explore done --flow cart --timeout 5m", "`explore done` takes no `--timeout`",
    ),
    (
      "explore done --flow cart --cutoff broken", "`--cutoff` and `--basis` are given together",
    ),
    (
      "explore done --flow cart --basis b", "`--cutoff` and `--basis` are given together",
    ),
    ("finding list total", "`finding list` takes no finding"),
    ("finding list --severity P1", "`finding list` takes no `--severity`"),
    (
      "finding add --flow cart --kind defect", "`finding add` takes the finding's id and its `--flow`",
    ),
    (
      "finding add total --kind defect", "`finding add` takes the finding's id and its `--flow`",
    ),
    ("finding add total --flow cart", "`finding add` takes `--kind`"),
    (
      "finding add total --flow cart --kind defect --open", "`finding add` takes no `--open`",
    ),
    (
      "finding update total --flow cart --kind defect", "`finding update` takes no `--kind`",
    ),
    (
      "finding withdraw total --flow cart", "`finding withdraw` takes `--why`, its reason",
    ),
    (
      "finding withdraw total --flow cart --seen s --why w", "`finding withdraw` takes no `--seen`",
    ),
    ("fix done total", "`fix done` takes the defect's id and its `--flow`"),
    (
      "fix done total --flow cart --issue shop#3", "`fix done` takes no `--issue`",
    ),
    (
      "fix filed total --flow cart", "`fix filed` takes `--issue`, `<checkout>#<n>`",
    ),
    ("flow list cart", "`flow list` takes no flow"),
    ("flow show cart --engine appium", "`flow show` takes no `--engine`"),
    ("flow import", "`flow import` takes the file, `lightbox.flows.json`"),
    (
      "replay --flow cart,,browse", "`--flow` takes flow names, comma-separated, none empty",
    ),
    (
      "lightbox flows --language zh_Hans", "`--language` is a language tag, such as `en` or `zh-Hans`, not `zh_Hans`",
    ),
    (
      "explore done --flow cart --needs photos", "`explore done` takes no `--needs`",
    ),
    ("ios session", "`ios session` takes `start` or `stop`"),
    ("ios screen start", "`ios screen` takes no action"),
    ("ios wda --quality high", "`ios wda` takes no `--quality`"),
  ]
  for refusal in refusals {
    let (line, why) = refusal
    assert_eq(
      asked(line.split(" ").map(word => word.to_owned()).to_array()),
      Err(why),
      msg=line,
    )
  }
}

///|
/// The edit of `explore begin` that binds a flow to `ios/iphone` and gives
/// `accept`, nothing else.
fn bound(accept : Bool?) -> @core.FlowEdit {
  {
    title: None,
    description: None,
    engine: None,
    script: None,
    steps: None,
    order: None,
    target: @ledger.Target::parse("ios/iphone"),
    accept,
    needs: None,
  }
}

///|
/// The edit of `explore begin` that gives `needs`, nothing else.
fn needing(needs : FixedArray[String]) -> @core.FlowEdit {
  { ..bound(None), target: None, needs: Some(needs), }
}

///|
test "a command's arguments are its request and what is not given its default" {
  let up_timeout = @core.UpTimeout::new(@core.up_timeout_default)
  let requests : Array[(Array[String], @core.Request)] = [
    (
      ["--dir", "shop", "replay", "--flow", "cart, browse", "--lightbox"],
      Replay(flows=["cart", "browse"], up_timeout~, lightbox=true, dir="shop"),
    ),
    (["replay"], Replay(flows=[], up_timeout~, lightbox=false, dir=".")),
    (
      [
        "explore", "done", "--flow", "cart", "--cutoff", "broken", "--basis", "b",
      ],
      Explore(
        verb=Done(flow="cart", cutoff=Some((Broken, "b")), up_timeout~),
        dir=".",
      ),
    ),
    (
      ["explore", "review", "--flow", "cart"],
      Explore(verb=Review(flow="cart", timeout="30m", up_timeout~), dir="."),
    ),
    (
      [
        "finding", "update", "total", "--flow", "cart", "--severity", "P1", "--repro",
        " add a mug \n\nadd another",
      ],
      Finding(
        verb=Update(flow="cart", id="total", edit={
          severity: Some(P1),
          should_hold: None,
          seen: None,
          repro: Some(["add a mug", "add another"]),
        }),
        dir=".",
      ),
    ),
    (
      [
        "explore", "begin", "--flow", "cart", "--title", "Cart", "--engine", "appium",
        "--script", "e2e/cart.spec.ts", "--order", "2", "--steps", " cart : two items | Open the cart | Two items \n\n pay:card|Pay|By card",
      ],
      Explore(
        verb=Begin(flow="cart", edit={
          title: Some("Cart"),
          description: None,
          engine: Some(Appium),
          script: Some("e2e/cart.spec.ts"),
          steps: Some([
            {
              name: "Open the cart",
              description: "Two items",
              screen: "cart",
              state: "two items",
            },
            {
              name: "Pay",
              description: "By card",
              screen: "pay",
              state: "card",
            },
          ]),
          order: Some(2),
          target: None,
          accept: None,
          needs: None,
        }),
        dir=".",
      ),
    ),
    (
      ["explore", "begin", "--flow", "cart"],
      Explore(
        verb=Begin(flow="cart", edit={
          title: None,
          description: None,
          engine: None,
          script: None,
          steps: None,
          order: None,
          target: None,
          accept: None,
          needs: None,
        }),
        dir=".",
      ),
    ),
    (
      ["explore", "begin", "--flow", "cart", "--needs", "photos, push"],
      Explore(
        verb=Begin(flow="cart", edit=needing(["photos", "push"])),
        dir=".",
      ),
    ),
    (
      ["explore", "begin", "--flow", "cart", "--needs", "none"],
      Explore(verb=Begin(flow="cart", edit=needing([])), dir="."),
    ),
    (
      [
        "explore", "begin", "--flow", "cart", "--target", "ios/iphone", "--accept",
        "compatibility",
      ],
      Explore(verb=Begin(flow="cart", edit=bound(Some(true))), dir="."),
    ),
    (
      [
        "explore", "begin", "--flow", "cart", "--target", "ios/iphone", "--accept",
        "device",
      ],
      Explore(verb=Begin(flow="cart", edit=bound(Some(false))), dir="."),
    ),
    (
      ["flow", "import", "flows.json"],
      Flow(verb=Import(file="flows.json", engine=Playwright), dir="."),
    ),
    (["ios", "screen"], Ios(verb=Look(quality=Low), dir=".")),
    (
      ["ios", "screen", "--quality", "high"],
      Ios(verb=Look(quality=High), dir="."),
    ),
  ]
  for expected in requests {
    let (argv, request) = expected
    assert_eq(asked(argv), Ok(request), msg=argv.join(" "))
  }
}

///|
test "a value an argument does not take, or what the parser refuses, is refused pointing at the help of the command given" {
  let refusals : Array[(String, String)] = [
    (
      "explore start --flow cart --engine selenium", "`<verb>` takes `begin`, `done`, `review`, `record`, not `start`; `--engine` takes `playwright`, `appium`, `scene`, not `selenium`; run `trot-cli explore --help`",
    ),
    (
      "explore begin --flow cart --nosuch", "unexpected argument '--nosuch' found; run `trot-cli explore --help`",
    ),
    (
      "nosuch", "unexpected value 'nosuch' found; no more were expected; run `trot-cli --help`",
    ),
  ]
  for refusal in refusals {
    let (line, why) = refusal
    assert_eq(
      asked(line.split(" ").map(word => word.to_owned()).to_array()),
      Err(why),
      msg=line,
    )
  }
}
