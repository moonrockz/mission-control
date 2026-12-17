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
test "a GitHub link can go to the review with or without an Individual" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let (opened, _) = view.model.setup_page(Profile, Setup::initial().draft)
  let (busy, _) = step(opened, SetupChanged(GitHub(Token)))
  let sam : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let selection : @app.GitHubSelection = {
    identity: { id: "20", login: "lee-hub", },
    account: None,
    records: [{ party: sam, relation: None, }],
    can_remember: false,
  }
  let answer = selection => {
    let reply = SetupEvent::GitHubReply(
      busy.setup.epoch,
      Some(Select(selection)),
    )
    step(busy, SetupChanged(reply)).0
  }
  let submit = model => step(model, SetupChanged(Submit(Profile, None))).1
  // A link without an Individual is a choice, and nothing is chosen at first.
  let others : Array[@app.PersonalAccount?] = [
    None,
    Some({ person: None, identities: [{ id: "7", login: "sam", }], }),
  ]
  for account in others {
    let find = answer({ ..selection, account, })
    assert_true(find.setup.draft.phase is Find)
    assert_true(submit(find).is_empty())
    let (alone, _) = step(find, SetupChanged(Phase(Alone)))
    assert_true(
      submit(alone)[0] is Call(GitHub(_, SelectAccount(remember=false))),
    )
    let (named, _) = step(find, SetupChanged(Choose(sam)))
    assert_true(
      submit(named)[0]
      is Call(GitHub(_, Select(person, existing=true, remember=false))) &&
      person == sam,
    )
  }
  // An Account with an Individual links through that Individual.
  let owner = answer({
    ..selection,
    account: Some({ person: Some(sam), identities: [], }),
  })
  assert_true(owner.setup.draft.phase is Inspect)
  assert_true(
    submit(owner)[0] is Call(GitHub(_, Select(person, ..))) && person == sam,
  )
}

///|
test "a user confirms a directory record as their own Individual" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let report = view.model.setup.report.unwrap()
  let sam : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let lee = { ..sam, name: "Lee", }
  let account : @app.PersonalAccount = {
    person: Some(sam),
    identities: [{ id: "7", login: "sam", }],
  }
  let data = {
    ..report.data,
    account: Some(account),
    records: ReadOnlyArray::from_array([
      @app.PartyLink::{ party: sam, relation: None, },
      { party: lee, relation: None, },
    ]),
  }
  let start = {
    ..view.model,
    setup: { ..view.model.setup, report: Some({ ..report, data, }), },
  }
  let (account_page, _) = step(start, SetupChanged(Account(Profile)))
  let (checklist, _) = step(start, SetupChanged(Begin(People)))
  let current = {
    ..account_page,
    setup: {
      ..account_page.setup,
      report: Some({ ..report, data, }),
      pending: false,
    },
  }
  let listed = {
    ..checklist,
    setup: {
      ..checklist.setup,
      screen: Some(SetupStep::People),
      report: Some({ ..report, data, }),
      pending: false,
    },
  }
  let wanted : @app.SetupAction = ChooseIndividual({
    person: lee,
    before: Some(sam),
  })
  for
    (model, screen, phase) in (
      [
        (current, SetupStep::Profile, SetupPhase::Start),
        (listed, People, Saved),
      ] : Array[(Model, SetupStep, SetupPhase)]) {
    let (people, _) = step(model, SetupChanged(Go(People)))
    let (record, _) = step(people, SetupChanged(Choose(lee)))
    let (review, sent) = step(record, SetupChanged(Phase(Own)))
    // The review alone saves nothing.
    assert_false(sent.iter().any(e => e is Call(GuidedSetup(_, _))))
    let (saving, calls) = step(review, SetupChanged(Submit(People, None)))
    assert_true(
      calls[0] is Call(GuidedSetup(_, { action, .. })) && action == wanted,
    )
    let saved = { ..data, account: Some({ ..account, person: Some(lee), }), }
    let (done, _) = step(
      saving,
      SetupChanged(
        Loaded(saving.setup.epoch, wanted, Ok({ ..report, data: saved, })),
      ),
    )
    assert_eq(done.setup.screen, Some(screen))
    assert_eq(done.setup.draft.phase, phase)
    // The saved choice leaves no draft in the checklist.
    assert_false(done.setup.has_edits(People))
    let (again, _) = step(done, SetupChanged(Go(Role)))
    let (again, _) = step(again, SetupChanged(Go(People)))
    assert_eq(again.setup.draft.phase, SetupPhase::Start)
  }
}

///|
test "an Account without an Individual continues past My teams" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let report = view.model.setup.report.unwrap()
  let sam : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let next = (person : @app.Party?) => {
    let data = {
      ..report.data,
      persona: Some("engineer"),
      account: Some({ person, identities: [{ id: "7", login: "sam", }], }),
      records: ReadOnlyArray::from_array([
        @app.PartyLink::{ party: sam, relation: None, },
      ]),
    }
    { ..view.model.setup, report: Some({ ..report, data, }), }.next_step()
  }
  assert_true(next(None) is Repository)
  assert_true(next(Some(sam)) is Teams)
}
