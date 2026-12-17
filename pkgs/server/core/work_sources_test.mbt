// Unit and table tests for connected personal work sources (`work_sources.mbt`).

///|
fn ws_id() -> @app.WorkspaceId {
  @app.WorkspaceId("urn:mc:ws:work-demo-12345678") catch {
    _ => abort("valid ws urn")
  }
}

///|
fn fp(text : String) -> @core.FolderPath {
  @core.FolderPath(text, Linux) catch {
    _ => abort("valid test path: \{text}")
  }
}

///|
fn ws_root() -> @core.FolderPath {
  fp("/repo/demo")
}

///|
fn run_work_inquiry(
  inquiry : @core.Inquiry[@app.WorkspaceWorkReport],
  files~ : Map[String, String] = {},
  real_paths~ : Map[String, @core.RealPathAnswer] = {},
  read_answers~ : Map[String, @core.FileText] = {},
  commands~ : Map[String, @core.ToolAnswer] = {},
) -> @app.WorkspaceWorkReport {
  let mut step = inquiry
  for _ in 0..<256 {
    match step {
      Done(report) => return report
      ReadFile(path, k) =>
        step = match files.get(path.to_string()) {
          Some(content) => k(Found(content))
          None => k(Missing)
        }
      ReadFileUpTo(path, _, k) =>
        step = match read_answers.get(path.to_string()) {
          Some(ans) => k(ans)
          None =>
            match files.get(path.to_string()) {
              Some(content) => k(Found(content))
              None => k(Missing)
            }
        }
      RealPath(path, k) =>
        step = match real_paths.get(path.to_string()) {
          Some(ans) => k(ans)
          None => k(Resolved(path))
        }
      Run(cmd, k) => {
        let key = cmd.program.to_string() + " " + cmd.args.join(" ")
        step = match commands.get(key) {
          Some(ans) => k(ans)
          None => k(NotInstalled)
        }
      }
      _ => abort("unexpected inquiry effect in work source test")
    }
  }
  abort("work inquiry exceeded step bound")
}

///|
test "parse_gh_user_login, parse_gh_assigned_issues, and parse_gh_assigned_prs decode recorded gh JSON" {
  assert_eq(@core.parse_gh_user_login("  octocat\n"), "octocat")

  let issues_json =
    #|[
    #|  {
    #|    "number": 101,
    #|    "title": "Fix policy card focus",
    #|    "url": "https://github.com/acme/demo/issues/101",
    #|    "state": "OPEN",
    #|    "updatedAt": "2026-12-10T10:00:00Z",
    #|    "body": "Ensure keyboard focus returns cleanly.\nMore details."
    #|  }
    #|]
  let issues = @core.parse_gh_assigned_issues(issues_json, "octocat")
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].external_id, "acme/demo#101")
  assert_eq(issues[0].kind, Issue)
  assert_eq(issues[0].activity, Some("issue-assignment"))
  assert_eq(issues[0].revision, None)
  assert_eq(issues[0].summary, "Ensure keyboard focus returns cleanly.")
  assert_true(issues[0].assigned_to_actor)

  let prs_json =
    #|[
    #|  {
    #|    "number": 202,
    #|    "title": "Connect products to work",
    #|    "url": "https://github.com/acme/demo/pull/202",
    #|    "state": "OPEN",
    #|    "updatedAt": "2026-12-11T12:00:00Z",
    #|    "headRefOid": "abc123def",
    #|    "isDraft": false,
    #|    "body": "Adds connected work panel."
    #|  },
    #|  {
    #|    "number": 203,
    #|    "title": "Draft spike",
    #|    "url": "https://github.com/acme/demo/pull/203",
    #|    "state": "OPEN",
    #|    "updatedAt": "2026-12-09T08:00:00Z",
    #|    "headRefOid": "",
    #|    "isDraft": true,
    #|    "body": ""
    #|  }
    #|]
  let prs = @core.parse_gh_assigned_prs(prs_json, "octocat")
  assert_eq(prs.length(), 2)
  assert_eq(prs[0].external_id, "acme/demo#202")
  assert_eq(prs[0].kind, PullRequest)
  assert_eq(prs[0].status, "open")
  assert_eq(prs[0].activity, Some("pull-request-review"))
  assert_eq(prs[0].revision, Some("abc123def"))
  assert_eq(prs[1].external_id, "acme/demo#203")
  assert_eq(prs[1].status, "draft")
  assert_eq(prs[1].revision, None)
}

///|
test "JiraFixtureWorkSource enforces workspace containment, symlink checks, and 1 MiB limit" {
  let root = ws_root()
  let id = ws_id()

  // 1. Absolute path rejected without reading file
  let abs_report = run_work_inquiry(@core.inspect_workspace_work(id, root), files={
    "/repo/demo/mission-control.toml": "[work]\njira_fixture = \"/etc/passwd\"\n",
  })
  assert_true(abs_report.configured)
  assert_eq(abs_report.items, [])
  assert_true(
    abs_report.sources[1].status is Unavailable(reason~) &&
    reason.contains("relative"),
  )

  // 2. Parent traversal `..` rejected
  let trav_report = run_work_inquiry(@core.inspect_workspace_work(id, root), files={
    "/repo/demo/mission-control.toml": "[work]\njira_fixture = \"../secret.json\"\n",
  })
  assert_true(
    trav_report.sources[1].status is Unavailable(reason~) &&
    reason.contains("inside the workspace"),
  )

  // 3. Symlink escape outside workspace root rejected via RealPath containment
  let sym_report = run_work_inquiry(
    @core.inspect_workspace_work(id, root),
    files={
      "/repo/demo/mission-control.toml": "[work]\njira_fixture = \"fixtures/jira.json\"\n",
    },
    real_paths={
      "/repo/demo": Resolved(fp("/repo/demo")),
      "/repo/demo/fixtures/jira.json": Resolved(fp("/outside/secret.json")),
    },
  )
  assert_true(
    sym_report.sources[1].status is Unavailable(reason~) &&
    reason.contains("escapes"),
  )

  // 4. Oversized file (> 1 MiB) rejected via ReadFileUpTo(TooLarge)
  let big_report = run_work_inquiry(
    @core.inspect_workspace_work(id, root),
    files={
      "/repo/demo/mission-control.toml": "[work]\njira_fixture = \"fixtures/jira.json\"\n",
    },
    read_answers={ "/repo/demo/fixtures/jira.json": TooLarge },
  )
  assert_true(
    big_report.sources[1].status is Unavailable(reason~) &&
    reason.contains("1 MiB"),
  )

  // 5. Invalid JSON rejected cleanly
  let bad_json_report = run_work_inquiry(
    @core.inspect_workspace_work(id, root),
    files={
      "/repo/demo/mission-control.toml": "[work]\njira_fixture = \"fixtures/jira.json\"\n",
      "/repo/demo/fixtures/jira.json": "{not-json",
    },
  )
  assert_true(
    bad_json_report.sources[1].status is Unavailable(reason~) &&
    reason.contains("invalid"),
  )
}

///|
test "fold_workspace_work deduplicates same-source and cross-source items strictly on explicit links, activity, and revision" {
  let id = ws_id()
  let cfg : @core.WorkspaceWorkConfig = {
    github_assignments: true,
    jira_fixture: Some("fixtures/jira.json"),
    actor: None,
    problems: [],
  }
  let gh_pr : @core.RawWorkItem = {
    id: "gh#42",
    title: "Implement policy card",
    summary: "Adds policy card",
    kind: PullRequest,
    status: "open",
    source_kind: GitHub,
    external_id: "gh#42",
    url: Some("https://github.com/acme/demo/pull/42"),
    assignee: Some("ada"),
    assignee_github: Some("ada"),
    github_node: None,
    assigned_to_actor: true,
    unassigned_visible: false,
    activity: Some("pull-request-review"),
    revision: Some("rev-abc"),
    updated_at: Some("2026-12-12T10:00:00Z"),
    external_links: [],
    product_path: None,
    capability_path: None,
    component_path: None,
    linked_documents: [],
  }
  // GitHub issue has NO revision -> MUST NOT merge with Jira item even if linked
  let gh_issue : @core.RawWorkItem = {
    ..gh_pr,
    id: "gh#99",
    title: "Track policy gaps",
    kind: Issue,
    external_id: "gh#99",
    url: Some("https://github.com/acme/demo/issues/99"),
    activity: Some("issue-assignment"),
    revision: None,
  }
  // Duplicate of gh_pr from same source (fresher timestamp)
  let gh_pr_dup : @core.RawWorkItem = {
    ..gh_pr,
    updated_at: Some("2026-12-12T12:00:00Z"),
  }
  // Jira item explicitly linked by URL with matching activity & revision -> MERGES with gh#42
  let jira_matching : @core.RawWorkItem = {
    id: "DEMO-12",
    title: "Policy card delivery",
    summary: "Tracked in Jira",
    kind: Task,
    status: "in_progress",
    source_kind: JiraFixture,
    external_id: "DEMO-12",
    url: Some("https://jira.example.test/browse/DEMO-12"),
    assignee: Some("ada"),
    assignee_github: Some("ada"),
    github_node: None,
    assigned_to_actor: false,
    unassigned_visible: false,
    activity: Some("pull-request-review"),
    revision: Some("rev-abc"),
    updated_at: Some("2026-12-12T09:00:00Z"),
    external_links: ["https://github.com/acme/demo/pull/42"],
    product_path: Some("kb/products/demo/product.md"),
    capability_path: Some("kb/capabilities/policy.md"),
    component_path: Some("kb/components/engine.md"),
    linked_documents: ["kb/docs/prd.md"],
  }
  // Jira item linked to gh#99, but gh#99 has revision = None -> MUST NOT MERGE
  let jira_no_rev_peer : @core.RawWorkItem = {
    ..jira_matching,
    id: "DEMO-13",
    title: "Issue tracker mirror",
    external_id: "DEMO-13",
    url: Some("https://jira.example.test/browse/DEMO-13"),
    activity: Some("issue-assignment"),
    revision: None,
    external_links: ["gh#99"],
  }
  // Jira item with matching activity & revision but NO explicit link -> MUST NOT MERGE
  let jira_unlinked : @core.RawWorkItem = {
    ..jira_matching,
    id: "DEMO-14",
    title: "Separate task same commit",
    external_id: "DEMO-14",
    url: Some("https://jira.example.test/browse/DEMO-14"),
    external_links: [],
  }

  let report = @core.fold_workspace_work(id, cfg, [
    (
      GitHub,
      "GitHub",
      Fetched(items=[gh_pr, gh_pr_dup, gh_issue], actor_login=Some("ada")),
    ),
    (
      JiraFixture,
      "Jira fixture",
      Fetched(
        items=[jira_matching, jira_no_rev_peer, jira_unlinked],
        actor_login=None,
      ),
    ),
  ])

  assert_eq(report.actor, Authenticated(login="ada", sources=[GitHub]))
  // 4 distinct items: DEMO-12 (merged with gh#42), DEMO-13, DEMO-14, gh#99
  assert_eq(report.items.length(), 4)
  let merged_opt = report.items.iter().find_first(i => i.id == "DEMO-12")
  guard merged_opt is Some(merged) else { fail("expected merged DEMO-12") }
  assert_eq(merged.linked_sources.length(), 2)
  assert_eq(merged.updated_at, Some("2026-12-12T12:00:00Z"))
  assert_eq(merged.product_path, Some("kb/products/demo/product.md"))
  assert_eq(merged.capability_path, Some("kb/capabilities/policy.md"))
  assert_eq(merged.linked_documents, ["kb/docs/prd.md"])
  assert_true(report.items.iter().any(i => i.id == "gh#99"))
  assert_true(report.items.iter().any(i => i.id == "DEMO-13"))
  assert_true(report.items.iter().any(i => i.id == "DEMO-14"))
}

///|
test "table test over {not configured, available, unavailable} x {known, unknown} actor" {
  let id = ws_id()
  let ada_item : @core.RawWorkItem = {
    id: "JIRA-1",
    title: "Ada task",
    summary: "",
    kind: Task,
    status: "open",
    source_kind: JiraFixture,
    external_id: "JIRA-1",
    url: None,
    assignee: Some("ada"),
    assignee_github: Some("ada-gh"),
    github_node: None,
    assigned_to_actor: false,
    unassigned_visible: false,
    activity: None,
    revision: None,
    updated_at: Some("2026-12-12T10:00:00Z"),
    external_links: [],
    product_path: None,
    capability_path: None,
    component_path: None,
    linked_documents: [],
  }
  let bob_item : @core.RawWorkItem = {
    ..ada_item,
    id: "JIRA-2",
    title: "Bob task",
    external_id: "JIRA-2",
    assignee: Some("bob"),
    assignee_github: Some("bob-gh"),
  }
  let shared_visible_item : @core.RawWorkItem = {
    ..ada_item,
    id: "JIRA-3",
    title: "Public triage",
    external_id: "JIRA-3",
    assignee: None,
    assignee_github: None,
    unassigned_visible: true,
  }
  let gh_item : @core.RawWorkItem = {
    ..ada_item,
    id: "gh#7",
    title: "GH assigned",
    kind: Issue,
    source_kind: GitHub,
    external_id: "gh#7",
    assignee: Some("ada-gh"),
    assignee_github: Some("ada-gh"),
    github_node: None,
    assigned_to_actor: true,
  }
  let jira_all : ReadOnlyArray[@core.RawWorkItem] = [
    ada_item, bob_item, shared_visible_item,
  ]

  // Case 1: Neither configured -> configured=false, NotRequired, empty
  let c1 = @core.fold_workspace_work(
    id,
    {
      github_assignments: false,
      jira_fixture: None,
      actor: None,
      problems: [],
    },
    [
      (GitHub, "GitHub", NotConfigured),
      (JiraFixture, "Jira fixture", NotConfigured),
    ],
  )
  assert_false(c1.configured)
  assert_eq(c1.actor, NotRequired)
  assert_eq(c1.items, [])

  // Case 2: Both configured & available -> GitHub authenticates "ada-gh", matches Jira assignee_github
  let c2 = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("jira.json"),
      actor: None,
      problems: [],
    },
    [
      (GitHub, "GitHub", Fetched(items=[gh_item], actor_login=Some("ada-gh"))),
      (JiraFixture, "Jira fixture", Fetched(items=jira_all, actor_login=None)),
    ],
  )
  assert_true(c2.configured)
  assert_eq(c2.actor, Authenticated(login="ada-gh", sources=[GitHub]))
  assert_eq(c2.items.map(i => i.id), ["JIRA-1", "gh#7"])
  assert_true(c2.items.iter().all(i => !i.read_only))

  // Case 3: GitHub unavailable, Jira available, `[work] actor = "ada"` set -> ConfiguredActor filters to Ada, GitHub outage preserved
  let c3 = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("jira.json"),
      actor: Some("ada"),
      problems: [],
    },
    [
      (
        GitHub,
        "GitHub",
        Unavailable(reason="gh auth expired", actor_login=None),
      ),
      (JiraFixture, "Jira fixture", Fetched(items=jira_all, actor_login=None)),
    ],
  )
  assert_true(c3.configured)
  assert_eq(c3.actor, ConfiguredActor(actor="ada"))
  assert_eq(c3.sources[0].status, Unavailable(reason="gh auth expired"))
  assert_eq(c3.sources[1].status, Available(item_count=1))
  assert_eq(c3.items.map(i => i.id), ["JIRA-1"])
  assert_false(c3.items[0].read_only)

  // Case 4: GitHub unavailable, Jira available, NO actor -> ReadOnly mode, shows only unassigned_visible/assigned_to_actor items as read_only=true
  let c4 = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("jira.json"),
      actor: None,
      problems: [],
    },
    [
      (
        GitHub,
        "GitHub",
        Unavailable(reason="network offline", actor_login=None),
      ),
      (JiraFixture, "Jira fixture", Fetched(items=jira_all, actor_login=None)),
    ],
  )
  assert_true(c4.configured)
  assert_true(c4.actor is ReadOnly(..))
  assert_eq(c4.sources[0].status, Unavailable(reason="network offline"))
  assert_eq(c4.items.map(i => i.id), ["JIRA-3"])
  assert_true(c4.items[0].read_only)

  // Case 5: Jira unavailable, GitHub available -> GitHub items still returned, Jira outage reported
  let c5 = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("jira.json"),
      actor: None,
      problems: [],
    },
    [
      (GitHub, "GitHub", Fetched(items=[gh_item], actor_login=Some("ada-gh"))),
      (
        JiraFixture,
        "Jira fixture",
        Unavailable(reason="missing fixture", actor_login=None),
      ),
    ],
  )
  assert_true(c5.configured)
  assert_eq(c5.actor, Authenticated(login="ada-gh", sources=[GitHub]))
  assert_eq(c5.sources[1].status, Unavailable(reason="missing fixture"))
  assert_eq(c5.items.map(i => i.id), ["gh#7"])

  // Case 6: Both configured & both unavailable -> configured=true, empty items, both Unavailable
  let c6 = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("jira.json"),
      actor: None,
      problems: [],
    },
    [
      (GitHub, "GitHub", Unavailable(reason="gh missing", actor_login=None)),
      (
        JiraFixture,
        "Jira fixture",
        Unavailable(reason="fixture missing", actor_login=None),
      ),
    ],
  )
  assert_true(c6.configured)
  assert_true(c6.actor is ReadOnly(..))
  assert_eq(c6.items, [])
  assert_eq(c6.sources[0].status, Unavailable(reason="gh missing"))
  assert_eq(c6.sources[1].status, Unavailable(reason="fixture missing"))
}

///|
test "repo-qualified GitHub IDs keep equal numbers in different repos distinct and known-actor filtering rejects conflicting assignees" {
  let id = ws_id()
  let repo_a_json =
    #|[{"number": 42, "title": "Repo A PR", "url": "https://github.com/acme/alpha/pull/42", "state": "OPEN", "updatedAt": "2026-12-12T10:00:00Z", "headRefOid": "aaa", "isDraft": false, "body": ""}]
  let repo_b_json =
    #|[{"number": 42, "title": "Repo B PR", "url": "https://github.com/acme/beta/pull/42", "state": "OPEN", "updatedAt": "2026-12-12T11:00:00Z", "headRefOid": "bbb", "isDraft": false, "body": ""}]
  let a_items = @core.parse_gh_assigned_prs(repo_a_json, "ada")
  let b_items = @core.parse_gh_assigned_prs(repo_b_json, "ada")
  assert_eq(a_items[0].external_id, "acme/alpha#42")
  assert_eq(b_items[0].external_id, "acme/beta#42")

  // Conflicting assignee (`assignee: "bob"` with `assigned_to_actor: true`) must NOT appear for known actor "ada".
  let bob_spoof : @core.RawWorkItem = {
    id: "JIRA-SPOOF",
    title: "Bob's task with assigned_to_actor flag",
    summary: "",
    kind: Task,
    status: "open",
    source_kind: JiraFixture,
    external_id: "JIRA-SPOOF",
    url: None,
    assignee: Some("bob"),
    assignee_github: Some("bob"),
    github_node: None,
    assigned_to_actor: true,
    unassigned_visible: false,
    activity: None,
    revision: None,
    updated_at: None,
    external_links: [],
    product_path: None,
    capability_path: None,
    component_path: None,
    linked_documents: [],
  }
  let report = @core.fold_workspace_work(
    id,
    {
      github_assignments: true,
      jira_fixture: Some("fixtures/jira.json"),
      actor: None,
      problems: [],
    },
    [
      (
        GitHub,
        "GitHub",
        Fetched(items=[a_items[0], b_items[0]], actor_login=Some("ada")),
      ),
      (
        JiraFixture,
        "Jira fixture",
        Fetched(items=[bob_spoof], actor_login=None),
      ),
    ],
  )
  assert_eq(report.items.map(i => i.external_id), [
    "acme/alpha#42", "acme/beta#42",
  ])
  assert_false(report.items.iter().any(i => i.id == "JIRA-SPOOF"))
}

///|
test "WorkExternalId and WorkActorName smart constructors reject blank and control characters" {
  assert_eq(@core.WorkExternalId("  DEMO-42  ").to_string(), "DEMO-42")
  assert_eq(@core.WorkActorName("  ada  ").to_string(), "ada")
  let bad_id = try {
    let _ = @core.WorkExternalId("   ")
    false
  } catch {
    EmptyWorkValue(..) => true
    _ => false
  }
  assert_true(bad_id)
  let ctrl_id = try {
    let _ = @core.WorkExternalId("DEMO\n42")
    false
  } catch {
    InvalidWorkValue(..) => true
    _ => false
  }
  assert_true(ctrl_id)
  let bad_actor = try {
    let _ = @core.WorkActorName("")
    false
  } catch {
    EmptyWorkValue(..) => true
    _ => false
  }
  assert_true(bad_actor)
  let ctrl_actor = try {
    let _ = @core.WorkActorName("ada\u0007")
    false
  } catch {
    InvalidWorkValue(..) => true
    _ => false
  }
  assert_true(ctrl_actor)
}

///|
test "collect_dictionary_ambiguities uses Unicode case folding for accented labels" {
  let local_concept : @app.WireDictionaryConcept = {
    iri: "https://local.example/ns#cafe",
    kind: Concept,
    source_graph: None,
    graph_id: "urn:mc:dict:local",
    graph_name: "local.ttl",
    origin: Local,
    access: ReadWrite,
    pref_label: "Café",
    definition: "Local café term.",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "",
  }
  let std_concept : @app.WireDictionaryConcept = {
    iri: "https://standards.example/ns#cafe",
    kind: Concept,
    source_graph: None,
    graph_id: "urn:mc:dict:standards:demo",
    graph_name: "demo@1.0.0",
    origin: Bundle,
    access: ReadOnly,
    pref_label: "café",
    definition: "Standards café term.",
    alt_labels: [],
    deprecated: false,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "",
  }
  let ambs = @core.collect_dictionary_ambiguities([local_concept, std_concept])
  assert_eq(ambs.length(), 1)
  assert_eq(ambs[0].entries.length(), 2)
}

///|
test "GhWorkSource retains authenticated login when issue or PR retrieval fails so Jira fixture stays actor-filtered" {
  let root = ws_root()
  let id = ws_id()
  let files : Map[String, String] = {
    "/repo/demo/mission-control.toml": "[work]\ngithub_assignments = true\njira_fixture = \"fixtures/jira.json\"\n",
    "/repo/demo/fixtures/jira.json": (
      #|{
      #|  "items": [
      #|    {
      #|      "id": "JIRA-ADA",
      #|      "title": "Ada's Jira task",
      #|      "assignee_github": "ada"
      #|    },
      #|    {
      #|      "id": "JIRA-BOB",
      #|      "title": "Bob's Jira task",
      #|      "assignee_github": "bob"
      #|    }
      #|  ]
      #|}
    ),
  }
  let login_cmd = "gh api user --jq .login"
  let issues_cmd = "gh issue list --assignee @me --json number,title,url,state,updatedAt,body"
  let prs_cmd = "gh pr list --search is:open assignee:@me --json number,title,url,state,updatedAt,headRefOid,isDraft,body"

  // 1. Login succeeds, issue retrieval fails -> GitHub Unavailable, actor Authenticated("ada"), Ada's Jira item returned with read_only=false.
  let report_issue_fail = run_work_inquiry(
    @core.inspect_workspace_work(id, root),
    files~,
    commands=Map::from_array([
      (login_cmd, Exited(code=0, stdout="ada\n", stderr="")),
      (issues_cmd, Exited(code=1, stdout="", stderr="HTTP 502 Bad Gateway")),
    ]),
  )
  assert_true(report_issue_fail.configured)
  assert_eq(
    report_issue_fail.actor,
    Authenticated(login="ada", sources=[GitHub]),
  )
  assert_true(report_issue_fail.sources[0].status is Unavailable(..))
  assert_eq(report_issue_fail.sources[1].status, Available(item_count=1))
  assert_eq(report_issue_fail.items.map(i => i.id), ["JIRA-ADA"])
  assert_false(report_issue_fail.items[0].read_only)

  // 2. Login and issue retrieval succeed, PR retrieval fails -> same retention of Authenticated("ada").
  let report_pr_fail = run_work_inquiry(
    @core.inspect_workspace_work(id, root),
    files~,
    commands=Map::from_array([
      (login_cmd, Exited(code=0, stdout="ada\n", stderr="")),
      (issues_cmd, Exited(code=0, stdout="[]", stderr="")),
      (prs_cmd, Exited(code=1, stdout="", stderr="rate limited")),
    ]),
  )
  assert_true(report_pr_fail.configured)
  assert_eq(report_pr_fail.actor, Authenticated(login="ada", sources=[GitHub]))
  assert_true(report_pr_fail.sources[0].status is Unavailable(..))
  assert_eq(report_pr_fail.items.map(i => i.id), ["JIRA-ADA"])
  assert_false(report_pr_fail.items[0].read_only)
}
