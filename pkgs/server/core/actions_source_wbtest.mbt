///|
let failed_attempt_json =
  #|{"id":9007199254740993,"repository":{"id":9223372036854775807,"full_name":"Org/Calendar"},"run_attempt":1,"workflow_id":9007199254740991,"name":null,"html_url":"https://github.com/org/calendar/actions/runs/9007199254740993","head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","status":"completed","conclusion":"failure"}

///|
test "Actions reader keeps exact digits, binds the selected run and excludes all other conclusions" {
  let url = "https://github.com/Org/Calendar/actions/runs/9007199254740993"
  let latest = ActionLocator::parse(url).unwrap()
  let pinned = ActionLocator::parse(url + "/attempts/1").unwrap()
  let page = failed_attempt_json
  let failure = latest.decode(page)
  let row = failure.to_snapshot()
  assert_eq(row.repository_id, "9223372036854775807")
  assert_eq(row.run_id, "9007199254740993")
  assert_eq(row.name, "9007199254740991")
  assert_eq(row.attempt, "1")
  assert_eq(pinned.decode(page), failure)
  assert_eq(
    pinned.decode(page.replace(old="0993\"", new="0993/attempts/1\"")),
    failure,
  )
  for
    bad in [
      "http://github.com/o/r/actions/runs/1",
      "https://login@github.com/o/r/actions/runs/1",
      "https://github.com:443/o/r/actions/runs/1",
      "https://github.com/o%2Fr/r/actions/runs/1",
      "https://github.com/o/../actions/runs/1",
      url + "?a",
      url + "#x",
      url + "/job/1",
      url + "/attempts/1/logs",
      url + "/attempts/01",
      url + "/attempts/0",
      url + "/attempts/9223372036854775808",
      url + "/attempts/+1",
    ] {
    assert_true(ActionLocator::parse(bad) is None)
  }
  for
    bad in [
      "{}",
      page + page,
      page + " ".repeat(32768),
      page.replace(old="\"id\":9007199254740993", new="\"id\":9007199254740992"),
      page.replace(old="Org/Calendar", new="org/other"),
      page.replace(old="org/calendar", new="org/other"),
      page.replace(old="\"run_attempt\":1", new="\"run_attempt\":2"),
      page.replace(old="0993\"", new="0993/attempts/2\""),
      page.replace(old="completed", new="in_progress"),
      page.replace(
        old="\"conclusion\":\"failure\"",
        new="\"conclusion\":\"success\",\"conclusion\":\"failure\"",
      ),
      page.replace(old="\"name\":null,", new=""),
      page.replace(old="\"name\":null", new="\"name\":\"\\u00a0\\u3000\""),
      page.replace(old="null", new="\"a\\nb\""),
      page.replace(old="null", new="\"" + "x".repeat(257) + "\""),
      page.replace(old="aaaaaaaa", new="aaaaaaaaZ"),
      page.replace(old="\"failure\"", new="null"),
      page.replace(old="failure", new="success"),
      page.replace(old="failure", new="cancelled"),
      page.replace(old="failure", new="timed_out"),
    ] {
    let result = Some(pinned.decode(bad)) catch { _ => None }
    assert_true(result is None)
  }
  for
    token in [
      "0", "-1", "2.1", "1e3", "9223372036854775808", "\"8\"", "true", "null",
    ] {
    let result = Some(
      latest.decode(page.replace(old="9223372036854775807", new=token)),
    ) catch {
      _ => None
    }
    assert_true(result is None)
  }
}

///|
test "workflow labels count Unicode characters including supplementary code points" {
  let locator = ActionLocator::parse(
    "https://github.com/org/calendar/actions/runs/9007199254740993",
  ).unwrap()
  let label = "📅".repeat(256)
  let valid = failed_attempt_json.replace(
    old="null",
    new=Json::string(label).stringify(),
  )
  assert_eq(locator.decode(valid).to_snapshot().name, label)
  let long = failed_attempt_json.replace(
    old="null",
    new=Json::string(label + "📅").stringify(),
  )
  let result = Some(locator.decode(long)) catch { _ => None }
  assert_true(result is None)
}

///|
test "A stored failed attempt has the same identity fields as the provider observation" {
  let url = "https://github.com/org/calendar/actions/runs/9007199254740993"
  let failure = ActionLocator::parse(url).unwrap().decode(failed_attempt_json)
  let row = failure.to_snapshot()
  assert_eq(FailedAttempt(row), failure)
  assert_eq(row.url, url + "/attempts/1")
  assert_eq(row.confirmation, None)
  let preview = { ..row, confirmation: Some("a".repeat(64)), }
  assert_eq(FailedAttempt(preview).to_snapshot(), row)
  for
    bad in [
      { ..row, repository_id: "9223372036854775808", },
      { ..row, repository_id: "0", },
      { ..row, workflow_id: "01", },
      { ..row, workflow_id: "1e3", },
      { ..row, run_id: "9007199254740992", },
      { ..row, attempt: "2", },
      { ..row, url, },
      { ..row, url: url + "/attempts/01", attempt: "01", },
      { ..row, head_sha: "a".repeat(39), },
      { ..row, head_sha: "g".repeat(40), },
      { ..row, name: " ", },
      { ..row, name: "a".repeat(257), },
      { ..row, status: "in_progress", },
      { ..row, conclusion: "success", },
    ] {
    let parsed = Some(FailedAttempt(bad)) catch { GhOutputError(_) => None }
    assert_true(parsed is None)
  }
}
