///|
/// A tree of one flow, `checkout`, its definition `flow` and its findings
/// `findings`, each `(id, text)`.
fn tree(flow : String, findings : Array[(String, String)]) -> @ledger.Tree {
  let files = [
    @ledger.File::{ path: "qa/flows/checkout/flow.json", text: Some(flow), },
  ]
  for finding in findings {
    files.push({
      path: "qa/flows/checkout/findings/\{finding.0}.json",
      text: Some(finding.1),
    })
  }
  { exists: true, files: FixedArray::from_array(files), }
}

///|
let flow : String =
  #|{"kind": "trot-cli.flow", "version": 1, "name": "checkout", "description": "d", "engine": "appium", "script": "e2e/checkout.ts", "steps": [{"screen": "cart", "state": "empty"}]}

///|
/// A finding of id `id` whose history is `history`, as JSON.
fn finding(id : String, history : String) -> String {
  "{\"kind\": \"trot-cli.finding\", \"version\": 1, \"id\": \"\{id}\", \"type\": \"defect\", \"should_hold\": \"s\", \"seen\": \"x\", \"repro\": [\"r\"], \"history\": \{history}}"
}

///|
/// The rule and message of each problem reading `tree` finds.
fn problems(tree : @ledger.Tree) -> Array[(String, String)] {
  @ledger.read(tree).problems
  .iter()
  .map(p => (@help.Table::code(p.rule), p.message))
  .to_array()
}

///|
test "a filed change carries its issue and a withdrawn one its reason" {
  let file = "qa/flows/checkout/findings/a.json"
  let open = "{\"status\": \"open\", \"at\": \"d\"}"
  assert_eq(
    problems(
      tree(flow, [
        ("a", finding("a", "[\{open}, {\"status\": \"filed\", \"at\": \"d\"}]")),
      ]),
    ),
    [("history", "`\{file}`: a `filed` change has no `issue`")],
  )
  assert_eq(
    problems(
      tree(flow, [
        (
          "a",
          finding(
            "a",
            "[\{open}, {\"status\": \"withdrawn\", \"at\": \"d\", \"issue\": \"i\"}]",
          ),
        ),
      ]),
    ),
    [
      ("history", "`\{file}`: a `withdrawn` change carries `issue`"),
      ("history", "`\{file}`: a `withdrawn` change has no `reason`"),
    ],
  )
  let settled = @ledger.read(
    tree(flow, [
      (
        "a",
        finding(
          "a",
          "[\{open}, {\"status\": \"filed\", \"at\": \"d\", \"issue\": \"shop 12\"}]",
        ),
      ),
    ]),
  )
  assert_eq(settled.problems.length(), 0)
  assert_eq(settled.entries[0].findings[0].status(), Filed)
}

///|
test "a ledger file names every fault of its shape at once" {
  let broken = flow
    .replace(old="\"version\": 1", new="\"version\": 2")
    .replace(old="\"engine\": \"appium\"", new="\"engine\": \"selenium\"")
    .replace(old="\"name\": \"checkout\"", new="\"name\": \"Check Out\"")
  let file = "qa/flows/checkout/flow.json"
  assert_eq(problems(tree(broken + " ", [])), [
    ("schema", "`\{file}`: `version` 2 is unknown: this trot-cli reads 1"),
    (
      "schema",
      "`\{file}`: `name` `Check Out` is not lowercase letters, digits and `-`, a letter or digit first",
    ),
    (
      "schema",
      "`\{file}`: `engine` `selenium` is none of `playwright`, `appium`",
    ),
  ])
}

///|
test "a ledger file reads back as it was written" {
  let read = @ledger.read(
    tree(flow, [("a", finding("a", "[{\"status\": \"open\", \"at\": \"d\"}]"))]),
  )
  let entry = read.entries[0]
  let back : @ledger.Flow = @json.from_json(ToJson::to_json(entry.flow))
  assert_eq(back, entry.flow)
  let back : @ledger.Finding = @json.from_json(
    ToJson::to_json(entry.findings[0]),
  )
  assert_eq(back, entry.findings[0])
}

///|
test "a script names its findings as [finding:<id>], each once" {
  assert_eq(
    @ledger.named_findings(
      "test('[finding:a] x'); test('[finding: b ] y'); // [finding:a]\n[finding:]",
    ),
    ["a", "b"],
  )
}

///|
test "flows and findings are in their names' order" {
  let open = "[{\"status\": \"open\", \"at\": \"d\"}]"
  let read = @ledger.read(
    tree(flow, [
      ("cart-total", finding("cart-total", open)),
      ("b", finding("b", open)),
    ]),
  )
  assert_eq(read.entries[0].findings.iter().map(f => f.id).to_array(), [
    "b", "cart-total",
  ])
}
