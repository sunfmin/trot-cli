///|
/// The script of the flow the tests explore: a baseline that holds, and the
/// shop's defect.
let cart_spec : String =
  #|import { test, expect } from '@playwright/test';
  #|
  #|test('[finding:count-shown] the cart counts the mugs', async ({ page }) => {
  #|  await page.goto('/');
  #|  await test.info().attach('[step:Open the shop]', { body: await page.screenshot(), contentType: 'image/png' });
  #|  await page.getByRole('button', { name: 'Add' }).click();
  #|  await expect(page.locator('#count')).toHaveText('1');
  #|});
  #|
  #|test('[finding:total-follows] the total follows the quantity', async ({ page }) => {
  #|  await page.goto('/');
  #|  await page.getByRole('button', { name: 'Add' }).dblclick();
  #|  await test.info().attach('[step:Fill the cart]', { body: await page.screenshot(), contentType: 'image/png' });
  #|  expect(await page.title()).toBe('Shop');
  #|  await expect(page.locator('#total')).toHaveText('$20', { timeout: 500 });
  #|});
  #|

///|
/// What the binary answers `args` on the product at `dir`, which must not
/// refuse them.
async fn done(dir : String, args : Array[String], exe : String) -> Json {
  let (code, json) = on(dir, args, exe)
  assert_eq(code, 0, msg=json.stringify())
  json
}

///|
/// The shop with the flow `cart` begun on it, a baseline `count-shown` and a
/// defect `total-follows` added, and `spec` its script.
async fn exploring(spec : String, exe : String) -> String {
  let dir = shop([])
  ignore(
    done(
      dir,
      [
        "explore", "begin", "--flow", "cart", "--title", "Count the mugs", "--description",
        "A shopper fills the cart", "--script", "e2e/cart.spec.ts", "--steps", "home: the shop open | Open the shop | A mug and an empty cart\nhome: two mugs in the cart | Fill the cart | Two mugs and their total",
      ],
      exe,
    ),
  )
  ignore(
    done(
      dir,
      [
        "finding", "add", "count-shown", "--flow", "cart", "--kind", "baseline",
        "--should-hold", "The cart counts the mugs", "--seen", "It reads 1 after one",
        "--repro", "add a mug",
      ],
      exe,
    ),
  )
  ignore(
    done(
      dir,
      [
        "finding", "add", "total-follows", "--flow", "cart", "--kind", "defect",
        "--severity", "P1", "--should-hold", "The total follows the quantity", "--seen",
        "It stays at $10", "--repro", "add a mug\nadd another",
      ],
      exe,
    ),
  )
  @fs.write_text("\{dir}/e2e/cart.spec.ts", spec)
  dir
}

///|
/// The faults, `(code, message)`, with which `explore done` refuses the flow
/// `cart` whose script is `spec`; its trial must not be recorded.
async fn refused_trial(spec : String) -> Array[(String, String)] {
  let exe = binary()
  let dir = exploring(spec, exe)
  let (code, json) = on(dir, ["explore", "done", "--flow", "cart"], exe)
  let recorded = @fs.exists("\{dir}/qa/flows/cart/trial.json")
  @fs.remove(dir, recursive=true)
  assert_true(code != 0, msg=json.stringify())
  assert_false(recorded)
  let answer : @core.Answer = @json.from_json(json)
  guard answer is Refused(faults~, ..) else { fail(json.stringify()) }
  faults.iter().map(f => (@help.Table::code(f.code), f.message)).to_array()
}

///|
/// Commits everything in the repository at `dir`.
async fn commit(dir : String) -> Unit {
  ignore(
    sh(
      dir, "git add -A && git -c user.name=trot -c user.email=trot@localhost commit -qm explored",
    ),
  )
}

///|
async test "explore: a flow explored and recorded passes its trial and then replays" {
  let exe = binary()
  let dir = exploring(cart_spec, exe)
  commit(dir)
  let (untried, why) = on(dir, ["replay", "--flow", "cart"], exe)
  // From beside the product, `--dir` a relative path.
  let tried = @json.parse(
    sh(
      "\{dir}/..",
      "'\{@fs.realpath(exe)}' --dir \"$(basename '\{dir}')\" explore done --flow cart",
    ),
  )
  commit(dir)
  let replayed = done(dir, ["replay", "--flow", "cart"], exe)
  @fs.write_text("\{dir}/e2e/cart.spec.ts", cart_spec + "// changed\n")
  commit(dir)
  let (changed, stale) = on(dir, ["replay", "--flow", "cart"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq(untried, 3)
  assert_true(why.stringify().contains("never passed a trial run"))
  guard (@json.from_json(tried) : @core.Answer) is Tried(trial~) else {
    fail(tried.stringify())
  }
  assert_eq(trial.findings.map(f => (f.id, f.outcome)), [
    ("count-shown", Some(Passed)),
    ("total-follows", Some(Failed)),
  ])
  assert_eq(
    trial.findings[1].message,
    Some("Error: expect(locator).toHaveText(expected) failed"),
  )
  guard (@json.from_json(replayed) : @core.Answer)
    is Replayed(replays=[replay], ..) else {
    fail(replayed.stringify())
  }
  assert_eq(replay.verdict, Red)
  assert_eq(replay.findings.map(f => (f.id, f.outcome)), [
    ("count-shown", Some(Passed)),
    ("total-follows", Some(Failed)),
  ])
  assert_eq(changed, 3)
  guard (@json.from_json(stale) : @core.Answer) is Refused(faults=[fault], ..) else {
    fail(stale.stringify())
  }
  assert_eq(fault.code, Ledger(Untried))
  assert_true(fault.message.contains("was changed since its trial run"))
}

///|
async test "explore done: a finding the script does not name is refused" {
  let faults = refused_trial(
    cart_spec.replace(old="[finding:count-shown] ", new=""),
  )
  assert_eq(faults.map(f => f.0), ["finding_unnamed"])
}

///|
async test "explore done: a finding named with no assertion and an assertion naming no finding are refused" {
  let faults = refused_trial(
    cart_spec.replace(
      old="test('[finding:count-shown] the cart",
      new="test('[finding:count-shown] nothing', async () => {});\ntest('the cart",
    ),
  )
  assert_eq(faults.map(f => f.0), ["not_asserted", "assertion_unnamed"])
  assert_true(faults[0].1.contains("`count-shown`"), msg=faults[0].1)
  assert_true(faults[1].1.contains("e2e/cart.spec.ts:8:"), msg=faults[1].1)
}

///|
async test "explore done: an assertion never seen red is refused" {
  let faults = refused_trial(
    cart_spec.replace(
      old="  expect(await page.title()).toBe('Shop');",
      new="  try { expect(await page.title()).toBe('Shop'); } catch {}",
    ),
  )
  assert_eq(faults.map(f => f.0), ["never_red"])
  assert_true(faults[0].1.contains("e2e/cart.spec.ts:14:"), msg=faults[0].1)
}

///|
async test "explore done: a defect green and a baseline red fail the trial" {
  let faults = refused_trial(
    cart_spec
    .replace(old="toHaveText('1')", new="toHaveText('7', { timeout: 300 })")
    .replace(old="'$20'", new="'$10'"),
  )
  assert_eq(faults.map(f => f.0), ["trial_failed", "trial_failed"])
  assert_true(faults[0].1.contains("`count-shown`"), msg=faults[0].1)
  assert_true(faults[1].1.contains("`total-follows`"), msg=faults[1].1)
}

///|
async test "check: untried for a script changed since its trial run" {
  breaks(
    [("e2e/checkout.spec.ts", Some(checkout_spec + "// changed\n"))],
    "untried",
    "e2e/checkout.spec.ts",
  )
}

///|
async test "finding list: the suggestions not yet decided" {
  let exe = binary()
  let dir = product([])
  let open = ["finding", "list", "--kind", "suggestion", "--open"]
  let listed = done(dir, open, exe)
  let withdrawn = done(
    dir,
    [
      "finding", "withdraw", "bigger-button", "--flow", "checkout", "--why", "it is big enough",
    ],
    exe,
  )
  let left = done(dir, open, exe)
  let (misplaced, _) = on(dir, [..open, "--why", "x"], exe)
  @fs.remove(dir, recursive=true)
  guard (@json.from_json(listed) : @core.Answer) is Findings(findings=[only]) else {
    fail(listed.stringify())
  }
  assert_eq(only.finding.id, "bigger-button")
  assert_true((@json.from_json(withdrawn) : @core.Answer) is Recorded(_))
  assert_eq(left, { "findings": [] })
  assert_eq(misplaced, 2)
}

///|
async test "explore begin: a repository's first flow, and every field it lacks" {
  let exe = binary()
  let dir = @fs.tmpdir(prefix="trot-cli-test-")
  let begin = ["explore", "begin", "--flow", "cart"]
  let (code, lacks) = on(dir, begin, exe)
  let made = done(
    dir,
    [
      ..begin, "--title", "Cart", "--description", "d", "--script", "e2e/cart.spec.ts",
      "--steps", "home: open | Open | The shop",
    ],
    exe,
  )
  let again = done(dir, begin, exe)
  let (zeroth, _) = on(dir, [..begin, "--order", "0"], exe)
  let first = done(dir, [..begin, "--order", "1"], exe)
  @fs.remove(dir, recursive=true)
  assert_eq(zeroth, 2)
  guard (@json.from_json(first) : @core.Answer) is Flow(entry=placed) else {
    fail(first.stringify())
  }
  assert_eq(placed.flow.order, Some(1))
  assert_eq(code, 2)
  for field in ["title", "description", "script", "steps"] {
    assert_true(
      lacks.stringify().contains("`\{field}` is empty"),
      msg=lacks.stringify(),
    )
  }
  guard (@json.from_json(made) : @core.Answer) is Flow(entry~) else {
    fail(made.stringify())
  }
  assert_eq(entry.flow.steps, [
    { name: "Open", description: "The shop", screen: "home", state: "open", },
  ])
  assert_eq(again, made)
}
