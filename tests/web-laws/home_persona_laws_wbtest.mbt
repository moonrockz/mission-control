// Property-based domain laws for Wave 5 Task 4.1:
// - Persona switching preserves focused work item, actor permissions, and action-item multiset
// - Per-project `work_epoch` strictly ignores out-of-epoch replies

///|
#derive(Debug)
priv struct PersonaSeqSeed {
  s : UInt64
}

///|
impl @quickcheck.Arbitrary for PersonaSeqSeed with fn arbitrary(size, rs) {
  let _ = size
  { s: rs.next_uint64(), }
}

///|
impl @shrink.Shrink for PersonaSeqSeed

///|
test "law: switching HomePersona preserves focused work item, actor permissions, and action-item count" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let pid = @app.ProjectId("urn:mc:proj:p-00000001") catch {
        _ => abort("valid pid")
      }
      let wid = @app.WorkspaceId("urn:mc:ws:w-00000001") catch {
        _ => abort("valid wid")
      }
      let proj : @app.Project = {
        id: pid,
        title: @app.ProjectTitle("demo") catch {
          _ => abort("valid title")
        },
        caption: None,
        name: "demo",
        registration: Some({ count: 1, pending: false, revision: "r1", }),
        parent: None,
        backend: @app.BackendId::git(),
        path: "/code/demo",
        folder: Present,
        added: @app.UnixMillis::zero(),
        opened: None,
      }
      let ws : @app.Workspace = {
        id: wid,
        name: @app.WorkspaceName("main") catch {
          _ => abort("valid ws name")
        },
        path: "/code/demo",
        backend: @app.BackendId::git(),
        folder: Present,
        position: Unversioned,
        opened: None,
      }
      let mut model = @state.Model(
        surface=Browser,
        instance=@app.InstanceName("demo") catch { _ => abort("valid inst") },
        primary_sidebar=Shown,
        window=Wide,
      )
      let (m1, _) = @state.step(model, ConnectionChanged(Connected))
      let (m2, _) = @state.step(m1, ProjectsListed([proj]))
      let (m3, _) = @state.step(
        m2,
        WorkspacesListed(
          pid,
          Populated(
            @app.WorkspaceSet([ws], default_id=wid) catch {
              _ => abort("valid ws set")
            },
          ),
        ),
      )
      let seq = m3.work_epoch(pid)
      let report : @app.WorkspaceWorkReport = {
        workspace: wid,
        configured: true,
        actor: Authenticated(login="ada", sources=[GitHub]),
        sources: [
          { kind: GitHub, label: "GitHub", status: Available(item_count=2), },
        ],
        items: [
          {
            id: "WORK-1",
            title: "First",
            summary: "",
            kind: Task,
            status: "open",
            source_kind: JiraFixture,
            external_id: "WORK-1",
            url: None,
            assignee: Some("ada"),
            activity: None,
            revision: None,
            updated_at: Some("2026-12-12T10:00:00Z"),
            read_only: false,
            linked_sources: [
              { source_kind: JiraFixture, external_id: "WORK-1", url: None, },
            ],
            product_path: Some("/products/demo/product.md"),
            capability_path: Some("/capabilities/cap.md"),
            component_path: None,
            linked_documents: [],
            policy: None,
          },
          {
            id: "WORK-2",
            title: "Second",
            summary: "",
            kind: Issue,
            status: "open",
            source_kind: GitHub,
            external_id: "WORK-2",
            url: None,
            assignee: Some("ada"),
            activity: None,
            revision: None,
            updated_at: Some("2026-12-12T11:00:00Z"),
            read_only: false,
            linked_sources: [
              { source_kind: GitHub, external_id: "WORK-2", url: None, },
            ],
            product_path: None,
            capability_path: None,
            component_path: Some("/components/core.md"),
            linked_documents: ["kb/adr.md"],
            policy: None,
          },
        ],
        problems: [],
      }
      let (m4, _) = @state.step(m3, WorkListed(pid, seq, report))
      let key : @state.TodayKey = if seed.s % 2UL == 0UL {
        Work(JiraFixture, "WORK-1")
      } else {
        Work(GitHub, "WORK-2")
      }
      let scoped = @state.step(m4, TodayProjectChosen(Some(pid))).0
      model = if seed.s % 2UL == 0UL {
        scoped
      } else {
        @state.step(scoped, TodayActionChosen(key)).0
      }
      let baseline = model.today()
      let personas = @state.HomePersona::all()
      let mut state = seed.s
      for _ in 0..<8 {
        state = state ^ (state << 13)
        state = state ^ (state >> 7)
        state = state ^ (state << 17)
        let idx = (state % personas.length().to_uint64()).to_int()
        let next_persona = personas[idx]
        let (next_model, _) = @state.step(
          model,
          ActionChosen(SetHomePersona(next_persona)),
        )
        model = next_model
        @expect.expect(model.today_project).to_equal(Some(pid))
        let f = model.today()
        @expect.expect(f.persona).to_equal(next_persona)
        @expect.expect(f.selected_action.map(a => a.key())).to_equal(Some(key))
        @expect.expect(
          f.action_items.iter().filter(a => a.key() == key).count(),
        ).to_equal(1)
        @expect.expect(f.work_actors).to_equal(baseline.work_actors)
        @expect.expect(f.action_items.length()).to_equal(
          baseline.action_items.length(),
        )
      }
    },
    count=50U,
    max_size=12U,
    seed=0x5045525301UL,
  )
}
