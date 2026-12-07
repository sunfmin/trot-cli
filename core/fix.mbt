///|
/// What `fix` does: end a defect fixed or filed.
#derive(Eq, Debug)
pub(all) enum FixVerb {
  /// `trot-cli fix done <id> --flow <flow>`: the fix is committed, and a
  /// replay of the flow sees it green.
  Done(flow~ : String, id~ : String, up_timeout~ : UpTimeout)
  /// `trot-cli fix filed <id> --flow <flow> --issue <checkout>#<n>`.
  Filed(flow~ : String, id~ : String, issue~ : String)
}

///|
/// `--issue` from its text, `<checkout>#<n>`: a name, `#`, a number; or why
/// it is not one.
pub fn issue(text : String) -> Result[String, String] {
  let refused = Err(
    "`--issue` is `<checkout>#<n>`, such as `shop#12`, not `\{text}`",
  )
  guard text.split_once("#") is Some((checkout, number)) else { return refused }
  let name_ok = checkout.length() > 0 &&
    checkout
    .iter()
    .all(c => (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')
  let number_ok = number.length() > 0 &&
    number.iter().all(c => c >= '0' && c <= '9')
  if name_ok && number_ok {
    Ok(text)
  } else {
    refused
  }
}

///|
/// `finding` with the change of `status` today appended.
fn changed(
  finding : @ledger.Finding,
  status : @ledger.Status,
  today : String,
  issue? : String,
  reason? : String,
) -> @ledger.Finding {
  let history = Array::from_fixed_array(finding.history)
  history.push({ status, at: today, issue, reason, })
  { ..finding, history: FixedArray::from_array(history), }
}

///|
/// The defect `id` of `flow`, with its flow's entry: refused when the ledger
/// has no such flow or finding, or when it is no defect, or withdrawn.
fn defect(
  dir : String,
  ledger : @ledger.Ledger,
  flow : String,
  id : String,
) -> Result[(@ledger.Entry, @ledger.Finding), Answer] {
  guard ledger.entry(flow) is Some(entry) else {
    return Err(no_flow(dir, flow))
  }
  guard entry.findings.iter().find_first(f => f.id == id) is Some(finding) else {
    return Err(
      Answer::refuse(
        NoFinding,
        "`\{flow}` has no finding `\{id}`",
        "run `\{binary} finding list --flow \{flow}` for the findings it has",
      ),
    )
  }
  if finding.kind != Defect || finding.status() == Withdrawn {
    return Err(not_open(flow, finding))
  }
  Ok((entry, finding))
}

///|
/// The refusal of `finding`, which is no defect waiting for its end.
fn not_open(flow : String, finding : @ledger.Finding) -> Answer {
  let what = if finding.kind != Defect {
    "a \{@help.Table::code(finding.kind)}, which needs no end"
  } else {
    "\{@help.Table::code(finding.status())} already"
  }
  Answer::refuse(
    NotOpen,
    "the finding `\{finding.id}` of `\{flow}` is \{what}",
    "run `\{binary} finding list --flow \{flow} --kind defect --open` for the defects still open",
  )
}

///|
/// What `fix filed` answers and writes: the defect `filed` as `issue`, once.
fn file(
  dir : String,
  ledger : @ledger.Ledger,
  flow : String,
  id : String,
  issue : String,
  today : String,
) -> Result[(Answer, Array[Write]), Answer] {
  let finding = match defect(dir, ledger, flow, id) {
    Ok((_, finding)) => finding
    Err(refused) => return Err(refused)
  }
  match finding.history.last() {
    Some({ status: Fixed, .. }) => Err(not_open(flow, finding))
    Some({ status: Filed, issue: Some(was), .. }) if was == issue =>
      Ok((Recorded(finding={ flow, finding, }), []))
    _ => {
      let finding = changed(finding, Filed, today, issue~)
      let path = @ledger.flow_path(flow, "findings/\{id}.json")
      Ok(
        (
          Recorded(finding={ flow, finding, }),
          [(path, ToJson::to_json(finding))],
        ),
      )
    }
  }
}

///|
/// The flow and defect `fix done` proves fixed; refused as `replay` is, and
/// as `defect` is. A defect fixed already is answered as it is, with
/// nothing to run: `Err` holds that answer.
pub fn fixing(
  request : Request,
  tree : @ledger.Tree,
  ledger : @ledger.Ledger,
  scripts : FixedArray[@ledger.File],
) -> Result[(@ledger.Entry, @ledger.Finding), Answer] {
  guard request is Fix(verb=Done(flow~, id~, ..), dir~) else {
    return Err(Answer::usage("not `fix done`"))
  }
  if plan(request, tree, ledger, scripts) is Err(refused) {
    return Err(refused)
  }
  defect(dir, ledger, flow, id).bind(target => {
    if target.1.status() == Fixed {
      Err(Recorded(finding={ flow, finding: target.1, }))
    } else {
      Ok(target)
    }
  })
}

///|
/// Why `fix done` on `head` cannot prove `finding` of `entry` fixed before
/// it runs: no red recorded on a commit before `head` (`earlier` says
/// whether the recorded red's commit is an ancestor of `head`), or a red
/// recorded on `head` itself. `None` when the red is earlier.
pub fn unproven(
  entry : @ledger.Entry,
  finding : @ledger.Finding,
  head : String,
  earlier : Bool,
) -> Answer? {
  let flow = entry.flow.name
  let replay = "run `\{binary} replay --flow \{flow}` on the commit before the fix, while it is red"
  match entry.red(finding.id) {
    None =>
      Some(
        Answer::refuse(
          NoRed,
          "no replay of `\{flow}` recorded the defect `\{finding.id}` red",
          "\{replay}, then commit the fix and run `fix done` again",
        ),
      )
    Some(red) if red == head =>
      Some(
        Answer::refuse(
          StillRed,
          "the defect `\{finding.id}` of `\{flow}` was seen red on this commit, \{head}",
          "commit the fix, then run `fix done` again",
        ),
      )
    Some(red) if !earlier =>
      Some(
        Answer::refuse(
          NoRed,
          "the defect `\{finding.id}` of `\{flow}` was last seen red on \{red}, which is not a commit before this one",
          "\{replay}, then commit the fix and run `fix done` again",
        ),
      )
    Some(_) => None
  }
}

///|
/// What `fix done` answers of `finding` of `entry` and writes, from the
/// replay `run` of its flow on `head`: fixed when it passed, refused
/// `still_red` when it did not. Either way the flow's replay record is
/// written, as `replay` writes it.
pub fn fix_done(
  entry : @ledger.Entry,
  finding : @ledger.Finding,
  head : String,
  run : Run,
  today : String,
) -> (Answer, Array[Write]) {
  let flow = entry.flow.name
  let (replay, record) = flow_replay(entry, run.report(), head)
  let writes = [
    (@ledger.flow_path(flow, @ledger.replay_file), ToJson::to_json(record)),
    ..settled(entry, replay, today, also=finding.id),
  ]
  let seen = replay.findings.iter().find_first(f => f.id == finding.id)
  if seen is Some({ outcome: Some(Passed), .. }) {
    let fixed = changed(finding, Fixed, today)
    return (Fixed(finding={ flow, finding: fixed, }, replay~), writes)
  }
  let why = match (replay.verdict, seen) {
    (_, Some({ outcome: Some(Failed), message, .. })) =>
      "failed\{message.map(m => " (\{m})").unwrap_or("")}"
    (verdict, _) =>
      "was not asserted: the replay ended `\{@help.Table::code(verdict)}`"
  }
  (
    Answer::refuse(
      StillRed,
      "the defect `\{finding.id}` of `\{flow}` \{why} in the replay on \{head}",
      "fix it until its test passes, commit, then run `fix done` again",
    ),
    writes,
  )
}

///|
/// The findings of `entry` that `replay` ends fixed, each written with its
/// `fixed` change: every `filed` defect it saw pass, and `also`, the one
/// `fix done` proves.
fn settled(
  entry : @ledger.Entry,
  replay : FlowReplay,
  today : String,
  also? : String,
) -> Array[Write] {
  let writes = []
  for finding in entry.findings {
    let ending = finding.kind == Defect &&
      (finding.status() == Filed || Some(finding.id) == also)
    let passed = replay.findings
      .iter()
      .any(f => f.id == finding.id && f.outcome == Some(Passed))
    if ending && passed {
      writes.push(
        (
          @ledger.flow_path(entry.flow.name, "findings/\{finding.id}.json"),
          ToJson::to_json(changed(finding, Fixed, today)),
        ),
      )
    }
  }
  writes
}
