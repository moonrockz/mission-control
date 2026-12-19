///|
async test "planning create-github reviews overrides and prints the separate map command" {
  let (fake, host) = planning_host((name, req) => {
    match name {
      "list_planning" =>
        Some(
          Ok(
            @app.WorkspacePlanning::Available(sample_planning_report([])).to_json(),
          ),
        )
      "create_github_milestone" => {
        guard req
          is {
            "repository": String("acme/billing"),
            "title": String("Beta"),
            ..
          } else {
          return None
        }
        let answer : @app.GitHubMilestoneReply = if req
          is { "confirm": String("--abc"), .. } {
          Created("https://github.com/acme/billing/milestone/7")
        } else {
          Review({
            repository: "acme/billing",
            login: "alex",
            fields: {
              title: "Beta",
              description: "Ship it",
              due: "2028-02-29",
            },
            confirmation: "--abc",
          })
        }
        Some(Ok(answer.to_json()))
      }
      _ => None
    }
  })
  let args = [
    "planning", "create-github", "self-corrections", "--repo", "acme/billing", "--title",
    "Beta",
  ]
  let preview = @command.execute(args, host)
  assert_eq(preview.exit.to_int(), 0)
  let lines = stdout(preview).join("\n")
  for part in ["--confirm=--abc", "alex", "2028-02-29", "Ship it"] {
    assert_true(lines.contains(part))
  }
  let created = @command.execute([..args, "--confirm=--abc"], host)
  assert_eq(created.exit.to_int(), 0)
  assert_true(
    stdout(created)
    .join("\n")
    .contains(
      "planning map self-corrections https://github.com/acme/billing/milestone/7",
    ),
  )
  assert_false(
    fake.calls.iter().any(call => call.has_prefix("save_milestone_mapping ")),
  )
}
