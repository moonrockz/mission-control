///|
test "account identifiers have a fixed width and a canonical alphabet" {
  for size in [0, 63, 64, 65] {
    let parsed = Some(@app.AccountId("a".repeat(size))) catch { _ => None }
    assert_eq(parsed is Some(_), size == 64)
  }
  for text in ["A".repeat(64), "g".repeat(64), " ".repeat(64)] {
    assert_true((Some(@app.AccountId(text)) catch { _ => None }) is None)
  }
  let text = "0123456789abcdef".repeat(4)
  assert_eq(@app.AccountId(text).to_string(), text)
}

///|
test "GitHub IDs retain all decimal digits" {
  for text in ["", "0", "01", "-1", "1.0", "1e2", "1 ", "9".repeat(21)] {
    assert_true((Some(@app.GitHubUserId(text)) catch { _ => None }) is None)
  }
  for text in ["1", "9".repeat(19), "9".repeat(20), "9007199254740993"] {
    assert_eq(@app.GitHubUserId(text).to_string(), text)
  }
}
