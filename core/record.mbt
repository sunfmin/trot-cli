///|
/// One input a trace observed: the profile's action kind, the semantic ID
/// of the control it went to, and its text: `None` for an input that takes
/// none, `Some(Sensitive)` for one the provider redacted or a control it
/// marks secure, which is never written down.
#derive(Eq, Debug)
pub(all) struct Input {
  kind : String
  target : String
  text : Typed?
}

///|
/// The text of an input as a trace has it.
#derive(Eq, Debug)
pub(all) enum Typed {
  Plain(String)
  Sensitive
}

///|
/// A flow as a Moonlight trace observed it, of one provider session: its
/// preconditions (the scenario and its variant, as recorded), each input in
/// order, and the state of each control the inputs changed after the last
/// one, by semantic ID: one entry per control that carries it, its `value`
/// when the provider showed one and its traits. The variant and the states
/// are JSON text: `moon prove` cannot read a `Json` in a struct.
#derive(Eq, Debug)
pub(all) struct Trace {
  session : String
  scenario : String
  variant : String
  inputs : Array[Input]
  expected : Array[(String, String)]
}

///|
/// The kinds of input a recorded script replays, as the profile names them.
let replayed_kinds : Array[String] = ["click", "clear", "type", "key", "press"]

///|
/// A control of an inspection: its semantic ID, what a recorded script
/// expects of it as JSON text (its `value` when the provider showed one and
/// its traits, sorted), and whether the provider marks it secure.
priv struct Control {
  id : String
  state : String
  secure : Bool
}

///|
/// An action record of a trace: where it was observed (its session,
/// revision, scenario and variant, the variant as JSON text), the action
/// (its kind, the semantic ID of its control, its text, whether the provider
/// redacted it) and the semantic IDs it changed. A field the record lacks is
/// `None`.
priv struct Action {
  session : String
  revision : Int32
  scenario : String?
  variant : String?
  kind : String?
  target : String?
  text : String?
  redacted : Bool
  changed : Array[String]
}

///|
/// A line of a trace: an action record or an inspection; any other line of
/// the wire is skipped. Each holds what it says, no `Json`: `moon prove`
/// cannot read one in a type.
priv enum Observed {
  Acted(Action)
  Inspected(session~ : String, revision~ : Int32, controls~ : Array[Control])
}

///|
/// The session and revision of the SceneState `state`.
fn observed_at(state : Json?) -> (String, Int32)? {
  match state {
    Some(Object(state)) =>
      match (state.get("session"), state.get("revision")) {
        (Some(String(session)), Some(Number(revision, ..))) =>
          Some((session, revision.to_int()))
        _ => None
      }
    _ => None
  }
}

///|
/// The texts of the array `json`, when it is one.
fn texts(json : Json?) -> Array[String] {
  match json {
    Some(Array(all)) =>
      all.filter_map(one => {
        guard one is String(one) else { None }
        Some(one)
      })
    _ => []
  }
}

///|
/// `traits` sorted as JavaScript's `sort` orders them, by code unit: a
/// recorded script compares them so.
fn sorted(traits : Array[String]) -> Array[String] {
  traits.sort_by((a, b) => {
    let shorter = if a.length() < b.length() { a.length() } else { b.length() }
    for i in 0..<shorter {
      if a.code_unit_at(i) != b.code_unit_at(i) {
        return a.code_unit_at(i).to_int() - b.code_unit_at(i).to_int()
      }
    }
    a.length() - b.length()
  })
  traits
}

///|
/// The control the Inspection's `control` is, `None` when it carries no
/// semantic ID.
fn control_of(control : Json) -> Control? {
  guard control is Object(control) &&
    control.get("semanticId") is Some(String(id)) else {
    return None
  }
  let traits = sorted(texts(control.get("traits")))
  let state : Map[String, Json] = Map([])
  if control.get("value") is Some(String(value)) {
    state["value"] = Json::string(value)
  }
  state["traits"] = Json::array(traits.map(Json::string))
  Some({
    id,
    state: Json::object(state).stringify(),
    secure: traits.contains("secure"),
  })
}

///|
/// What `line` of a trace observed: a BiDi event `moonlight:scene.action`,
/// or a Classic response whose value is an Inspection; `None` for any other.
fn observed(line : Json) -> Observed? {
  guard line is Object(line) else { return None }
  match (line.get("method"), line.get("params"), line.get("value")) {
    (Some(String("moonlight:scene.action")), Some(Object(record)), _) => {
      guard observed_at(record.get("state")) is Some((session, revision)) &&
        record.get("state") is Some(Object(state)) else {
        return None
      }
      let variant = match state.get("variant") {
        Some(Object(_) as variant) => Some(variant.stringify())
        _ => None
      }
      let action = match record.get("action") {
        Some(Object(action)) => action
        _ => Map([])
      }
      let changed = match record.get("outcome") {
        Some(Object(outcome)) => texts(outcome.get("changed"))
        _ => []
      }
      Some(
        Acted({
          session,
          revision,
          scenario: text_of(state, "scenario"),
          variant,
          kind: text_of(action, "kind"),
          target: text_of(action, "semanticId"),
          text: text_of(action, "text"),
          redacted: action.get("redacted") is Some(True),
          changed,
        }),
      )
    }
    (_, _, Some(Object(value))) =>
      match (observed_at(value.get("state")), value.get("controls")) {
        (Some((session, revision)), Some(Array(controls))) =>
          Some(
            Inspected(
              session~,
              revision~,
              controls=controls.filter_map(control_of),
            ),
          )
        _ => None
      }
    _ => None
  }
}

///|
/// The flow the trace `text`, JSON lines as Moonlight records them, observed
/// of the provider session `session`, or of its one session that acted when
/// `None`; or why it is no flow a script can replay.
pub fn read_trace(text : String, session : String?) -> Result[Trace, String] {
  let seen : Array[Observed] = []
  for n, line in text.split("\n").to_array() {
    if line.trim() == "" {
      continue
    }
    let json = @json.parse(line.to_owned()) catch {
      _ => return Err("line \{n + 1} of the trace is not JSON")
    }
    if observed(json) is Some(one) {
      seen.push(one)
    }
  }
  let acted = []
  for one in seen {
    if one is Acted({ session, .. }) && !acted.contains(session) {
      acted.push(session)
    }
  }
  let session = match (session, acted) {
    (Some(session), _) if acted.contains(session) => session
    (Some(session), _) =>
      return Err("the trace holds no action of the session `\{session}`")
    (None, [one]) => one
    (None, []) =>
      return Err("the trace holds no `moonlight:scene.action` event")
    (None, several) =>
      return Err(
        "the trace holds actions of several sessions, \{several.map(s => "`\{s}`").join(", ")}: `--session` names the one to record",
      )
  }
  let actions = seen.filter_map(one => {
    guard one is Acted(action) && action.session == session else { None }
    Some(action)
  })
  guard actions[0] is { scenario: Some(scenario), variant: Some(variant), .. } else {
    return Err("the first action of `\{session}` names no scenario and variant")
  }
  let last_revision = actions[actions.length() - 1].revision
  let mut inspected = None
  for one in seen {
    if one is Inspected(session=of, revision~, controls~) &&
      of == session &&
      revision >= last_revision {
      inspected = Some(controls)
    }
  }
  guard inspected is Some(controls) else {
    return Err(
      "the trace holds no inspection of `\{session}` after its last action: inspect the scene before the recording ends, so the script knows what to expect",
    )
  }
  let carrying = (id : String) => controls.filter(control => control.id == id)
  let inputs = []
  let changed : Array[String] = []
  for action in actions {
    guard action.scenario == Some(scenario) && action.variant == Some(variant) else {
      return Err(
        "the actions of `\{session}` change the scenario or its variant: record one flow from one starting point",
      )
    }
    guard action.kind is Some(kind) else {
      return Err("an action of `\{session}` has no kind")
    }
    guard replayed_kinds.contains(kind) else {
      return Err(
        "an action of `\{session}` is of the kind `\{kind}`, which the profile does not define",
      )
    }
    guard action.target is Some(target) && target != "" else {
      return Err(
        "a `\{kind}` of `\{session}` names no control by its semantic ID: the app must give every control it acts on one",
      )
    }
    let carriers = carrying(target)
    if carriers.length() > 1 {
      return Err(
        "the semantic ID `\{target}` is ambiguous: \{carriers.length()} controls carry it, and a replay would not know which one the `\{kind}` was of; the app must give each its own",
      )
    }
    let secure = carriers.iter().any(control => control.secure)
    let typed = match action.text {
      _ if action.redacted => Some(Sensitive)
      Some(_) if secure => Some(Sensitive)
      Some(text) => Some(Plain(text))
      None if kind == "type" || kind == "key" => Some(Sensitive)
      None => None
    }
    inputs.push({ kind, target, text: typed, })
    for id in action.changed {
      if !changed.contains(id) {
        changed.push(id)
      }
    }
  }
  let expected = changed.map(id => {
    let states = carrying(id).map(control => control.state).join(",")
    (id, "[\{states}]")
  })
  Ok({ session, scenario, variant, inputs, expected, })
}

///|
/// The control of the first of `substitutes` that stands for no sensitive
/// one of `inputs`, if any.
fn stray_substitute(
  substitutes : FixedArray[Substitute],
  inputs : Array[Input],
) -> String? {
  substitutes
  .iter()
  .find_first(substitute => {
    !inputs
    .iter()
    .any(input => {
      input.target == substitute.target && input.text is Some(Sensitive)
    })
  })
  .map(substitute => substitute.target)
}

///|
/// The text a script types for `input`: its own, or for a sensitive one the
/// fixture's substitute `substitutes` gives for its control; or why there
/// is none.
fn typed_text(
  input : Input,
  substitutes : FixedArray[Substitute],
) -> Result[String?, String] {
  match input.text {
    None => Ok(None)
    Some(Plain(text)) => Ok(Some(text))
    Some(Sensitive) =>
      match substitutes.iter().find_first(s => s.target == input.target) {
        Some(substitute) => Ok(Some(substitute.text))
        None =>
          Err(
            "the input to `\{input.target}` is sensitive, and Moonlight keeps no text of it: give the fixture's own, `--substitute \{input.target}=<text>`, never a real one",
          )
      }
  }
}

///|
/// A JavaScript string of `text`.
fn js(text : String) -> String {
  Json::string(text).stringify()
}

///|
/// The line of a recorded script that does `input`, typing `text`.
fn input_line(input : Input, text : String?) -> String {
  let found = "await control(driver, \{js(input.target)})"
  let typed = js(text.unwrap_or(""))
  match input.kind {
    "type" => "  await driver.elementSendKeys(\{found}, \{typed});"
    "clear" => "  await driver.elementClear(\{found});"
    "key" =>
      "  await driver.performActions([{ type: 'key', id: 'keys', actions: [{ type: 'keyDown', value: \{typed} }, { type: 'keyUp', value: \{typed} }] }]);"
    // A click, and a press where it was: the control is found by its
    // semantic ID wherever it is now.
    _ => "  await driver.elementClick(\{found});"
  }
}

///|
/// The script of `flow` that replays `trace`, its expectations asserting the
/// finding `finding`, typing for each sensitive input the fixture's text
/// `substitutes` gives for its control: or why there is none. It pictures the
/// flow's last step after the last input, and its first, when it has more
/// than one, once the scenario is selected.
pub fn recorded_script(
  trace : Trace,
  flow : @ledger.Flow,
  finding : String,
  substitutes : FixedArray[Substitute],
) -> Result[String, String] {
  if stray_substitute(substitutes, trace.inputs) is Some(id) {
    return Err(
      "`--substitute \{id}=…` names no sensitive input of the trace: a substitute stands only for what the trace redacted",
    )
  }
  let lines = []
  for input in trace.inputs {
    match typed_text(input, substitutes) {
      Ok(text) => lines.push(input_line(input, text))
      Err(why) => return Err(why)
    }
  }
  let picture = (step : @ledger.Step) => {
    "  await picture(driver, \{js("[step:\{step.name}]")});"
  }
  let steps = flow.steps
  let first = if steps.length() > 1 { [picture(steps[0])] } else { [] }
  let last = if steps.length() > 0 {
    [picture(steps[steps.length() - 1])]
  } else {
    []
  }
  let expects = trace.expected.map(pair => {
    "  expect(state(seen, \{js(pair.0)})).toEqual(\{pair.1});"
  })
  let title = js("[finding:\{finding}] \{flow.title} ends as recorded")
  let body = [
    "test(\{title}, async ({ driver }) => {",
    "  addExtensionCommands(driver);",
    "  await driver.moonlightSelect(\{js(trace.scenario)}, \{trace.variant});",
    ..first,
    ..lines,
    ..last,
    "  const seen = await driver.moonlightInspect();",
    ..expects,
    "});",
  ]
  Ok(recorded_header + body.join("\n") + "\n")
}

///|
/// What a script recorded from a trace opens with.
let recorded_header : String = trace_words + recorded_helpers

///|
/// The opening words of a script recorded from a trace.
let trace_words : String =
  #|// Recorded by trot-cli from a Moonlight trace (`trot-cli explore --help`):
  #|// record it again rather than edit it. Each control is found by its
  #|// semantic ID, anew for each input, wherever it is and whatever its label;
  #|// the expectations are the state the trace observed after the last input.
  #|

///|
/// What every recorded script imports and defines, after its opening words.
let recorded_helpers : String =
  #|import { test, expect } from '@playwright/test';
  #|import { profile, addExtensionCommands, ELEMENT_KEY } from 'moonlight-protocol/conformance/profile.mjs';
  #|
  #|const control = async (driver, id: string) => {
  #|  const found = await driver.findElement(profile.locatorStrategies[0].name, id);
  #|  if (!found?.[ELEMENT_KEY]) throw new Error(`no control carries the semantic ID ${id}: ${found?.message ?? JSON.stringify(found)}`);
  #|  return found[ELEMENT_KEY];
  #|};
  #|const state = (inspection, id: string) => inspection.controls
  #|  .filter((c) => c.semanticId === id)
  #|  .map((c) => ({ ...(c.value === undefined ? {} : { value: c.value }), traits: [...c.traits].sort() }));
  #|const picture = async (driver, step: string) =>
  #|  test.info().attach(step, { body: Buffer.from(await driver.takeScreenshot(), 'base64'), contentType: 'image/png' });
  #|
  #|

///|
/// What `explore record` does in the product at `dir` with `ledger`, of the
/// flow `flow`, the trace at `trace` holding `text` (`None` when it is not a
/// file): the answer, and the script to write, its path from the
/// repository's root and its text; or the refusal.
pub fn record_script(
  dir : String,
  ledger : @ledger.Ledger,
  flow : String,
  trace : String,
  text : String?,
  finding~ : String,
  session~ : String?,
  substitutes~ : FixedArray[Substitute],
) -> Result[(Answer, String, String), Answer] {
  if ledger.problems.length() > 0 {
    return Err(Answer::broken(dir, Array::from_fixed_array(ledger.problems)))
  }
  guard ledger.entry(flow) is Some(entry) else {
    return Err(no_flow(dir, flow))
  }
  match entry.flow.engine {
    Scene => ()
    Playwright | Appium =>
      return Err(
        Answer::refuse(
          NotScene,
          "`\{flow}` is driven by `\{@help.Table::code(entry.flow.engine)}`, and a trace records a scene flow",
          "`\{binary} explore begin --flow \{flow} --engine scene`, if it is one",
        ),
      )
  }
  guard entry.flow.script is Some(script) else {
    return Err(
      Answer::refuse(
        NoScript,
        "`\{flow}` names no script to write",
        "`\{binary} explore begin --flow \{flow} --script <path>`",
      ),
    )
  }
  if !entry.findings.iter().any(f => f.id == finding) {
    return Err(no_finding(flow, finding))
  }
  let bad = (why : String) => {
    Err(
      Answer::refuse(
        BadTrace,
        "`\{trace}`: \{why}",
        "record the flow in Moonlight again, or give what the message names",
      ),
    )
  }
  guard text is Some(text) else { return bad("there is no such file") }
  let read = match read_trace(text, session) {
    Ok(read) => read
    Err(why) => return bad(why)
  }
  match recorded_script(read, entry.flow, finding, substitutes) {
    Ok(written) =>
      Ok(
        (
          Scripted(
            flow~,
            script~,
            session=read.session,
            inputs=read.inputs.length(),
            expects=FixedArray::from_array(read.expected.map(pair => pair.0)),
          ),
          script,
          written,
        ),
      )
    Err(why) => bad(why)
  }
}
