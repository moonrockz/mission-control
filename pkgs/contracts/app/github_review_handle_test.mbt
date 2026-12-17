///|
test "Private review handles reject malformed input and redact diagnostics" {
  for value in ["", "a".repeat(42), "a".repeat(44), "a".repeat(42) + "/"] {
    let parsed = Some(
      @app.GitHubReviewHandle::parse({ "handle": Json::string(value) }),
    ) catch {
      _ => None
    }
    assert_true(parsed is None)
  }
  let value = "Az0-_" + "b".repeat(38)
  let handle = @app.GitHubReviewHandle::parse({ "handle": Json::string(value) })
  assert_eq(handle.header(), value)
  assert_false(@debug.to_string(handle).contains(value))
}

///|
test "Back requires a different handle and a selection reply" {
  let first = "a".repeat(43)
  let second = "b".repeat(43)
  let original = @app.GitHubReviewHandle::parse({
    "handle": Json::string(first),
  })
  let selection : Json = {
    "state": "select",
    "identity": { "id": "11", "login": "sam" },
    "directory": [],
    "account": null,
    "can_remember": true,
  }
  let unchanged = Some(
    original.reselect({ "handle": Json::string(first), "selection": selection }),
  ) catch {
    _ => None
  }
  assert_true(unchanged is None)
  let wrong = Some(
    original.reselect({
      "handle": Json::string(second),
      "selection": { "state": "superseded" },
    }),
  ) catch {
    _ => None
  }
  assert_true(wrong is None)
  let (next, answer) = original.reselect({
    "handle": Json::string(second),
    "selection": selection,
  })
  assert_true(next != original)
  assert_true(answer is Select(_))
}
