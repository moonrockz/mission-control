///|
test "Account cancellation ignores pending approvals and never forwards a token to setup" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let (opened, _) = view.model.setup_page(Profile, Setup::initial().draft)
  let (waiting, fx) = step(opened, SetupChanged(GitHub(Device)))
  assert_true(fx[0] is Call(GitHub(_, Device)))
  let pending = @app.GitHubAnswer::parse({
    "state": "pending",
    "remaining_ms": 500,
    "user_code": "DEMO-TEST",
    "verification_uri": "https://github.com/login/device",
  })
  let (live, poll) = step(
    waiting,
    SetupChanged(GitHubReply(waiting.setup.epoch, Some(pending))),
  )
  assert_true(poll[0] is Call(GitHub(_, Poll)))
  assert_true(poll[1] is Focus(LiveItemTrigger("mc-github-approval")))
  let (_, again) = step(
    live,
    SetupChanged(GitHubReply(live.setup.epoch, Some(pending))),
  )
  assert_eq(again.length(), 1)
  assert_true(again[0] is Call(GitHub(_, Poll)))
  let (cancelled, effects) = step(live, SetupChanged(GitHub(Cancel)))
  assert_true(effects[0] is Call(GitHub(_, Cancel)))
  let (late, ignored) = step(
    cancelled,
    SetupChanged(GitHubReply(live.setup.epoch, Some(pending))),
  )
  assert_true(late.setup.draft.github is Methods)
  assert_true(ignored.is_empty())
  let (form, _) = step(late, SetupChanged(ShowToken))
  let (_, requests) = step(form, SetupChanged(Submit(Profile, None)))
  assert_true(requests[0] is Call(GitHub(_, Token)))
  assert_false(@app.GitHubIntent::Token.body().stringify().contains("token"))
}
