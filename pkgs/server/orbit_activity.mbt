///|
let orbit_offline = "Orbit Calendar is a local demo. Live actions are unavailable."

///|
let orbit_issue : @app.IssueSnapshot = {
  url: "orbit://sample/calendar/issues/42",
  node_id: "sample-orbit-42",
  title: "Calendar reminder #42",
  state: "open",
}

///|
fn orbit_time() -> @app.UnixMillis {
  @app.UnixMillis(1772978700000L) catch {
    _ => @app.UnixMillis::zero()
  }
}

///|
/// Give the sample the same workspace-bound identity used by issue intake.
/// This never opens the private work store or the personal Following list.
fn orbit_view(target : @app.WorkspaceRef) -> @app.WorkView raise Refusal {
  let id = @core.IssueKey(target, orbit_issue.node_id).work_item() catch {
    _ => raise Refusal("Cannot identify the sample issue.")
  }
  {
    id: Some(id),
    source: Issue(orbit_issue),
    observed_at: orbit_time(),
    promotion: None,
    delivery: Some({
      revision: 1,
      slug: orbit_change,
      stream: "sample-reminder-42",
      published: false,
      outcome: "In review",
      verification: "Sample check passed",
      merge: None,
      checks: [
        {
          name: "Verify daylight saving time",
          result: "fresh",
          revision: Some("Sample v1"),
          evidence: Some("kb/reminder-example.md"),
        },
      ],
    }),
  }
}

///|
fn orbit_assignment(workspace : @app.WorkspaceId) -> @app.WorkspaceWorkReport {
  {
    workspace,
    configured: true,
    actor: ConfiguredActor(actor="Sample reviewer"),
    sources: [
      { kind: GitHub, label: "Sample issue", status: Available(item_count=1), },
    ],
    problems: [],
    items: [
      {
        id: orbit_issue.node_id,
        title: "Review calendar reminder #42",
        summary: "Check the reminder policy and example dates for Orbit Calendar.",
        kind: Issue,
        status: "In review",
        source_kind: GitHub,
        external_id: "sample/calendar#42",
        url: None,
        assignee: Some("Sample reviewer"),
        activity: Some("review"),
        revision: Some("v1"),
        updated_at: None,
        read_only: true,
        github_node: Some(orbit_issue.node_id),
        linked_sources: [],
        product_path: Some("kb/product.md"),
        component_path: Some("kb/reminders.md"),
        capability_path: None,
        linked_documents: [
          "kb/reminder-policy.md", "kb/reminder-example.md", "kb/roadmap.md",
        ],
        policy: None,
      },
    ],
  }
}

///|
/// Resolve only this workspace, before any cross-project intent search.
async fn App::orbit_workspace(
  self : App,
  target : @app.WorkspaceRef,
) -> ResolvedWorkspace raise Refusal {
  let root = self.resolve_workspace_root(target)
  let ws : ResolvedWorkspace = {
    ws_ref: target,
    name: root.name(),
    project_title: self.entry_of(target.project).title.to_string(),
    root,
    is_default: true,
    workspace_count: 1,
  }
  if self.authorize_sync_workspace(ws, Read) is Denied(reason~, ..) {
    raise Refusal(reason)
  }
  ws
}

///|
async fn App::orbit_plan(
  self : App,
  request : @app.IssuePlanRequest,
) -> @app.IssuePlanReply raise Refusal {
  let view = orbit_view(request.target)
  match request.action {
    List => ()
    Open(id) if Some(id) == view.id => ()
    _ => raise Refusal(orbit_offline)
  }
  let ws = self.orbit_workspace(request.target)
  let row = issue_documents(ws.root, {
    ..issue_empty_row(view),
    followed: true,
    slug: Some(orbit_change),
  })
  guard read_contained_markdown(ws.root, orbit_intent)
    is Ok(Some((path, text, digest))) else {
    raise Refusal("Restore the sample Product Intent or reset this demo.")
  }
  let doc = @intent.parse_product_intent_document(
    path~,
    raw_text=text,
    default_product_urn=default_product_urn_for(ws),
    exact_digest=digest,
  ) catch {
    _ => raise Refusal("Check the sample Product Intent.")
  }
  let discovery = @app.WireDiscoveryId("sample-reminder-42") catch {
    _ => raise Refusal("Cannot identify the sample review.")
  }
  let promotion : @app.PromotionView = {
    discovery,
    path: orbit_intent,
    digest: intake_hash(text),
    preview: None,
    complete: true,
    current_revision: Some(1),
  }
  issue_plan_reply(
    [
      {
        ..row,
        work: { ..view, promotion: Some(promotion), },
        product: Some(text),
        purpose: doc.purpose(),
        scope: doc.scope(),
      },
    ],
    "Local demo",
  )
}

///|
fn orbit_activity() -> @app.ProjectRuns {
  try {
    let change = @app.ChangeName(orbit_change)
    let run = @app.Run(
      name=@app.RunName::of_change(change),
      kind=Change,
      branch=None,
      changes=[@app.ChangeTasks(change, ticked=1, total=3)],
      size=None,
      last_commit_at=orbit_time(),
      pull_request=None,
      health=OnPlan,
    )
    Available(
      @app.RunsReport(
        base=@app.LineName("main"),
        base_updated_at=orbit_time(),
        base_time_source=TipCommit,
        pull_requests=Unknown(orbit_offline),
        open_pull_requests=[],
        runs=[run],
        parked=[],
        recent_merges=[],
      ),
    )
  } catch {
    _ => Unavailable("Cannot read the sample run.")
  }
}

///|
/// Use the selected demo's directory only. Its parties never enter setup.json.
async fn App::orbit_directory(
  self : App,
  project : @app.Project,
  requested : @app.WorkspaceId?,
) -> @app.SetupReport raise Refusal {
  guard self.list_workspaces(project.id) is Populated(set) else {
    raise Refusal("Open the demo workspace first.")
  }
  let workspace = set.default_workspace()
  guard requested is None || requested == Some(workspace.id) else {
    raise Refusal("Choose this demo's workspace.")
  }
  let target : @app.WorkspaceRef = {
    project: project.id,
    workspace: workspace.id,
  }
  let team : @app.Party = {
    kind: Team,
    name: "Calendar engineering",
    identifier: None,
  }
  let author : @app.Party = {
    kind: Individual,
    name: "Sample author",
    identifier: None,
  }
  let reviewer : @app.Party = {
    kind: Individual,
    name: "Sample reviewer",
    identifier: None,
  }
  let product : @app.SetupProduct = {
    name: "Orbit Calendar",
    source: Some({ target, bundle: "kb", document: "/product.md", }),
  }
  {
    first_use: false,
    associations: @app.AssociationCatalog::empty(),
    verified: None,
    creation: None,
    discovery: "Orbit Calendar · Local demo",
    workspace: Some(workspace),
    data: {
      ..@app.SetupData::empty(),
      current: Some(project.id),
      products: [
        { product, component: Some("Reminders"), project: Some(project.id), },
      ],
      records: [
        { party: team, relation: Some(Owns(product)), },
        { party: author, relation: Some(MemberOf(team)), },
        { party: reviewer, relation: Some(MemberOf(team)), },
        {
          party: reviewer,
          relation: Some(Holds({ role: TeamLead, group: team, })),
        },
      ],
    },
    project: Some(project),
    overviews: [],
    catalog: [product],
    repo_setup: None,
    factory_preview: None,
    notice: Some(orbit_offline),
  }
}
