///|
test "issue URLs and returned identity must match exactly" {
  let url = "https://github.com/a/calendar/issues/42"
  for
    bad in [
      "http://github.com/a/calendar/issues/42",
      "https://example.org/a/calendar/issues/42",
      url + "?page=1",
      url + "#x",
      url + "/x",
      "https://github.com/a/b/issues/0",
      "https://github.com/a/../issues/42",
      "https://github.com/a/calendar/pull/42",
    ] {
    assert_true(IssueLocator::parse(bad) is None)
  }
  let locator = IssueLocator::parse(url).unwrap()
  let record =
    #|{"url":"https://github.com/a/calendar/issues/42","repository_url":"https://api.github.com/repos/a/calendar","number":"42","pull_request":false,"title":"Reminder","state":"open","node_id":"I_42"}
  assert_eq(locator.decode(record).node_id, "I_42")
  for
    bad in [
      record.replace(old="false", new="true"),
      record.replace(old="42", new="43"),
      record.replace(old="calendar", new="other"),
      record.replace(old="I_42", new=""),
      "{}",
    ] {
    let rejected = try {
      ignore(locator.decode(bad))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
