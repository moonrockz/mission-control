///|
let run_url = "https://github.com/example/calendar/actions/runs/9001"

///|
priv struct A9001 {
  preview : @app.WorkView
  saved : @app.WorkView
  count : Int32
  offline : @app.WorkView
  calls : Int32
  draft : String
  source : String
  published : @app.WorkReply
  early_draft : Bool
}

///|
impl @moonspec.World for A9001 with fn configure(self, setup) {
  setup.given0(
    "attempt 1 of calendar run 9001 failed on the midnight reminder test",
    () => {
      assert_eq(self.preview.source.url(), run_url + "/attempts/1")
      assert_true(self.preview.id is None)
    },
  )
  setup.when0("Maya inspects the run and confirms tracking", () => {
    assert_true(self.saved.id is Some(_))
    assert_eq(self.saved.source.url(), self.preview.source.url())
  })
  setup.then0(
    "one work item records attempt 1 and its commit without creating intent",
    () => {
      assert_eq(self.count, 1)
      assert_true(self.saved.promotion is None && self.saved.delivery is None)
      assert_false(self.early_draft)
      guard self.saved.source is Actions(a) else { fail("attempt") }
      assert_eq(a.attempt, "1")
      assert_eq(a.head_sha, "a".repeat(40))
      assert_true(a.confirmation is None)
    },
  )
  setup.when0(
    "attempt 2 passes and Maya opens the item offline after restart",
    () => {
      assert_eq(self.calls, 0)
      assert_eq(self.offline.id, self.saved.id)
    },
  )
  setup.then0("attempt 1 is still failed and delivery is unverified", () => {
    assert_eq(self.offline.source, self.saved.source)
    guard self.offline.source is Actions(a) else { fail("source") }
    assert_eq(a.conclusion, "failure")
    assert_true(self.offline.delivery is None)
  })
  setup.when0("Maya previews and approves the midnight reminder request", () => {
    assert_true(self.draft.contains("Deliver reminders at midnight"))
    assert_true(self.draft.contains("status: Draft"))
  })
  setup.then0(
    "one discovery refers to attempt 1 and one Draft also names its commit",
    () => {
      assert_eq(self.source, run_url + "/attempts/1")
      assert_true(
        self.draft.contains(self.source) && self.draft.contains("a".repeat(40)),
      )
    },
  )
  setup.then0("the passing rerun does not authorize publication", () => {
    assert_eq(
      self.published,
      Refused("A Ready revision and its verified handoff are required."),
    )
  })
}

///|
async test "A9001 a passing rerun" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="failed-check-")),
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
  let path = bundle.child("midnight-reminders.md").to_string()
  let mut first = None
  let home = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
  }).instance(@app.InstanceName::dev())
  let fixture : @fixture.Fixture = { online: true, node: "I_42", }
  let attempts : @fixture.Attempts = {
    calls: 0,
    page: Some(@fixture.failed_check),
  }
  @fixture.serve_once(home, fixture, actions=attempts, server => {
    let project = server.call(@app.add_project, {
        path: root.to_string(),
        title: Some(@app.ProjectTitle("Calendar")),
        caption: None,
      }).project.id
    guard server.call(@app.list_workspaces, project) is Populated(set) else {
      fail("workspace")
    }
    let target : @app.WorkspaceRef = { project, workspace: set.default_id(), }
    assert_true(
      server.call(@app.query_mixed_work, {
        target,
        query: Inspect(run_url + "/job/1"),
      })
      is Refused(_),
    )
    assert_true(
      server.call(@app.query_work, { target, query: Inspect(run_url), })
      is Refused(_),
    )
    assert_eq(attempts.calls, 0)
    let before = @fs.readdir(home.path(), sort=true)
    let reply = server.call(@app.query_mixed_work, {
      target,
      query: Inspect(run_url),
    })
    guard reply is Items([preview]) else {
      fail(
        "Expected a failed attempt, got \{ToJson::to_json(reply).stringify()}",
      )
    }
    guard preview.source is Actions(row) && row.confirmation is Some(reference) else {
      fail("missing confirmation")
    }
    assert_eq(@fs.readdir(home.path(), sort=true), before)
    guard server.call(@app.change_mixed_work, {
        target,
        change: Track(run_url, reference),
      })
      is Items([saved]) else {
      fail("track")
    }
    guard server.call(@app.query_mixed_work, { target, query: List, })
      is Items(rows) else {
      fail("list")
    }
    assert_eq(attempts.calls, 2)
    assert_eq(rows, [saved])
    assert_eq(server.call(@app.query_work, { target, query: List, }), Items([]))
    first = Some((target, preview, saved, rows.length(), @fs.exists(path)))
    attempts.page = Some(
      @fixture.failed_check
      .replace(old="failure", new="success")
      .replace(old="run_attempt\":1", new="run_attempt\":2"),
    )
    assert_true(
      server.call(@app.query_mixed_work, { target, query: Inspect(run_url), })
      is Refused(_),
    )
  })
  attempts.page = None
  let online_calls = attempts.calls
  @fixture.serve_once(home, fixture, actions=attempts, server => {
    let (target, preview, saved, count, early_draft) = first.unwrap()
    let item = saved.id.unwrap()
    guard server.call(@app.query_mixed_work, { target, query: Show(item), })
      is Items([offline]) else {
      fail("show")
    }
    let producer = @app.WireProducerRef("pm:maya")
    let rationale = @app.WireRationale(
      "Send one reminder when the local date changes",
    )
    let input : @app.PromoteItem = {
      item,
      bundle: "kb/calendar",
      slug: "midnight-reminders",
      producer,
      rationale,
      title: Some(@app.WireDiscoveryTitle("Deliver reminders at midnight")),
    }
    let missing = { ..input, title: None, }
    assert_true(
      server.call(@app.query_mixed_work, { target, query: Preview(missing), })
      is Refused(_),
    )
    assert_true(
      server.call(@app.change_mixed_work, {
        target,
        change: Promote(missing, "0".repeat(64)),
      })
      is Refused(_),
    )
    guard server.call(@app.query_mixed_work, { target, query: Preview(input), })
      is Items([plan_row]) else {
      fail("preview")
    }
    let plan = plan_row.promotion.unwrap()
    let approve : @app.ChangeIntake = {
      target,
      change: Promote(input, plan.digest),
    }
    assert_true(
      server.call(@app.change_mixed_work, {
        target,
        change: Promote(input, "0".repeat(64)),
      })
      is Refused(_),
    )
    assert_true(server.call(@app.change_work, approve) is Refused(_))
    assert_true(server.call(@app.change_intake, approve) is Refused(_))
    assert_true(
      server.call(@app.query_work, { target, query: Preview(input), })
      is Refused(_),
    )
    assert_true(
      server.call(@app.query_intake, { target, query: Show(item), })
      is Refused(_),
    )
    assert_false(@fs.exists(path))
    let lookup : @app.ShowLedgerDiscoveryRequest = {
      project: target.project,
      discovery_id: plan.discovery,
    }
    assert_true(server.call(@app.show_ledger_discovery, lookup) is NotFound(..))
    for _ in 0..<2 {
      guard server.call(@app.change_mixed_work, approve) is Items([created]) else {
        fail("approve")
      }
      assert_eq(created.promotion.unwrap().discovery, plan.discovery)
    }
    guard server.call(@app.show_ledger_discovery, lookup) is Ready(detail~) else {
      fail("ledger")
    }
    let draft = @fs.read_file(path).text()
    assert_eq(plan.preview, Some(draft))
    assert_true(
      server.call(@app.record_ledger_revision, {
        project: target.project,
        workspace: Some(target),
        discovery_id: plan.discovery,
        source_ref: @app.WireSourceRef(plan.path),
        source_digest: None,
        intent_uri: None,
        status: None,
        producer,
        rationale,
      })
      is Ready(..),
    )
    let publish : @app.ChangeIntake = {
      target,
      change: Materialize({
        item,
        revision: @app.WireRevisionNumber(1),
        slug: input.slug,
        capability: "calendar/reminders",
        checks: ["test"],
      }),
    }
    assert_true(server.call(@app.change_work, publish) is Refused(_))
    let published = server.call(@app.change_mixed_work, publish)
    let result : A9001 = {
      preview,
      saved,
      count,
      offline,
      calls: attempts.calls - online_calls,
      draft,
      source: detail.source_ref.to_string(),
      published,
      early_draft,
    }
    let options = @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "work-intake-acceptance/features/actions.feature",
      ),
    ])
    @moonspec.run_or_fail(() => result, options)
    guard offline.source is Actions(a) else { fail("source") }
    for
      bad in [
        {
          ..result,
          offline: {
            ..offline,
            source: Actions({ ..a, attempt: "2", conclusion: "success", }),
          },
        },
        { ..result, early_draft: true, },
        {
          ..result,
          offline: {
            ..offline,
            delivery: Some({
              revision: 1,
              slug: "midnight-reminders",
              stream: "reminders",
              published: true,
              outcome: "merged",
              verification: "verified",
              merge: Some("a".repeat(40)),
              checks: [],
            }),
          },
        },
        { ..result, published: Items([saved]), },
      ] {
      assert_eq(@moonspec.run(() => bad, options).summary.failed, 1)
    }
  })
}
