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
