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
/// The defect `id` of `entry`'s flow: refused when the flow has no such
/// finding, or when it is no defect, or withdrawn.
fn defect(
  entry : @ledger.Entry,
  id : String,
) -> Result[@ledger.Finding, Answer] {
  let flow = entry.flow.name
  match entry.findings.iter().find_first(f => f.id == id) {
    None => Err(no_finding(flow, id))
    Some(finding) if finding.kind != Defect || finding.status() == Withdrawn =>
      Err(not_open(flow, finding))
    Some(finding) => Ok(finding)
  }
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
/// The defect `id` of `flow` as `fix filed` makes it of `old`: `filed` as
/// `issue`, once; refused unless it is a defect open or filed.
fn filing(
  flow : String,
  id : String,
  old : @ledger.Finding?,
  issue : String,
  today : String,
) -> Result[@ledger.Finding, Answer] {
  match old {
    None => Err(no_finding(flow, id))
    Some(finding) =>
      match finding.history.last() {
        _ if finding.kind != Defect => Err(not_open(flow, finding))
        Some({ status: Fixed | Withdrawn, .. }) => Err(not_open(flow, finding))
        Some({ status: Filed, issue: Some(was), .. }) if was == issue =>
          Ok(finding)
        _ => Ok(changed(finding, Filed, today, issue~))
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
  guard request is Fix(verb=Done(id~, ..), ..) else {
    return Err(Answer::usage("not `fix done`"))
  }
  let entry = match plan(request, tree, ledger, scripts) {
    Ok(entries) => entries[0]
    Err(refused) => return Err(refused)
  }
  defect(entry, id).bind(finding => {
    if finding.status() == Fixed {
      Err(Recorded(finding={ flow: entry.flow.name, finding, }))
    } else {
      Ok((entry, finding))
    }
  })
}

///|
/// Why `fix done` on `head` cannot prove `finding` of `flow` fixed before
/// it runs, `red` the commit of the last replay that saw it fail: no red,
/// or one not before `head` (`earlier` says whether it is an ancestor of
/// `head`), or a red on `head` itself. `None` when the red is earlier.
pub fn unproven(
  flow : String,
  finding : @ledger.Finding,
  red : String?,
  head : String,
  earlier : Bool,
) -> Answer? {
  let id = finding.id
  let no_red = (why : String) => {
    Some(
      Answer::refuse(
        NoRed,
        why,
        "run `\{binary} replay --flow \{flow}` on the commit before the fix, while it is red, then commit the fix and run `fix done` again",
      ),
    )
  }
  match red {
    None => no_red("no replay of `\{flow}` recorded the defect `\{id}` red")
    Some(red) if red == head =>
      Some(
        Answer::refuse(
          StillRed,
          "the defect `\{id}` of `\{flow}` was seen red on this commit, \{head}",
          "commit the fix, then run `fix done` again",
        ),
      )
    Some(red) if !earlier =>
      no_red(
        "the defect `\{id}` of `\{flow}` was last seen red on \{red}, which is not a commit before this one",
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
  let (replay, writes, ended) = replay_writes(
    entry,
    run.report(),
    head,
    today,
    also=finding.id,
  )
  if ended.iter().find_first(f => f.id == finding.id) is Some(fixed) {
    return (Fixed(finding={ flow, finding: fixed, }, replay~), writes)
  }
  let seen = replay.findings.iter().find_first(f => f.id == finding.id)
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
/// The replay of `entry` on `commit` from `report`, and what it writes: its
/// replay record, and each finding it ends `fixed` as of `today`, every
/// `filed` defect it saw pass and `also`, the one `fix done` proves; those
/// findings, too.
fn replay_writes(
  entry : @ledger.Entry,
  report : Result[(Array[Test], Array[String]), String],
  commit : String,
  today : String,
  also? : String,
  handed? : Handed,
) -> (FlowReplay, Array[Write], Array[@ledger.Finding]) {
  let flow = entry.flow.name
  let (replay, record) = flow_replay(entry, report, commit, handed?)
  let writes = [
    (@ledger.flow_path(flow, @ledger.replay_file), ToJson::to_json(record)),
  ]
  let ended = []
  for finding in entry.findings {
    let ending = finding.kind == Defect &&
      (finding.status() == Filed || Some(finding.id) == also)
    let passed = replay.findings
      .iter()
      .any(f => f.id == finding.id && f.outcome == Some(Passed))
    if ending && passed {
      let fixed = changed(finding, Fixed, today)
      ended.push(fixed)
      writes.push(
        (
          @ledger.flow_path(flow, "findings/\{finding.id}.json"),
          ToJson::to_json(fixed),
        ),
      )
    }
  }
  (replay, writes, ended)
}
