///|
fn project_member(n : Int32) -> String {
  "{\"id\":\"IT_\{n}\",\"isArchived\":false,\"content\":{\"__typename\":\"Issue\",\"id\":\"I_42\"},\"project\":{\"id\":\"P_\{n}\",\"url\":\"https://github.com/orgs/example/projects/\{n}\",\"title\":\"Board\"},\"status\":{\"__typename\":\"ProjectV2ItemFieldSingleSelectValue\",\"name\":\"Done\"}}"
}

///|
fn project_page(rows : Array[String]) -> String {
  "{\"data\":{\"node\":{\"__typename\":\"Issue\",\"id\":\"I_42\",\"projectItems\":{\"pageInfo\":{\"hasNextPage\":false},\"nodes\":[" +
  rows.join(",") +
  "]}}}}"
}

///|
test "project lookup rejects incomplete, inconsistent and unsafe pages" {
  let locator = @core.ProjectLookup("I_42")
  let rows = Array::makei(20, i => project_member(i + 1))
  assert_eq(locator.decode(project_page(rows)).length(), 20)
  assert_eq(locator.decode(project_page([])).length(), 0)
  let one = project_page([project_member(1)])
  let two = project_page([project_member(1), project_member(2)])
  for
    bad in [
      "",
      "null",
      "{\"data\":null}",
      "x".repeat(32769),
      project_page([..rows, project_member(21)]),
      project_page([project_member(1), project_member(1)]),
      two.replace(old="IT_2", new="IT_1"),
      two.replace(old="P_2", new="P_1"),
      one.replace(old="\"data\":", new="\"errors\":[{}],\"data\":"),
      one.replace(old="\"data\":", new="\"data\":null,\"data\":"),
      one.replace(old="\"hasNextPage\":false", new="\"hasNextPage\":true"),
      one.replace(old="\"isArchived\":false", new="\"isArchived\":true"),
      one.replace(old="I_42", new="I_99"),
      one.replace(
        old=project_member(1),
        new=project_member(1).replace(old="I_42", new="I_99"),
      ),
      one.replace(
        old=project_member(1),
        new=project_member(1).replace(old="Issue", new="PullRequest"),
      ),
      one.replace(old="\"status\"", new="\"other\""),
      one.replace(old="\"name\"", new="\"other\""),
      one.replace(old="\"Done\"", new="42"),
      one.replace(old="Done", new="\\n"),
      one.replace(old="Board", new=" "),
      one.replace(old="Board", new="Board\\u001b"),
      one.replace(old="github.com", new="github.com.evil"),
      one.replace(old="/orgs/", new="/repos/"),
      one.replace(old="/projects/1", new="/projects/01"),
      one.replace(old="/example/", new="/../"),
      one.replace(old="/example/", new="/user?x/"),
      one.replace(old="IT_1", new="@file"),
    ] {
    assert_true((Some(locator.decode(bad)) catch { _ => None }) is None)
  }
}

///|
test "project labels need visible text and support multilingual names" {
  let locator = @core.ProjectLookup("I_42")
  let page = project_page([project_member(1)])
  for label in ["Board", "Done"] {
    for blank in ["\u{00a0}", "\u{3000}", " \u{2007} "] {
      let bad = page.replace(old=label, new=blank)
      assert_true((Some(locator.decode(bad)) catch { _ => None }) is None)
    }
    assert_eq(
      locator
      .decode(page.replace(old=label, new="リリース Équipe"))
      .length(),
      1,
    )
  }
}
