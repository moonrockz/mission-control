///|
test "Discussion locator only accepts a repository and a positive GraphQL Int" {
  let base = "https://github.com/true/123/discussions/"
  let d = DiscussionLocator::parse(base + "73").unwrap()
  assert_eq(d.url(), base + "73")
  assert_eq(d.args()[9], "owner=true")
  assert_eq(d.args()[11], "repo=123")
  assert_eq(d.args()[13], "number=73")
  for n in ["1", "2147483647"] {
    assert_true(DiscussionLocator::parse(base + n) is Some(_))
  }
  for
    bad in [
      "", "01", "+1", "0", "-1", "1.0", "2147483648", "999999999999", "73/x", "73#discussioncomment-1",
      "73?x=1", "73/",
    ] {
    assert_true(DiscussionLocator::parse(base + bad) is None)
  }
  for
    bad in [
      "http://github.com/a/b",
      "https://example.com/a/b",
      "https://github.com/Orgs/calendar",
      "https://github.com/a/..",
      "https://github.com/@a/b",
      "https://github.com/a/" + "b".repeat(101),
    ] {
    assert_true(DiscussionLocator::parse(bad + "/discussions/73") is None)
  }
}

///|
test "Discussion reader rejects errors, invalid metadata and the wrong source" {
  let d = DiscussionLocator::parse(
    "https://github.com/a/calendar/discussions/73",
  ).unwrap()
  let data =
    #|{"data":{"repository":{"discussion":{"id":"D_73","number":73,"url":"https://github.com/A/Calendar/discussions/73","title":"Quiet","isAnswered":true}}}}
  assert_eq(d.decode(data).node_id, "D_73")
  assert_false(d.decode(data.replace(old="true", new="false")).answered)
  for
    bad in [
      "{}",
      "null",
      data + data,
      "{\"errors\":[{}],\"errors\":[]," + data[1:].to_owned(),
      data.replace(old="\"id\":", new="\"id\":\"wrong\",\"id\":"),
      "{\"errors\":[{}]," + data[1:].to_owned(),
      "{\"data\":{\"repository\":{\"discussion\":null}}}",
      data.replace(old="true", new="null"),
      data.replace(old=":73", new=":72"),
      data.replace(old="/73", new="/74"),
      data.replace(old="Calendar", new="Other"),
      data.replace(old="https:", new="http:"),
      data.replace(old="D_73", new=""),
      data.replace(old="D_73", new="x".repeat(257)),
      data.replace(old="D_73", new="bad node"),
      data.replace(old="Quiet", new=" "),
      data.replace(old="Quiet", new="test\\nline"),
      data.replace(old="Quiet", new="x".repeat(4097)),
    ] {
    let rejected = try {
      ignore(d.decode(bad))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}
