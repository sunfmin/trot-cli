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
