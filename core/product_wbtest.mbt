///|
test "a source is pinned at a commit only by a whole hex commit id" {
  let commit = "bf44861614f01033207007c5431979b83cb92a91"
  assert_eq(pinned_commit("github:o/r#\{commit}"), Some(commit))
  assert_eq(
    pinned_commit("https://codeload.github.com/o/r/tar.gz/\{commit}"),
    Some(commit),
  )
  // Forty characters, not all hex: a branch's name, no commit.
  assert_eq(pinned_commit("github:o/r#\{"z".repeat(40)}"), None)
  assert_eq(pinned_commit("github:o/r#\{commit.to_upper()}"), None)
  assert_eq(pinned_commit("github:o/r#main"), None)
}

///|
test "doctor names the latest profile its bound flows need, whichever flow comes last" {
  let flow = (name : String, compatibility : Bool) => {
    (
      {
        flow: {
          name,
          title: name,
          description: "d",
          order: None,
          engine: Scene,
          script: None,
          steps: [
            { name: "Open", description: "d", screen: "home", state: "open", },
          ],
          target: Some({
            platform: "ios",
            device_family: "iphone",
            compatibility,
          }),
          needs: [],
        },
        findings: [],
        decisions: [],
        replay: None,
        trial: None,
      } : @ledger.Entry)
  }
  // The opted-in flow, which needs 1.3, before the device-only one (1.2).
  let ledger : @ledger.Ledger = {
    entries: [flow("mac-ios", true), flow("iphone", false)],
    language: None,
    problems: [],
  }
  guard unbound("shop", ledger, Some("{\"version\": \"1.1\"}")) is Some(found) else {
    fail("no finding of a 1.1 protocol")
  }
  assert_true(found.finding.contains("a profile before 1.3"), msg=found.finding)
  assert_true(found.fix.contains("the profile 1.3 or later"), msg=found.fix)
}
