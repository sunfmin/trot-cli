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
  guard @core.read_recording(text) is Ok(read) else { fail("not read") }
  assert_eq(read.scenario, "conformance")
  assert_eq(read.variant, "{\"locale\":\"en\"}")
  assert_eq(read.actions, [
    (
      { kind: "type", target: "secret", text: Some(Sensitive), },
      { changed: ["secret"], focus: Some("secret"), },
    ),
    (
      { kind: "click", target: "submit", text: None, },
      { changed: ["Status", "status", "submit"], focus: None, },
    ),
  ])
  let steps = @core.recording_steps(read)
  assert_eq(steps.map(step => step.name), ["1. type secret", "2. click submit"])
  assert_eq(
    steps[1].description,
    "Changes Status, status, submit; nothing focused",
  )
  assert_eq(steps[0].screen, "conformance")
}

///|
test "what is no recording of one flow is refused, saying what it lacks" {
  let click = acted(
    "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[]}",
  )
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
    guard @core.read_recording(one.0) is Err(why) else {
      fail("read: \{one.0}")
    }
    assert_true(why.contains(one.1), msg=why)
  }
}

///|
test "a typed or keyed text the recording leaves out is sensitive; a step that changes nothing says so" {
  let text = recording([
    acted(
      "{\"kind\":\"type\",\"semanticId\":\"name\",\"redacted\":false}", "{\"changed\":[]}",
    ),
    acted(
      "{\"kind\":\"key\",\"semanticId\":\"name\",\"redacted\":false}", "{\"changed\":[],\"focus\":\"name\"}",
    ),
  ])
  guard @core.read_recording(text) is Ok(read) else { fail("not read") }
  assert_eq(read.actions.map(one => one.0.text), [
    Some(Sensitive),
    Some(Sensitive),
  ])
  assert_eq(@core.recording_steps(read).map(step => step.description), [
    "Changes nothing; nothing focused", "Changes nothing; name focused",
  ])
}

///|
/// `explore record --recording` of `flow` in `ledger`, a recording of one
/// click, its finding `finding` and `edit`.
fn record_click(
  ledger : @ledger.Ledger,
  flow : String,
  finding : String,
  edit : @core.FlowEdit,
) -> Result[(@core.Answer, Array[@core.Write], String, String), @core.Answer] {
  let text = recording([
    acted(
      "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
    ),
  ])
  @core.record_flow(
    ".",
    ledger,
    flow,
    "rec.json",
    Some(text),
    finding~,
    edit~,
    substitutes=[],
    scripts=[],
    today="2026-12-13",
  )
}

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
}

///|
test "a new flow recorded takes its title, description and script, each one" {
  let ledger : @ledger.Ledger = { entries: [], language: None, problems: [], }
  let whole : @core.FlowEdit = {
    ..unedited,
    title: Some("t"),
    description: Some("d"),
    script: Some("e2e/new.spec.ts"),
  }
  assert_true(record_click(ledger, "new", "as-recorded", whole) is Ok(_))
  for
    edit in (
      [
        { ..whole, title: None, },
        { ..whole, description: None, },
        { ..whole, script: None, },
      ] : Array[@core.FlowEdit]) {
    guard record_click(ledger, "new", "as-recorded", edit)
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
  let ledger : @ledger.Ledger = {
    entries: [entry],
    language: None,
    problems: [],
  }
  guard record_click(ledger, "checkout", "pay-shown", unedited)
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
  acted(
    "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
  ).replace(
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
test "a recording keeps where it was rendered, and a host that changed during it is refused" {
  guard @core.read_recording(
      recording([
        rendered_on(on_iphone, for_iphone),
        rendered_on(on_iphone, for_iphone),
      ]),
    )
    is Ok(read) else {
    fail("not read")
  }
  assert_eq(
    read.target,
    Some({ platform: "ios", device_family: "iphone", compatibility: false, }),
  )
  assert_eq(read.runtime.map(r => r.environment), Some("device"))
  // From before 1.2: unknown provenance.
  let click = acted(
    "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[]}",
  )
  guard @core.read_recording(recording([click])) is Ok(old) else {
    fail("not read")
  }
  assert_eq((old.target, old.runtime), (None, None))
  assert_eq(
    @core.read_recording(
      recording([
        rendered_on(on_iphone, for_iphone),
        rendered_on(on_mac, for_iphone),
      ]),
    ),
    Err(
      "action 2 of the recording was rendered on ios on mac (compatibility, 26.2) for `ios/iphone`, action 1 on ios on iphone (device, 26.2) for `ios/iphone`: the host changed during the recording; record the flow again on one host",
    ),
  )
  assert_true(
    @core.read_recording(recording([rendered_on(on_iphone, for_iphone), click]))
    is Err(_),
  )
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
  let read = (actions : Array[String]) => {
    guard @core.read_recording(recording(actions)) is Ok(read) else {
      fail("not read")
    }
    read
  }
  let on_device = read([rendered_on(on_iphone, for_iphone)])
  assert_eq(@core.recorded_target(on_device, None, None), Ok(Some(ios)))
  // The same semantic actions, for a Mac flow named or kept.
  assert_eq(@core.recorded_target(on_device, Some(mac), None), Ok(Some(mac)))
  assert_eq(@core.recorded_target(on_device, None, Some(mac)), Ok(Some(mac)))
  // An iPhone's drawn on a Mac is no iPhone's: only a target named takes it.
  let drawn_on_mac = read([rendered_on(on_mac, for_iphone)])
  assert_eq(
    @core.recorded_target(drawn_on_mac, None, None),
    Err(
      "it was recorded for `ios/iphone` on ios on mac (compatibility, 26.2), a host that does not serve it: give `--target ios/iphone` to keep its actions for a flow replayed only on such a host, or record it again on one",
    ),
  )
  assert_eq(@core.recorded_target(drawn_on_mac, Some(ios), None), Ok(Some(ios)))
  // Unbound, or from before: bound to nothing, as before.
  assert_eq(
    @core.recorded_target(read([rendered_on(on_mac, "null")]), None, None),
    Ok(None),
  )
}

///|
test "a flow recorded on an iPhone is bound to it, one drawn on a Mac is refused until a target is named" {
  let ledger : @ledger.Ledger = { entries: [], language: None, problems: [], }
  let whole : @core.FlowEdit = {
    ..unedited,
    title: Some("t"),
    description: Some("d"),
    script: Some("e2e/new.spec.ts"),
  }
  let record = (action : String, edit : @core.FlowEdit) => {
    @core.record_flow(
      ".",
      ledger,
      "new",
      "rec.json",
      Some(recording([action])),
      finding="as-recorded",
      edit~,
      substitutes=[],
      scripts=[],
      today="2026-12-13",
    )
  }
  guard record(rendered_on(on_iphone, for_iphone), whole)
    is Ok((Flow(entry~), writes, _, _)) else {
    fail("not recorded")
  }
  assert_eq(
    entry.flow.target,
    Some({ platform: "ios", device_family: "iphone", compatibility: false, }),
  )
  let flow_json = writes.iter().find_first(w => w.0 == "qa/flows/new/flow.json")
  assert_true(
    flow_json.map(w => {
      w.1
      .stringify()
      .contains("\"target\":{\"platform\":\"ios\",\"deviceFamily\":\"iphone\"}")
    }) ==
    Some(true),
  )
  guard record(rendered_on(on_mac, for_iphone), whole)
    is Err(Refused(faults=[fault], ..)) else {
    fail("not refused")
  }
  assert_eq(@help.Table::code(fault.code), "bad_trace")
  assert_true(
    fault.message.contains("give `--target ios/iphone`"),
    msg=fault.message,
  )
  let named = {
    ..whole,
    target: Some({
      platform: "ios",
      device_family: "iphone",
      compatibility: false,
    }),
  }
  assert_true(record(rendered_on(on_mac, for_iphone), named) is Ok(_))
}

///|
test "a recording whose observation is not the profile's is refused" {
  let no_os = "{\"platform\":\"ios\",\"deviceFamily\":\"iphone\",\"environment\":\"device\"}"
  assert_eq(
    @core.read_recording(recording([rendered_on(no_os, for_iphone)])),
    Err(
      "action 1 of the recording carries an observation that is not the profile's: `osVersion` is missing",
    ),
  )
}

///|
test "a recorded script selects its scenario in the variant the session offers in the recorded locale and appearance, of any size" {
  let text = recording([
    acted(
      "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
    ),
  ]).replace_all(
    old="\"variant\":{\"locale\":\"en\"}",
    new="\"variant\":{\"locale\":\"en\",\"width\":393,\"height\":852,\"appearance\":\"light\"}",
  )
  guard @core.read_recording(text) is Ok(read) else { fail("not read") }
  let flow : @ledger.Flow = {
    name: "new",
    title: "t",
    description: "d",
    order: None,
    engine: Scene,
    script: Some("e2e/new.spec.ts"),
    steps: @core.recording_steps(read),
    target: None,
  }
  guard @core.recording_script(read, flow, "as-recorded", []) is Ok(script) else {
    fail("no script")
  }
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
  @core.record_flow(
    ".",
    { entries: [entry], language: None, problems: [], },
    flow,
    "rec.json",
    Some(recording(actions)),
    finding="as-recorded",
    edit={
      ..unedited,
      title: Some("On an iPad"),
      description: Some("d"),
      script: Some("e2e/new.spec.ts"),
      target: Some({
        platform: "ipados",
        device_family: "ipad",
        compatibility: false,
      }),
    },
    substitutes=[],
    scripts=[{ path: "e2e/new.spec.ts", text: Some(kept), }],
    today="2026-12-14",
  )
}

///|
test "a flow of another target recorded into a script another flow names keeps it when its actions and outcomes are the script's, and is refused naming the first difference when not" {
  let click = (id : String) => {
    acted(
      "{\"kind\":\"click\",\"semanticId\":\"\{id}\",\"redacted\":false}",
      "{\"changed\":[\"status\"]}",
    )
  }
  guard record_click(
      { entries: [], language: None, problems: [], },
      "new",
      "as-recorded",
      {
        ..unedited,
        title: Some("On an iPhone"),
        description: Some("d"),
        script: Some("e2e/new.spec.ts"),
      },
    )
    is Ok((_, _, _, kept)) else {
    fail("not recorded")
  }
  guard record_shared("new-ipad", [click("submit")], kept)
    is Ok((_, _, script, written)) else {
    fail("not recorded")
  }
  assert_eq(script, "e2e/new.spec.ts")
  assert_eq(written, kept)
  guard record_shared("new-ipad", [click("cancel")], kept)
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
  guard record_click(
      { entries: [], language: None, problems: [], },
      "new",
      "as-recordee",
      {
        ..unedited,
        title: Some("On an iPhone"),
        description: Some("d"),
        script: Some("e2e/new.spec.ts"),
      },
    )
    is Ok((_, _, _, kept)) else {
    fail("not recorded")
  }
  guard kept.split("\n").to_array().search_by(l => l.has_prefix("test("))
    is Some(at) else {
    fail("no test line in \{kept}")
  }
  guard record_shared(
      "new-ipad",
      [
        acted(
          "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
        ),
      ],
      kept,
    )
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
  let click = acted(
    "{\"kind\":\"click\",\"semanticId\":\"submit\",\"redacted\":false}", "{\"changed\":[\"status\"]}",
  )
  @core.record_flow(
    ".",
    { entries: FixedArray::from_array(entries), language: None, problems: [], },
    flow,
    "rec.json",
    Some(
      recording([click]).replace_all(
        old="\"variant\":{\"locale\":\"en\"}",
        new="\"variant\":{\"locale\":\"en\",\"width\":393,\"height\":852,\"appearance\":\"light\",\"id\":\"\{id}\"}",
      ),
    ),
    finding="as-recorded",
    edit={
      ..unedited,
      title: Some("On \{target}"),
      description: Some("d"),
      script: Some("e2e/new.spec.ts"),
      target: @ledger.Target::parse(target),
    },
    substitutes=[],
    scripts=[{ path: "e2e/new.spec.ts", text: kept, }],
    today="2026-12-15",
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
