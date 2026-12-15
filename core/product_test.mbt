///|
test "doctor names an agent-xcode that does not run and a package.json that is not JSON" {
  let entry = checkout(None)
  let ledger : @ledger.Ledger = {
    entries: [{ ..entry, flow: { ..entry.flow, engine: Appium, }, }],
    language: None,
    problems: [],
  }
  guard @core.doctor(
      "shop",
      ledger,
      Ready,
      Some("{"),
      [],
      Some((false, Built("wda"))),
    )
    is Doctor(findings=[pool, manifest]) else {
    fail("not two findings")
  }
  assert_true(
    pool.finding.contains("`agent-xcode` does not run"),
    msg=pool.finding,
  )
  assert_eq(pool.fix, "`brew install sunfmin/tap/agent-xcode`")
  assert_true(
    manifest.finding.contains("`shop/package.json` is not JSON"),
    msg=manifest.finding,
  )
  // Both of the engine's packages, at the versions trot-cli runs.
  assert_true(
    manifest.fix.contains("appium@3") &&
    manifest.fix.contains("appium-xcuitest-driver@12"),
    msg=manifest.fix,
  )
}
