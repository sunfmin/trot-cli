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
  { exists: true, files: FixedArray::from_array(files), flows_file: None, }
}

///|
let flow : String =
  #|{"kind": "trot-cli.flow", "version": 1, "name": "checkout", "title": "Check out", "description": "d", "engine": "appium", "script": "e2e/checkout.ts", "steps": [{"name": "Open", "description": "d", "screen": "cart", "state": "empty"}]}

///|
/// A finding of id `id` whose history is `history`, as JSON.
fn finding(id : String, history : String) -> String {
  "{\"kind\": \"trot-cli.finding\", \"version\": 1, \"id\": \"\{id}\", \"type\": \"defect\", \"severity\": \"P2\", \"should_hold\": \"s\", \"seen\": \"x\", \"repro\": [\"r\"], \"history\": \{history}}"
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
      "`\{file}`: `engine` `selenium` is none of `playwright`, `appium`, `scene`",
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

///|
test "a flow's replay record is read, and schema-checked" {
  let record =
    #|{"kind": "trot-cli.replay", "version": 1, "commit": "c1", "verdict": "red", "findings": [{"id": "a", "result": "failed", "commit": "c1"}]}
  let with_record = (text : String) => {
    let base = tree(flow, [])
    let files = Array::from_fixed_array(base.files)
    files.push({ path: "qa/flows/checkout/replay.json", text: Some(text), })
    @ledger.Tree::{
      exists: true,
      files: FixedArray::from_array(files),
      flows_file: None,
    }
  }
  let read = @ledger.read(with_record(record))
  assert_eq(read.problems.length(), 0)
  assert_eq(
    read.entries[0].replay,
    Some({
      commit: "c1",
      verdict: Red,
      pictures: [],
      findings: [{ id: "a", outcome: Failed, commit: "c1", red: None, }],
      target: None,
      runtime: None,
    }),
  )
  assert_eq(
    problems(with_record(record.replace(old="\"red\"", new="\"pink\""))),
    [
      (
        "schema", "`qa/flows/checkout/replay.json`: `verdict` `pink` is none of `green`, `red`, `cutoff`, `setup-failed`",
      ),
    ],
  )
  assert_true(@ledger.is_replay_record("qa/flows/checkout/replay.json"))
  assert_false(
    @ledger.is_replay_record("qa/flows/checkout/findings/replay.json"),
  )
}

///|
test "a language tag is letters and digits, `-` between its parts" {
  let tags = ["en", "zh-Hans", "es-419", "de-1996", "en!", "zh_Hans", "en-", ""]
  assert_eq(tags.filter(@ledger.is_language), [
    "en", "zh-Hans", "es-419", "de-1996",
  ])
}

///|
test "a flow file whose flow's place is an earlier flow's name is refused" {
  let flows = ["Flow 2", "取消"].map(title => {
    "{\"name\": \"\{title}\", \"description\": \"d\", \"steps\": [{\"name\": \"n\", \"description\": \"d\", \"screen\": \"s\", \"state\": \"t\"}]}"
  })
  let file = "{\"kind\": \"lightbox.flows\", \"version\": 1, \"flows\": [\{flows.join(", ")}]}"
  guard @ledger.import_flows(file, Playwright) is Err(faults) else {
    fail("imported two flows of one name")
  }
  assert_eq(faults, ["two flows would be named `flow-2`"])
}

///|
test "a scene flow names its target, a flow of another engine none" {
  let scene = flow
    .replace(old="\"appium\"", new="\"scene\"")
    .replace(
      old="\"steps\"",
      new="\"target\": {\"platform\": \"ios\", \"deviceFamily\": \"iphone\"}, \"steps\"",
    )
  let read = @ledger.read(tree(scene, []))
  assert_eq(read.problems.length(), 0)
  let target = read.entries[0].flow.target
  assert_eq(
    target,
    Some({ platform: "ios", device_family: "iphone", compatibility: false, }),
  )
  // Written back as it was read; a flow bound to no host writes no `target`.
  assert_eq(
    @json.from_json(ToJson::to_json(read.entries[0].flow)),
    read.entries[0].flow,
  )
  let bound_to_none = @ledger.read(tree(flow, [])).entries[0].flow
  assert_false(ToJson::to_json(bound_to_none).stringify().contains("target"))
  assert_eq(
    problems(tree(scene.replace(old="\"scene\"", new="\"appium\""), [])),
    [
      (
        "schema", "`qa/flows/checkout/flow.json`: `target` binds a scene flow to its host; a flow of `appium` names none",
      ),
    ],
  )
  assert_eq(
    problems(tree(scene.replace(old="\"iphone\"", new="\"iPhone\""), [])),
    [
      (
        "schema", "`qa/flows/checkout/flow.json`: `deviceFamily` `iPhone` is not lowercase letters, digits and `-`, a letter or digit first",
      ),
    ],
  )
}

///|
test "an iOS flow names the features its simulator needs, a flow of another engine none" {
  let file = "qa/flows/checkout/flow.json"
  let needing = (needs : String) => {
    flow.replace(old="\"steps\"", new="\"needs\": \{needs}, \"steps\"")
  }
  let read = @ledger.read(tree(needing("[\"photos\", \"app-store\"]"), []))
  assert_eq(read.problems.length(), 0)
  let entry = read.entries[0]
  assert_eq(entry.flow.needs, ["photos", "app-store"])
  // Written back as it was read; a flow without any writes no `needs`.
  assert_eq(@json.from_json(ToJson::to_json(entry.flow)), entry.flow)
  let none = @ledger.read(tree(flow, []))
  assert_eq(none.needs(), [])
  assert_false(
    ToJson::to_json(none.entries[0].flow).stringify().contains("needs"),
  )
  // What the ledger's flows need together, each once.
  let other = { ..entry, flow: { ..entry.flow, needs: ["push", "photos"], }, }
  assert_eq({ ..read, entries: [entry, other], }.needs(), [
    "photos", "app-store", "push",
  ])
  assert_eq(problems(tree(needing("[\"--holder\"]"), [])), [
    (
      "schema",
      "`\{file}`: `needs` holds `--holder`, which is not lowercase letters, digits and `-`, a letter or digit first",
    ),
  ])
  let web = needing("[\"photos\"]").replace(
    old="\"appium\"",
    new="\"playwright\"",
  )
  assert_eq(problems(tree(web, [])), [
    (
      "schema",
      "`\{file}`: `needs` are what a leased simulator turns on; a flow of `playwright` runs on none",
    ),
  ])
}

///|
test "a replay record speaks for its flow only when it ran for the flow's target" {
  let ios : @ledger.Target = {
    platform: "ios",
    device_family: "iphone",
    compatibility: false,
  }
  let mac : @ledger.Runtime = {
    platform: "macos",
    device_family: "mac",
    environment: "device",
    os_version: "26.2",
  }
  let record : @ledger.Replay = {
    commit: "c1",
    verdict: Green,
    findings: [{ id: "a", outcome: Failed, commit: "c0", red: Some("c0"), }],
    pictures: [],
    target: None,
    runtime: Some(mac),
  }
  let read = @ledger.read(
    tree(flow.replace(old="\"appium\"", new="\"scene\""), []),
  )
  let entry = { ..read.entries[0], replay: Some(record), }
  // Bound to no host, as the record was: it counts.
  assert_eq(entry.last(), Some(record))
  assert_eq(entry.red("a"), Some("c0"))
  // The flow now asks for an iPhone: the record of a run on no target, a Mac,
  // proves nothing of it; it stays, with where it ran.
  let bound = { ..entry, flow: { ..entry.flow, target: Some(ios), }, }
  assert_eq(bound.last(), None)
  assert_eq(bound.red("a"), None)
  assert_eq(bound.replay, Some(record))
  let ran_there = { ..bound, replay: Some({ ..record, target: Some(ios), }), }
  assert_eq(ran_there.red("a"), Some("c0"))
  // The record keeps where it ran, and reads back so.
  let json = ToJson::to_json({ ..record, target: Some(ios), })
  assert_eq(
    json
    .stringify()
    .contains(
      "\"runtime\":{\"platform\":\"macos\",\"deviceFamily\":\"mac\",\"environment\":\"device\",\"osVersion\":\"26.2\"}",
    ),
    true,
  )
  let back : @ledger.Replay = @json.from_json(json)
  assert_eq(back, { ..record, target: Some(ios), })
}

///|
test "a target is written `<platform>/<device family>`" {
  assert_eq(
    @ledger.Target::parse("ipados/ipad"),
    Some({ platform: "ipados", device_family: "ipad", compatibility: false, }),
  )
  assert_eq(
    @ledger.Target::parse("ipados/ipad").map(t => t.code()),
    Some("ipados/ipad"),
  )
  for bad in ["ios", "ios/", "/iphone", "iOS/iphone", "ios/iphone/x", ""] {
    assert_eq(@ledger.Target::parse(bad), None, msg=bad)
  }
}

///|
test "a flow's target in the ledger has the profile's fields alone" {
  let scene = flow
    .replace(old="\"appium\"", new="\"scene\"")
    .replace(
      old="\"steps\"",
      new="\"target\": {\"platform\": \"ios\", \"deviceFamily\": \"iphone\", \"later\": true}, \"steps\"",
    )
  assert_eq(problems(tree(scene, [])), [
    ("schema", "`qa/flows/checkout/flow.json`: `later` is not a field of it"),
  ])
}

///|
test "a target opts in to compatibility mode with trot-cli's `accept` alone" {
  let bound = (accept : String) => {
    flow
    .replace(old="\"appium\"", new="\"scene\"")
    .replace(
      old="\"steps\"",
      new="\"target\": {\"platform\": \"ios\", \"deviceFamily\": \"iphone\", \"accept\": \{accept}}, \"steps\"",
    )
  }
  let read = @ledger.read(tree(bound("[\"device\", \"compatibility\"]"), []))
  assert_eq(read.problems.length(), 0)
  let flow = read.entries[0].flow
  assert_eq(
    flow.target,
    Some({ platform: "ios", device_family: "iphone", compatibility: true, }),
  )
  // Written back as it was read.
  assert_eq(@json.from_json(ToJson::to_json(flow)), flow)
  assert_true(
    ToJson::to_json(flow)
    .stringify()
    .contains("\"accept\":[\"device\",\"compatibility\"]"),
  )
  let only = "`qa/flows/checkout/flow.json`: `accept` is `[\"device\", \"compatibility\"]` or left out: a flow opts in to its platform's compatibility mode beside its device, and to nothing else"
  assert_eq(problems(tree(bound("[\"compatibility\"]"), [])), [
    (
      "schema", "`qa/flows/checkout/flow.json`: `accept` leaves out `device`: a target trot-cli holds a run to always accepts its device",
    ),
  ])
  assert_eq(
    problems(tree(bound("[\"device\", \"compatibility\", \"simulator\"]"), [])),
    [("schema", only)],
  )
  assert_eq(problems(tree(bound("[\"emulated\"]"), [])), [
    (
      "schema", "`qa/flows/checkout/flow.json`: `accept` lists an environment that is none of `device`, `compatibility`, `simulator`, `virtual-machine`",
    ),
  ])
}

///|
test "a runtime serves a target by the profile 1.3 rule: compatibility mode only where it opts in, a simulator or a VM never" {
  let iphone : @ledger.Target = {
    platform: "ios",
    device_family: "iphone",
    compatibility: false,
  }
  let opted = { ..iphone, compatibility: true, }
  let on = (family : String, environment : String) => @ledger.Runtime::{
    platform: "ios",
    device_family: family,
    environment,
    os_version: "26.2",
  }
  assert_true(on("iphone", "device").satisfies(iphone))
  assert_true(on("iphone", "device").satisfies(opted))
  assert_false(on("mac", "compatibility").satisfies(iphone))
  assert_true(on("mac", "compatibility").satisfies(opted))
  for environment in ["simulator", "virtual-machine"] {
    assert_false(on("iphone", environment).satisfies(opted), msg=environment)
  }
  // Another platform's compatibility mode, and another family's device.
  assert_false(
    on("mac", "compatibility").satisfies({ ..opted, platform: "ipados", }),
  )
  assert_false(on("ipad", "device").satisfies(opted))
}

///|
test "an engine names the packages its flows need, whether its runs go beside each other and whether it leases a simulator" {
  let engines = @ledger.Engine::all().map(engine => {
    (engine.packages(), engine.beside(), engine.leases())
  })
  assert_eq(engines, [
    (["@playwright/test"], true, false),
    (
      ["@playwright/test", "appium", "appium-xcuitest-driver", "webdriverio"],
      false,
      true,
    ),
    (["@playwright/test", "webdriverio", "moonlight-protocol"], true, false),
  ])
}

///|
/// The rule, file and fix of each problem `check` finds in `tree`, its
/// flow's script holding `script`, or not there.
fn checked(
  tree : @ledger.Tree,
  script : String?,
) -> Array[(String, String, String)] {
  let scripts = [@ledger.File::{ path: "e2e/checkout.ts", text: script, }]
  @ledger.check(tree, @ledger.read(tree), FixedArray::from_array(scripts))
  .iter()
  .map(p => (@help.Table::code(p.rule), p.file, p.fix))
  .to_array()
}

///|
test "each fault between a flow and its script names the file at fault and its fix" {
  let undefined = @ledger.Tree::{
    exists: true,
    files: [
      {
        path: "qa/flows/checkout/findings/total.json",
        text: Some(finding("total", "[{\"status\": \"open\", \"at\": \"d\"}]")),
      },
    ],
    flows_file: None,
  }
  assert_eq(checked(undefined, None), [
    (
      "no_definition", "qa/flows/checkout/", "write the flow's `flow.json`, or remove the directory",
    ),
  ])
  assert_eq(checked(tree(flow, []), None), [
    (
      "script_missing", "qa/flows/checkout/flow.json", "write the script at that path, or point `script` at the one that replays the flow",
    ),
  ])
  let open = "[{\"status\": \"open\", \"at\": \"d\"}]"
  let named = "test('[finding:a] x'); '[step:Open]'"
  let two = tree(flow, [("a", finding("a", open)), ("b", finding("b", open))])
  assert_eq(checked(two, Some(named)), [
    (
      "finding_unnamed", "qa/flows/checkout/findings/b.json", "name it in the script as `[finding:<id>]` (in the title of the test that asserts it), or withdraw it with its reason",
    ),
  ])
  assert_eq(checked(tree(flow, []), Some("test('[finding:ghost] x')")), [
    (
      "finding_unregistered", "e2e/checkout.ts", "register it with `trot-cli finding add`, or take the name out of the script",
    ),
    (
      "step_unnamed", "e2e/checkout.ts", "where the script is at the step, picture it: `await test.info().attach('[step:<name>]', { body: await page.screenshot(), contentType: 'image/png' })`",
    ),
  ])
}

///|
test "a decision's file is named as its id, and one that is not is left out" {
  let decision = "{\"kind\": \"trot-cli.decision\", \"version\": 1, \"id\": \"revamp\", \"by\": \"b\", \"what\": \"w\", \"options\": [\"a\", \"b\"], \"chose\": \"a\", \"because\": \"c\", \"undo\": \"u\"}"
  let read = @ledger.read({
    exists: true,
    files: [
      { path: "qa/flows/checkout/flow.json", text: Some(flow), },
      { path: "qa/flows/checkout/decisions/revamp.json", text: Some(decision), },
      { path: "qa/flows/checkout/decisions/other.json", text: Some(decision), },
    ],
    flows_file: None,
  })
  assert_eq(
    read.problems
    .iter()
    .map(p => (@help.Table::code(p.rule), p.message))
    .to_array(),
    [
      (
        "name_mismatch", "`qa/flows/checkout/decisions/other.json` holds the decision `revamp`, its file is named `other`",
      ),
    ],
  )
  assert_eq(read.entries[0].decisions.iter().map(d => d.id).to_array(), [
    "revamp",
  ])
}
