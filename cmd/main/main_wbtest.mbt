///|
/// The binary built for native: the path of its executable.
async fn binary() -> String {
  let built = @process.run(
    "moon",
    ["build", "--target", "native", "cmd/main"],
    stdout=Collect,
    stderr=Collect,
  )
  let path = built
    .stdout_text()
    .split("\n")
    .filter_map(line => {
      let line = line.trim()
      if line.has_suffix("main.exe") {
        line.split(" ").to_array().last().map(path => path.to_owned())
      } else {
        None
      }
    })
  guard path.next() is Some(path) else {
    fail("`moon build` named no main.exe: \{built.stdout_text()}")
  }
  path
}

///|
/// What the real binary answers `args`: its exit code, stdout and stderr.
/// `exe` is the binary already built, when a test has it.
async fn run(args : Array[String], exe? : String) -> (Int32, String, String) {
  let exe = match exe {
    Some(exe) => exe
    None => binary()
  }
  let ran = @process.run(
    exe,
    args,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// A flow's definition, as the fixture writes it.
let checkout_flow : String =
  #|{"kind": "trot-cli.flow", "version": 1, "name": "checkout", "title": "Check out", "description": "A shopper buys what is in the cart", "order": null, "engine": "playwright", "script": "e2e/checkout.spec.ts", "steps": [{"name": "Open the cart", "description": "Two items and their total", "screen": "cart", "state": "two items"}]}

///|
let cart_total : String =
  #|{"kind": "trot-cli.finding", "version": 1, "id": "cart-total", "type": "defect", "severity": "P2", "should_hold": "The total follows the quantity", "seen": "The total stays at one item's price", "repro": ["add two items", "open the cart"], "history": [{"status": "open", "at": "2026-12-07", "issue": null, "reason": null}]}

///|
let bigger_button : String =
  #|{"kind": "trot-cli.finding", "version": 1, "id": "bigger-button", "type": "suggestion", "should_hold": "The pay button is easy to hit", "seen": "It is small on a phone", "repro": ["open payment"], "history": [{"status": "open", "at": "2026-12-07"}]}

///|
let revamp_cart : String =
  #|{"kind": "trot-cli.decision", "version": 1, "id": "revamp-cart", "by": "a worker, for the owner", "what": "the new cart is a revamp, not a break", "options": ["revamp", "broken"], "chose": "revamp", "because": "the issue redesigned the cart", "undo": "file the defect"}

///|
let checkout_spec : String =
  #|import { test, expect } from '@playwright/test';
  #|test('[finding:cart-total] the total follows the quantity', async ({ page }) => {
  #|  await test.info().attach('[step:Open the cart]', { body: await page.screenshot(), contentType: 'image/png' });
  #|});

///|
/// `lightbox.flows.json` as the valid product's ledger generates it.
let checkout_flows : String =
  #|{
  #|  "kind": "lightbox.flows",
  #|  "version": 1,
  #|  "flows": [
  #|    {
  #|      "name": "Check out",
  #|      "description": "A shopper buys what is in the cart",
  #|      "steps": [
  #|        {
  #|          "name": "Open the cart",
  #|          "description": "Two items and their total",
  #|          "screen": "cart",
  #|          "state": "two items"
  #|        }
  #|      ]
  #|    }
  #|  ]
  #|}
  #|

///|
/// The files of a product whose ledger keeps every rule and that `doctor`
/// finds nothing in.
fn valid_product() -> Map[String, String] {
  {
    "qa/up.sh": "#!/bin/sh\nexec npm run dev -- --port \"$1\"\n",
    "qa/flows/checkout/flow.json": checkout_flow,
    "qa/flows/checkout/findings/cart-total.json": cart_total,
    "qa/flows/checkout/findings/bigger-button.json": bigger_button,
    "qa/flows/checkout/decisions/revamp-cart.json": revamp_cart,
    "qa/flows/checkout/trial.json": ToJson::to_json(
      @ledger.Trial::of(checkout_spec),
    ).stringify(),
    "e2e/checkout.spec.ts": checkout_spec,
    "lightbox.flows.json": checkout_flows,
    "package.json": "{\"devDependencies\": {\"@playwright/test\": \"1.49.1\"}}",
    "node_modules/@playwright/test/package.json": "{\"name\": \"@playwright/test\", \"version\": \"1.49.1\"}",
  }
}

///|
/// Writes a product in a new temp directory: the valid product with
/// `changes` applied, a `None` removing that file. `qa/up.sh` is executable
/// unless `executable` says not. Answers the directory.
async fn product(
  changes : Array[(String, String?)],
  executable~ : Bool = true,
) -> String {
  let files = valid_product()
  for change in changes {
    match change {
      (path, Some(text)) => files[path] = text
      (path, None) => files.remove(path)
    }
  }
  let dir = @fs.tmpdir(prefix="trot-cli-test-")
  for path, text in files {
    let full = "\{dir}/\{path}"
    if full.rev_find("/") is Some(at) {
      @fs.mkdir(full.clamped_view(end=at), recursive=true, allow_existing=true)
    }
    @fs.write_text(full, text)
  }
  if files.contains("qa/up.sh") {
    @fs.chmod("\{dir}/qa/up.sh", if executable { 0o755 } else { 0o644 })
  }
  dir
}

///|
/// What the binary answers `args` run on the product at `dir`, as JSON.
async fn on(dir : String, args : Array[String], exe : String) -> (Int32, Json) {
  let (code, out, err) = run(["--dir", dir, ..args], exe~)
  assert_eq(err, "")
  (code, @json.parse(out))
}

///|
/// Asserts the binary's `check` on a product with `changes` breaks `rule`
/// and no other, each fault naming `file`.
async fn breaks(
  changes : Array[(String, String?)],
  rule : String,
  file : String,
) -> Unit {
  let dir = product(changes)
  let (code, out, err) = run(["--dir", dir, "check"])
  @fs.remove(dir, recursive=true)
  assert_eq((code, err), (3, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) else { fail("not refused: \{out}") }
  assert_true(faults.length() > 0, msg=out)
  for fault in faults {
    assert_eq(@help.Table::code(fault.code), rule)
    assert_true(fault.message.contains("`\{file}`"), msg=fault.message)
    assert_true(fault.fix != "", msg=out)
  }
}

///|
async test "check: a ledger that keeps every rule answers what it checked" {
  let dir = product([])
  let (code, json) = on(dir, ["check"], binary())
  @fs.remove(dir, recursive=true)
  assert_eq(code, 0)
  assert_eq(json, { "checked": { "flows": 1, "findings": 2, "decisions": 1 } })
}

///|
async test "check: no_ledger, a repository without qa/" {
  let dir = @fs.tmpdir(prefix="trot-cli-test-")
  let (code, out, _) = run(["--dir", dir, "check"])
  @fs.remove(dir, recursive=true)
  assert_eq(code, 3)
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail(out)
  }
  assert_eq(faults[0].code, Ledger(NoLedger))
  assert_true(faults[0].message.contains("`qa/`"), msg=out)
}

///|
async test "check: bad_json, a ledger file that is not JSON" {
  breaks(
    [("qa/flows/checkout/flow.json", Some("{\"kind\": "))],
    "bad_json",
    "qa/flows/checkout/flow.json",
  )
}

///|
async test "check: schema, a field the format does not know" {
  breaks(
    [
      (
        "qa/flows/checkout/decisions/revamp-cart.json",
        Some(revamp_cart.replace(old="\"by\"", new="\"who\"")),
      ),
    ],
    "schema",
    "qa/flows/checkout/decisions/revamp-cart.json",
  )
}

///|
async test "check: history, a history that does not start open" {
  breaks(
    [
      (
        "qa/flows/checkout/findings/cart-total.json",
        Some(cart_total.replace(old="\"open\"", new="\"fixed\"")),
      ),
    ],
    "history",
    "qa/flows/checkout/findings/cart-total.json",
  )
}

///|
async test "check: name_mismatch, a flow named not as its directory" {
  breaks(
    [
      (
        "qa/flows/checkout/flow.json",
        Some(
          checkout_flow.replace(
            old="\"name\": \"checkout\"",
            new="\"name\": \"pay\"",
          ),
        ),
      ),
    ],
    "name_mismatch",
    "qa/flows/checkout/flow.json",
  )
}

///|
async test "check: no_definition, a flow's directory without flow.json" {
  breaks(
    [("qa/flows/orphan/findings/cart-total.json", Some(cart_total))],
    "no_definition",
    "qa/flows/orphan/",
  )
}

///|
async test "check: script_missing, a flow whose script is not there" {
  breaks(
    [("e2e/checkout.spec.ts", None)],
    "script_missing",
    "qa/flows/checkout/flow.json",
  )
}

///|
async test "check: finding_unnamed, a defect its script does not name" {
  breaks(
    [
      (
        "e2e/checkout.spec.ts",
        Some(checkout_spec.replace(old="[finding:cart-total] ", new="")),
      ),
    ],
    "finding_unnamed",
    "qa/flows/checkout/findings/cart-total.json",
  )
}

///|
async test "check: a withdrawn defect needs no name in its script" {
  let withdrawn = cart_total.replace(
    old="\"reason\": null}]",
    new="\"reason\": null}, {\"status\": \"withdrawn\", \"at\": \"2026-12-08\", \"reason\": \"the quantity cannot change\"}]",
  )
  let spec = checkout_spec.replace(old="[finding:cart-total] ", new="")
  let dir = product([
    ("qa/flows/checkout/findings/cart-total.json", Some(withdrawn)),
    ("e2e/checkout.spec.ts", Some(spec)),
    (
      "qa/flows/checkout/trial.json",
      Some(ToJson::to_json(@ledger.Trial::of(spec)).stringify()),
    ),
  ])
  let (code, json) = on(dir, ["check"], binary())
  @fs.remove(dir, recursive=true)
  assert_eq(code, 0)
  assert_eq(json, { "checked": { "flows": 1, "findings": 2, "decisions": 1 } })
}

///|
async test "check: finding_unregistered, a script naming a finding not there" {
  breaks(
    [("e2e/checkout.spec.ts", Some(checkout_spec + "\n// [finding:ghost]\n"))],
    "finding_unregistered",
    "e2e/checkout.spec.ts",
  )
}

///|
async test "check: stray_file for a screenshot in the ledger" {
  breaks(
    [("qa/flows/checkout/cart.png", Some("not really a picture"))],
    "stray_file",
    "qa/flows/checkout/cart.png",
  )
}

///|
async test "flow list and show answer the ledger's flows" {
  let exe = binary()
  let dir = product([])
  let (listed, flows) = on(dir, ["flow", "list"], exe)
  let (shown, flow) = on(dir, ["flow", "show", "checkout"], exe)
  let (missing, none) = on(dir, ["flow", "show", "nope"], exe)
  @fs.remove(dir, recursive=true)
  let definition = @json.parse(checkout_flow)
  assert_eq(listed, 0)
  assert_eq(flows, { "flows": [definition] })
  assert_eq(shown, 0)
  guard flow is Object(flow) else { fail("not an object") }
  assert_eq(flow.get("flow"), Some(definition))
  assert_eq(flow.get("decisions"), Some([@json.parse(revamp_cart)]))
  guard flow.get("findings") is Some(Array(findings)) else { fail("findings") }
  assert_eq(findings.map(f => field(f, "id")), [
    Some("bigger-button"),
    Some("cart-total"),
  ])
  assert_eq(missing, 4)
  guard none is Object(none) && none.get("faults") is Some([fault]) else {
    fail("no one fault")
  }
  assert_eq(field(fault, "code"), Some("no_flow"))
}

///|
async test "finding list answers each finding with its flow" {
  let exe = binary()
  let dir = product([])
  let (code, json) = on(dir, ["finding", "list"], exe)
  let (only, _) = on(dir, ["finding", "list", "--flow", "checkout"], exe)
  let (missing, _) = on(dir, ["finding", "list", "--flow", "nope"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq((code, only, missing), (0, 0, 4))
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Findings(findings~) else { fail("not findings") }
  assert_eq(
    findings
    .iter()
    .map(f => (f.flow, f.finding.id, f.finding.status()))
    .to_array(),
    [("checkout", "bigger-button", Open), ("checkout", "cart-total", Open)],
  )
}

///|
async test "a read of a ledger that does not read is refused with exit 3" {
  let dir = product([("qa/flows/checkout/flow.json", Some("{"))])
  let (code, json) = on(dir, ["flow", "list"], binary())
  @fs.remove(dir, recursive=true)
  assert_eq(code, 3)
  guard json is Object(json) && json.get("faults") is Some([fault]) else {
    fail("no one fault")
  }
  assert_eq(field(fault, "code"), Some("bad_json"))
}

///|
/// The findings `doctor` answers on the product at `dir`, removed after.
async fn doctor(dir : String) -> Array[@core.Finding] {
  let (code, out, err) = run(["doctor", "--dir", dir])
  @fs.remove(dir, recursive=true)
  assert_eq((code, err), (0, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Doctor(findings~) else { fail("not doctor's: \{out}") }
  findings.iter().collect()
}

///|
/// Asserts `findings` is one finding containing `finding`, its fix `fix`.
fn one(
  findings : Array[@core.Finding],
  finding : String,
  fix : String,
) -> Unit raise {
  guard findings is [found] else {
    fail("not one finding: \{ToJson::to_json(findings).stringify()}")
  }
  assert_true(found.finding.contains(finding), msg=found.finding)
  assert_true(found.fix.contains(fix), msg=found.fix)
}

///|
async test "doctor finds nothing in a product it can run" {
  assert_eq(doctor(product([])), [])
}

///|
async test "doctor names a missing qa/up.sh and package.json, each with its fix" {
  let findings = doctor(product([("qa/up.sh", None), ("package.json", None)]))
  assert_eq(
    findings.length(),
    2,
    msg="\{ToJson::to_json(findings).stringify()}",
  )
  assert_true(findings[0].finding.contains("qa/up.sh` is missing"))
  assert_true(findings[0].fix.contains("write `qa/up.sh`"))
  assert_true(findings[1].finding.contains("package.json` is missing"))
  assert_true(
    findings[1].fix.contains(
      "npm install --save-dev --save-exact @playwright/test",
    ),
  )
}

///|
async test "doctor names a qa/up.sh that is not executable" {
  one(
    doctor(product([], executable=false)),
    "qa/up.sh` is not executable",
    "chmod +x",
  )
}

///|
async test "doctor names a package pinned as a range" {
  one(
    doctor(
      product([
        (
          "package.json",
          Some("{\"dependencies\": {\"@playwright/test\": \"^1.49.1\"}}"),
        ),
      ]),
    ),
    "pinned as `^1.49.1`",
    "--save-exact @playwright/test@<version>",
  )
}

///|
async test "doctor names a package not installed, or not at its pin" {
  one(
    doctor(product([("node_modules/@playwright/test/package.json", None)])),
    "`@playwright/test` is not installed",
    "npm ci",
  )
  one(
    doctor(
      product([
        (
          "node_modules/@playwright/test/package.json",
          Some("{\"version\": \"1.48.0\"}"),
        ),
      ]),
    ),
    "1.48.0 is installed",
    "npm ci",
  )
}

///|
async test "doctor holds an iOS flow to Appium 3, its driver and WebdriverIO, each with its fix" {
  let flow = checkout_flow.replace(old="\"playwright\"", new="\"appium\"")
  let pinned = "{\"devDependencies\": {\"@playwright/test\": \"1.49.1\", \"appium\": \"4.0.2\"}}"
  let findings = doctor(
    product([
      ("qa/flows/checkout/flow.json", Some(flow)),
      ("package.json", Some(pinned)),
    ]),
  )
  let named = (finding : String, fix : String) => {
    assert_true(
      findings
      .iter()
      .any(f => f.finding.contains(finding) && f.fix.contains(fix)),
      msg="\{finding}: \{ToJson::to_json(findings).stringify()}",
    )
  }
  named("trot-cli runs Appium 3", "appium@3")
  // The latest driver takes Appium 4 alone.
  named(
    "`appium-xcuitest-driver` is not in", "--save-exact appium-xcuitest-driver@12",
  )
  named("`webdriverio` is not in", "--save-exact webdriverio")
  named("holds no WebDriverAgent", "npm ci")
}

///|
async test "doctor names what keeps the ledger from reading" {
  one(
    doctor(product([("qa/flows/checkout/flow.json", Some("[]"))])),
    "schema: `qa/flows/checkout/flow.json`",
    "help ledger",
  )
}

///|
async test "--version names the binary and its stamped version" {
  let (code, out, err) = run(["--version"])
  assert_eq((code, err), (0, ""))
  assert_true(out.has_prefix("\{@core.binary} 0.1.0"), msg=out)
}

///|
async test "--help answers the manual's index" {
  let (code, out, err) = run(["--help"])
  assert_eq((code, err), (0, ""))
  assert_eq(out, manual().index())
}

///|
async test "a command there is not is refused: usage, exit 2" {
  let (code, out, err) = run(["nosuch"])
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  assert_eq(faults[0].code, Usage)
  assert_eq(
    faults[0].fix,
    "run `\{@core.binary} --help`, then the command with what it takes",
  )
}

///|
async test "flow show without a flow is refused: usage" {
  let (code, out, _) = run(["flow", "show"])
  assert_eq(code, 2)
  assert_true(out.contains("takes the flow to show"), msg=out)
}

///|
test "the manual is whole" {
  @help.check(manual())
}

///|
/// The field `key` of `json`, when it is an object that has it.
fn field(json : Json, key : String) -> Json? {
  if json is Object(object) {
    object.get(key)
  } else {
    None
  }
}

///|
test "help <topic> answers its page, all the whole manual, and refuses one there is not" {
  let manual = manual()
  assert_eq(manual.topic_help("all"), manual.manual())
  let ledger = manual.topic_help("ledger")
  assert_true(ledger.contains("ledger"), msg=ledger)
  assert_false(ledger == manual.manual())
  let fault = try manual.topic_help("nosuch") catch {
    @help.Faults([fault]) => fault
    error => fail("not one fault: \{error}")
  } noraise {
    page => fail("answered a page: \{page}")
  }
  assert_true(fault.has_prefix("no topic `nosuch`; topics are "), msg=fault)
  assert_true(fault.contains("ledger"), msg=fault)
}
