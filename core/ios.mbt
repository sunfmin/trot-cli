///|
/// What `ios` does.
#derive(Eq, Debug)
pub(all) enum IosVerb {
  /// `trot-cli ios session start`.
  Start(up_timeout~ : UpTimeout)
  /// `trot-cli ios session stop`.
  Stop
  /// `trot-cli ios screen`.
  Look(quality~ : Quality)
  /// `trot-cli ios wda`.
  BuildWda
}

///|
/// How large a picture `ios screen` takes.
#derive(Eq, Debug)
pub(all) enum Quality {
  Low
  Medium
  High
}

///|
/// Every quality, in the order the manual lists them.
pub fn Quality::all() -> Array[Quality] {
  [Low, Medium, High]
}

///|
pub impl @help.Table for Quality with fn code(self) {
  match self {
    Low => "low"
    Medium => "medium"
    High => "high"
  }
}

///|
pub impl @help.Table for Quality with fn help(self) {
  match self {
    Low => "At most 640 pixels high: where things are."
    Medium => "At most 1200 pixels high: small text reads."
    High => "As the simulator draws it."
  }
}

///|
/// The most pixels the picture is high; 0 for no bound.
pub fn Quality::height(self : Quality) -> Int32 {
  match self {
    Low => 640
    Medium => 1200
    High => 0
  }
}

///|
/// How many hours a session not stopped runs.
pub let session_hours : Int32 = 2

///|
/// An Appium session on a leased simulator with the product's app in front:
/// all it takes to drive it, and to give everything back. `id` is Appium's
/// session at 127.0.0.1:`appium_port`; the pool leases the simulator `udid`
/// to the process `holder`; `appium` and `product` are process
/// groups; `cache` is where its logs and its own WebDriverAgent are.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Session {
  id : String
  udid : String
  holder : Int32
  appium : Int32
  appium_port : Int32
  product : Int32
  product_port : Int32
  cache : String
}

///|
/// What WebdriverIO's `attach` takes to drive the session: the same for a
/// replayed script and for the agent exploring. `attach` gives a wait no
/// defaults, and one without an interval gives up at its first look: these are
/// WebdriverIO's own for a session it makes.
pub fn Session::attach(self : Session) -> Json {
  {
    "sessionId": Json::string(self.id),
    "hostname": "127.0.0.1",
    "port": ToJson::to_json(self.appium_port),
    "path": "/",
    "logLevel": "error",
    "waitforInterval": 100,
    "waitforTimeout": 5000,
    "capabilities": {
      "platformName": "iOS",
      "appium:automationName": "XCUITest",
      "appium:udid": Json::string(self.udid),
    },
  }
}

///|
/// The body of the request that makes an Appium session on the simulator
/// `udid`: its ports and the build of WebDriverAgent at `wda` are its own, so
/// sessions run beside each other, and that build is never made by Appium.
/// `headless` says no window shows the host's simulators: told otherwise than
/// it is, the driver opens that app, or quits it, for everyone on the host.
pub fn new_session(
  udid : String,
  wda_port : Int32,
  mjpeg_port : Int32,
  wda : String,
  headless : Bool,
) -> Json {
  {
    "capabilities": {
      "firstMatch": [{}],
      "alwaysMatch": {
        "platformName": "iOS",
        "appium:automationName": "XCUITest",
        "appium:udid": Json::string(udid),
        "appium:wdaLocalPort": ToJson::to_json(wda_port),
        "appium:mjpegServerPort": ToJson::to_json(mjpeg_port),
        "appium:derivedDataPath": Json::string(wda),
        "appium:usePrebuiltWDA": true,
        "appium:newCommandTimeout": 0,
        "appium:isHeadless": ToJson::to_json(headless),
      },
    },
  }
}

///|
/// What an iOS run's config adds: each test's `driver`, WebdriverIO of the
/// product at `dir` attached to `session`.
fn driver_fixture(dir : String, session : Session) -> String {
  "{\n  const { createRequire } = await import('node:module');\n  const { pathToFileURL } = await import('node:url');\n  const product = createRequire(\{Json::string(dir + "/package.json").stringify()});\n  const session = \{session.attach().stringify()};\n" +
  (
    #|  const pw = product('@playwright/test');
    #|  pw.test = pw.test.extend({
    #|    driver: [async ({}, use) => {
    #|      const { attach } = await import(pathToFileURL(product.resolve('webdriverio')).href);
    #|      await use(await attach(session));
    #|    }, { scope: 'worker' }],
    #|  });
    #|}
    #|
  )
}

///|
/// A place on the screen, in points.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Rect {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
/// An element `ios screen` answers: `n` is its number in the picture and
/// `inside` that of the element around it. `find` is the WebdriverIO selector
/// that finds it and no other; without one it is reached only by `tap`, the
/// coordinates of its middle.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Element {
  n : Int32
  kind : String
  id : String?
  label : String?
  value : String?
  inside : Int32?
  rect : Rect
  find : String?
  tap : FixedArray[Int32]?
}

///|
/// What is on the simulator's screen: the app in front, where the picture
/// is, and the elements boxed in it.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Screen {
  app : String
  picture : String
  elements : FixedArray[Element]
}

///|
/// The kinds kept even with nothing to name them by: a user acts on them.
let acted_on : Array[String] = [
  "Button", "TextField", "SecureTextField", "SearchField", "TextView", "Switch",
  "Slider", "Link", "Cell",
]

///|
/// A node of the tree WebDriverAgent answers, `around` the index of the one
/// it is in: a list, as `moon prove` cannot read a type that holds itself.
priv struct Node {
  kind : String
  id : String?
  label : String?
  value : String?
  /// What an accessibility id is compared with: the id, else the label.
  name : String?
  visible : Bool
  rect : Rect
  around : Int32?
}

///|
/// The text of `object`'s `key`, when it has one that is not empty.
fn some_text(object : Map[String, Json], key : String) -> String? {
  match object.get(key) {
    Some(String("")) => None
    Some(String(text)) => Some(text)
    Some(Number(n, ..)) => Some(Json::number(n).stringify())
    _ => None
  }
}

///|
/// A node's `rect`, in whole points.
fn rect_of(object : Map[String, Json]) -> Rect {
  let side = (key : String) => {
    match object.get("rect") {
      Some(Object(rect)) if rect.get(key) is Some(Number(n, ..)) => n.to_int()
      _ => 0
    }
  }
  { x: side("x"), y: side("y"), width: side("width"), height: side("height"), }
}

///|
/// Adds the node `json` holds to `nodes`, then those in it but the keys of a
/// keyboard.
fn add_nodes(json : Json, around : Int32?, nodes : Array[Node]) -> Unit {
  guard json is Object(object) else { return }
  let kind = some_text(object, "type").unwrap_or("Other")
  let kind = kind.strip_prefix("XCUIElementType").unwrap_or(kind).to_owned()
  let at = nodes.length()
  nodes.push({
    kind,
    id: some_text(object, "rawIdentifier"),
    label: some_text(object, "label"),
    value: some_text(object, "value"),
    name: some_text(object, "name"),
    visible: object.get("isVisible") is Some(String("1") | True | Number(1, ..)),
    rect: rect_of(object),
    around,
  })
  if kind != "Keyboard" {
    for child in array_of(object, "children") {
      add_nodes(child, Some(at), nodes)
    }
  }
}

///|
/// The selector that finds `self` and no other of `nodes`: its accessibility
/// id, else its kind and label; `None` when neither tells it from another.
fn Node::selector(self : Node, nodes : Array[Node]) -> String? {
  let alone = (is_it : (Node) -> Bool) => nodes.filter(is_it).length() == 1
  match (self.id, self.label) {
    (Some(id), _) if alone(node => node.name == Some(id)) => Some("~\{id}")
    (_, Some(label)) if alone(node => {
        node.kind == self.kind && node.label == Some(label)
      }) =>
      Some(
        "-ios predicate string:type == \"XCUIElementType\{self.kind}\" AND label == \{Json::string(label).stringify()}",
      )
    _ => None
  }
}

///|
/// The elements of `source`, the tree WebDriverAgent answers as JSON, that
/// are worth reading: the visible ones that say something or are acted on,
/// without the application, its windows, a text that repeats the element
/// around it, and the keys of a keyboard.
pub fn elements(source : Json) -> FixedArray[Element] {
  let nodes = []
  add_nodes(source, None, nodes)
  let found : Array[Element] = []
  // For each node, the element it is or is in.
  let within : Array[Element?] = []
  for node in nodes {
    let around = node.around.bind(at => within[at])
    let frame = node.kind == "Application" || node.kind == "Window"
    let says = node.id is Some(_) ||
      node.label is Some(_) ||
      node.value is Some(_)
    let repeats = node.kind == "StaticText" &&
      node.id is None &&
      around is Some({ label: Some(label), .. }) &&
      node.label == Some(label)
    if !node.visible ||
      frame ||
      repeats ||
      !(says || acted_on.contains(node.kind)) {
      within.push(around)
      continue
    }
    let find = node.selector(nodes)
    let { x, y, width, height, } = node.rect
    let element = {
      n: found.length() + 1,
      kind: node.kind,
      id: node.id,
      label: node.label,
      value: if node.value == node.label {
        None
      } else {
        node.value
      },
      inside: around.map(around => around.n),
      rect: node.rect,
      find,
      tap: if find is None {
        Some([x + width / 2, y + height / 2])
      } else {
        None
      },
    }
    found.push(element)
    within.push(Some(element))
  }
  FixedArray::from_array(found)
}

///|
/// The JavaScript `osascript` draws `ios screen`'s picture with, given the
/// screenshot, the picture to write, its height at most (0 for no bound), the
/// screen's width in points and the elements as JSON: macOS's own AppKit, so
/// the tool needs no image library.
pub let boxes_script : String =
  #|ObjC.import('AppKit');
  #|function run([shot, picture, most, points, elements]) {
  #|  const from = $.NSBitmapImageRep.imageRepWithContentsOfFile(shot);
  #|  const [w, h] = [Number(from.pixelsWide), Number(from.pixelsHigh)];
  #|  const by = Number(most) ? Math.min(1, Number(most) / h) : 1;
  #|  const [width, height] = [Math.round(w * by), Math.round(h * by)];
  #|  const to = $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
  #|    null, width, height, 8, 4, true, false, $.NSDeviceRGBColorSpace, 0, 0);
  #|  $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithBitmapImageRep(to));
  #|  from.drawInRect($.NSMakeRect(0, 0, width, height));
  #|  const scale = width / Number(points);
  #|  const size = Math.max(9, height / 70);
  #|  const style = $.NSMutableDictionary.alloc.init;
  #|  style.setObjectForKey($.NSFont.boldSystemFontOfSize(size), $.NSFontAttributeName);
  #|  style.setObjectForKey($.NSColor.whiteColor, $.NSForegroundColorAttributeName);
  #|  style.setObjectForKey($.NSColor.redColor, $.NSBackgroundColorAttributeName);
  #|  for (const { n, rect } of JSON.parse(elements)) {
  #|    const top = height - rect.y * scale;
  #|    $.NSColor.redColor.setStroke; // drawing a label sets another
  #|    $.NSBezierPath.strokeRect($.NSMakeRect(rect.x * scale, top - rect.height * scale, rect.width * scale, rect.height * scale));
  #|    // Left of its box, so it hides no text.
  #|    const label = $(String(n));
  #|    const left = rect.x * scale - label.sizeWithAttributes(style).width - 1;
  #|    label.drawAtPointWithAttributes($.NSMakePoint(Math.max(0, left), top - size * 1.2), style);
  #|  }
  #|  const quality = $.NSDictionary.dictionaryWithObjectForKey($(0.7), $.NSImageCompressionFactor);
  #|  const jpeg = to.representationUsingTypeProperties($.NSBitmapImageFileTypeJPEG, quality);
  #|  if (!jpeg.writeToFileAtomically(picture, true)) throw new Error('could not write ' + picture);
  #|}

///|
/// The width in points of the screen `source` is of: its application's.
pub fn screen_width(source : Json) -> Int32 {
  match source {
    Object(root) => rect_of(root).width
    _ => 0
  }
}

///|
/// Where WebDriverAgent of `version` built by the Xcode of `xcode` (what
/// `xcodebuild -version` prints) is kept, from the cache directory: a build
/// is of one of each, and every product that pins them shares it.
pub fn wda_dir(version : String, xcode : String) -> String {
  let build = xcode.trim().split(" ").to_array().last().unwrap_or("")
  "wda/\{version}-\{build}"
}

///|
/// What the service found of an iOS flow's needs beside its npm packages.
#derive(Eq, Debug)
pub(all) enum Wda {
  /// The product's node_modules hold no WebDriverAgent: its driver is not
  /// installed.
  NoSource
  /// `xcodebuild` does not run.
  NoXcode
  /// Not built yet; it is built at this path.
  NotBuilt(String)
  /// Built, at this path.
  Built(String)
}

///|
/// What is missing of `self` in the product at `dir`, with its fix: `None`
/// when WebDriverAgent is built.
pub fn Wda::missing(self : Wda, dir : String) -> Finding? {
  match self {
    Built(_) => None
    NotBuilt(path) =>
      Some({
        finding: "WebDriverAgent is not built for this driver and Xcode: `\{path}` is missing",
        fix: "`\{binary} --dir \{dir} ios wda` builds it, once for every product that pins this driver",
      })
    NoSource =>
      Some({
        finding: "`\{dir}/node_modules` holds no WebDriverAgent: `appium-xcuitest-driver` brings it",
        fix: "`npm ci` in `\{dir}`",
      })
    NoXcode =>
      Some({
        finding: "`xcodebuild -version` does not run, and WebDriverAgent is built and started by it",
        fix: "install Xcode, and select it: `xcode-select --switch /Applications/Xcode.app`",
      })
  }
}

///|
/// The refusal of an `ios` command that could not do its part: `why`.
pub fn ios_failed(why : String) -> Answer {
  Answer::refuse(
    IosFailed,
    why,
    "run `\{binary} doctor`, and fix what it or the log says",
  )
}

///|
/// The refusal of a look at the product at `dir`, which has no session.
pub fn no_session(dir : String) -> Answer {
  Answer::refuse(
    NoSession,
    "no session of the product at `\{dir}` runs",
    "start one: `\{binary} ios session start`",
  )
}
