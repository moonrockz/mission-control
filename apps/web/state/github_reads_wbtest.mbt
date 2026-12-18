///|
test "Changing a repository invalidates the review and ignores late evidence" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Home)))
  let report = view.model.setup.report.unwrap()
  let user : @app.GitHubIdentity = { login: "sam", id: "123", }
  let account : @app.PersonalAccount = {
    person: Some({ name: "Sam", identifier: None, kind: Individual, }),
    identities: [user],
  }
  let (opened, _) = view.model.setup_page(Profile, Setup::initial().draft)
  let model = {
    ..opened,
    setup: {
      ..opened.setup,
      report: Some({
        ..report,
        data: { ..report.data, account: Some(account), },
      }),
    },
  }
  let (form, _) = step(model, SetupChanged(RepositoryRead(Start(user))))
  let (name, _) = step(form, SetupChanged(RepositoryRead(Name("org/demo"))))
  let (empty, none) = step(name, SetupChanged(Submit(Profile, None)))
  assert_true(none.is_empty())
  assert_true(empty.setup.problem is Some(_))
  let (chosen, _) = step(
    empty,
    SetupChanged(RepositoryRead(Toggle(PullRequests))),
  )
  let (saved, _) = step(chosen, SetupChanged(RepositoryRead(Credential(Saved))))
  let (busy, fx) = step(saved, SetupChanged(Submit(Profile, None)))
  let plan = @app.GitHubReadPlan("123", "org/demo", [PullRequests], Saved)
  assert_true(fx[0] is Call(GitHub(_, PrepareReads(p))) && p == plan)
  let (review, _) = step(
    busy,
    SetupChanged(GitHubReply(busy.setup.epoch, Some(ReadReview(user, plan)))),
  )
  let (checking, request) = step(review, SetupChanged(Submit(Profile, None)))
  assert_true(request[0] is Call(GitHub(_, CheckReads)))
  let (reset, cancel) = step(checking, SetupChanged(RepositoryRead(Change)))
  assert_true(cancel[0] is Call(GitHub(_, Cancel)))
  let (edited, _) = step(reset, SetupChanged(RepositoryRead(Name("org/other"))))
  let result : @app.GitHubReadReport = {
    identity: user,
    repository: plan.repository,
    checked: @app.UnixMillis::zero(),
    issues: Omitted,
    discussions: Omitted,
    pulls: Readable,
  }
  let (late, ignored) = step(
    edited,
    SetupChanged(GitHubReply(checking.setup.epoch, Some(ReadResult(result)))),
  )
  assert_true(ignored.is_empty())
  assert_true(late.setup.draft.github is ReadForm)
  assert_eq(late.setup.draft.reading.unwrap().repository, "org/other")
}
