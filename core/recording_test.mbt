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
