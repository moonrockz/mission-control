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
impl @shrink.Shrink for PersonaSeqSeed with fn shrink(self) {
  let smaller : Array[PersonaSeqSeed] = []
  if self.s != 0UL {
    smaller.push({ s: self.s / 2UL, })
  }
  smaller.iter()
}

///|
fn home_work_sample(
  node : String?,
) -> (
  @state.Model,
  ReadOnlyArray[@state.Effect],
  @app.ProjectId,
  @app.WorkspaceWorkReport,
) raise {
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
    demo: false,
    registration: Some({ count: 2, pending: false, revision: "r1", }),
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
  let other = {
    ..ws,
    id: @app.WorkspaceId("urn:mc:ws:w-00000002"),
    path: "/code/demo-alt",
    name: @app.WorkspaceName("alt"),
  }
  let model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName("demo") catch { _ => abort("valid inst") },
    primary_sidebar=Shown,
    window=Wide,
  )
  let (m1, _) = @state.step(model, ConnectionChanged(Connected))
  let (m2, _) = @state.step(m1, ProjectsListed([proj]))
  let (m3, effects) = @state.step(
    m2,
    WorkspacesListed(
      pid,
      Populated(
        @app.WorkspaceSet([ws, other], default_id=wid) catch {
          _ => abort("valid ws set")
        },
      ),
    ),
  )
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
        github_node: None,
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
        github_node: node,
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
  (m3, effects, pid, report)
}

///|
test "law: switching HomePersona preserves focused work item, actor permissions, and action-item count" {
  @expect.for_all(
    (seed : PersonaSeqSeed) => {
      let node = if seed.s % 4UL == 1UL { Some("I_\{seed.s}") } else { None }
      let (m3, _, pid, report) = home_work_sample(node)
      let seq = m3.work_epoch(pid)
      let (m4, _) = @state.step(m3, WorkListed(pid, seq, report))
      let key : @state.TodayKey = if seed.s % 2UL == 0UL {
        Work(JiraFixture, "WORK-1")
      } else if node is Some(value) {
        Issue({ project: pid, workspace: report.workspace, }, value)
      } else {
        Work(GitHub, "WORK-2")
      }
      let scoped = @state.step(m4, TodayProjectChosen(Some(pid))).0
      let mut model = if seed.s % 2UL == 0UL {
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

///|
#derive(Debug)
priv struct FollowingSample {
  number : Int32
  other_node : Bool
  assignment_first : Bool
  reverse : Bool
}

///|
impl @quickcheck.Arbitrary for FollowingSample with fn arbitrary(size, rs) {
  let (n, other_node, reverse, assignment_first) : (UInt32, Bool, Bool, Bool) = @quickcheck.Arbitrary::arbitrary(
    size, rs,
  )
  {
    number: (n % 9999U + 1U).reinterpret_as_int(),
    other_node,
    reverse,
    assignment_first,
  }
}

///|
impl @shrink.Shrink for FollowingSample with fn shrink(self) {
  let smaller : Array[FollowingSample] = []
  if self.number > 1 {
    smaller.push({ ..self, number: (self.number + 1) / 2, })
  }
  if self.other_node {
    smaller.push({ ..self, other_node: false, })
  }
  if self.assignment_first {
    smaller.push({ ..self, assignment_first: false, })
  }
  if self.reverse {
    smaller.push({ ..self, reverse: false, })
  }
  smaller.iter()
}

///|
fn followed_issue_reply(
  issue : @app.IssueSnapshot,
) -> @app.IssuePlanReply raise {
  let row : @app.IssuePlanRow = {
    work: {
      id: Some(@app.WorkItemRef("work-" + issue.node_id)),
      source: Issue(issue),
      observed_at: @app.UnixMillis::zero(),
      promotion: None,
      delivery: None,
    },
    pending: false,
    reviewed: false,
    comparison: "",
    followed: true,
    slug: None,
    proposal: None,
    purpose: "",
    scope: "",
    product: None,
    drift: false,
    tasks_done: 0,
    tasks_total: 0,
    pull_request: None,
    ready: false,
    handed_off: false,
    notice: None,
  }
  {
    guided: false,
    usage: None,
    host: "Linux",
    rows: [row],
    candidates: [],
    bundles: [],
    preview: None,
    stamp: "",
    sources: [],
    suggestions: [],
    notice: None,
  }
}

///|
fn github_assignment(
  template : @app.WorkItem,
  repo : String,
  number : Int32,
  node : String?,
) -> @app.WorkItem {
  let external_id = "example/\{repo}#\{number}"
  let url = Some("https://github.com/example/\{repo}/issues/\{number}")
  {
    ..template,
    id: external_id,
    external_id,
    url,
    github_node: node,
    linked_sources: [{ source_kind: GitHub, external_id, url, }],
  }
}

///|
test "law: only a verified GitHub node in the same workspace moves Following to an action and back without changing unrelated work" {
  @expect.for_all(
    (sample : FollowingSample) => {
      let node = "I_\{sample.number}"
      let (initial, effects, pid, report) = home_work_sample(None)
      let target : @app.WorkspaceRef = {
        project: pid,
        workspace: report.workspace,
      }
      let issue : @app.IssueSnapshot = {
        node_id: node,
        title: report.items[1].title,
        state: "open",
        url: "https://github.com/example/original/issues/\{sample.number}",
      }
      let reply = followed_issue_reply(issue)
      let unrelated = github_assignment(
        report.items[1],
        "original",
        sample.number,
        if sample.other_node {
          Some(node + "_other")
        } else {
          None
        },
      )
      let renamed = github_assignment(
        report.items[1],
        "renamed",
        sample.number,
        Some(node),
      )
      let duplicate = github_assignment(
        report.items[1],
        "moved",
        sample.number,
        Some(node),
      )
      let fixed = [report.items[0], unrelated]
      let key : @state.TodayKey = Issue(target, node)
      let seq = initial.work_epoch(pid)
      let mut model = initial
      if sample.assignment_first {
        model = @state.step(
            model,
            WorkListed(pid, seq, { ..report, items: [renamed], }),
          ).0
        model = @state.step(model, TodayActionChosen(key)).0
      }
      for effect in effects {
        if effect is Call(PlanIssue(epoch, { target: ws, action: List, })) {
          model = @state.step(model, IssuePlan(Reply(epoch, ws, Ok(reply)))).0
        }
      }
      if !sample.assignment_first {
        model = @state.step(model, TodayActionChosen(key)).0
      }
      let initial_facts = model.today()
      guard initial_facts.following
        .iter()
        .find_first(item => item.target != target)
        is Some(other) else {
        fail("Expected the other workspace's follow")
      }
      @expect.expect(initial_facts.selection()).to_equal(Some(key))
      @expect.expect(initial_facts.following.length()).to_equal(
        if sample.assignment_first {
          1
        } else {
          2
        },
      )
      for assigned in [false, true, false] {
        let items = if assigned { [..fixed, renamed, duplicate] } else { fixed }
        let next = {
          ..report,
          items: ReadOnlyArray::from_array(
            if sample.reverse {
              items.rev()
            } else {
              items
            },
          ),
        }
        model = @state.step(model, WorkListed(pid, seq, next)).0
        let facts = model.today()
        let rest = facts.work_items.filter(item => {
          item.item.github_node != Some(node)
        })
        @expect.expect_all(s => {
          s.expect(facts.selection()).to_equal(Some(key))
          s.expect(facts.following.contains(other)).to_be_true()
          s
          .expect(facts.following.length())
          .to_equal(if assigned { 1 } else { 2 })
          s
          .expect(
            facts.work_items
            .iter()
            .any(hw => hw.issue is Some(saved) && saved.key() == key),
          )
          .to_equal(assigned)
          s
          .expect(facts.following.iter().any(i => i.key() == key))
          .to_equal(!assigned)
          s.expect(facts.selected_follow is None).to_equal(assigned)
          s
          .expect(facts.action_items.length())
          .to_equal(if assigned { 3 } else { 2 })
          s
          .expect(
            facts.action_items.iter().filter(item => item.key() == key).count(),
          )
          .to_equal(if assigned { 1 } else { 0 })
          s.expect(rest.length()).to_equal(fixed.length())
          for item in fixed {
            s
            .expect(rest.iter().any(hw => hw.item == item && hw.issue is None))
            .to_be_true()
          }
        })
        let stale = @state.step(
          model,
          WorkListed(pid, seq - 1, { ..report, items: [], }),
        ).0.today()
        @expect.expect(stale.action_items).to_equal(facts.action_items)
        @expect.expect(stale.following).to_equal(facts.following)
      }
    },
    count=80U,
    max_size=16U,
    seed=0x464f4c4c4f57UL,
  )
}
