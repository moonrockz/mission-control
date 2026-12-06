///|
fn sample_git_project() -> (@app.Project, Map[String, @app.ProjectWorkspaces]) {
  let proj = project(
    "payments-a1b2c3d4",
    "/code/payments",
    title="Payments",
    backend=@app.BackendId::git(),
  )
  let rev_a = @app.RevisionId("1111111111111111111111111111111111111111") catch {
    _ => panic()
  }
  let rev_b = @app.RevisionId("2222222222222222222222222222222222222222") catch {
    _ => panic()
  }
  let main_ws : @app.Workspace = {
    id: wid("payments-a1b2c3d4"),
    name: @app.WorkspaceName("payments") catch {
      _ => panic()
    },
    path: "/code/payments",
    backend: @app.BackendId::git(),
    folder: Present,
    position: OnLine(
      line=@app.LineName("main") catch { _ => panic() },
      revision=rev_a,
    ),
    opened: Some(@app.UnixMillis(1764756673000L) catch { _ => panic() }),
  }
  let billing_ws : @app.Workspace = {
    id: wid("payments-billing-7c1f8a2b"),
    name: @app.WorkspaceName("payments-billing") catch {
      _ => panic()
    },
    path: "/worktrees/payments-billing",
    backend: @app.BackendId::git(),
    folder: Present,
    position: OnLine(
      line=@app.LineName("feat/billing") catch { _ => panic() },
      revision=rev_b,
    ),
    opened: None,
  }
  let set = @app.WorkspaceSet([main_ws, billing_ws], default_id=main_ws.id) catch {
    _ => panic()
  }
  (proj, Map([(proj.id.to_string(), Populated(set))]))
}

///|
async test "workspace list lists peer workspaces for a named project or current worktree" {
  let (proj, workspaces) = sample_git_project()
  for
    item in [
      (["workspace", "list", "payments"], "/"),
      (["workspace", "list"], "/code/payments/src"),
      (["workspace", "list"], "/worktrees/payments-billing/api"),
    ] {
    let (args, working_dir) = item
    let fake = launcher(projects=[proj], workspaces~)
    let outcome = @command.execute(args, fake.host(working_dir~))
    assert_eq(outcome.exit.to_int(), 0)
    assert_eq(stdout(outcome), [
      "payments-a1b2c3d4          payments          git  main          /code/payments",
      "payments-billing-7c1f8a2b  payments-billing  git  feat/billing  /worktrees/payments-billing",
    ])
    assert_eq(stderr(outcome), [])
  }
}

///|
async test "workspace list writes workspace JSONL records" {
  let (proj, workspaces) = sample_git_project()
  let outcome = @command.execute(
    ["workspace", "list", "payments", "--format", "jsonl"],
    launcher(projects=[proj], workspaces~).host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stderr(outcome), [])
  let recs = records(outcome)
  assert_eq(recs.length(), 2)
  guard recs[0] is Workspace(first) && recs[1] is Workspace(second) else {
    fail("not workspace records")
  }
  assert_eq(first.id.to_string(), "urn:mc:ws:payments-a1b2c3d4")
  assert_eq(first.is_default, true)
  assert_eq(second.id.to_string(), "urn:mc:ws:payments-billing-7c1f8a2b")
  assert_eq(second.is_default, false)
}

///|
async test "workspace list handles zero workspaces with exit code 0" {
  let proj = project(
    "bare-00000001",
    "/code/bare.git",
    title="bare",
    backend=@app.BackendId::git(),
  )
  let workspaces : Map[String, @app.ProjectWorkspaces] = Map([
    (proj.id.to_string(), Empty),
  ])
  let outcome = @command.execute(
    ["workspace", "list", "bare"],
    launcher(projects=[proj], workspaces~).host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stdout(outcome), [])
  assert_eq(stderr(outcome), [
    "No workspaces in bare. Run `git worktree add <path>` to create a workspace.",
  ])
}

///|
async test "workspace list handles unavailable store with exit code 1 and remembered workspaces" {
  let proj = project(
    "payments-a1b2c3d4",
    "/code/payments",
    title="Payments",
    backend=@app.BackendId::git(),
  )
  let remembered : ReadOnlyArray[@app.RememberedWorkspace] = [
    {
      id: wid("payments-a1b2c3d4"),
      name: @app.WorkspaceName("payments"),
      path: "/code/payments",
      opened: None,
    },
  ]
  let workspaces : Map[String, @app.ProjectWorkspaces] = Map([
    (proj.id.to_string(), Unavailable(reason=StoreMissing, remembered~)),
  ])
  let outcome = @command.execute(
    ["workspace", "list", "payments"],
    launcher(projects=[proj], workspaces~).host(),
  )
  assert_eq(outcome.exit.to_int(), 1)
  let err = stderr(outcome).join("\n")
  assert_true(err.contains("repository store was not found"))
  assert_true(err.contains("payments-a1b2c3d4"))
  assert_true(err.contains("/code/payments"))
}

///|
async test "workspace list outside any project names the folder and project add" {
  let outcome = @command.execute(
    ["workspace", "list"],
    launcher().host(working_dir="/elsewhere"),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_eq(stderr(outcome), [
    "mission-control: no project contains /elsewhere. To add a project: mission-control project add <folder>",
  ])
}

///|
async test "workspace show shows current workspace, project/workspace, short ID, and full URN" {
  let (proj, workspaces) = sample_git_project()
  for
    item in [
      (["workspace", "show"], "/worktrees/payments-billing/sub"),
      (["workspace", "show", "payments/payments-billing-7c1f8a2b"], "/"),
      (["workspace", "show", "payments/payments-billing"], "/"),
      (["workspace", "show", "urn:mc:ws:payments-billing-7c1f8a2b"], "/"),
      (["workspace", "show", "payments-billing-7c1f8a2b"], "/code/payments"),
    ] {
    let (args, working_dir) = item
    let outcome = @command.execute(
      args,
      launcher(projects=[proj], workspaces~).host(working_dir~),
    )
    assert_eq(outcome.exit.to_int(), 0, msg=args.join(" "))
    assert_eq(detail_lines(outcome), [
      "ID           urn:mc:ws:payments-billing-7c1f8a2b", "Project      urn:mc:proj:payments-a1b2c3d4",
      "Name         payments-billing", "Backend      git", "Position     feat/billing (22222222)",
      "State        Folder found", "Path         /worktrees/payments-billing", "Default      no",
      "Last opened  never",
    ])
  }
}

///|
async test "workspace show unknown workspace names the argument and exits with 1" {
  let (proj, workspaces) = sample_git_project()
  let outcome = @command.execute(
    ["workspace", "show", "nope"],
    launcher(projects=[proj], workspaces~).host(working_dir="/code/payments"),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_true(stderr(outcome)[0].contains("'nope'"))
}

///|
async test "workspace alone prints the help of the noun" {
  let outcome = @command.execute(["workspace"], launcher().host())
  assert_eq(outcome.exit.to_int(), 2)
  let text = stderr(outcome).join("\n")
  assert_true(text.contains("Usage: mission-control workspace <command>"))
  assert_true(text.contains("workspace list"))
  assert_true(text.contains("workspace show"))
  assert_true(text.contains("workspace sources"))
}

///|
fn sample_workspace_sources() -> @app.WorkspaceSources {
  let ws_id = wid("payments-a1b2c3d4")
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml") catch {
    _ => panic()
  }
  let user_origin = @app.ConfigOrigin(
    "/home/ada/.config/mission-control/mission-control.toml",
  ) catch {
    _ => panic()
  }
  {
    workspace: ws_id,
    sources: [
      InTree({
        id: @app.SourceId("urn:mc:src:openspec-11111111") catch {
          _ => panic()
        },
        name: @app.SourceName("openspec") catch {
          _ => panic()
        },
        adapter: @app.AdapterId::openspec(),
        role: Intent,
        location: Subpath(@app.TreePath("openspec") catch { _ => panic() }),
        path: "/code/payments/openspec",
        access: ReadWrite,
        status: Available,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:org-kb-22222222") catch {
            _ => panic()
          },
          name: @app.SourceName("org-kb") catch {
            _ => panic()
          },
          kind: @app.MountKind::folder(),
          role: KnowledgeBase,
          target: "/org/pci-kb",
          resolved_path: "/org/pci-kb",
          access: ReadOnly,
          trust: UserMount,
          origin: user_origin,
          status: Available,
        }),
      ),
      Mounted(
        Refused({
          id: @app.SourceId("urn:mc:src:escape-33333333") catch {
            _ => panic()
          },
          name: @app.SourceName("escape") catch {
            _ => panic()
          },
          kind: Some(@app.MountKind::folder()),
          role: Some(Dictionary),
          target: Some("../secrets"),
          trust: ProjectMount,
          origin,
          reason: InvalidPath(
            InvalidTreePath(text="../secrets", rule=PathTraversal),
          ),
        }),
      ),
    ],
    problems: [ConfigParseFailed(origin~, reason="unexpected token at line 4")],
  }
}

///|
async test "workspace sources prints sources on stdout and problems on stderr in text mode and exits 0" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = sample_workspace_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources"],
    launcher(projects=[proj], workspaces~, sources~).host(
      working_dir="/code/payments",
    ),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let out_text = stdout(outcome).join("\n")
  assert_true(out_text.contains("openspec"))
  assert_true(out_text.contains("org-kb"))
  assert_true(out_text.contains("available"))
  assert_true(out_text.contains("refused"))
  assert_true(out_text.contains("InvalidPath(PathTraversal)"))
  let err_text = stderr(outcome).join("\n")
  assert_true(err_text.contains("/code/payments/mission-control.toml"))
  assert_true(err_text.contains("unexpected token"))
}

///|
async test "workspace sources emits workspace.source and workspace.source.problem JSONL records" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = sample_workspace_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources", "payments/payments-a1b2c3d4", "--format", "jsonl"],
    launcher(projects=[proj], workspaces~, sources~).host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stderr(outcome), [])
  let recs = records(outcome)
  assert_eq(recs.length(), 4)
  assert_true(recs[0] is WorkspaceSource(_))
  assert_true(recs[1] is WorkspaceSource(_))
  assert_true(recs[2] is WorkspaceSource(_))
  assert_true(recs[3] is WorkspaceSourceProblem(_))
}

///|
async test "workspace sources unknown workspace names the argument and exits with 1" {
  let (proj, workspaces) = sample_git_project()
  let outcome = @command.execute(
    ["workspace", "sources", "nope"],
    launcher(projects=[proj], workspaces~).host(working_dir="/code/payments"),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_true(stderr(outcome)[0].contains("'nope'"))
}

///|
async test "project show and web without arguments resolve a linked worktree to its owning project and workspace" {
  let (proj, workspaces) = sample_git_project()
  let show_fake = launcher(projects=[proj], workspaces~)
  let shown = @command.execute(
    ["project", "show"],
    show_fake.host(working_dir="/worktrees/payments-billing/api"),
  )
  assert_eq(shown.exit.to_int(), 0)
  assert_true(stdout(shown)[0].contains("urn:mc:proj:payments-a1b2c3d4"))
  let web_fake = launcher(projects=[proj], workspaces~)
  let opened = @command.execute(
    ["web", "--no-open"],
    web_fake.host(working_dir="/worktrees/payments-billing/api"),
  )
  assert_eq(opened.exit.to_int(), 0)
  assert_true(
    web_fake.calls.contains(
      "open_workspace {\"project\":\"urn:mc:proj:payments-a1b2c3d4\",\"workspace\":\"urn:mc:ws:payments-billing-7c1f8a2b\"}",
    ),
    msg=web_fake.calls.join("\n"),
  )
}

///|
async test "workspace show rejects malformed urn:mc:ws: syntax without querying projects" {
  let (proj, workspaces) = sample_git_project()
  let fake = launcher(projects=[proj], workspaces~)
  let outcome = @command.execute(
    ["workspace", "show", "urn:mc:ws:INVALID_UPPER"],
    fake.host(),
  )
  assert_eq(outcome.exit.to_int(), 1)
  assert_true(stderr(outcome)[0].contains("'urn:mc:ws:INVALID_UPPER'"))
  assert_false(
    fake.calls.iter().any(call => call.has_prefix("list_workspaces")),
    msg=fake.calls.join("\n"),
  )
}

///|
async test "workspace lifecycle commands print help and validate required arguments" {
  let fake = launcher()
  let h1 = @command.execute(["workspace", "create", "--help"], fake.host())
  assert_eq(h1.exit.to_int(), 0)
  assert_true(stdout(h1).join("\n").contains("--branch BRANCH"))
  let h2 = @command.execute(["workspace", "rename", "--help"], fake.host())
  assert_eq(h2.exit.to_int(), 0)
  assert_true(stdout(h2).join("\n").contains("BRANCH [WORKSPACE]"))
  let h3 = @command.execute(["workspace", "reset", "--help"], fake.host())
  assert_eq(h3.exit.to_int(), 0)
  assert_true(stdout(h3).join("\n").contains("--hard"))
  let h4 = @command.execute(["workspace", "delete", "--help"], fake.host())
  assert_eq(h4.exit.to_int(), 0)
  assert_true(stdout(h4).join("\n").contains("--force"))
  let missing_branch = @command.execute(
    ["workspace", "create", "/tmp/wt"],
    fake.host(),
  )
  assert_eq(missing_branch.exit.to_int(), 2)
  let missing_ws = @command.execute(["workspace", "delete"], fake.host())
  assert_eq(missing_ws.exit.to_int(), 2)
}

///|
fn bundle_sources() -> @app.WorkspaceSources {
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml") catch {
    _ => panic()
  }
  {
    workspace: wid("payments-a1b2c3d4"),
    sources: [
      Bundle({
        id: @app.SourceId("urn:mc:src:fx-0a1b2c3d") catch {
          _ => panic()
        },
        name: @app.SourceName("fx") catch {
          _ => panic()
        },
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("bundles/fx") catch { _ => panic() }),
        path: "/code/payments/bundles/fx",
        access: ReadWrite,
        status: Unavailable("folder missing"),
        found_by: [@app.StrategyId::okf_scan()],
      }),
    ],
    problems: [
      InvalidBundleEntry(origin~, name="fx", reason="path is not relative"),
      DiscoveryLimitReached(
        strategy=@app.StrategyId::okf_scan(),
        container=Workspace,
        limit=Folders(8192),
      ),
    ],
  }
}

///|
async test "workspace sources prints a bundle row under the right columns" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = bundle_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources"],
    launcher(projects=[proj], workspaces~, sources~).host(
      working_dir="/code/payments",
    ),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let out = stdout(outcome)
  assert_eq(out.length(), 1)
  let cells = out[0].split(" ").filter(c => !c.is_empty()).collect()
  assert_eq(cells[0], "fx-0a1b2c3d")
  assert_eq(cells[1], "fx")
  assert_eq(cells[2], "OKF")
  assert_eq(cells[3], "0.3")
  assert_eq(cells[4], "knowledge-base")
  assert_eq(cells[5], "in-tree")
  assert_eq(cells[6], "read-write")
  assert_true(out[0].contains("unavailable (folder missing)"))
  assert_true(out[0].contains("/code/payments/bundles/fx"))
}

///|
async test "workspace sources writes no malformed JSONL record for bundles and new problems" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = bundle_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources", "payments/payments-a1b2c3d4", "--format", "jsonl"],
    launcher(projects=[proj], workspaces~, sources~).host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let lines = stdout(outcome)
  assert_eq(lines.length(), 3)
  assert_true(lines[0].contains("\"origin_kind\":\"bundle\""))
  assert_true(lines[0].contains("\"id\":\"urn:mc:src:fx-0a1b2c3d\""))
  assert_true(lines[0].contains("\"status\":\"unavailable\""))
  assert_true(lines[1].contains("\"kind\":\"invalid_bundle_entry\""))
  assert_true(lines[2].contains("\"kind\":\"discovery_limit_reached\""))
  assert_true(lines[2].contains("\"limit\":8192"), msg=lines[2])
  assert_true(lines[2].contains("\"limit_kind\":\"folders\""), msg=lines[2])
}

///|
async test "workspace sources names the limit and the container of a discovery problem" {
  let (proj, workspaces) = sample_git_project()
  let base = sample_workspace_sources()
  let org_kb = @app.BundleContainer::Mount(
    @app.SourceId("urn:mc:src:org-kb-22222222") catch {
      _ => panic()
    },
  )
  let gone = @app.BundleContainer::Mount(
    @app.SourceId("urn:mc:src:gone-44444444") catch {
      _ => panic()
    },
  )
  let ws_sources = {
    ..base,
    problems: [
      DiscoveryLimitReached(
        strategy=@app.StrategyId::okf_scan(),
        container=Workspace,
        limit=Folders(8192),
      ),
      DiscoveryLimitReached(
        strategy=@app.StrategyId::okf_scan(),
        container=org_kb,
        limit=Depth(32),
      ),
      DiscoveryLimitReached(
        strategy=@app.StrategyId::legacy(),
        container=gone,
        limit=Names(64),
      ),
      DiscoveryScopeUnreadable(
        strategy=@app.StrategyId::okf_scan(),
        container=Workspace,
        reason="denied",
      ),
      DiscoveryScopeUnreadable(
        strategy=@app.StrategyId::legacy(),
        container=org_kb,
        reason="timed out",
      ),
    ],
  }
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources"],
    launcher(projects=[proj], workspaces~, sources~).host(
      working_dir="/code/payments",
    ),
  )
  assert_eq(outcome.exit.to_int(), 0)
  assert_eq(stderr(outcome), [
    "Problem: discovery strategy 'okf-scan' reached its folder limit of 8192 in the workspace",
    "Problem: discovery strategy 'okf-scan' reached its depth limit of 32 in mount org-kb",
    "Problem: discovery strategy 'legacy' reached its limit of 64 top-level names in mount urn:mc:src:gone-44444444",
    "Problem: discovery strategy 'okf-scan' cannot read the workspace: denied", "Problem: discovery strategy 'legacy' cannot read mount org-kb: timed out",
  ])
}

///|
fn finance_sources() -> @app.WorkspaceSources {
  {
    workspace: wid("payments-a1b2c3d4"),
    sources: [
      Bundle({
        id: @app.SourceId("urn:mc:src:finance-0a1b2c3d") catch {
          _ => panic()
        },
        name: @app.SourceName("finance") catch {
          _ => panic()
        },
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("kb/finance") catch { _ => panic() }),
        path: "/code/payments/kb/finance",
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
      Bundle({
        id: @app.SourceId("urn:mc:src:notes-1a1b2c3d") catch {
          _ => panic()
        },
        name: @app.SourceName("notes") catch {
          _ => panic()
        },
        kind: Folder,
        container: Mount(
          @app.SourceId("urn:mc:src:org-kb-2a1b2c3d") catch {
            _ => panic()
          },
        ),
        location: Root,
        path: "/org/pci-kb",
        access: ReadOnly,
        status: EscapesContainer,
        found_by: [@app.StrategyId::declared(), @app.StrategyId::legacy()],
      }),
    ],
    problems: [],
  }
}

///|
async test "workspace sources writes a bundle record" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = finance_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources", "payments/payments-a1b2c3d4", "--format", "jsonl"],
    launcher(projects=[proj], workspaces~, sources~).host(),
  )
  assert_eq(outcome.exit.to_int(), 0)
  let lines = stdout(outcome)
  assert_eq(lines.length(), 2)
  assert_true(lines[0].contains("\"v\":\"0.2.0\""), msg=lines[0])
  assert_true(lines[0].contains("\"origin_kind\":\"bundle\""), msg=lines[0])
  assert_true(lines[0].contains("\"bundle_kind\":\"okf\""), msg=lines[0])
  assert_true(lines[0].contains("\"okf_version\":\"0.3\""), msg=lines[0])
  assert_true(lines[0].contains("\"container\":\"workspace\""), msg=lines[0])
  assert_true(lines[0].contains("\"found_by\":[\"okf-scan\"]"), msg=lines[0])
  assert_true(lines[1].contains("\"bundle_kind\":\"folder\""), msg=lines[1])
  assert_false(lines[1].contains("okf_version"), msg=lines[1])
  assert_true(
    lines[1].contains("\"container\":\"urn:mc:src:org-kb-2a1b2c3d\""),
    msg=lines[1],
  )
  assert_true(lines[1].contains("\"status\":\"escapes_container\""))
  let recs = records(outcome)
  assert_eq(
    recs[0],
    WorkspaceSource({
      workspace: ws_sources.workspace,
      source: ws_sources.sources[0],
    }),
  )
  assert_eq(
    recs[1],
    WorkspaceSource({
      workspace: ws_sources.workspace,
      source: ws_sources.sources[1],
    }),
  )
}

///|
async test "workspace sources shows the kind of a bundle in the table" {
  let (proj, workspaces) = sample_git_project()
  let ws_sources = finance_sources()
  let sources : Map[String, @app.WorkspaceSources] = Map([
    (ws_sources.workspace.to_string(), ws_sources),
  ])
  let outcome = @command.execute(
    ["workspace", "sources"],
    launcher(projects=[proj], workspaces~, sources~).host(
      working_dir="/code/payments",
    ),
  )
  let out = stdout(outcome)
  assert_true(out[0].contains("OKF 0.3"), msg=out[0])
  assert_true(out[1].contains("Folder"), msg=out[1])
  assert_true(out[1].contains("escapes-container"), msg=out[1])
}
