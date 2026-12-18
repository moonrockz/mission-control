///|
test "a preview received on Build is ready on return to Milestones" {
  let (view, ws) = roadmap_test_view()
  view.send(
    Roadmap(ShowMilestone(ws, "kb:/beta.md", roadmap=Some("kb:/2027.md"))),
  )
  view.send(Roadmap(Mapping(Edit(ws, "kb:/beta.md"))))
  view.send(Roadmap(Mapping(Address("https://example.org/2"))))
  view.send(Roadmap(Mapping(Preview)))
  view.send(Roadmap(DeliveryTabChosen(BuildTab)))
  view.reply(
    "list_counterpart_choices",
    @app.CounterpartChoices::Unavailable("Offline"),
  )
  view.reply("preview_milestone_mapping", @app.MilestoneMapping::Unchanged)
  view.send(Roadmap(DeliveryTabChosen(MilestonesTab)))
  assert_true(
    view.model.roadmap.mapping
    is Some(
      {
        phase: Checked(_, Unchanged, ..),
        choices: Some(Unavailable("Offline")),
        ..
      },
    ),
  )
}

///|
test "a mapping requires a current preview and a conflict requires another confirmation" {
  let (view, ws) = roadmap_test_view()
  let name = "kb:/beta.md"
  view.send(Roadmap(ShowMilestone(ws, name, roadmap=Some("kb:/2027.md"))))
  view.send(Roadmap(Mapping(Edit(ws, name))))
  assert_true(view.asked("list_counterpart_choices"))
  view.reply(
    "list_counterpart_choices",
    @app.CounterpartChoices::Unavailable("Offline"),
  )
  view.send(Roadmap(Mapping(Address("https://example.org/1"))))
  view.send(Roadmap(Mapping(Preview)))
  view.send(Roadmap(Mapping(Address("https://example.org/2"))))
  let preview : @app.MilestoneMappingPreview = {
    file: "kb/beta.md",
    before: [],
    after: ["maps_to: https://example.org/2"],
    added: [],
    fingerprint: "abc",
  }
  view.reply("preview_milestone_mapping", @app.MilestoneMapping::Ready(preview))
  view.send(Roadmap(Mapping(Save)))
  assert_false(view.asked("save_milestone_mapping"))
  view.send(Roadmap(Mapping(Preview)))
  view.reply("preview_milestone_mapping", @app.MilestoneMapping::Ready(preview))
  view.send(Roadmap(Mapping(Save)))
  guard view.model.roadmap.on_connection_lost().mapping
    is Some({ phase: Checked(_, Refused(reason), ..), address, .. }) else {
    fail("lost the mapping draft")
  }
  assert_eq(reason, lost_write_text)
  assert_eq(address, "https://example.org/2")
  let newer = { ..preview, fingerprint: "def", }
  view.reply(
    "save_milestone_mapping",
    @app.MilestoneMappingSaved::NotSaved(Ready(newer)),
  )
  assert_false(view.asked("save_milestone_mapping"))
  guard view.model.roadmap.mapping
    is Some({ phase: Checked(change, Ready(next), changed=true), .. }) else {
    fail("missing new preview")
  }
  assert_eq(change.workspace, ws)
  assert_eq(change.add, ["https://example.org/2"])
  assert_eq(next.fingerprint, "def")
  view.send(Roadmap(Mapping(Save)))
  view.reply(
    "save_milestone_mapping",
    @app.MilestoneMappingSaved::Saved("kb/beta.md"),
  )
  assert_true(view.model.roadmap.mapping is None)
  assert_true(view.asked("list_planning"))
}

///|
test "refresh keeps the report visible then reads the new counts exactly once" {
  let (view, ws) = roadmap_test_view()
  let plan = plan_report(ws, Private)
  let beta = {
    ..plan.milestones[0],
    counterparts: [
      {
        address: "https://example.org/1",
        platform: Some("Version"),
        reading: NotReadYet,
      },
    ],
  }
  let report = { ..plan, milestones: [beta], }
  assert_false(view.asked("refresh_counterparts"))
  view.send(Roadmap(RefreshRequested))
  view.reply("list_planning", @app.WorkspacePlanning::Available(report))
  assert_true(view.asked("refresh_counterparts"))
  assert_true(view.model.delivery_reports().length() > 0)
  view.reply("refresh_counterparts", @app.CounterpartsRefreshed::Done)
  view.reply("list_planning", @app.WorkspacePlanning::Available(report))
  assert_false(view.asked("refresh_counterparts"))
  view.send(Roadmap(RefreshRequested))
  view.reply("list_planning", @app.WorkspacePlanning::Available(report))
  view.reply(
    "refresh_counterparts",
    @app.CounterpartsRefreshed::Unavailable("Offline"),
  )
  assert_true(
    view.model.roadmap.reads.iter().any(r => r.problem == Some("Offline")),
  )
}
