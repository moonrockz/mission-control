///|
test "the idle time is in whole minutes, hours or days" {
  let last = @app.UnixMillis(1_000_000_000L)
  let at = (minutes : Int64) => 1_000_000_000L + minutes * 60_000L
  inspect(idle_text(at(0L), last), content="0m")
  inspect(idle_text(at(59L), last), content="59m")
  inspect(idle_text(at(60L), last), content="1h")
  inspect(idle_text(at(24L * 60L - 1L), last), content="23h")
  inspect(idle_text(at(24L * 60L), last), content="1d")
  inspect(idle_text(at(10L * 24L * 60L), last), content="10d")
  // A commit after the time of the clock.
  inspect(idle_text(at(-5L), last), content="0m")
}

///|
test "the tasks and the size of a run" {
  inspect(run_tasks_text([]), content="-")
  inspect(
    run_tasks_text([
      @app.ChangeTasks(@app.ChangeName("add-a"), ticked=4, total=100),
      @app.ChangeTasks(@app.ChangeName("add-b"), ticked=3, total=28),
    ]),
    content="7/128",
  )
  inspect(run_size_text(None), content="-")
  let size = (lines, commits) => {
    @app.RunSize(
      commits~,
      requirement_lines=lines,
      delivery_lines=0,
      commits_after_delivery=commits,
      requirement_lines_after_delivery=lines,
    )
  }
  inspect(run_size_text(Some(size(237, 6))), content="237 lines, 6 commits")
  inspect(run_size_text(Some(size(1, 1))), content="1 line, 1 commit")
  inspect(run_size_text(Some(size(0, 0))), content="0 lines, 0 commits")
}

///|
test "the pull request of a run" {
  let pr : @app.PullRequest = {
    number: @app.PullRequestNumber(121),
    title: "Wave A",
    draft: false,
    url: "https://github.com/acme/payments/pull/121",
    head_branch: @app.LineName("campaign/wave-a"),
  }
  inspect(run_pull_request_text(Known(GhCli), Some(pr)), content="#121")
  inspect(
    run_pull_request_text(Known(GhCli), Some({ ..pr, draft: true, })),
    content="#121 draft",
  )
  inspect(run_pull_request_text(Known(GhCli), None), content="-")
  inspect(
    run_pull_request_text(Unknown("gh is not installed"), None),
    content="unknown",
  )
}
