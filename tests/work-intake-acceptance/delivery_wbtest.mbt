///|
async test "review the Draft, hand off the third revision and retain it through later refinement" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="intake-delivery-")),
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
  let fixture : @fixture.Fixture = { online: true, node: "I_long", }
  let boards : @fixture.Boards = {
    calls: 0,
    page: Some(
      @fixture.page([@fixture.board(1, "Done")]).replace_all(
        old="I_42",
        new="I_long",
      ),
    ),
  }
  @fixture.serve_once(home, fixture, boards~, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: Some(@app.ProjectTitle("Calendar")),
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    guard server.call(@app.change_intake, {
        target,
        change: Track(@fixture.url, fixture.node),
      })
      is Items(saved) else {
      fail("track")
    }
    fixture.online = false
    let item = saved[0].id.unwrap()
    let producer = @app.WireProducerRef("pm:maya")
    let rationale = @app.WireRationale("Recover missed reminders")
    let input : @app.PromoteItem = {
      item,
      bundle: "kb/calendar",
      slug: "fix-reminders",
      title: None,
      producer,
      rationale,
    }
    assert_true(
      server.call(@app.query_intake, { target, query: Preview(input), })
      is Refused(_),
    )
    let reviewed = {
      ..input,
      title: Some(@app.WireDiscoveryTitle("Missing reminder")),
    }
    guard server.call(@app.query_intake, { target, query: Preview(reviewed), })
      is Items(plan) else {
      fail("preview")
    }
    for slug in ["[", "Bad Name", "../bad"] {
      assert_true(
        server.call(@app.query_intake, {
          target,
          query: Preview({ ..reviewed, slug, }),
        })
        is Refused(_),
      )
    }
    let p = plan[0].promotion.unwrap()
    let discovery_id = p.discovery
    let file = bundle.child("fix-reminders.md").to_string()
    assert_eq(p.path, "kb/calendar/fix-reminders.md")
    assert_true(p.preview.unwrap().contains("status: Draft"))
    assert_true(p.preview.unwrap().contains(@fixture.url))
    assert_true(
      server.call(@app.change_intake, {
        target,
        change: Promote({ ..reviewed, slug: "changed", }, p.digest),
      })
      is Refused(_),
    )
    assert_false(@fs.exists(file))
    assert_true(
      server.call(@app.show_ledger_discovery, { project, discovery_id, })
      is NotFound(..),
    )
    let approve : @app.ChangeIntake = {
      target,
      change: Promote(reviewed, p.digest),
    }
    @fs.write_file(file, "existing", create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_intake, approve) is Refused(_))
    assert_eq(@fs.read_file(file).text(), "existing")
    @fs.remove(file)
    guard server.call(@app.change_intake, approve) is Items(created) else {
      fail("draft")
    }
    assert_true(created[0].promotion.unwrap().complete)
    assert_eq(created[0].issue.title.length(), 161)
    assert_eq(@fs.read_file(file).text(), p.preview.unwrap())
    // Simulate stopping immediately after the ledger write.
    @fs.remove(file)
    let path = restore_issue_record(home, "promotion")
    let frozen = @fs.read_file(path).text()
    let snapshot = @fs.read_file(path).binary()
    guard server.call(@app.query_work_projects, { target, item, inspect: true, })
      is Projects([selection]) else {
      fail("inspect while pending")
    }
    assert_true(
      server.call(@app.link_work_project, {
        target,
        item,
        expected: selection.confirmation.unwrap(),
      })
      is Projects([_]),
    )
    assert_eq(@fs.read_file(path).binary(), snapshot)
    guard server.call(@app.query_work, { target, query: Show(item), })
      is Items([pending]) else {
      fail("upgrade")
    }
    assert_eq(pending.promotion.unwrap().digest, p.digest)
    assert_false(pending.promotion.unwrap().complete)
    assert_eq(@fs.read_file(path).text(), frozen)
    guard server.call(@app.change_work, approve) is Items([restored]) else {
      fail("resume promotion")
    }
    assert_eq(restored.as_issue(), Some(created[0]))
    assert_eq(@fs.read_file(file).text(), p.preview.unwrap())
    let revise : @app.RecordLedgerRevisionRequest = {
      project,
      workspace: Some(target),
      discovery_id,
      source_ref: @app.WireSourceRef(p.path),
      source_digest: None,
      intent_uri: None,
      status: None,
      producer,
      rationale,
    }
    let revision = @app.WireRevisionNumber(3)
    let handoff : @app.RecordLedgerHandoffRequest = {
      project,
      workspace: Some(target),
      discovery_id,
      revision,
      expected_source_digest: None,
      evidence_refs: [@app.WireEvidenceRef("review:calendar")],
      producer,
      rationale,
    }
    let publish : @app.ChangeIntake = {
      target,
      change: Materialize({
        item,
        revision,
        slug: "fix-reminders",
        capability: "calendar/reminders",
        checks: ["test"],
      }),
    }
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    assert_true(
      server.call(@app.record_ledger_handoff, {
        ..handoff,
        revision: @app.WireRevisionNumber(1),
      })
      is Refused(..),
    )
    assert_true(server.call(@app.change_intake, publish) is Refused(_))
    let refined = p.preview.unwrap() +
      "\n## Scope\n\n- Send reminders for selected events.\n"
    @fs.write_file(file, refined, create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_intake, approve) is Items(_))
    assert_eq(@fs.read_file(file).text(), refined)
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    let ready = refined.replace(old="status: Draft", new="status: Ready")
    @fs.write_file(file, ready, create_mode=CreateOrTruncate)
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    assert_true(
      server.call(@app.record_ledger_handoff, { ..handoff, evidence_refs: [], })
      is Refused(..),
    )
    assert_true(server.call(@app.record_ledger_handoff, handoff) is Ready(..))
    @fs.write_file(file, ready + "\n", create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_intake, publish) is Refused(_))
    let proposal = root.to_string() +
      "/openspec/changes/fix-reminders/proposal.md"
    assert_false(@fs.exists(proposal))
    @fs.write_file(file, ready, create_mode=CreateOrTruncate)
    let config = root.child(".mission-control")
    @fs.mkdir(config.to_string(), allow_exist=true)
    @fs.write_file(
      config.child("workflow.toml").to_string(),
      "preset = 4\n",
      create_mode=CreateOrTruncate,
    )
    assert_true(server.call(@app.change_intake, publish) is Refused(_))
    @fs.remove(config.child("workflow.toml").to_string())
    assert_true(
      server.call(@app.change_intake, {
        target,
        change: Materialize({
          item,
          revision,
          slug: "other",
          capability: "../bad",
          checks: ["test"],
        }),
      })
      is Refused(_),
    )
    guard server.call(@app.change_intake, publish) is Items(first) else {
      fail("publish")
    }
    assert_true(first[0].delivery.unwrap().published)
    ignore(restore_issue_record(home, "publication"))
    let snapshot = @fs.read_file(path).binary()
    guard server.call(@app.query_work_projects, { target, item, inspect: true, })
      is Projects([selection]) else {
      fail("inspect while pending")
    }
    assert_true(
      server.call(@app.link_work_project, {
        target,
        item,
        expected: selection.confirmation.unwrap(),
      })
      is Projects([_]),
    )
    assert_eq(@fs.read_file(path).binary(), snapshot)
    @fs.remove(home.intent_sync_links())
    guard server.call(@app.change_intake, publish) is Items(second) else {
      fail("retry publication")
    }
    assert_eq(first[0].delivery, second[0].delivery)
    assert_true(@fs.exists(home.intent_sync_links()))
    ignore(restore_issue_record(home, "published"))
    let old = @fs.read_file(path).text()
    guard server.call(@app.query_work, { target, query: Show(item), })
      is Items([after]) else {
      fail("published")
    }
    assert_eq(after.as_issue(), Some(second[0]))
    assert_eq(@fs.read_file(path).text(), old)
    @fs.write_file(proposal, "user edit", create_mode=CreateOrTruncate)
    assert_true(server.call(@app.change_intake, publish) is Refused(_))
    assert_eq(@fs.read_file(proposal).text(), "user edit")
    assert_true(server.call(@app.record_ledger_revision, revise) is Ready(..))
    guard server.call(@app.query_intake, { target, query: Show(item), })
      is Items(history) else {
      fail("show")
    }
    assert_eq(history[0].promotion.unwrap().current_revision, Some(4))
    assert_eq(history[0].delivery.unwrap().revision, 3)
    assert_eq(history[0].delivery.unwrap().verification, "unknown")
  })
}

///|
/// Rebase captures from cf649b2c onto a temporary instance. Only IDs,
/// timestamps and digests tied to the checkout or generation date vary.
async fn restore_issue_record(
  home : @core.InstanceFolder,
  stage : String,
) -> String {
  let files = @fs.readdir(home.path()).filter(n => {
    n.has_prefix("issues-") && n.has_suffix(".json")
  })
  assert_eq(files.length(), 1)
  let path = home.file(files[0])
  let captured = @fs.read_file(
    "work-intake-acceptance/schema1/" + stage + ".json",
  ).text()
  let live = @json.parse(@fs.read_file(path).text())
  let fixture = @json.parse(captured)
  fn rebind(original : Json, current : Json) -> Json raise {
    match (original, current) {
      (Object(obj), Object(values)) => {
        let restored : Map[String, Json] = Map([])
        for key, value in obj {
          guard values.get(key) is Some(now) else {
            fail("missing legacy field " + key)
          }
          restored[key] = match key {
            "project"
            | "workspace"
            | "item"
            | "id"
            | "discovery_id"
            | "observed_at"
            | "digest"
            | "fact_id"
            | "recorded_at"
            | "outputs"
            | "framework_fingerprint" => now
            "discovery" if value is String(_) => now
            "published" | "complete" => value
            _ => rebind(value, now)
          }
        }
        Json::object(restored)
      }
      _ => {
        assert_eq(original, current)
        original
      }
    }
  }
  @fs.write_file(
    path,
    rebind(fixture, live).stringify(),
    create_mode=CreateOrTruncate,
  )
  path
}
