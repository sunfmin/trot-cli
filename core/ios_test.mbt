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
test "an element is found by its id then its label then only where it is" {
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
test "WebDriverAgent is kept per its version and Xcode's build, and each lack names its fix" {
  let xcode = "Xcode 16.2\nBuild version 16C5032a\n"
  assert_eq(@core.wda_dir("9.1.0", xcode), "wda/9.1.0-16C5032a")
  assert_eq(@core.Wda::Built("/c/wda").missing("shop"), None)
  let fixes = [@core.Wda::NotBuilt("/c/wda"), NoSource, NoXcode].map(wda => {
    wda.missing("shop").map(f => f.fix)
  })
  assert_eq(fixes, [
    Some(
      "`trot-cli --dir shop ios wda` builds it, once for every product that pins this driver",
    ),
    Some("`npm ci` in `shop`"),
    Some(
      "install Xcode, and select it: `xcode-select --switch /Applications/Xcode.app`",
    ),
  ])
}

///|
test "the screen's width is its application's, and an ios part that failed exits 12" {
  assert_eq(@core.screen_width(wda_node("Application", 0, {}, [])), 40)
  assert_eq(@core.screen_width(Json::string("no tree")), 0)
  guard @core.ios_failed("no simulator") is Refused(faults=[fault], ..) else {
    fail("not refused")
  }
  assert_eq((fault.code, fault.message), (IosFailed, "no simulator"))
  assert_eq(@core.ios_failed("x").exit_code().get(), 12)
}

///|
test "a new session is on its simulator, its own ports and prebuilt WebDriverAgent, headless as told" {
  let always = (headless : Bool) => {
    match @core.new_session("UDID-1", 8101, 9101, "/cache/wda", headless) {
      { "capabilities": { "alwaysMatch": always, .. }, .. } => always
      body => fail("no alwaysMatch: \{body.stringify()}")
    }
  }
  let fields = (always : Json, keys : Array[String]) => {
    guard always is Object(map) else { fail("not an object") }
    keys.map(key => map.get(key))
  }
  assert_eq(
    fields(always(true), [
      "platformName", "appium:automationName", "appium:udid", "appium:wdaLocalPort",
      "appium:mjpegServerPort", "appium:derivedDataPath", "appium:usePrebuiltWDA",
      "appium:isHeadless",
    ]),
    [
      Some("iOS"),
      Some("XCUITest"),
      Some("UDID-1"),
      Some(8101),
      Some(9101),
      Some("/cache/wda"),
      Some(true),
      Some(true),
    ],
  )
  assert_eq(fields(always(false), ["appium:isHeadless"]), [Some(false)])
}
