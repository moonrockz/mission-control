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
  for choice in [GitHubCopy::CopyOnly, CopyAndOpen] {
    let (unchanged, copy) = step(live, SetupChanged(CopyUserCode(choice)))
    assert_eq(copy.length(), 1)
    assert_true(copy[0] is CopyGitHubCode(action) && action == choice)
    assert_eq(unchanged.setup.epoch, live.setup.epoch)
  }
  let (_, again) = step(
    live,
    SetupChanged(GitHubReply(live.setup.epoch, Some(pending))),
  )
  assert_eq(again.length(), 1)
  assert_true(again[0] is Call(GitHub(_, Poll)))
  let (cancelled, effects) = step(live, SetupChanged(GitHub(Cancel)))
  assert_true(effects[0] is Call(GitHub(_, Cancel)))
  let (_, stale) = step(cancelled, SetupChanged(CopyUserCode(CopyAndOpen)))
  assert_true(stale.is_empty())
  let (late, ignored) = step(
    cancelled,
    SetupChanged(GitHubReply(live.setup.epoch, Some(pending))),
  )
  assert_true(late.setup.draft.github is Methods)
  assert_true(ignored.is_empty())
  let (form, focus) = step(late, SetupChanged(ShowToken))
  assert_true(focus[0] is Focus(LiveItemTrigger("mc-github-token")))
  let (verifying, requests) = step(form, SetupChanged(Submit(Profile, None)))
  assert_true(requests[0] is Call(GitHub(_, Token)))
  assert_false(@app.GitHubIntent::Token.body().stringify().contains("token"))
  let (failed, _) = step(
    verifying,
    SetupChanged(GitHubReply(verifying.setup.epoch, None)),
  )
  assert_true(failed.setup.draft.github is Methods)
  assert_true(failed.setup.problem.unwrap().contains("verify the token"))
  let (retry, _) = step(failed, SetupChanged(ShowToken))
  assert_true(retry.setup.problem is None)
  assert_true(retry.setup.draft.github is Password)
}

///|
test "A lost GitHub confirmation and failed refresh retry status alone" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let report = view.model.setup.report.unwrap()
  let (opened, _) = view.model.setup_page(Profile, Setup::initial().draft)
  let (saving, _) = step(
    opened,
    SetupChanged(GitHub(Confirm(existing=false, remember=false))),
  )
  assert_true(saving.setup.report is None)
  let (away, retire) = step(saving, SetupChanged(Go(Teams)))
  assert_true(retire[0] is Call(GitHub(_, Cancel)))
  let (back, _) = step(away, SetupChanged(Go(Profile)))
  let (late, ignored) = step(
    back,
    SetupChanged(GitHubReply(saving.setup.epoch, Some(Finished("Linked")))),
  )
  assert_true(ignored.is_empty())
  assert_true(late.setup.report is None)
  let (_, blocked) = step(late, SetupChanged(GitHub(Device)))
  assert_true(blocked.is_empty())
  let (refresh, retry_status) = step(
    late,
    SetupChanged(Save(Status, Some(Profile))),
  )
  assert_true(retry_status[0] is Call(GuidedSetup(_, { action: Status, .. })))
  let (current, _) = step(
    refresh,
    SetupChanged(Loaded(refresh.setup.epoch, Status, Ok(report))),
  )
  assert_true(current.setup.report is Some(_))
  let (reading, effects) = step(
    saving,
    SetupChanged(GitHubReply(saving.setup.epoch, None)),
  )
  assert_true(effects[0] is Call(GuidedSetup(_, { action: Status, .. })))
  let (unknown, _) = step(
    reading,
    SetupChanged(Loaded(reading.setup.epoch, Status, Err("Unavailable"))),
  )
  assert_true(unknown.setup.draft.github is Retry)
  assert_true(unknown.setup.report is None)
  let (profile, _) = step(unknown, SetupChanged(Go(Profile)))
  let (teams, _) = step(profile, SetupChanged(Go(Teams)))
  let (returned, _) = step(teams, SetupChanged(Go(Profile)))
  for current in [profile, returned] {
    assert_true(current.setup.report is None)
    let (still, ignored) = step(current, SetupChanged(ShowToken))
    assert_false(still.setup.draft.github is Password)
    assert_true(ignored.is_empty())
    let (_, calls) = step(current, SetupChanged(GitHub(Device)))
    assert_true(calls.is_empty())
  }
  let (retry, calls) = step(unknown, SetupChanged(Save(Status, Some(Profile))))
  assert_eq(calls.length(), 1)
  assert_true(calls[0] is Call(GuidedSetup(_, { action: Status, .. })))
  let (loaded, _) = step(
    retry,
    SetupChanged(Loaded(retry.setup.epoch, Status, Ok(report))),
  )
  assert_true(loaded.setup.draft.github is Methods)
  assert_true(loaded.setup.problem.unwrap().contains("current link"))
}

///|
test "an Account without an Individual goes to the review without a choice of people" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let (opened, _) = view.model.setup_page(Profile, Setup::initial().draft)
  let (busy, _) = step(opened, SetupChanged(GitHub(Token)))
  let selection : @app.GitHubSelection = {
    identity: { id: "20", login: "lee-hub", },
    account: None,
    records: [],
    needs_individual: false,
    can_remember: false,
  }
  let answer = (model : Model, selection) => {
    step(
      model,
      SetupChanged(GitHubReply(model.setup.epoch, Some(Select(selection)))),
    ).0
  }
  let (_, sent) = step(
    answer(busy, selection),
    SetupChanged(Submit(Profile, None)),
  )
  assert_true(sent[0] is Call(GitHub(_, SelectAccount(remember=false))))
  // The owner of a personal instance still chooses a record first.
  let owner = answer(busy, { ..selection, needs_individual: true, })
  assert_true(owner.setup.draft.phase is Find)
  let (_, none) = step(owner, SetupChanged(Submit(Profile, None)))
  assert_true(none.is_empty())
}
