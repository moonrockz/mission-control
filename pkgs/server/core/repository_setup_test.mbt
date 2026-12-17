///|
test "repository names identify a single portable directory" {
  for
    name in [
      "",
      ".",
      "..",
      ".git",
      "a/../b",
      "a\\b",
      "C:a",
      "con",
      "LPT1.txt",
      "a.",
      "-test",
      "a".repeat(65),
    ] {
    let parsed = Some(@core.RepositoryName(name)) catch { _ => None }
    assert_eq(parsed, None, msg=name)
  }
  for name in ["a", "a".repeat(64), "orbit-calendar_1.0"] {
    let parsed = @core.RepositoryName(name)
    assert_eq(parsed.under(@core.FolderPath("/demos", Linux)).name(), name)
  }
}
