///|
async test "resume promotion after either durable effect, preserve conflicting edits and enforce access" {
  with_product_test_app(
    async fn(dir, _) {
      @fs.mkdir(dir + "/kb/calendar", recursive=true)
      @fs.write_file(
        dir + "/kb/calendar/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Calendar\n---\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, target, dir, _) {
      make_private_folder(app.folder.path())
      guard app.resolve_sync_workspace(target) is Ok(ws) else {
        fail("workspace")
      }
      for i in 0..<9 {
        let node_id = "I_\{i}"
        let issue : @app.IssueSnapshot = {
          node_id,
          title: "Missing reminder",
          state: "closed",
          url: "https://github.com/example/calendar/issues/\{i+1}",
        }
        let source : @app.WorkSource = if i < 3 {
          Issue(issue)
        } else if i < 6 {
          Discussion({
            node_id,
            title: "Quiet hours",
            answered: true,
            url: "https://github.com/example/calendar/discussions/73",
          })
        } else {
          Actions({
            url: "https://github.com/example/calendar/actions/runs/9001/attempts/\{i}",
            repository_id: "12",
            run_id: "9001",
            attempt: i.to_string(),
            workflow_id: "8",
            name: "Calendar",
            head_sha: "a".repeat(40),
            status: "completed",
            conclusion: "failure",
            confirmation: None,
          })
        }
        let id = source_id(target, source)
        let record : Tracked = {
          schema: match source {
            Issue(_) => 1
            Discussion(_) => 2
            Actions(_) => 3
          },
          target,
          id,
          source,
          observed_at: (app.now)(),
          promotion: None,
          delivery: None,
        }
        let input : @app.PromoteItem = {
          item: id,
          bundle: "kb/calendar",
          slug: "reminder-\{i}",
          title: if source is Actions(_) {
            Some(@app.WireDiscoveryTitle("Deliver reminders at midnight"))
          } else {
            None
          },
          producer: @app.WireProducerRef("pm:maya"),
          rationale: @app.WireRationale("Recover missed reminders"),
        }
        guard draft_plan(ws, record, input) is Ok(plan) else { fail("plan") }
        guard draft_plan(ws, record, { ..input, bundle: ".", }) is Ok(root_plan) else {
          fail("root draft")
        }
        assert_eq(root_plan.view.path, input.slug + ".md")
        for reserved in ["log", "index"] {
          assert_true(
            draft_plan(ws, record, { ..input, slug: reserved, }) is Err(_),
          )
        }
        let apply : @app.ChangeIntake = {
          target,
          change: Promote(input, plan.view.digest),
        }
        let file = dir + "/" + plan.view.path
        let refreshed : Tracked = match source {
          Issue(_) | Actions(_) => record
          Discussion(d) =>
            {
              ..record,
              source: Discussion({ ..d, title: "New title", answered: false, }),
            }
        }
        app.save_work({ ..refreshed, promotion: Some(plan), })
        app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_writes=[
          ws.name,
        ])
        assert_true(app.change_work(apply, actions=true) is Refused(_))
        assert_false(@fs.exists(file))
        app.workspace_access_policy.val = @core.WorkspaceAccessPolicy(denied_reads=[
          ws.name,
        ])
        assert_true(app.query_work({ target, query: Show(id), }) is Refused(_))
        app.workspace_access_policy.val = @core.WorkspaceAccessPolicy::allow_all()
        guard app.record_ledger_discovery(plan.discovery) is Ready(detail~) else {
          fail("discovery")
        }
        if i % 3 == 1 {
          @fs.write_file(file, plan.draft, create_mode=CreateOrTruncate)
        }
        if i % 3 == 2 {
          app.save_work({
            ..record,
            promotion: Some({ ..plan, draft: "changed", }),
          })
          assert_true(app.change_work(apply, actions=true) is Refused(_))
          assert_false(@fs.exists(file))
          app.save_work({ ..record, promotion: Some(plan), })
          @fs.write_file(file, "edited", create_mode=CreateOrTruncate)
          assert_true(app.change_work(apply, actions=true) is Refused(_))
          assert_eq(@fs.read_file(file).text(), "edited")
          continue
        }
        assert_true(app.change_work(apply, actions=true) is Items(_))
        assert_true(app.change_work(apply, actions=true) is Items(_))
        assert_eq(@fs.read_file(file).text(), plan.draft)
        let stored = app.lookup_work(target, id)
        guard stored is Ok(row) else { fail("saved work") }
        assert_eq(row.source, refreshed.source)
        assert_eq(row.promotion.unwrap().observation, record.source)
        guard app.show_ledger_discovery({
            project: target.project,
            discovery_id: plan.view.discovery,
          })
          is Ready(detail=after) else {
          fail("show")
        }
        assert_eq(
          detail.freshness.local_sequence,
          after.freshness.local_sequence,
        )
      }
    },
  )
}
