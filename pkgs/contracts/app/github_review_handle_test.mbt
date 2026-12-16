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
    "needs_individual": true,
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

///|
test "a link of an Account without an Individual names no person" {
  let base : Map[String, Json] = {
    "state": "review",
    "identity": { "id": "11", "login": "sam" },
    "person": null,
    "relationships": [],
    "existing": false,
    "remember": false,
    "disconnect": false,
  }
  guard @app.GitHubAnswer::parse(Json::object(base)) is Review(link) else {
    fail("expected a review")
  }
  assert_eq(link.person, None)
  assert_eq(link.confirmation(), "Link GitHub to my Account")
  base["disconnect"] = true
  guard @app.GitHubAnswer::parse(Json::object(base)) is Review(gone) else {
    fail("expected a review")
  }
  assert_false(gone.effect().contains("Individual"))
  base["person"] = { "kind": "Individual", "name": "Sam" }
  guard @app.GitHubAnswer::parse(Json::object(base)) is Review(named) else {
    fail("expected a review")
  }
  assert_eq(named.person.map(p => p.name), Some("Sam"))
  assert_true(named.effect().contains("Individual"))
  // An answer that does not name the field is not a link without a person.
  base.remove("person")
  let missing = Some(@app.GitHubAnswer::parse(Json::object(base))) catch {
    _ => None
  }
  assert_true(missing is None)
  assert_eq(@app.GitHubIntent::SelectAccount(remember=true).body(), {
    "operation": "select",
    "person": null,
    "remember": true,
  })
}
