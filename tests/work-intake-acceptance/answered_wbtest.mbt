///|
/// Observations from the real async server for the synchronous step bindings.
priv struct Answered {
  observation : @app.DiscussionSnapshot
  draft : String
  revision : Int32?
  selected : @app.PublishItem
  result : @app.WorkReply
  outputs : Bool
  delivery : @app.DeliveryView?
}

///|
impl @moonspec.World for Answered with fn configure(self, setup) {
  setup.given1("I tracked answered Discussion 73 from {string}", (repo : String) => {
    assert_eq(
      self.observation.url,
      "https://github.com/" + repo + "/discussions/73",
    )
    assert_true(self.observation.answered)
  })
  setup.given0("I promoted it to a Draft for quiet hours", () => {
    assert_true(self.draft.contains("status: Draft"))
    assert_true(self.draft.contains("id: quiet-hours"))
    assert_true(self.draft.contains(self.observation.url))
  })
  setup.given0("I recorded the Draft as the current ledger revision 1", () => {
    assert_eq(self.revision, Some(1))
  })
  setup.when3(
    "I materialize revision 1 for {string} with capability {string} and required check {string}",
    (slug : String, cap : String, check : String) => {
      assert_eq(self.selected.revision.to_int(), 1)
      assert_eq(self.selected.slug, slug)
      assert_eq(self.selected.capability, cap)
      assert_eq(self.selected.checks, [check])
    },
  )
  setup.then0(
    "the command requires a Ready revision and its verified handoff",
    () => {
      assert_eq(
        self.result,
        Refused("A Ready revision and its verified handoff are required."),
      )
    },
  )
  setup.then0("no change files or publication link exist", () => {
    assert_false(self.outputs)
  })
  setup.then0("the work item has no verified delivery", () => {
    assert_true(self.delivery is None)
  })
}

///|
async test "D73 an answer does not authorize delivery" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="discussion-gate-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let root = tmp.child("calendar")
  let bundle = root.child("kb").child("calendar")
  @fs.mkdir(bundle.to_string(), recursive=true)
  @fs.write_file(
    bundle.child("index.md").to_string(),
    "---\nokf_version: \"0.3\"\ntitle: Calendar\n---\n",
    create_mode=CreateOrTruncate,
  )
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "D_long", }
  @fixture.serve_once(home, fixture, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: Some(@app.ProjectTitle("Calendar")),
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    guard server.call(@app.change_work, {
        target,
        change: Track(discussion_url, fixture.node),
      })
      is Items([tracked]) &&
      tracked.source is Discussion(observation) else {
      fail("track")
    }
    let item = tracked.id.unwrap()
    let producer = @app.WireProducerRef("pm:maya")
    let rationale = @app.WireRationale("Keep alarms audible")
    let input : @app.PromoteItem = {
      item,
      bundle: "kb/calendar",
      slug: "quiet-hours",
      title: None,
      producer,
      rationale,
    }
    assert_eq(observation.title.length(), 161)
    assert_true(
      server.call(@app.query_work, { target, query: Preview(input), })
      is Refused(_),
    )
    let reviewed = {
      ..input,
      title: Some(@app.WireDiscoveryTitle("Quiet hours for reminders")),
    }
    guard server.call(@app.query_work, { target, query: Preview(reviewed), })
      is Items([preview]) else {
      fail("preview")
    }
    let plan = preview.promotion.unwrap()
    let doc = bundle.child("quiet-hours.md").to_string()
    assert_false(@fs.exists(doc))
    let approval : @app.ChangeIntake = {
      target,
      change: Promote(reviewed, plan.digest),
    }
    assert_true(server.call(@app.change_intake, approval) is Refused(_))
    let moved = "https://github.com/example/moved/discussions/73"
    assert_true(
      server.call(@app.change_work, {
        target,
        change: Track(moved, fixture.node),
      })
      is Items(_),
    )
    assert_true(server.call(@app.change_work, approval) is Refused(_))
    assert_false(@fs.exists(doc))
    assert_true(
      server.call(@app.show_ledger_discovery, {
        project,
        discovery_id: plan.discovery,
      })
      is NotFound(..),
    )
    assert_true(
      server.call(@app.change_work, {
        target,
        change: Track(discussion_url, fixture.node),
      })
      is Items(_),
    )
    fixture.online = false
    guard server.call(@app.change_work, approval) is Items([created]) else {
      fail("approval")
    }
    assert_eq(created.promotion.unwrap().discovery, plan.discovery)
    let draft = @fs.read_file(doc).text()
    assert_eq(draft, plan.preview.unwrap())
    let revise : @app.RecordLedgerRevisionRequest = {
      project,
      workspace: Some(target),
      discovery_id: plan.discovery,
      source_ref: @app.WireSourceRef(plan.path),
      source_digest: None,
      intent_uri: None,
      status: None,
      producer,
      rationale,
    }
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    let selected : @app.PublishItem = {
      item,
      revision: @app.WireRevisionNumber(1),
      slug: "quiet-hours",
      capability: "calendar/reminders",
      checks: ["test"],
    }
    let result = server.call(@app.change_work, {
      target,
      change: Materialize(selected),
    })
    guard server.call(@app.query_work, { target, query: Show(item), })
      is Items([shown]) else {
      fail("show")
    }
    let world : Answered = {
      observation,
      draft,
      revision: shown.promotion.unwrap().current_revision,
      selected,
      result,
      outputs: @fs.exists(
        root.child("openspec").child("changes").child("quiet-hours").to_string(),
      ) ||
      @fs.exists(home.intent_sync_links()),
      delivery: shown.delivery,
    }
    let options = @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "work-intake-acceptance/features/answered.feature",
      ),
    ])
    @moonspec.run_or_fail(() => world, options)
    for
      wrong in [
        @app.WorkReply::Items([shown]),
        Refused("Select the current discovery revision."),
      ] {
      let negative = @moonspec.run(() => { ..world, result: wrong, }, options)
      assert_eq(negative.summary.failed, 1)
    }

    // The same item can be published after independent review.
    let refined = draft + "\n## Scope\n\n- Leave alarms audible.\n"
    @fs.write_file(doc, refined, create_mode=CreateOrTruncate)
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    let ready = refined.replace(old="status: Draft", new="status: Ready")
    @fs.write_file(doc, ready, create_mode=CreateOrTruncate)
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    let revision = @app.WireRevisionNumber(3)
    let publish : @app.ChangeIntake = {
      target,
      change: Materialize({ ..selected, revision, }),
    }
    assert_true(server.call(@app.change_work, publish) is Refused(_))
    assert_true(
      server.call(@app.record_ledger_handoff, {
        project,
        workspace: Some(target),
        discovery_id: plan.discovery,
        revision,
        expected_source_digest: None,
        evidence_refs: [@app.WireEvidenceRef("review:calendar")],
        producer,
        rationale,
      })
      is Ready(..),
    )
    @fs.write_file(doc, ready + "\n", create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_work, publish) is Refused(_))
    @fs.write_file(doc, ready, create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_intake, publish) is Refused(_))
    guard server.call(@app.change_work, publish) is Items([first]) &&
      first.delivery is Some(delivery) else {
      fail("publish")
    }
    assert_true(delivery.published)
    assert_eq(first.id, Some(item))
    assert_eq(first.source, tracked.source)
    assert_eq(server.call(@app.change_work, publish), Items([first]))
    assert_eq(
      @fs.readdir(root.child("openspec").child("changes").to_string()),
      ["quiet-hours"],
    )
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    fixture.online = true
    assert_true(
      server.call(@app.change_work, {
        target,
        change: Track(moved, fixture.node),
      })
      is Items(_),
    )
    guard server.call(@app.query_work, { target, query: Show(item), })
      is Items([history]) else {
      fail("delivery")
    }
    assert_eq(history.promotion.unwrap().current_revision, Some(4))
    assert_eq(history.source.url(), moved)
    assert_eq(history.delivery, Some(delivery))
    assert_eq(delivery.revision, 3)

    // Independently damage each persisted boundary, after a valid rename.
    let names = @fs.readdir(home.path()).filter(n => {
      n.has_prefix("discussions-") && n.has_suffix(".json")
    })
    assert_eq(names.length(), 1)
    let path = home.file(names[0])
    let good = @fs.read_file(path).text()
    for
      damaged in [
        good.replace(old="\"schema\":2", new="\"schema\":1,\"schema\":2"),
        good.replace(old="\"test\"]", new="\"test\",\"test\"]"),
        good.replace(old=plan.digest, new="edited"),
        good.replace(old="status: Draft", new="status: Ready"),
        good.replace(old=moved, new="invalid"),
        good.replace(
          old="\"url\":\"" + discussion_url + "\"",
          new="\"url\":\"invalid\"",
        ),
        good.replace(old=observation.title, new="  "),
        good.replace(old=observation.title, new="bad\\nline"),
      ] {
      assert_not_eq(damaged, good)
      @fs.write_file(path, damaged, create_mode=CreateOrTruncate)
      assert_true(
        server.call(@app.query_work, { target, query: List, }) is Refused(_),
      )
      assert_true(
        server.call(@app.query_work, { target, query: Show(item), })
        is Refused(_),
      )
      assert_true(
        server.call(@app.change_work, {
          target,
          change: Track(moved, fixture.node),
        })
        is Refused(_),
      )
      assert_eq(@fs.read_file(path).text(), damaged)
    }
    @fs.write_file(path, good, create_mode=CreateOrTruncate)
  })
}
