///|
/// The shop's `index.html` with its defect fixed: the total follows the
/// count.
async fn shop_fixed(dir : String) -> Unit {
  let page = @fs.read_text("\{dir}/index.html")
  @fs.write_text(
    "\{dir}/index.html",
    page.replace(old="= '$10';", new="= '$' + count * 10;"),
  )
}

///|
/// The codes the answer `json` refuses with.
fn refused_codes(json : Json) -> Array[String] {
  let answer : @core.Answer? = Some(@json.from_json(json)) catch { _ => None }
  match answer {
    Some(Refused(faults~, ..)) =>
      faults.iter().map(f => @help.Table::code(f.code)).to_array()
    _ => []
  }
}

///|
async test "fix done: red on an earlier commit, green now, is fixed" {
  let exe = binary()
  let dir = shop([])
  let fix = ["fix", "done", "cart-total", "--flow", "checkout"]
  let (unseen, never) = on(dir, fix, exe)
  ignore(done(dir, ["replay", "--flow", "checkout"], exe))
  let (here, same) = on(dir, fix, exe)
  @fs.write_text("\{dir}/notes.txt", "not a fix\n")
  commit(dir)
  let (still, red) = on(dir, fix, exe)
  shop_fixed(dir)
  commit(dir)
  let fixed = done(dir, fix, exe)
  let again = done(dir, fix, exe)
  let finding = @fs.read_text(
    "\{dir}/qa/flows/checkout/findings/cart-total.json",
  )
  let status = sh(dir, "git status --porcelain")
  commit(dir)
  let (open, _) = on(dir, ["check", "--open"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq((unseen, refused_codes(never)), (10, ["no_red"]))
  assert_eq((here, refused_codes(same)), (10, ["still_red"]))
  assert_eq((still, refused_codes(red)), (10, ["still_red"]))
  guard (@json.from_json(fixed) : @core.Answer) is Fixed(finding=f, replay~) else {
    fail(fixed.stringify())
  }
  assert_eq(f.finding.status(), Fixed)
  assert_eq(replay.verdict, Green)
  assert_true((@json.from_json(again) : @core.Answer) is Recorded(_))
  let finding : @ledger.Finding = @json.from_json(@json.parse(finding))
  assert_eq(finding.status(), Fixed)
  assert_eq(
    status, " M qa/flows/checkout/findings/cart-total.json\n M qa/flows/checkout/replay.json\n",
  )
  assert_eq(open, 0)
}

///|
async test "fix filed records the issue, and a malformed one is refused" {
  let exe = binary()
  let dir = product([])
  let filed = done(
    dir,
    ["fix", "filed", "cart-total", "--flow", "checkout", "--issue", "shop#3"],
    exe,
  )
  let (bad, _) = on(
    dir,
    ["fix", "filed", "cart-total", "--flow", "checkout", "--issue", "3"],
    exe,
  )
  let (baseline, not_open) = on(
    dir,
    ["fix", "filed", "bigger-button", "--flow", "checkout", "--issue", "shop#4"],
    exe,
  )
  @fs.remove(dir, recursive=true)
  guard (@json.from_json(filed) : @core.Answer) is Recorded(finding~) else {
    fail(filed.stringify())
  }
  assert_eq(finding.finding.history.last().bind(c => c.issue), Some("shop#3"))
  assert_eq(bad, 2)
  assert_eq((baseline, refused_codes(not_open)), (7, ["not_open"]))
}

///|
async test "check --open names each open defect" {
  let exe = binary()
  let dir = product([])
  let (plain, _) = on(dir, ["check"], exe)
  let (code, json) = on(dir, ["check", "--open"], exe)
  ignore(
    done(
      dir,
      [
        "finding", "withdraw", "cart-total", "--flow", "checkout", "--why", "the quantity cannot change",
      ],
      exe,
    ),
  )
  let (ended, _) = on(dir, ["check", "--open"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq((plain, code, ended), (0, 3, 0))
  guard (@json.from_json(json) : @core.Answer) is Refused(faults=[fault], ..) else {
    fail(json.stringify())
  }
  assert_eq(fault.code, Ledger(OpenDefect))
  assert_true(
    fault.message.contains("`qa/flows/checkout/findings/cart-total.json`"),
    msg=fault.message,
  )
  assert_true(fault.fix.contains("fix done"), msg=fault.fix)
}
