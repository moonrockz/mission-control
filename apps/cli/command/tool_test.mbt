///|
fn tool_test_host(
  fake : FakeLauncher,
  working_dir~ : String = "/code/demo",
  stdin_text~ : String = "",
) -> @command.Host {
  { ..fake.host(working_dir~), read_stdin: fn() { stdin_text }, }
}

///|
fn stdout_lines(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stdout(text) {
      out.push(text)
    }
  }
  out
}

///|
fn stderr_lines(outcome : @command.Outcome) -> Array[String] {
  let out : Array[String] = []
  for line in outcome.lines {
    if line is Stderr(text) {
      out.push(text)
    }
  }
  out
}

///|
async test "tool list emits versioned tool.summary JSONL records and filters by namespace/tag/allow-writes" {
  let fake = launcher()
  let host = tool_test_host(fake)
  let ro = @command.execute(["tool", "list", "--format", "jsonl"], host)
  assert_eq(ro.exit, @command.ExitCode::success())
  let ro_lines = stdout_lines(ro)
  assert_eq(ro_lines.length(), 30)
  for raw in ro_lines {
    let parsed = @output.Line::parse(raw)
    assert_eq(parsed.version().to_string(), "0.1.0")
    guard parsed.record() is ToolSummary(s) else {
      fail("expected tool.summary record")
    }
    assert_eq(s.effect, ReadOnly)
    assert_true(s.exposure != InternalRpcOnly)
  }
  let prod_write = @command.execute(
    [
      "tool", "list", "--allow-writes", "--namespace", "products", "--tag", "write",
      "--format", "jsonl",
    ],
    host,
  )
  assert_eq(prod_write.exit, @command.ExitCode::success())
  assert_eq(stdout_lines(prod_write).length(), 4)
}

///|
async test "tool describe emits JSON Schema JSONL record and plain TypeScript declaration" {
  let fake = launcher()
  let host = tool_test_host(fake)
  let json_desc = @command.execute(
    [
      "tool", "describe", "read_scorecard", "--schema", "json", "--format", "jsonl",
    ],
    host,
  )
  assert_eq(json_desc.exit, @command.ExitCode::success())
  let lines = stdout_lines(json_desc)
  assert_eq(lines.length(), 1)
  let parsed = @output.Line::parse(lines[0])
  assert_eq(parsed.version().to_string(), "0.1.0")
  guard parsed.record() is ToolDescription(d) else {
    fail("expected tool.description record")
  }
  assert_eq(d.id, "read_scorecard")
  assert_eq(d.format, JsonSchema)
  assert_true(d.json_schema is Some(_))

  let ts_desc = @command.execute(
    ["tool", "describe", "read_scorecard", "--schema", "ts"],
    host,
  )
  assert_eq(ts_desc.exit, @command.ExitCode::success())
  let ts_out = stdout_lines(ts_desc).join("\n")
  assert_true(ts_out.contains("export function readScorecard("))
}

///|
async test "tool call reads stdin, resolves cwd workspace, emits tool.result, and gates writes/internal tools" {
  let proj = project("demo-12345678", "/code/demo")
  let ws_id = wid("demo-main-12345678")
  let ws : @app.Workspace = {
    id: ws_id,
    name: @app.WorkspaceName("main") catch {
      _ => panic()
    },
    backend: @app.BackendId::folder(),
    folder: Present,
    position: Unversioned,
    path: "/code/demo",
    opened: None,
  }
  let ws_set = @app.WorkspaceSet([ws], default_id=ws_id) catch { _ => panic() }
  let workspaces : Map[String, @app.ProjectWorkspaces] = Map([
    (proj.id.to_string(), Populated(ws_set)),
  ])
  let fake = launcher(projects=[proj], workspaces~)
  let host = tool_test_host(
    fake,
    working_dir="/code/demo",
    stdin_text="{\"path\":\"README.md\"}",
  )

  let ok = @command.execute(
    ["tool", "call", "read_document_text", "--stdin", "--format", "jsonl"],
    host,
  )
  assert_eq(ok.exit, @command.ExitCode::success())
  let ok_lines = stdout_lines(ok)
  assert_eq(ok_lines.length(), 1)
  let parsed = @output.Line::parse(ok_lines[0])
  assert_eq(parsed.version().to_string(), "0.1.0")
  assert_true(parsed.record() is ToolResult({ tool: "read_document_text", .. }))

  // Mutation without --allow-writes -> PolicyDenied error record on stdout, exit 1.
  let denied_host = tool_test_host(
    fake,
    working_dir="/code/demo",
    stdin_text="{\"pref_label\":\"Tool\",\"definition\":\"A tool.\",\"alt_labels\":[]}",
  )
  let denied = @command.execute(
    ["tool", "call", "add_dictionary_concept", "--stdin", "--format", "jsonl"],
    denied_host,
  )
  assert_eq(denied.exit, @command.ExitCode::failure())
  let denied_lines = stdout_lines(denied)
  assert_eq(denied_lines.length(), 1)
  guard @output.Line::parse(denied_lines[0]).record() is Error(err_rec) else {
    fail("expected error record")
  }
  assert_true(err_rec.message.contains("PolicyDenied"))

  // InternalRpcOnly tool refused with ToolNotExposed, exit 1.
  let internal = @command.execute(
    ["tool", "call", "stop_app", "--format", "jsonl"],
    host,
  )
  assert_eq(internal.exit, @command.ExitCode::failure())
  guard @output.Line::parse(stdout_lines(internal)[0]).record() is Error(e2) else {
    fail("expected error record")
  }
  assert_true(e2.message.contains("ToolNotExposed"))
}

///|
async test "tool commands report older running server version and restart guidance on plain 404" {
  let older_fake = launcher(server=info(version="0.14.0"))
  let host = tool_test_host(older_fake)
  let out = @command.execute(["tool", "list"], host)
  assert_eq(out.exit, @command.ExitCode::failure())
  let err_text = stderr_lines(out).join("\n")
  assert_true(err_text.contains("0.14.0"))
  assert_true(err_text.contains(@contracts.version().to_string()))
  assert_true(err_text.contains("mission-control stop"))
}

///|
async test "tool call --workspace prefers exact nested worktree and deepest ancestor over parent" {
  let proj = project("demo-12345678", "/code/demo")
  let main_id = wid("demo-main-12345678")
  let wt_id = wid("demo-feat-87654321")
  let main_ws : @app.Workspace = {
    id: main_id,
    name: @app.WorkspaceName("main") catch {
      _ => panic()
    },
    backend: @app.BackendId::folder(),
    folder: Present,
    position: Unversioned,
    path: "/code/demo",
    opened: None,
  }
  let wt_ws : @app.Workspace = {
    id: wt_id,
    name: @app.WorkspaceName("feature") catch {
      _ => panic()
    },
    backend: @app.BackendId::folder(),
    folder: Present,
    position: Unversioned,
    path: "/code/demo/.worktrees/feature",
    opened: None,
  }
  // Parent workspace intentionally listed BEFORE nested worktree.
  let ws_set = @app.WorkspaceSet([main_ws, wt_ws], default_id=main_id) catch {
    _ => panic()
  }
  let workspaces : Map[String, @app.ProjectWorkspaces] = Map([
    (proj.id.to_string(), Populated(ws_set)),
  ])
  let fake = launcher(projects=[proj], workspaces~)
  let host = tool_test_host(
    fake,
    working_dir="/code/demo",
    stdin_text="{\"path\":\"README.md\"}",
  )

  let exact = @command.execute(
    [
      "tool", "call", "read_document_text", "--workspace", "/code/demo/.worktrees/feature",
      "--stdin", "--format", "jsonl",
    ],
    host,
  )
  assert_eq(exact.exit, @command.ExitCode::success())
  let exact_call = fake.calls
    .iter()
    .filter(c => c.has_prefix("post_tool_json /api/tools/call "))
    .last()
  guard exact_call is Some(call_text) else {
    fail("expected recorded /api/tools/call request")
  }
  assert_true(call_text.contains(wt_id.to_string()))
  assert_false(call_text.contains(main_id.to_string()))

  let nested_sub = @command.execute(
    [
      "tool", "call", "read_document_text", "--workspace", "/code/demo/.worktrees/feature/src/app",
      "--stdin", "--format", "jsonl",
    ],
    host,
  )
  assert_eq(nested_sub.exit, @command.ExitCode::success())
  let nested_call = fake.calls
    .iter()
    .filter(c => c.has_prefix("post_tool_json /api/tools/call "))
    .last()
  guard nested_call is Some(nested_text) else {
    fail("expected recorded /api/tools/call request for nested subdir")
  }
  assert_true(nested_text.contains(wt_id.to_string()))
  assert_false(nested_text.contains(main_id.to_string()))
}
