///|
/// A flow as Moonlight's live session recorded it (`GET /live/<id>/recording`,
/// `moonlight.recording` version 1): the scenario and variant it started
/// from, the variant as JSON text, and each action with its outcome, in
/// order. `moon prove` cannot read a `Json` in a struct. Where it was
/// rendered, as each action's state observed it (profile 1.2): the target
/// its session was bound to, if any, and the runtime; `None` for a recording
/// from before, of unknown provenance.
#derive(Eq, Debug)
pub(all) struct Recording {
  scenario : String
  variant : String
  actions : Array[(Input, Outcome)]
  target : @ledger.Target?
  runtime : @ledger.Runtime?
}

///|
/// Where an action's state was rendered: its observation's target and
/// runtime, `None` when it carries none; or why it reads as neither.
fn rendered(
  state : Json?,
) -> Result[(@ledger.Target?, @ledger.Runtime)?, String] {
  guard state is Some({ "observation": observation, .. }) else {
    return Ok(None)
  }
  guard observation is { "runtime": runtime, .. } else {
    return Err("carries an observation without its runtime")
  }
  let faults = []
  let runtime = @ledger.runtime_from(runtime, faults, strict=false)
  let target = match observation {
    { "target": target, .. } =>
      Some(@ledger.target_from(target, faults, strict=false))
    _ => None
  }
  if faults.is_empty() {
    Ok(Some((target, runtime)))
  } else {
    Err(
      "carries an observation that is not the profile's: \{faults.join("; ")}",
    )
  }
}

///|
/// What an action changed, as the profile's Outcome says: the semantic IDs
/// whose state changed, sorted by code unit, and the control focused after,
/// if any.
#derive(Eq, Debug)
pub(all) struct Outcome {
  changed : Array[String]
  focus : String?
}

///|
/// The recording `text` holds, or why it is none a script can replay.
pub fn read_recording(text : String) -> Result[Recording, String] {
  let json = @json.parse(text) catch {
    _ => return Err("the recording is not JSON")
  }
  guard json is Object(top) &&
    top.get("kind") == Some(Json::string("moonlight.recording")) &&
    top.get("version") is Some(Number(version, ..)) &&
    version == 1.0 else {
    return Err(
      "the recording is not Moonlight's, `{\"kind\": \"moonlight.recording\", \"version\": 1, …}`",
    )
  }
  guard text_of(top, "scenario") is Some(scenario) &&
    scenario != "" &&
    top.get("variant") is Some(Object(_) as variant) else {
    return Err("the recording names no scenario and variant it started from")
  }
  let variant = variant.stringify()
  guard top.get("actions") is Some(Array(records)) && records.length() > 0 else {
    return Err("the recording holds no action")
  }
  let actions = []
  let mut first : (@ledger.Target?, @ledger.Runtime)? = None
  for n, record in records {
    let at = "action \{n + 1} of the recording"
    guard record is Object(record) &&
      record.get("action") is Some(Object(action)) &&
      record.get("outcome") is Some(Object(outcome)) else {
      return Err("\{at} is not an ActionRecord, `{state, action, outcome}`")
    }
    if record.get("state") is Some(Object(state)) &&
      (
        text_of(state, "scenario") != Some(scenario) ||
        state.get("variant").map(v => v.stringify()) != Some(variant)
      ) {
      return Err(
        "\{at} is of another scenario or variant than the recording's: record one flow from one starting point",
      )
    }
    let here = match rendered(record.get("state")) {
      Ok(here) => here
      Err(why) => return Err("\{at} \{why}")
    }
    if n == 0 {
      first = here
    } else if here != first {
      return Err(
        "\{at} was rendered \{where_(here)}, action 1 \{where_(first)}: the host changed during the recording; record the flow again on one host",
      )
    }
    guard text_of(action, "kind") is Some(kind) else {
      return Err("\{at} has no kind")
    }
    guard replayed_kinds.contains(kind) else {
      return Err(
        "\{at} is of the kind `\{kind}`, which the profile does not define",
      )
    }
    guard text_of(action, "semanticId") is Some(target) && target != "" else {
      return Err(
        "\{at}, a `\{kind}`, names no control by its semantic ID: the app must give every control it acts on one",
      )
    }
    let text = match text_of(action, "text") {
      _ if action.get("redacted") is Some(True) => Some(Sensitive)
      Some(text) => Some(Plain(text))
      None if kind == "type" || kind == "key" => Some(Sensitive)
      None => None
    }
    let changed = sorted(texts(outcome.get("changed")))
    actions.push(
      ({ kind, target, text, }, { changed, focus: text_of(outcome, "focus"), }),
    )
  }
  Ok({
    scenario,
    variant,
    actions,
    target: first.bind(f => f.0),
    runtime: first.map(f => f.1),
  })
}

///|
/// Where an action was rendered, in words.
fn where_(here : (@ledger.Target?, @ledger.Runtime)?) -> String {
  match here {
    None => "with no observation"
    Some((target, runtime)) => {
      let bound = target.map(t => " for `\{t.code()}`").unwrap_or("")
      "on \{runtime.describe()}\{bound}"
    }
  }
}

///|
/// The target a flow recorded from `recording` is bound to: `given`, else
/// the one the flow has, `kept`, else the recording's own when it was
/// rendered on a host that serves it, accepting compatibility mode as
/// `accept` says when given; or why there is none to choose. A recording
/// bound to a target and rendered on a host that does not serve it, an
/// iPhone's drawn on a Mac, is no evidence of that target: its actions are
/// kept only for a target named.
pub fn recorded_target(
  recording : Recording,
  given : @ledger.Target?,
  kept : @ledger.Target?,
  accept? : Bool,
) -> Result[@ledger.Target?, String] {
  if given is Some(_) {
    return Ok(given)
  }
  if kept is Some(_) {
    return Ok(kept)
  }
  let target = recording.target.map(target => {
    ..target,
    compatibility: accept.unwrap_or(target.compatibility),
  })
  match (target, recording.runtime) {
    (Some(target), Some(runtime)) if runtime.satisfies(target) =>
      Ok(Some(target))
    (Some(target), Some(runtime)) =>
      Err(
        "it was recorded for `\{target.code()}` on \{runtime.describe()}, a host that does not serve it: give `--target \{target.code()}` to keep its actions for a flow replayed only on such a host, or record it again on one",
      )
    _ => Ok(None)
  }
}

///|
/// The steps of a flow recorded as `recording`, one per action: named by its
/// place, kind and control, described by its outcome, on the scenario's
/// screen.
pub fn recording_steps(recording : Recording) -> FixedArray[@ledger.Step] {
  FixedArray::from_array(
    recording.actions.mapi((i, one) => {
      let (input, outcome) = one
      let changed = if outcome.changed.is_empty() {
        "Changes nothing"
      } else {
        "Changes \{outcome.changed.join(", ")}"
      }
      let focus = match outcome.focus {
        Some(id) => "; \{id} focused"
        None => "; nothing focused"
      }
      @ledger.Step::{
        name: "\{i + 1}. \{input.kind} \{input.target}",
        description: changed + focus,
        screen: recording.scenario,
        state: "after step \{i + 1}",
      }
    }),
  )
}

///|
/// The expected outcome of one step, as the script compares it.
fn outcome_json(outcome : Outcome) -> String {
  let json : Map[String, Json] = {
    "changed": Json::array(outcome.changed.map(Json::string)),
  }
  if outcome.focus is Some(id) {
    json["focus"] = Json::string(id)
  }
  Json::object(json).stringify()
}

///|
/// The script of `flow`, its steps those `recording_steps` made, that
/// replays `recording` and asserts each step's outcome as the finding
/// `finding`, typing for each sensitive input the fixture's text
/// `substitutes` gives for its control, and telling the variants of a session
/// apart by the `ids` of its targets; or why there is none.
pub fn recording_script(
  recording : Recording,
  flow : @ledger.Flow,
  finding : String,
  substitutes : FixedArray[Substitute],
  ids~ : Map[String, Json] = Map([]),
) -> Result[String, String] {
  if stray_substitute(substitutes, recording.actions.map(one => one.0))
    is Some(id) {
    return Err(
      "`--substitute \{id}=…` names no redacted input of the recording: a substitute stands only for what Moonlight did not keep",
    )
  }
  let lines = []
  for i, one in recording.actions {
    let (input, outcome) = one
    let text = match typed_text(input, substitutes) {
      Ok(text) => text
      Err(why) => return Err(why)
    }
    lines.push("  before = await driver.moonlightInspect();")
    lines.push(input_line(input, text))
    lines.push(
      "  await picture(driver, \{js("[step:\{flow.steps[i].name}]")});",
    )
    lines.push(
      "  expect(outcome(before, await driver.moonlightInspect(), \{js(input.kind)}, \{js(input.target)})).toEqual(\{outcome_json(outcome)});",
    )
  }
  let title = js(
    "[finding:\{finding}] \{flow.title}: each step ends as recorded",
  )
  let body = [
    "test(\{title}, async ({ driver }) => {",
    "  addExtensionCommands(driver);",
    "  await driver.moonlightSelect(\{js(recording.scenario)}, await offered(driver, \{js(recording.scenario)}, \{starting(recording).0}));",
    "  let before;",
    ..lines,
    "});",
  ]
  Ok(
    recording_words +
    recorded_helpers +
    "\{ids_prefix}\{Json::object(ids).stringify()};\n" +
    variant_helpers +
    outcome_helpers +
    body.join("\n") +
    "\n",
  )
}

///|
/// What a script selects the recorded variant by, as JSON text, and the
/// variant's `id`, if its provider gives one. The size is the target's, an
/// iPhone's on an iPhone and a Mac window's on a Mac, and the id names that
/// display: neither is among what it selects by, so one script serves the
/// flows of every target.
fn starting(recording : Recording) -> (String, String?) {
  let kept : Map[String, Json] = Map([])
  let mut id = None
  let parsed = Some(@json.parse(recording.variant)) catch { _ => None }
  if parsed is Some(Object(fields)) {
    for key, value in fields {
      match (key, value) {
        ("width" | "height", _) => ()
        ("id", String(text)) => id = Some(text)
        _ => kept[key] = value
      }
    }
  }
  (Json::object(kept).stringify(), id)
}

///|
/// What the line of a recorded script that keeps its ids opens with: JSON of
/// the id of the variant recorded on each target, by the target's code, or
/// `unbound` for a recording of none, and a semicolon follow.
let ids_prefix : String = "const recordedIds = "

///|
/// The ids the recorded script `script` keeps; none in one from before it
/// kept them.
fn recorded_ids(script : String) -> Map[String, Json] {
  for line in script.split("\n") {
    if line.strip_prefix(ids_prefix) is Some(rest) &&
      rest.strip_suffix(";") is Some(json) {
      let parsed = Some(@json.parse(json)) catch { _ => None }
      if parsed is Some(Object(ids)) {
        return ids
      }
    }
  }
  Map([])
}

///|
/// How a script recorded from a recording picks the variant it selects: the
/// first the session lists of its scenario in the recorded locale and
/// appearance, whatever its size; where several fit, two text sizes of one
/// display, the one of the id recorded on the session's target, if any.
let variant_helpers : String =
  #|const offered = async (driver, scenario: string, recorded) => {
  #|  const listed = (await driver.moonlightListScenarios()).scenarios.find((s) => s.id === scenario);
  #|  const fit = (listed?.variants ?? []).filter((v) => Object.keys(recorded).every((k) => JSON.stringify(v[k]) === JSON.stringify(recorded[k])));
  #|  const bound = driver.capabilities['moonlight:target'];
  #|  const id = recordedIds[bound ? `${bound.platform}/${bound.deviceFamily}` : 'unbound'];
  #|  const variant = fit.length > 1 && id ? fit.find((v) => v.id === id) : fit[0];
  #|  if (!variant) throw new Error(`the session offers ${scenario} in no variant of ${JSON.stringify({ ...recorded, id })}: ${JSON.stringify(listed?.variants ?? [])}`);
  #|  return variant;
  #|};
  #|

///|
/// The opening words of a script recorded from a recording.
let recording_words : String =
  #|// Recorded by trot-cli from a Moonlight recording (`trot-cli explore --help`):
  #|// record it again rather than edit it. Each control is found by its
  #|// semantic ID, anew for each input, wherever it is and whatever its label;
  #|// each step expects the outcome Moonlight recorded of it: the controls whose
  #|// value or traits changed, the one typed into among them, and the one focused.
  #|

///|
/// How a script recorded from a recording works out an action's outcome.
let outcome_helpers : String =
  #|const observed = (inspection) => {
  #|  const seen = new Map();
  #|  for (const c of inspection.controls) {
  #|    if (typeof c.semanticId !== 'string') continue;
  #|    const traits = (c.traits ?? []).filter((t) => t !== 'focused').map((t) => JSON.stringify(t)).join(',');
  #|    const value = c.value === undefined ? '' : JSON.stringify(c.value);
  #|    seen.set(c.semanticId, (seen.get(c.semanticId) ?? '') + value + traits + ';');
  #|  }
  #|  return seen;
  #|};
  #|const outcome = (before, after, kind: string, id: string) => {
  #|  const was = observed(before), now = observed(after);
  #|  const changed = [...now.keys()]
  #|    .filter((k) => was.get(k) !== now.get(k) || (k === id && (kind === 'type' || kind === 'clear')))
  #|    .sort();
  #|  const focused = after.controls
  #|    .filter((c) => typeof c.semanticId === 'string' && (c.traits ?? []).includes('focused'))
  #|    .map((c) => c.semanticId);
  #|  return focused.length === 0 ? { changed } : { changed, focus: focused[focused.length - 1] };
  #|};
  #|
  #|

///|
/// What `explore record --recording` does in the product at `dir` with
/// `ledger`: the flow `flow` defined from the recording at `source` holding
/// `text` (`None` when there is none), its steps one per action, `edit`'s
/// title, description and script set (a new flow takes all three); its
/// finding `finding`, a baseline registered on `today` when the flow has
/// none of that id. Of a script another flow names too, its text among
/// `scripts`, the test is kept, and the recording refused unless its actions
/// and outcomes are the script's and its variant the one recorded on its
/// target, where another flow of that target names the script. The answer,
/// the ledger's files to write, and the script to write, its path from the
/// repository's root and its text; or the refusal.
pub fn record_flow(
  dir : String,
  ledger : @ledger.Ledger,
  flow : String,
  source : String,
  text : String?,
  finding~ : String,
  edit~ : FlowEdit,
  substitutes~ : FixedArray[Substitute],
  scripts~ : FixedArray[@ledger.File],
  today~ : String,
) -> Result[(Answer, Array[Write], String, String), Answer] {
  let problems = ledger.problems
    .iter()
    .filter(p => !(p.rule is NoLedger))
    .to_array()
  if problems.length() > 0 {
    return Err(Answer::broken(dir, problems))
  }
  let old = ledger.entry(flow)
  match old {
    Some({ flow: { engine: Playwright | Appium as engine, .. }, .. }) =>
      return Err(
        Answer::refuse(
          NotScene,
          "`\{flow}` is driven by `\{@help.Table::code(engine)}`, and a recording records a scene flow",
          "record it under another `--flow`",
        ),
      )
    Some(_) => ()
    None =>
      if edit.title is None || edit.description is None || edit.script is None {
        return Err(
          Answer::usage(
            "`\{flow}` is a new flow: `explore record --recording` takes its `--title`, `--description` and `--script`",
          ),
        )
      }
  }
  let bad = (why : String) => {
    Err(
      Answer::refuse(
        BadTrace,
        "`\{source}`: \{why}",
        "record the flow in Moonlight again, or give what the message names",
      ),
    )
  }
  guard text is Some(text) else { return bad("there is no such file") }
  let recording = match read_recording(text) {
    Ok(recording) => recording
    Err(why) => return bad(why)
  }
  let target = match
    recorded_target(
      recording,
      edit.target,
      old.bind(entry => entry.flow.target),
      accept?=edit.accept,
    ) {
    Ok(target) => target
    Err(why) => return bad(why)
  }
  let edit = {
    ..edit,
    engine: Some(Scene),
    steps: Some(recording_steps(recording)),
    order: None,
    target,
  }
  let (entry, writes) = match begin(ledger, flow, edit) {
    Ok((Flow(entry~), writes)) => (entry, writes)
    Ok((answer, _)) | Err(answer) => return Err(answer)
  }
  let defined = entry.flow
  guard defined.script is Some(script) && script != "" else {
    return Err(
      Answer::refuse(
        NoScript,
        "`\{flow}` names no script to write",
        "give `--script <path>`",
      ),
    )
  }
  let findings = Array::from_fixed_array(entry.findings)
  if !findings.iter().any(f => f.id == finding) {
    let baseline : @ledger.Finding = {
      id: finding,
      kind: Baseline,
      severity: None,
      should_hold: "Each step ends as recorded in Moonlight: the same controls change, the same one is focused",
      seen: "Recorded in Moonlight on \{recording.scenario}, \{recording.actions.length()} steps, each as its step describes",
      repro: defined.steps.map(step => step.name),
      history: [{ status: Open, at: today, issue: None, reason: None, }],
    }
    match shaped(baseline, "the finding `\{finding}`") {
      Ok(baseline) => {
        findings.push(baseline)
        writes.push(
          (
            @ledger.flow_path(flow, "findings/\{finding}.json"),
            ToJson::to_json(baseline),
          ),
        )
      }
      Err(refused) => return Err(refused)
    }
  }
  let sharers = ledger.entries
    .iter()
    .filter(other => {
      other.flow.name != flow && other.flow.script == Some(script)
    })
    .to_array()
  let kept = if sharers.is_empty() {
    None
  } else {
    scripts.iter().find_first(file => file.path == script).bind(f => f.text)
  }
  let ids = kept.map(recorded_ids).unwrap_or(Map([]))
  // The id names a display of the target it was recorded on, whichever the
  // flow is bound to.
  let on = (if recording.target is None {
    defined.target
  } else {
    recording.target
  }).map(target => target.code())
  let key = on.unwrap_or("unbound")
  let id = starting(recording).1.map(Json::string)
  if ids.get(key) is Some(String(there) as other) &&
    id != Some(other) &&
    sharers
    .iter()
    .find_first(other => other.flow.target.map(t => t.code()) == on)
    is Some(sharer) {
    return bad(
      "`\{script}` is the script of `\{sharer.flow.name}` too, and `\{sharer.flow.name}` starts it in the variant `\{there}` on `\{key}`, not in this recording's: record it in that variant, or give another `--script`",
    )
  }
  match id {
    Some(id) => ids[key] = id
    None => ids.remove(key)
  }
  let written = match
    recording_script(recording, defined, finding, substitutes, ids~) {
    Ok(written) => written
    Err(why) => return bad(why)
  }
  let written = match (sharers, kept) {
    ([other, ..], Some(kept)) => {
      let (opening, test_) = opened(written)
      let (before, kept) = opened(kept)
      match first_difference(kept, test_) {
        None => opening + kept
        Some((line, there, here)) =>
          return bad(
            "`\{script}` is the script of `\{other.flow.name}` too, and this recording is not its: line \{before.split("\n").count().to_int() - 1 + line} is `\{there}` there, `\{here}` here. Flows share a script only with the same actions and outcomes: record them so, or give another `--script`",
          )
      }
    }
    _ => written
  }
  Ok(
    (
      Flow(entry={
        ..entry,
        flow: defined,
        findings: FixedArray::from_array(findings),
      }),
      writes,
      script,
      written,
    ),
  )
}

///|
/// The recorded script `script` as what it opens with, which is trot-cli's
/// and written anew by each recording, and its test.
fn opened(script : String) -> (String, String) {
  let at = script.find("\ntest(").map_or(0, at => at + 1)
  (
    script.clamped_view(end=at).to_owned(),
    script.clamped_view(start=at).to_owned(),
  )
}

///|
/// The first line, counted from 1, where the tests `kept` and `written`
/// differ, and that line of each (empty past its end); `None` when they are
/// the same but for the title of the test after its finding.
fn first_difference(
  kept : String,
  written : String,
) -> (Int32, String, String)? {
  let there = kept.split("\n")
  let here = written.split("\n")
  let titled = (line : StringView) => {
    if line.has_prefix("test(") && line.find("]") is Some(at) {
      line.clamped_view(end=at + 1)
    } else {
      line
    }
  }
  for i = 1; ; i = i + 1 {
    match (there.next(), here.next()) {
      (None, None) => break
      (a, b) => {
        let a = a.unwrap_or("")
        let b = b.unwrap_or("")
        if titled(a) != titled(b) {
          return Some((i, a.to_owned(), b.to_owned()))
        }
      }
    }
  }
  None
}
