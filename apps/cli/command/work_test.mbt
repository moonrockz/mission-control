///|
async test "work track never retries a refusal, timeout or malformed reply" {
  let (proj, workspaces) = sample_git_project()
  let replies : Array[Result[Json, @command.LaunchFailure]] = [
    Err(Refused("Upgrade the server.")),
    Err(NotReachable("Timeout")),
    Ok(Json::null()),
  ]
  for result in replies {
    let fake = launcher(projects=[proj], workspaces~, work_result=result)
    let outcome = @command.execute(
      [
        "work", "track", "https://github.com/example/calendar/discussions/73", "--expect",
        "D_73",
      ],
      fake.host(working_dir="/code/payments"),
    )
    assert_not_eq(outcome.exit.to_int(), 0)
    assert_eq(fake.calls.filter(s => s.has_prefix("change_work ")).length(), 1)
    assert_false(fake.calls.iter().any(s => s.has_prefix("change_intake ")))
    assert_eq(
      stderr(outcome).join(" ").contains("Upgrade"),
      result is Err(Refused(_)),
    )
  }
}

///|
async test "mixed local work has distinct labels and JSONL record types" {
  let (proj, workspaces) = sample_git_project()
  let issue : @app.WorkView = {
    id: Some(@app.WorkItemRef("work-a")),
    source: Issue({
      url: "https://github.com/example/app/issues/73",
      node_id: "I_73",
      title: "Example",
      state: "open",
    }),
    observed_at: @app.UnixMillis(42L),
    promotion: None,
    delivery: None,
  }
  let discussion : @app.WorkView = {
    ..issue,
    id: Some(@app.WorkItemRef("work-discussion-b")),
    source: Discussion({
      url: "https://github.com/example/calendar/discussions/73",
      node_id: "D_73",
      title: "Quiet",
      answered: true,
    }),
  }
  let fake = launcher(
    projects=[proj],
    workspaces~,
    work_result=Ok(ToJson::to_json(@app.WorkReply::Items([discussion, issue]))),
  )
  let host = fake.host(working_dir="/code/payments")
  let text = stdout(@command.execute(["work", "list"], host)).join(" ")
  assert_true(
    text.contains("Issue https://") &&
    text.contains("Discussion https://") &&
    text.contains("[answered]"),
  )
  let lines = stdout(
    @command.execute(["work", "list", "--format", "jsonl"], host),
  )
  assert_eq(lines.length(), 2)
  guard @output.Line::parse(lines[0]).record() is WorkDiscussion(row) else {
    fail("Discussion JSONL")
  }
  assert_true(row.discussion.answered)
  assert_eq(row.id, discussion.id)
  assert_eq(
    @output.Line::parse(lines[1]).record(),
    WorkItem(issue.as_issue().unwrap()),
  )
}
