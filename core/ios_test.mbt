///|
/// A node of WebDriverAgent's tree: `fields` its own, at `x`, 100, 40 by 20.
fn wda_node(
  kind : String,
  x : Int32,
  fields : Map[String, Json],
  children : Array[Json],
) -> Json {
  let node : Map[String, Json] = {
    "type": Json::string(kind),
    "isVisible": "1",
    "rect": { "x": ToJson::to_json(x), "y": 100, "width": 40, "height": 20 },
    "children": Json::array(children),
  }
  for key, value in fields {
    node[key] = value
  }
  Json::object(node)
}

///|
test "an element is found by its id, then its label, then only where it is" {
  let add : Map[String, Json] = {
    "rawIdentifier": "add",
    "name": "add",
    "label": "Add",
  }
  let remove : Map[String, Json] = { "name": "Remove", "label": "Remove" }
  let empty : Map[String, Json] = { "name": "Empty", "label": "Empty \"it\"" }
  let found = @core.elements(
    wda_node("Application", 0, { "label": "Counter" }, [
      wda_node("Button", 0, add, []),
      wda_node("Button", 50, empty, []),
      wda_node("Button", 100, remove, []),
      wda_node("Button", 200, remove, []),
    ]),
  )
  assert_eq(found.map(e => (e.find, e.tap)), [
    (Some("~add"), None),
    (
      Some(
        "-ios predicate string:type == \"XCUIElementTypeButton\" AND label == \"Empty \\\"it\\\"\"",
      ),
      None,
    ),
    (None, Some([120, 110])),
    (None, Some([220, 110])),
  ])
}

///|
test "the screen's tree is pruned to what says something or is acted on" {
  let found = @core.elements(
    wda_node("Application", 0, { "label": "Counter" }, [
      wda_node("Window", 0, {}, [
        wda_node("Other", 0, {}, [
          wda_node("Cell", 0, { "label": "Mug" }, [
            wda_node("StaticText", 0, { "label": "Mug" }, []),
            wda_node("StaticText", 50, { "label": "$10" }, []),
          ]),
          wda_node("TextField", 0, {}, []),
          wda_node("Button", 0, { "label": "Off", "isVisible": "0" }, []),
          wda_node("Keyboard", 0, { "label": "Keys" }, [
            wda_node("Key", 0, { "label": "q" }, []),
          ]),
        ]),
      ]),
    ]),
  )
  assert_eq(found.map(e => (e.n, e.kind, e.label, e.inside)), [
    (1, "Cell", Some("Mug"), None),
    (2, "StaticText", Some("$10"), Some(1)),
    (3, "TextField", None, None),
    (4, "Keyboard", Some("Keys"), None),
  ])
}

///|
test "web flows share a run and each iOS flow has its own" {
  let of = (name : String, engine : @ledger.Engine) => {
    ..checkout(None),
    flow: { ..checkout(None).flow, name, engine, },
  }
  let batches = @core.batches([
    of("a", Appium),
    of("b", Playwright),
    of("c", Appium),
    of("d", Playwright),
  ])
  assert_eq(batches.map(batch => batch.map(e => e.flow.name)), [
    ["b", "d"],
    ["a"],
    ["c"],
  ])
}
