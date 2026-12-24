///|
/// A Moonlight recording of `actions`, ActionRecords as JSON text, from the
/// conformance scenario in English.
fn recording(actions : Array[String]) -> String {
  "{\"kind\":\"moonlight.recording\",\"version\":1,\"profile\":\"1\",\"scenario\":\"conformance\",\"variant\":{\"locale\":\"en\"},\"actions\":[\{actions.join(",")}]}"
}

///|
/// An ActionRecord of `action` with the outcome `outcome`, in English.
fn acted(action : String, outcome : String) -> String {
  "{\"state\":{\"session\":\"s1\",\"scenario\":\"conformance\",\"variant\":{\"locale\":\"en\"}},\"action\":\{action},\"outcome\":\{outcome}}"
}

///|
/// A click on `submit` that changes `status`.
let click : String = acted(
  "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
)

///|
let empty : @ledger.Ledger = { entries: [], language: None, problems: [], }

///|
let unedited : @core.FlowEdit = {
  title: None,
  description: None,
  engine: None,
  script: None,
  steps: None,
  order: None,
  target: None,
  accept: None,
  needs: None,
}

///|
/// What a new flow takes.
let whole : @core.FlowEdit = {
  ..unedited,
  title: Some("t"),
  description: Some("d"),
  script: Some("e2e/new.spec.ts"),
}

///|
/// `explore record --recording` of `text`: by default, a new flow `new` of
/// the finding `as-recorded`, in a ledger that has none.
fn record_text(
  text : String,
  ledger~ : @ledger.Ledger = empty,
  flow~ : String = "new",
  finding~ : String = "as-recorded",
  edit~ : @core.FlowEdit = whole,
  substitutes~ : FixedArray[@core.Substitute] = [],
  scripts~ : FixedArray[@ledger.File] = [],
) -> Result[(@core.Answer, Array[@core.Write], String, String), @core.Answer] {
  @core.record_flow(
    ".",
    ledger,
    flow,
    "rec.json",
    Some(text),
    finding~,
    edit~,
    substitutes~,
    scripts~,
    today="2026-12-13",
  )
}

///|
/// The flow `record_text` defined, and its script.
fn defined(
  recorded : Result[
    (@core.Answer, Array[@core.Write], String, String),
    @core.Answer,
  ],
) -> (@ledger.Flow, String) raise {
  match recorded {
    Ok((Flow(entry~), writes, _, script)) => {
      let path = "qa/flows/\{entry.flow.name}/flow.json"
      assert_true(writes.contains((path, ToJson::to_json(entry.flow))))
      (entry.flow, script)
    }
    Ok((answer, _, _, _)) | Err(answer) =>
      fail("not recorded: \{ToJson::to_json(answer).stringify()}")
  }
}

///|
/// Why `record_text` refused the recording as one no script can replay.
fn refused(
  recorded : Result[
    (@core.Answer, Array[@core.Write], String, String),
    @core.Answer,
  ],
) -> String raise {
  guard recorded is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_eq(@help.Table::code(fault.code), "bad_trace")
  fault.message
}

///|
test "a recording is one step per action, its outcome sorted by code unit, a redacted text never read" {
  let text = recording([
    acted(
      "{\"kind\":\"type\",\"semanticId\":\"secret\",\"redacted\":true,\"text\":\"leaked\"}",
      "{\"changed\":[\"secret\"],\"focus\":\"secret\"}",
    ),
    acted(
      "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"submit\",\"Status\",\"status\"]}",
    ),
  ])
  let (flow, script) = defined(
    record_text(text, substitutes=[{ target: "secret", text: "fixture", }]),
  )
  assert_eq(flow.steps, [
    {
      name: "1. type secret",
      description: "Changes secret; secret focused",
      screen: "conformance",
      state: "after step 1",
    },
    {
      name: "2. click submit",
      description: "Changes Status, status, submit; nothing focused",
      screen: "conformance",
      state: "after step 2",
    },
  ])
  for
    line in [
      "await control(driver, \"secret\"), \"fixture\");", "toEqual({\"changed\":[\"secret\"],\"focus\":\"secret\"});",
      "toEqual({\"changed\":[\"Status\",\"status\",\"submit\"]});",
    ] {
    assert_true(script.contains(line), msg="\{line} in \{script}")
  }
  assert_false(script.contains("leaked"), msg=script)
}

///|
test "what is no recording of one flow is refused, saying what it lacks" {
  let cases = [
    ("[]", "not Moonlight's"),
    (recording([]), "holds no action"),
    (
      recording([click]).replace(
        old="\"scenario\":\"conformance\",\"variant\":{\"locale\":\"en\"},\"actions\"",
        new="\"actions\"",
      ),
      "names no scenario",
    ),
    (recording([click.replace(old="click", new="scroll")]), "the kind `scroll`"),
    (
      recording([
        acted("{\"kind\":\"type\",\"redacted\":false}", "{\"changed\":[]}"),
      ]),
      "names no control",
    ),
    (
      recording([click.replace(old="\"en\"}}", new="\"zh-Hans\"}}")]),
      "another scenario or variant",
    ),
    (recording(["{}"]), "not an ActionRecord"),
  ]
  for one in cases {
    let why = refused(record_text(one.0))
    assert_true(why.contains(one.1), msg=why)
  }
}

///|
test "a typed or keyed text the recording leaves out is sensitive; a step that changes nothing says so" {
  for kind in ["type", "key"] {
    let text = recording([
      acted(
        "{\"kind\":\"\{kind}\",\"semanticId\":\"name\",\"redacted\":false}",
        "{\"changed\":[]}",
      ),
    ])
    let why = refused(record_text(text))
    assert_true(why.contains("`name` is sensitive"), msg=why)
    let (flow, _) = defined(
      record_text(text, substitutes=[{ target: "name", text: "Ada", }]),
    )
    assert_eq(flow.steps.map(step => step.description), [
      "Changes nothing; nothing focused",
    ])
  }
}

///|
test "a new flow recorded takes its title, description and script, each one" {
  assert_true(record_text(recording([click])) is Ok(_))
  for
    edit in (
      [
        { ..whole, title: None, },
        { ..whole, description: None, },
        { ..whole, script: None, },
      ] : Array[@core.FlowEdit]) {
    guard record_text(recording([click]), edit~)
      is Err(Refused(faults=[fault], ..)) else {
      fail("not refused")
    }
    assert_eq(@help.Table::code(fault.code), "usage")
    assert_true(
      fault.message.contains(
        "takes its `--title`, `--description` and `--script`",
      ),
      msg=fault.message,
    )
  }
}

///|
test "a flow recorded again keeps the finding it has of that id, writing none" {
  let entry = checkout(None)
  let entry = { ..entry, flow: { ..entry.flow, engine: Scene, }, }
  guard record_text(
      recording([click]),
      ledger={ ..empty, entries: [entry], },
      flow="checkout",
      finding="pay-shown",
      edit=unedited,
    )
    is Ok((Flow(entry=recorded), writes, _, _)) else {
    fail("not recorded")
  }
  assert_eq(recorded.findings, entry.findings)
  assert_eq(writes.map(write => write.0), ["qa/flows/checkout/flow.json"])
}

///|
/// An ActionRecord like `acted`'s, its state rendered on `runtime` (the
/// profile's Runtime as JSON text) for `target`, `null` for none.
fn rendered_on(runtime : String, target : String) -> String {
  let observation = if target == "null" {
    "{\"runtime\":\{runtime},\"textCategory\":\"large\",\"bounds\":{\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"scale\":3,\"limitations\":[]}"
  } else {
    "{\"target\":\{target},\"runtime\":\{runtime},\"textCategory\":\"large\",\"bounds\":{\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"scale\":3,\"limitations\":[]}"
  }
  click.replace(
    old="\"variant\":{\"locale\":\"en\"}}",
    new="\"variant\":{\"locale\":\"en\"},\"observation\":\{observation}}",
  )
}

///|
let on_iphone : String = "{\"platform\":\"ios\",\"deviceFamily\":\"iphone\",\"environment\":\"device\",\"osVersion\":\"26.2\"}"

///|
let on_mac : String = "{\"platform\":\"ios\",\"deviceFamily\":\"mac\",\"environment\":\"compatibility\",\"osVersion\":\"26.2\"}"

///|
let for_iphone : String = "{\"platform\":\"ios\",\"deviceFamily\":\"iphone\"}"

///|
test "a recording whose host changed during it is refused" {
  let on_device = rendered_on(on_iphone, for_iphone)
  assert_true(record_text(recording([on_device, on_device])) is Ok(_))
  assert_eq(
    refused(
      record_text(recording([on_device, rendered_on(on_mac, for_iphone)])),
    ),
    "`rec.json`: action 2 of the recording was rendered on ios on mac (compatibility, 26.2) for `ios/iphone`, action 1 on ios on iphone (device, 26.2) for `ios/iphone`: the host changed during the recording; record the flow again on one host",
  )
  // One from before 1.2, of unknown provenance, after one that tells it.
  let why = refused(record_text(recording([on_device, click])))
  assert_true(why.contains("was rendered with no observation"), msg=why)
}

///|
test "a recorded flow is bound to the target named, kept, or rendered on a host of it" {
  let ios : @ledger.Target = {
    platform: "ios",
    device_family: "iphone",
    compatibility: false,
  }
  let mac : @ledger.Target = {
    platform: "macos",
    device_family: "mac",
    compatibility: false,
  }
  // The target `new` is bound to, recorded from `action`: new, or a flow of
  // the ledger bound to `kept`.
  let bound = (action : String, given : @ledger.Target?, kept : @ledger.Target?) => {
    let entry = checkout(None)
    let entries : FixedArray[@ledger.Entry] = match kept {
      None => []
      Some(_) =>
        [
          {
            ..entry,
            flow: { ..entry.flow, name: "new", engine: Scene, target: kept, },
          },
        ]
    }
    record_text(recording([action]), ledger={ ..empty, entries, }, edit={
      ..whole,
      target: given,
    })
  }
  let on_device = rendered_on(on_iphone, for_iphone)
  assert_eq(defined(bound(on_device, None, None)).0.target, Some(ios))
  // The same semantic actions, for a Mac flow named or kept.
  assert_eq(defined(bound(on_device, Some(mac), None)).0.target, Some(mac))
  assert_eq(defined(bound(on_device, None, Some(mac))).0.target, Some(mac))
  // An iPhone's drawn on a Mac is no iPhone's: only a target named takes it.
  let drawn_on_mac = rendered_on(on_mac, for_iphone)
  assert_eq(
    refused(bound(drawn_on_mac, None, None)),
    "`rec.json`: it was recorded for `ios/iphone` on ios on mac (compatibility, 26.2), a host that does not serve it: give `--target ios/iphone` to keep its actions for a flow replayed only on such a host, or record it again on one",
  )
  assert_eq(defined(bound(drawn_on_mac, Some(ios), None)).0.target, Some(ios))
  // Unbound, or from before 1.2: bound to nothing.
  assert_eq(
    defined(bound(rendered_on(on_mac, "null"), None, None)).0.target,
    None,
  )
  assert_eq(defined(bound(click, None, None)).0.target, None)
}

///|
test "a recording whose observation is not the profile's is refused" {
  let no_os = "{\"platform\":\"ios\",\"deviceFamily\":\"iphone\",\"environment\":\"device\"}"
  assert_eq(
    refused(record_text(recording([rendered_on(no_os, for_iphone)]))),
    "`rec.json`: action 1 of the recording carries an observation that is not the profile's: `osVersion` is missing",
  )
}

///|
test "a recorded script selects its scenario in the variant the session offers in the recorded locale and appearance, of any size" {
  let text = recording([click]).replace_all(
    old="\"variant\":{\"locale\":\"en\"}",
    new="\"variant\":{\"locale\":\"en\",\"width\":393,\"height\":852,\"appearance\":\"light\"}",
  )
  let (_, script) = defined(record_text(text))
  assert_true(
    script.contains(
      "  await driver.moonlightSelect(\"conformance\", await offered(driver, \"conformance\", {\"locale\":\"en\",\"appearance\":\"light\"}));",
    ),
    msg=script,
  )
  assert_false(script.contains("393"), msg=script)
}

///|
/// `explore record --recording` of the flow `flow`, a new one bound to
/// `ipados/ipad` naming `e2e/new.spec.ts`, from a recording of `actions`, in
/// a ledger whose flow `new` names that script, holding `kept`.
fn record_shared(
  flow : String,
  actions : Array[String],
  kept : String,
) -> Result[(@core.Answer, Array[@core.Write], String, String), @core.Answer] {
  let entry = checkout(None)
  let entry = {
    ..entry,
    flow: {
      ..entry.flow,
      name: "new",
      engine: Scene,
      script: Some("e2e/new.spec.ts"),
    },
    findings: [],
  }
  record_text(
    recording(actions),
    ledger={ ..empty, entries: [entry], },
    flow~,
    edit={
      ..whole,
      title: Some("On an iPad"),
      target: Some({
        platform: "ipados",
        device_family: "ipad",
        compatibility: false,
      }),
    },
    scripts=[{ path: "e2e/new.spec.ts", text: Some(kept), }],
  )
}

///|
test "a flow of another target recorded into a script another flow names keeps it when its actions and outcomes are the script's, and is refused naming the first difference when not" {
  let clicked = (id : String) => {
    acted(
      "{\"kind\":\"click\",\"semanticId\":\"\{id}\",\"redacted\":false}",
      "{\"changed\":[\"status\"]}",
    )
  }
  let (_, kept) = defined(
    record_text(recording([click]), edit={
      ..whole,
      title: Some("On an iPhone"),
    }),
  )
  guard record_shared("new-ipad", [clicked("submit")], kept)
    is Ok((_, _, script, written)) else {
    fail("not recorded")
  }
  assert_eq(script, "e2e/new.spec.ts")
  assert_eq(written, kept)
  guard record_shared("new-ipad", [clicked("cancel")], kept)
    is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_eq(@help.Table::code(fault.code), "bad_trace")
  assert_true(
    fault.message.contains(
      "`e2e/new.spec.ts` is the script of `new` too, and this recording is not its",
    ),
    msg=fault.message,
  )
  assert_true(
    fault.message.contains(
      "is `  await driver.elementClick(await control(driver, \"submit\"));` there, `  await driver.elementClick(await control(driver, \"cancel\"));` here",
    ),
    msg=fault.message,
  )
}

///|
test "a recording into a shared script is refused at the line where it differs, the finding its test is titled after among them" {
  let (_, kept) = defined(
    record_text(recording([click]), finding="as-recordee", edit={
      ..whole,
      title: Some("On an iPhone"),
    }),
  )
  guard kept.split("\n").to_array().search_by(l => l.has_prefix("test("))
    is Some(at) else {
    fail("no test line in \{kept}")
  }
  guard record_shared("new-ipad", [click], kept)
    is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_true(
    fault.message.contains("line \{at + 1} is `test(\"[finding:as-recordee]"),
    msg=fault.message,
  )
}

///|
/// `explore record --recording` of the flow `flow` bound to `target`, one
/// click recorded in the variant `id` of a light English `conformance`, into
/// `e2e/new.spec.ts`, holding `kept`, which the flows `sharers`, each a name
/// and its target, name too.
fn record_variant(
  flow : String,
  target : String,
  id : String,
  kept : String?,
  sharers : Array[(String, String)],
) -> Result[(@core.Answer, Array[@core.Write], String, String), @core.Answer] {
  let entry = checkout(None)
  let entries = sharers.map(sharer => {
    ..entry,
    flow: {
      ..entry.flow,
      name: sharer.0,
      engine: Scene,
      script: Some("e2e/new.spec.ts"),
      target: @ledger.Target::parse(sharer.1),
    },
    findings: [],
  })
  record_text(
    recording([click]).replace_all(
      old="\"variant\":{\"locale\":\"en\"}",
      new="\"variant\":{\"locale\":\"en\",\"width\":393,\"height\":852,\"appearance\":\"light\",\"id\":\"\{id}\"}",
    ),
    ledger={ ..empty, entries: FixedArray::from_array(entries), },
    flow~,
    edit={
      ..whole,
      title: Some("On \{target}"),
      target: @ledger.Target::parse(target),
    },
    scripts=[{ path: "e2e/new.spec.ts", text: kept, }],
  )
}

///|
test "flows of several targets recorded in variants of their own ids share one script, which keeps each target's id" {
  guard record_variant("new", "ios/iphone", "iphone-large", None, [])
    is Ok((_, _, _, first)) else {
    fail("not recorded")
  }
  assert_true(
    first.contains("\nconst recordedIds = {\"ios/iphone\":\"iphone-large\"};\n"),
    msg=first,
  )
  // The variant selected names no id: only where several fit is one read.
  assert_true(
    first.contains(
      "await offered(driver, \"conformance\", {\"locale\":\"en\",\"appearance\":\"light\"})",
    ),
    msg=first,
  )
  guard record_variant("new-ipad", "ipados/ipad", "ipad-large", Some(first), [
      ("new", "ios/iphone"),
    ])
    is Ok((_, _, _, both)) else {
    fail("not shared")
  }
  assert_eq(
    both,
    first.replace(
      old="\"iphone-large\"}",
      new="\"iphone-large\",\"ipados/ipad\":\"ipad-large\"}",
    ),
  )
  // Recorded again, either is the same script; in another variant, its
  // target's id alone moves.
  guard record_variant("new", "ios/iphone", "iphone-large", Some(both), [
      ("new", "ios/iphone"),
      ("new-ipad", "ipados/ipad"),
    ])
    is Ok((_, _, _, again)) else {
    fail("not recorded again")
  }
  assert_eq(again, both)
  guard record_variant(
      "new",
      "ios/iphone",
      "iphone-accessibility3",
      Some(both),
      [("new", "ios/iphone"), ("new-ipad", "ipados/ipad")],
    )
    is Ok((_, _, _, larger)) else {
    fail("not recorded larger")
  }
  assert_eq(
    larger,
    both.replace(old="iphone-large", new="iphone-accessibility3"),
  )
}

///|
test "a script two flows of one target share is recorded in one variant: another id is refused" {
  guard record_variant("new", "ios/iphone", "iphone-large", None, [])
    is Ok((_, _, _, kept)) else {
    fail("not recorded")
  }
  let sharers = [("new", "ios/iphone")]
  assert_true(
    record_variant("two", "ios/iphone", "iphone-large", Some(kept), sharers)
    is Ok(_),
  )
  guard record_variant(
      "two",
      "ios/iphone",
      "iphone-accessibility3",
      Some(kept),
      sharers,
    )
    is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_eq(@help.Table::code(fault.code), "bad_trace")
  assert_true(
    fault.message.contains(
      "`new` starts it on `ios/iphone` in the variant of the id \"iphone-large\", this recording in that of \"iphone-accessibility3\"",
    ),
    msg=fault.message,
  )
}

///|
test "a script shared since before it kept ids takes the opening recorded now, its test the same" {
  guard record_variant("new", "ios/iphone", "iphone-large", None, [])
    is Ok((_, _, _, kept)) else {
    fail("not recorded")
  }
  // Its opening ended otherwise too: none of it is held to today's.
  assert_true(kept.contains("\n\ntest("), msg=kept)
  let older = kept
    .replace(
      old="const recordedIds = {\"ios/iphone\":\"iphone-large\"};\n",
      new="",
    )
    .replace(old="\n\ntest(", new="\ntest(")
  guard record_variant("new-ipad", "ipados/ipad", "ipad-large", Some(older), [
      ("new", "ios/iphone"),
    ])
    is Ok((_, _, _, shared)) else {
    fail("not shared")
  }
  assert_eq(
    shared,
    kept.replace(
      old="\"ios/iphone\":\"iphone-large\"",
      new="\"ipados/ipad\":\"ipad-large\"",
    ),
  )
}
