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

///|
async test "project previews and saved links have separate output and never replay a write" {
  let (proj, workspaces) = sample_git_project()
  let target : @app.WorkspaceRef = {
    project: proj.id,
    workspace: wid("payments-a1b2c3d4"),
  }
  let item = @core.IssueKey(target, "I_42").work_item()
  let reference = "a".repeat(64)
  let preview : @app.WorkProject = {
    work_id: item,
    issue_id: "I_42",
    observed_at: @app.UnixMillis(42L),
    project: {
      project_id: "P_1",
      item_id: "PI_1",
      url: "https://github.com/users/example/projects/1",
      title: "Calendar",
      status: Some("Done"),
    },
    confirmation: Some(reference),
    replaces: Some("PI_old"),
  }
  let second = {
    ..preview,
    project: {
      ..preview.project,
      project_id: "P_2",
      item_id: "PI_2",
      url: "https://github.com/users/example/projects/2",
    },
  }
  let repeated = launcher(
    projects=[proj],
    workspaces~,
    work_result=Ok(
      ToJson::to_json(@app.WorkProjectsReply::Projects([preview, second])),
    ),
  )
  let rejected = @command.execute(
    ["work", "project", "inspect", item.to_string()],
    repeated.host(working_dir="/code/payments"),
  )
  assert_not_eq(rejected.exit.to_int(), 0)
  assert_eq(stdout(rejected).length(), 0)
  let invalid_lines = @command.execute(
    ["work", "project", "inspect", item.to_string(), "--format", "jsonl"],
    repeated.host(working_dir="/code/payments"),
  )
  assert_not_eq(invalid_lines.exit.to_int(), 0)
  assert_false(stdout(invalid_lines).join(" ").contains("work.project"))
  let saved = { ..preview, confirmation: None, replaces: None, }
  for verb in ["inspect", "link", "list"] {
    let row = if verb == "inspect" { preview } else { saved }
    let args = ["work", "project", verb, item.to_string()]
    if verb == "link" {
      args.push("--expect")
      args.push(reference)
    }
    let fake = launcher(
      projects=[proj],
      workspaces~,
      work_result=Ok(ToJson::to_json(@app.WorkProjectsReply::Projects([row]))),
    )
    let host = fake.host(working_dir="/code/payments")
    let text = stdout(@command.execute(args, host)).join(" ")
    assert_true(text.contains("Calendar") && text.contains("Status Done"))
    assert_eq(text.contains("--expect " + reference), verb == "inspect")
    assert_eq(text.contains("Replaces item PI_old"), verb == "inspect")
    assert_eq(text.contains("Last observed"), verb != "inspect")
    let lines = stdout(@command.execute([..args, "--format", "jsonl"], host))
    assert_eq(lines.length(), 1)
    assert_eq(@output.Line::parse(lines[0]).record(), WorkProject(row))
    let empty = launcher(
      projects=[proj],
      workspaces~,
      work_result=Ok(ToJson::to_json(@app.WorkProjectsReply::Projects([]))),
    )
    let empty_host = empty.host(working_dir="/code/payments")
    let outcome = @command.execute(args, empty_host)
    assert_eq(outcome.exit.to_int() == 0, verb != "link")
    if verb != "link" {
      assert_true(stdout(outcome).join(" ").contains("No "))
      assert_eq(
        stdout(@command.execute([..args, "--format", "jsonl"], empty_host)).length(),
        0,
      )
    }
    let failures : Array[Result[Json, @command.LaunchFailure]] = [
      Err(Refused("Upgrade the server.")),
      Err(NotReachable("Timeout")),
      Ok(Json::null()),
      Ok(
        ToJson::to_json(
          @app.WorkProjectsReply::Projects([{ ..row, issue_id: "wrong", }]),
        ),
      ),
    ]
    for bad in failures {
      let broken = launcher(projects=[proj], workspaces~, work_result=bad)
      let result = @command.execute(
        args,
        broken.host(working_dir="/code/payments"),
      )
      assert_not_eq(result.exit.to_int(), 0)
      assert_eq(
        stderr(result).join(" ").contains("Upgrade"),
        bad is Err(Refused(_)),
      )
      assert_eq(
        broken.calls
        .filter(s => {
          s.has_prefix("link_work_project ") ||
          s.has_prefix("query_work_projects ")
        })
        .length(),
        1,
      )
      assert_false(broken.calls.iter().any(s => s.has_prefix("change_work ")))
    }
  }
}
