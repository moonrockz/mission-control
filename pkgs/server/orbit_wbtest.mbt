///|
async test "Orbit sample files populate the catalog, roadmap, review, knowledge and OpenSpec readers" {
  with_workspace_app(
    "orbit",
    async fn(dir) {
      for file in orbit_files() {
        write_below(dir, file.0, file.1)
      }
    },
    async fn(app, target, _) {
      let intent = app.list_workspace_intent(target)
      let knowledge = app.list_workspace_knowledge(target)
      let workflow = app.evaluate_workspace_sdlc(target)
      let reviews = app.list_workspace_reviews(target)
      guard app.list_products(target) is Available(products) else {
        fail("Expected an Orbit product")
      }
      guard app.list_planning({
          attached: false,
          workspace: target,
          scope: Private,
        })
        is Available(plan) else {
        fail("Expected an Orbit roadmap")
      }
      @expect.expect_all(s => {
        s.expect(products.problems).to_equal([])
        s
        .expect(
          products.products
          is [
            {
              title: "Orbit Calendar",
              components: [{ title: "Reminders", .. }],
              ..
            },
          ],
        )
        .to_equal(true)
        s
        .expect(intent.items is [{ slug: "add-calendar-reminder", .. }])
        .to_equal(true)
        s
        .expect(
          knowledge.documents.iter().any(d => d.title == "Reminder policy"),
        )
        .to_equal(true)
        s.expect(knowledge.problems).to_equal([])
        s.expect(workflow.effective_workflow.problems).to_equal([])
        s
        .expect(
          workflow.evaluations
          .iter()
          .any(item => {
            workflow.effective_workflow.stages
            .iter()
            .any(stage => {
              stage.id.to_string() == item.stage && stage.label == "Build"
            })
          }),
        )
        .to_equal(true)
        s
        .expect(workflow.effective_workflow.title)
        .to_equal("Deliver a reminder")
        s.expect(reviews.problems).to_equal([])
        s
        .expect(
          reviews.requests
          is [
            {
              artifact_title: "Calendar reminder #42",
              artifact_path: Some(
                "openspec/changes/add-calendar-reminder/proposal.md",
              ),
              ..
            },
          ],
        )
        .to_equal(true)
        s.expect(plan.problems).to_equal([])
        s.expect(plan.roadmaps.length()).to_equal(1)
        s.expect(plan.milestones.length()).to_equal(1)
      })
    },
  )
}

///|
priv struct OrbitIssueProbe {
  mut reads : Int32
}

///|
impl @core.IssueSource for OrbitIssueProbe with fn issue(self, _, _) {
  self.reads += 1
  Done(Err(Unavailable(NotInstalled)))
}

///|
async test "Orbit Today, issue and sessions stay in one demo and reject live requests" {
  with_workspace_app(
    "ordinary",
    _ => (),
    async fn(app, ordinary, _) {
      let github = CountingGitHub()
      let issues = OrbitIssueProbe::{ reads: 0, }
      let app = {
        ..app,
        github: github as &@core.GitHubSource,
        work_sources: WorkSources(issue_source=issues as &@core.IssueSource),
      }
      let one = app.confirm_repository(Demo("orbit-a"))
      let two = app.confirm_repository(Demo("orbit-b"))
      guard one.open is Some(target) && two.open is Some(other) else {
        fail("Open both demos")
      }
      let automatic : @app.SetupRequest = {
        project: None,
        workspace: None,
        action: Status,
      }
      let app = App(
        app.folder,
        app.version,
        read_projects(app.folder),
        states=app.states,
        machine=app.machine,
        host_env=app.host_env,
        demo_area=app.demo_area,
        github=app.github,
        work_sources=app.work_sources,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=app.now,
      )
      let selected = app.guided_setup(automatic)
      let implicit = app.list_agent_sessions({ workspace_id: None, })
      let implicit_provider = refusal_of(() => {
        ignore(app.list_agent_providers({ workspace_id: None, }))
      })
      let work = app.list_workspace_work(target)
      let rows = app.issue_plan({ target, action: List, }).rows
      guard rows is [row] && row.work.id is Some(id) else {
        fail("Missing tracked reminder")
      }
      let opened = app.issue_plan({ target, action: Open(id), })
      let known = app.query_work({ target, query: Show(id), })
      let unknown = app.query_work({ target: other, query: Show(id), })
      let directory = app.guided_setup({
        project: Some(target.project),
        workspace: Some(target.workspace),
        action: Status,
      })
      let reviews = app.list_workspace_reviews(target)
      let runs = app.list_tracked_runs(target.project)
      let sessions = app.list_agent_sessions({
        workspace_id: Some(target.workspace.to_string()),
      })
      let peer = app.list_agent_sessions({
        workspace_id: Some(other.workspace.to_string()),
      })
      guard sessions is [first, second] && peer is [another, ..] else {
        fail("Sample sessions")
      }
      let detail = app.read_agent_session({
        session_id: second.session_id,
        after_sequence: None,
      })
      let inspect = app.query_work({
        target,
        query: Inspect("https://github.com/example/calendar/issues/42"),
      })
      let provider = refusal_of(() => {
        ignore(
          app.list_agent_providers({
            workspace_id: Some(target.workspace.to_string()),
          }),
        )
      })
      let folder = refusal_of(() => {
        ignore(app.list_agent_providers({ workspace_id: Some(one.path), }))
      })
      let send = refusal_of(() => {
        ignore(app.cancel_agent_session({ session_id: first.session_id, }))
      })
      let assist = refusal_of(() => {
        ignore(
          app.setup_assist({
            project: Some(target.project),
            workspace: Some(target.workspace),
            action: Inspect,
          }),
        )
      })
      let blocked = refusal_of(() => {
        ignore(
          app.call(@app.start_live_run.name(), { "workspace": target.to_json() }),
        )
      })
      let refused_start = refusal_of(() => {
        ignore(
          app.start_agent_session({
            workspace_id: target.workspace.to_string(),
            view_context: None,
            provider_id: None,
            prompt: "Review sample",
            mutation_policy: None,
            model: None,
            effort: None,
            client_request_id: None,
            action: None,
            target: None,
          }),
        )
      })
      let ordinary_work = app.list_workspace_work(ordinary)
      ignore(app.confirm_repository(ExitDemo(other.project)))
      let exited = app.guided_setup(automatic)
      ignore(app.open_workspace(target))
      let reopened = app.guided_setup(automatic)
      @expect.expect_all(s => {
        s.expect(selected.project.map(p => p.id)).to_equal(Some(other.project))
        s
        .expect(exited.project.map(p => p.demo).unwrap_or(false))
        .to_equal(false)
        s.expect(reopened.project.map(p => p.id)).to_equal(Some(target.project))
        s.expect(github.reads + github.merged_reads + issues.reads).to_equal(0)
        s.expect(refused_start).to_equal(orbit_offline)
        s
        .expect(work.items is [{ title: "Review calendar reminder #42", .. }])
        .to_equal(true)
        s.expect(work.items[0].github_node).to_equal(Some(orbit_issue.node_id))
        s.expect(row.followed).to_equal(true)
        s.expect(row.tasks_done).to_equal(1)
        s.expect(row.tasks_total).to_equal(3)
        s
        .expect(
          row.proposal is Some(text) && text.contains("Calendar reminder #42"),
        )
        .to_equal(true)
        s
        .expect(row.product is Some(text) && text.contains("reminder policy"))
        .to_equal(true)
        s
        .expect(
          row.work.delivery is Some({ checks: [{ result: "fresh", .. }], .. }),
        )
        .to_equal(true)
        s.expect(opened.rows).to_equal(rows)
        s
        .expect(known is Items([{ id: Some(saved), .. }]) && saved == id)
        .to_equal(true)
        s.expect(unknown is Refused(_)).to_equal(true)
        s.expect(directory.data.account is None).to_equal(true)
        s
        .expect(
          directory.data.records
          is [
            {
              party: { name: "Calendar engineering", .. },
              relation: Some(Owns(_)),
            },
            ..,
          ],
        )
        .to_equal(true)
        s
        .expect(
          reviews.requests is [{ participation: { satisfied: false, .. }, .. }],
        )
        .to_equal(true)
        s.expect(runs is Available({ runs: [_], .. })).to_equal(true)
        s.expect(implicit).to_equal(peer)
        s.expect(implicit_provider).to_equal(orbit_offline)
        s.expect(first.workspace_id).to_equal(target.workspace.to_string())
        s.expect(first.session_id == another.session_id).to_equal(false)
        s.expect(detail.summary).to_equal(second)
        s.expect(detail.turns[0].prompt.contains("#42")).to_equal(true)
        s.expect(app.agents.store.val is None).to_equal(true)
        s.expect(inspect is Refused(_)).to_equal(true)
        s
        .expect(
          [provider, folder, send, assist, blocked]
          .iter()
          .all(reason => reason == orbit_offline),
        )
        .to_equal(true)
        s.expect(ordinary_work.items).to_equal([])
      })
    },
    fixture_timeout_ms=60000,
  )
}

///|
test "an edited work configuration cannot start a GitHub login check for a demo review" {
  let root = @core.FolderPath("/demo", Linux)
  let calls = Ref(0)
  let machine = FakeMachine(
    on_run=_ => {
      calls.val += 1
      NotInstalled
    },
    on_read_file=path => {
      match path.name() {
        "mission-control.toml" =>
          Found(
            "[work]\ngithub_assignments = true\n[reviews]\nreviews_fixture = \"review.json\"\n",
          )
        "review.json" => Found(server_reviews_fixture)
        _ => Missing
      }
    },
  )
  let offline = machine.answer_sync(
    @core.load_workspace_reviews_inputs(root, offline=true),
  )
  let demo_calls = calls.val
  ignore(machine.answer_sync(@core.load_workspace_reviews_inputs(root)))
  @expect.expect_all(s => {
    s.expect(offline.work_config.github_assignments).to_equal(true)
    s.expect(offline.fixture is Some(_)).to_equal(true)
    s.expect(demo_calls).to_equal(0)
    s.expect(calls.val > 0).to_equal(true)
  })
}
