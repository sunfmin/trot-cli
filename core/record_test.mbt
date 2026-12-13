///|
/// A Moonlight action event of the session `s1`, at `revision`, pressing
/// `row`, in the locale `locale`.
fn pressed(revision : Int32, locale : String) -> String {
  "{\"type\":\"event\",\"method\":\"moonlight:scene.action\",\"params\":{\"state\":{\"session\":\"s1\",\"scenario\":\"conformance\",\"variant\":{\"locale\":\"\{locale}\"},\"generation\":1,\"revision\":\{revision},\"frame\":\{revision}},\"action\":{\"kind\":\"press\",\"semanticId\":\"row\",\"redacted\":false},\"outcome\":{\"changed\":[\"row\"]}}}"
}

///|
/// An inspection of the session `s1` at `revision`: one control, `row`,
/// carrying `traits`.
fn inspected(revision : Int32, traits : String) -> String {
  "{\"value\":{\"state\":{\"session\":\"s1\",\"scenario\":\"conformance\",\"variant\":{\"locale\":\"en\"},\"generation\":1,\"revision\":\{revision},\"frame\":\{revision}},\"controls\":[{\"semanticId\":\"row\",\"role\":\"row\",\"traits\":\{traits}}]}}"
}

///|
test "a recorded control's traits are expected in code unit order, a prefix first" {
  let trace = [pressed(1, "en"), inspected(1, "[\"b\",\"abc\",\"a\",\"ab\"]")]
  guard @core.read_trace(trace.join("\n"), None) is Ok(read) else {
    fail("not read")
  }
  assert_eq(read.expected, [
    ("row", "[{\"traits\":[\"a\",\"ab\",\"abc\",\"b\"]}]"),
  ])
}

///|
test "a trace whose variant changes midway is no one flow" {
  let trace = [pressed(1, "en"), pressed(2, "zh-Hans"), inspected(2, "[]")]
  guard @core.read_trace(trace.join("\n"), None) is Err(why) else {
    fail("read")
  }
  assert_true(why.contains("change the scenario or its variant"), msg=why)
}
