///|
test "creating on GitHub requires a fresh review, then an independent mapping" {
  let (view, ws) = roadmap_test_view()
  let name = "kb:/beta.md"
  view.send(Roadmap(ShowMilestone(ws, name, roadmap=Some("kb:/2027.md"))))
  view.send(Roadmap(Mapping(Edit(ws, name))))
  view.send(Roadmap(Mapping(StartCreation)))
  let fields : @app.GitHubMilestoneFields = {
    title: "Beta",
    description: "Summary",
    due: "2028-02-29",
  }
  view.reply(
    "create_github_milestone",
    @app.GitHubMilestoneReply::Draft(fields),
  )
  view.send(Roadmap(Mapping(EditCreation("acme/billing", fields))))
  view.send(Roadmap(Mapping(ReviewCreation)))
  let review : @app.GitHubMilestoneReply = Review({
    repository: "acme/billing",
    login: "person",
    fields,
    confirmation: "one",
  })
  view.reply("create_github_milestone", review)
  view.send(Roadmap(Mapping(EditCreation("acme/billing", fields))))
  view.send(Roadmap(Mapping(ConfirmCreation)))
  assert_false(view.asked("create_github_milestone"))
  view.send(Roadmap(Mapping(ReviewCreation)))
  view.reply("create_github_milestone", review)
  view.send(Roadmap(Mapping(ConfirmCreation)))
  view.send(Roadmap(Mapping(ConfirmCreation)))
  assert_true(
    view.model.roadmap.on_connection_lost().mapping
    is Some({ phase: CreationFailed(_), .. }),
  )
  assert_eq(
    view.model.roadmap.on_connection_lost().github_receipts.last(),
    Some(
      (
        ws,
        name,
        Err(
          "No confirmation received. Check acme/billing on GitHub before trying again.",
        ),
      ),
    ),
  )
  let url = "https://github.com/acme/billing/milestone/7"
  view.reply("create_github_milestone", @app.GitHubMilestoneReply::Created(url))
  assert_false(view.asked("create_github_milestone"))
  assert_false(view.asked("save_milestone_mapping"))
  assert_eq(view.model.roadmap.mapping.unwrap().address, url)
  view.send(Roadmap(Mapping(Cancel)))
  assert_eq(
    view.model.roadmap.github_receipts.last(),
    Some((ws, name, Ok(url))),
  )
  view.send(Roadmap(Mapping(Edit(ws, name))))
  view.send(Roadmap(Mapping(StartCreation)))
  view.reply(
    "create_github_milestone",
    @app.GitHubMilestoneReply::Draft(fields),
  )
  view.send(Roadmap(Mapping(EditCreation("acme/billing", fields))))
  view.send(Roadmap(Mapping(ReviewCreation)))
  view.reply("create_github_milestone", review)
  view.send(Roadmap(Mapping(ConfirmCreation)))
  let next = "https://github.com/acme/billing/milestone/8"
  view.reply(
    "create_github_milestone",
    @app.GitHubMilestoneReply::Created(next),
  )
  assert_eq(view.model.roadmap.github_receipts, [
    (ws, name, Ok(url)),
    (ws, name, Ok(next)),
  ])
}
