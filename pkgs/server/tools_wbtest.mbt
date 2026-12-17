// White-box socket and server tests for front-door `/api/tools/*` endpoints
// and `RunningServer::post_tool_json` (SRV-1; closes P0-1, P1-2, P1-3, P2-4).

///|
/// Reads one raw HTTP/1.1 response (headers + exact Content-Length body) from a
/// live TCP socket without closing the socket so a second request can follow.
async fn read_one_http_response(
  tcp : @socket.Tcp,
  buf : Array[Byte],
) -> (Int32, String, String) {
  let mut header_end = find_subbytes(buf, b"\r\n\r\n")
  while header_end is None {
    match tcp.read_some() {
      Some(bytes) => {
        for b in bytes {
          buf.push(b)
        }
        header_end = find_subbytes(buf, b"\r\n\r\n")
      }
      None => abort("unexpected EOF before HTTP response headers")
    }
  }
  let end_idx = header_end.unwrap()
  let header_text = @utf8.decode_lossy(
    Bytes::from_array(buf[:end_idx].iter().collect()),
  )
  pop_front_bytes(buf, end_idx + 4)
  let lines : Array[String] = []
  for l in header_text.split("\r\n") {
    lines.push(l.to_owned())
  }
  let status_parts : Array[String] = []
  for p in lines[0].split(" ") {
    status_parts.push(p.to_owned())
  }
  let status = @string.parse_int(status_parts[1]) catch { _ => 0 }
  let mut content_len : Int32? = None
  for i = 1; i < lines.length(); i = i + 1 {
    let lower = lines[i].to_lower()
    if lower.has_prefix("content-length:") {
      let raw = lines[i][15:].trim().to_owned()
      content_len = Some(@string.parse_int(raw) catch { _ => 0 })
    }
  }
  let body = match content_len {
    Some(cl) => {
      while buf.length() < cl {
        match tcp.read_some() {
          Some(bytes) =>
            for b in bytes {
              buf.push(b)
            }
          None => break
        }
      }
      let slice = Bytes::from_array(buf[:cl].iter().collect())
      pop_front_bytes(buf, cl)
      @utf8.decode_lossy(slice)
    }
    None => {
      for ;; {
        match tcp.read_some() {
          Some(bytes) =>
            for b in bytes {
              buf.push(b)
            }
          None => break
        }
      }
      let all = Bytes::from_array(buf)
      buf.clear()
      @utf8.decode_lossy(all)
    }
  }
  (status, header_text, body)
}

///|
/// Recursively snapshots every relative file path and its exact byte contents
/// under `dir` (sorted deterministically) for read-only invariance checks.
async fn snapshot_tree(root : String) -> Array[(String, Bytes)] {
  let out : Array[(String, Bytes)] = []
  async fn walk(abs : String, rel : String) -> Unit {
    let entries = @fs.readdir(abs, sort=true) catch { _ => return }
    for name in entries {
      let child_abs = "\{abs}/\{name}"
      let child_rel = if rel.is_empty() { name } else { "\{rel}/\{name}" }
      let kind = @fs.kind(child_abs) catch { _ => continue }
      match kind {
        Directory => walk(child_abs, child_rel)
        Regular => {
          let data = @fs.read_file(child_abs).binary() catch { _ => b"" }
          out.push((child_rel, data))
        }
        _ => ()
      }
    }
  }
  walk(root, "")
  out
}

///|
async test "tools: 64 KiB body succeeds, >1 MiB Content-Length and chunked return 413, and unauth rejects before body" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    @fs.write_file("\{docs}/README.md", b"# Demo Workspace\n")
    let added : @app.AddedProject = @json.from_json(
      control_call(running, "add_project", { "path": Json::string(docs) }).json(),
    )
    let ws_id = match added.target {
      WorkspaceRoot(id) => id
      RepositoryOnly => fail("expected workspace root")
    }
    let ws_ref : @app.WorkspaceRef = {
      project: added.project.id,
      workspace: ws_id,
    }

    // (a) Valid 64 KiB JSON body succeeds via RunningServer::post_tool_json.
    let pad = String::make(66_000, 'a')
    let preview_args : Json = {
      "mode": {
        "Create": {
          "kind": "Product",
          "bundle_dir": "kb",
          "document_path": "/products/big/product.md",
          "bootstrap_bundle": true,
          "title": "Large Product",
          "description": Json::string(pad),
        },
      },
    }
    let call_req : @app.ToolCallRequest = {
      tool: "preview_product_draft",
      arguments: preview_args,
      allow_writes: false,
      workspace: Some(ws_ref),
    }
    guard running.post_tool_json("/api/tools/call", call_req.to_json())
      is JsonReply(status=200, body=reply_json) else {
      fail("expected 200 JsonReply for 64 KiB body")
    }
    let decoded_reply : @app.ToolCallReply = @json.from_json(reply_json)
    assert_true(decoded_reply is Ok(tool="preview_product_draft", ..))

    let addr = @socket.Addr::parse("127.0.0.1:\{running.port.to_int()}")

    // (b1) Unauthenticated request with 2 MiB Content-Length and NO body sent
    // must receive HTTP 403 immediately before waiting for body bytes.
    let unauth_sock = @socket.Tcp::connect(addr)
    defer unauth_sock.close()
    unauth_sock.write(
      @utf8.encode(
        "POST /api/tools/list HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nContent-Length: 2097152\r\n\r\n",
      ),
    )
    let unauth_buf : Array[Byte] = []
    let (unauth_status, _, _) = read_one_http_response(unauth_sock, unauth_buf)
    assert_eq(unauth_status, 403)

    // (b2) > 1 MiB Content-Length returns HTTP 413 PayloadTooLarge immediately.
    let cl_sock = @socket.Tcp::connect(addr)
    defer cl_sock.close()
    cl_sock.write(
      @utf8.encode(
        "POST /api/tools/call HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Secret: \{running.secret.to_text()}\r\nContent-Length: 1048577\r\n\r\n",
      ),
    )
    let cl_buf : Array[Byte] = []
    let (cl_status, _, cl_body) = read_one_http_response(cl_sock, cl_buf)
    assert_eq(cl_status, 413)
    let cl_reply : @app.ToolCallReply = @json.from_json(@json.parse(cl_body))
    assert_true(cl_reply is Err(error={ code: PayloadTooLarge, .. }, ..))

    // (b3) > 1 MiB chunked transfer encoding returns HTTP 413 PayloadTooLarge.
    let chunk_sock = @socket.Tcp::connect(addr)
    defer chunk_sock.close()
    chunk_sock.write(
      @utf8.encode(
        "POST /api/tools/call HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Secret: \{running.secret.to_text()}\r\nTransfer-Encoding: chunked\r\n\r\n100001\r\n",
      ),
    )
    let chunk_buf : Array[Byte] = []
    let (chunk_status, _, chunk_body) = read_one_http_response(
      chunk_sock, chunk_buf,
    )
    assert_eq(chunk_status, 413)
    let chunk_reply : @app.ToolCallReply = @json.from_json(
      @json.parse(chunk_body),
    )
    assert_true(chunk_reply is Err(error={ code: PayloadTooLarge, .. }, ..))
  })
}

///|
async test "tools: second request on one kept-alive TCP connection succeeds cleanly" {
  with_server(async fn(_place, running) {
    let addr = @socket.Addr::parse("127.0.0.1:\{running.port.to_int()}")
    let sock = @socket.Tcp::connect(addr)
    defer sock.close()
    let buf : Array[Byte] = []

    // Request 1: normal SignalR fallback HTTP endpoint (keep-alive).
    sock.write(
      @utf8.encode(
        "GET /control/status HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Secret: \{running.secret.to_text()}\r\n\r\n",
      ),
    )
    let (st1, _, body1) = read_one_http_response(sock, buf)
    assert_eq(st1, 200)
    assert_true(body1.contains("mission-control"))

    // Request 2 on the SAME TCP socket: POST /api/tools/call.
    let payload = "{\"tool\":\"app_info\",\"arguments\":{}}"
    sock.write(
      @utf8.encode(
        "POST /api/tools/call HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Secret: \{running.secret.to_text()}\r\nContent-Type: application/json\r\nContent-Length: \{payload.length()}\r\n\r\n\{payload}",
      ),
    )
    let (st2, hdr2, body2) = read_one_http_response(sock, buf)
    assert_eq(st2, 200)
    assert_true(hdr2.to_lower().contains("connection: close"))
    let reply2 : @app.ToolCallReply = @json.from_json(@json.parse(body2))
    assert_true(reply2 is Ok(tool="app_info", ..))
  })
}

///|
async test "tools: HTTP status and ToolErrorCode mapping plus older-server plain 404 detection" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    let added : @app.AddedProject = @json.from_json(
      control_call(running, "add_project", { "path": Json::string(docs) }).json(),
    )
    let ws_id = match added.target {
      WorkspaceRoot(id) => id
      RepositoryOnly => fail("expected workspace root")
    }
    let ws_ref : @app.WorkspaceRef = {
      project: added.project.id,
      workspace: ws_id,
    }
    let other_ws : @app.WorkspaceRef = {
      project: @app.ProjectId("urn:mc:proj:other-12345678"),
      workspace: @app.WorkspaceId("urn:mc:ws:other-main-12345678"),
    }

    // Table-driven status + ToolErrorCode assertions.
    let cases : Array[(String, Json, Int32, @app.ToolErrorCode)] = [
      (
        "UnknownTool",
        { "tool": "no_such_tool", "arguments": {} },
        404,
        UnknownTool,
      ),
      (
        "ToolNotExposed stop_app",
        { "tool": "stop_app", "arguments": {}, "allow_writes": true },
        422,
        ToolNotExposed,
      ),
      (
        "ToolNotExposed save_config_file",
        { "tool": "save_config_file", "arguments": {}, "allow_writes": true },
        422,
        ToolNotExposed,
      ),
      (
        "ToolNotExposed apply_agent_proposal",
        {
          "tool": "apply_agent_proposal",
          "arguments": {},
          "allow_writes": true,
        },
        422,
        ToolNotExposed,
      ),
      (
        "PolicyDenied add_dictionary_concept default allow_writes",
        {
          "tool": "add_dictionary_concept",
          "workspace": ws_ref.to_json(),
          "arguments": {
            "pref_label": "Tool",
            "definition": "A tool.",
            "alt_labels": [],
          },
        },
        422,
        PolicyDenied,
      ),
      (
        "WorkspaceRequired read_document_text",
        { "tool": "read_document_text", "arguments": { "path": "README.md" } },
        400,
        WorkspaceRequired,
      ),
      (
        "WorkspaceMismatch read_document_text",
        {
          "tool": "read_document_text",
          "workspace": ws_ref.to_json(),
          "arguments": { "workspace": other_ws.to_json(), "path": "README.md" },
        },
        422,
        WorkspaceMismatch,
      ),
      (
        "ValidationError missing path",
        {
          "tool": "read_document_text",
          "workspace": ws_ref.to_json(),
          "arguments": {},
        },
        400,
        ValidationError,
      ),
      (
        "Refusal missing document",
        {
          "tool": "read_document_text",
          "workspace": ws_ref.to_json(),
          "arguments": { "path": "does-not-exist.md" },
        },
        422,
        Refusal,
      ),
    ]
    for item in cases {
      let (label, req_json, expected_status, expected_code) = item
      guard running.post_tool_json("/api/tools/call", req_json)
        is JsonReply(status~, body~) else {
        fail("expected JsonReply for \{label}")
      }
      assert_eq(status, expected_status, msg=label)
      let parsed : @app.ToolCallReply = @json.from_json(body)
      guard parsed is Err(error~, ..) else {
        fail("expected Err reply for \{label}")
      }
      assert_eq(error.code, expected_code, msg=label)
    }

    // Nesting depth > 32 returns 413 PayloadTooLarge.
    let mut nested : Json = Json::string("leaf")
    for _ in 0..<36 {
      nested = Json::array([nested])
    }
    guard running.post_tool_json("/api/tools/call", {
        "tool": "app_info",
        "arguments": nested,
      })
      is JsonReply(status=413, body=depth_body) else {
      fail("expected 413 for deep JSON")
    }
    let depth_reply : @app.ToolCallReply = @json.from_json(depth_body)
    assert_true(depth_reply is Err(error={ code: PayloadTooLarge, .. }, ..))

    // Older server plain 404 detection via RunningServer::post_tool_json.
    let mock_server = @socket.TcpServer(
      @socket.Addr::parse("127.0.0.1:0"),
      reuse_addr=true,
    )
    defer mock_server.close()
    let mock_port = @core.Port::Port(mock_server.addr.port())
    @async.with_task_group(group => {
      group.spawn_bg(no_wait=true, () => {
        let (conn, _) = mock_server.accept()
        defer conn.close()
        let _ = conn.read_some()
        conn.write(
          @utf8.encode(
            "HTTP/1.1 404 Not Found\r\nContent-Length: 9\r\nConnection: close\r\n\r\nNot Found",
          ),
        )
      })
      let older : RunningServer = {
        folder: running.folder,
        version: @contracts.Version::Version("0.14.0"),
        port: mock_port,
        secret: running.secret,
      }
      let res = older.post_tool_json("/api/tools/list", {})
      assert_eq(res, OlderServerUnsupported)
      group.return_immediately(())
    })
  })
}

///|
async test "tools: every ReadOnly exposed tool leaves workspace files unchanged" {
  with_server(async fn(place, running) {
    let docs = place.make("docs")
    @fs.write_file("\{docs}/README.md", b"# Demo Workspace\n\nHello world.\n")
    let added : @app.AddedProject = @json.from_json(
      control_call(running, "add_project", { "path": Json::string(docs) }).json(),
    )
    let ws_id = match added.target {
      WorkspaceRoot(id) => id
      RepositoryOnly => fail("expected workspace root")
    }
    let ws_ref : @app.WorkspaceRef = {
      project: added.project.id,
      workspace: ws_id,
    }

    // Fetch all ReadOnly exposed tools from /api/tools/list.
    guard running.post_tool_json("/api/tools/list", { "allow_writes": false })
      is JsonReply(status=200, body=list_json) else {
      fail("expected 200 list reply")
    }
    let list_reply : @app.ToolListReply = @json.from_json(list_json)
    assert_eq(list_reply.tools.length(), 44)

    let ws_before = snapshot_tree(docs)
    let inst_before_non_bookkeeping = snapshot_tree(running.folder.path())
    let bookkeeping_tools : ReadOnlyArray[String] = [
      "list_workspaces", "list_agent_sessions", "read_agent_session",
    ]
    for summary in list_reply.tools {
      let args : Json = match summary.id {
        "app_info" | "list_projects" | "list_profiles" => {}
        "list_workspaces"
        | "list_runs"
        | "attest_list"
        | "release_status"
        | "release_channels"
        | "flag_list" =>
          { "project": Json::string(added.project.id.to_string()) }
        "attest_show" | "attest_verify" =>
          {
            "project": Json::string(added.project.id.to_string()),
            "id": "att-nonexistent",
          }
        "flag_show" =>
          {
            "project": Json::string(added.project.id.to_string()),
            "key": "nonexistent.flag",
          }
        "flag_evaluate" =>
          {
            "project": Json::string(added.project.id.to_string()),
            "key": "nonexistent.flag",
            "platform": "DarwinArm64",
          }
        "show_live_run" | "list_run_audit" =>
          {
            "project": Json::string(added.project.id.to_string()),
            "run_id": "lr-nonexistent",
          }
        "list_products"
        | "list_workspace_sources"
        | "list_workspace_intent"
        | "intent_sync_status"
        | "list_workspace_dictionary"
        | "list_workspace_knowledge"
        | "evaluate_workspace_sdlc"
        | "list_workflows"
        | "validate_workflows"
        | "inspect_effective_workflow"
        | "list_workspace_comments"
        | "list_workspace_problems"
        | "list_workspace_work"
        | "list_workspace_reviews"
        | "read_workspace_decision"
        | "state_store_status" => {}
        "plan_intent_reconcile" => { "product_intent": "nonexistent" }
        "show_workflow" => { "name": "standard-flow" }
        "preview_product_draft" =>
          {
            "mode": {
              "Create": {
                "kind": "Product",
                "bundle_dir": "kb",
                "document_path": "/products/ro/product.md",
                "bootstrap_bundle": true,
                "title": "ReadOnly Check",
              },
            },
          }
        "read_document_text" | "read_resource_view" => { "path": "README.md" }
        "read_review_files" => { "document": "README.md", "revision": "rev-1" }
        "read_scorecard" => { "target": "Workspace" }
        "read_rule_plan" => { "scope": "PolicyRoot" }
        "read_rule_definition" =>
          { "target": { "Gate": { "name": "Scorecard Floor" } } }
        "list_agent_providers" | "list_agent_actions" | "list_agent_sessions" =>
          {}
        "read_agent_session" => { "session_id": "nonexistent-session" }
        other => fail("unhandled ReadOnly tool in test: \{other}")
      }
      let req : @app.ToolCallRequest = {
        tool: summary.id,
        arguments: args,
        allow_writes: false,
        workspace: if summary.scope == WorkspaceScoped {
          Some(ws_ref)
        } else {
          None
        },
      }
      guard running.post_tool_json("/api/tools/call", req.to_json())
        is JsonReply(status~, body~) else {
        fail("expected JsonReply for \{summary.id}")
      }
      if summary.id == "read_agent_session" ||
        summary.id == "show_live_run" ||
        summary.id == "list_run_audit" ||
        summary.id == "read_review_files" ||
        summary.id == "attest_show" ||
        summary.id == "attest_verify" ||
        summary.id == "flag_show" {
        // Nonexistent session/run/review/attestation/flag returns structured Refusal (422), still read-only.
        assert_eq(status, 422)
      } else {
        assert_eq(
          status,
          200,
          msg="tool=\{summary.id} body=\{body.stringify()}",
        )
        let decoded : @app.ToolCallReply = @json.from_json(body)
        assert_true(decoded is Ok(..), msg="tool=\{summary.id}")
      }
      if !bookkeeping_tools.contains(summary.id) {
        let inst_now = snapshot_tree(running.folder.path())
        assert_eq(
          inst_now,
          inst_before_non_bookkeeping,
          msg="unexpected instance write during \{summary.id}",
        )
      }
    }
    let ws_after = snapshot_tree(docs)
    assert_eq(ws_after, ws_before)
  })
}

///|
async test "turn tokens: IsolatedWorktree capped at ReadOnly, WorkspaceMismatch refused, 33rd call PolicyDenied, admin endpoints 403, revoked 403" {
  with_server(async fn(place, running) {
    let ws_a = place.make("ws-a")
    let ws_b = place.make("ws-b")
    @fs.write_file("\{ws_a}/README.md", b"# Workspace A\n")
    @fs.write_file("\{ws_b}/README.md", b"# Workspace B\n")
    let added_a : @app.AddedProject = @json.from_json(
      control_call(running, "add_project", { "path": Json::string(ws_a) }).json(),
    )
    let added_b : @app.AddedProject = @json.from_json(
      control_call(running, "add_project", { "path": Json::string(ws_b) }).json(),
    )
    let ws_ref_a : @app.WorkspaceRef = {
      project: added_a.project.id,
      workspace: match added_a.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root A")
      },
    }
    let ws_ref_b : @app.WorkspaceRef = {
      project: added_b.project.id,
      workspace: match added_b.target {
        WorkspaceRoot(id) => id
        RepositoryOnly => fail("expected workspace root B")
      },
    }
    let session_id = @agents_core.SessionId("sess-sec-1")
    let turn_id = @agents_core.TurnId("turn-1")

    // 1. IsolatedWorktree token is capped at ReadOnly and cannot mutate base workspace.
    let iso_token = place.machine.tool_tokens.issue(
      session_id~,
      turn_id~,
      workspace=ws_ref_a,
      mutation_policy=IsolatedWorktree,
    )
    let server_url = @app.LoopbackServerUrl(running.address())
    let before_a = snapshot_tree(ws_a)
    guard post_hosted_tool_json(
        server_url,
        iso_token.to_text(),
        "/api/tools/list",
        @app.ToolListRequest::{
          namespace_filter: None,
          tag: None,
          allow_writes: true,
        }.to_json(),
      )
      is JsonReply(status=200, body=iso_list_body) else {
      fail("expected 200 list for IsolatedWorktree token")
    }
    let iso_list : @app.ToolListReply = @json.from_json(iso_list_body)
    assert_true(iso_list.tools.length() > 0)
    for t in iso_list.tools {
      assert_eq(t.exposure, @app.ToolExposure::HostedAndExternal)
      assert_eq(t.effect, @app.ToolEffect::ReadOnly)
    }
    // Mutation tool refused with PolicyDenied (422) even when allow_writes=true.
    guard post_hosted_tool_json(
        server_url,
        iso_token.to_text(),
        "/api/tools/call",
        @app.ToolCallRequest::{
          tool: "add_dictionary_concept",
          arguments: {
            "pref_label": Json::string("Blocked"),
            "definition": Json::string("Must not write"),
            "alt_labels": Json::array([]),
          },
          allow_writes: true,
          workspace: None,
        }.to_json(),
      )
      is JsonReply(status=422, body=iso_mut_body) else {
      fail("expected 422 PolicyDenied for IsolatedWorktree mutation")
    }
    let iso_mut_reply : @app.ToolCallReply = @json.from_json(iso_mut_body)
    assert_true(
      iso_mut_reply is Err(error={ code: PolicyDenied, .. }, ..),
      msg=iso_mut_body.stringify(),
    )
    assert_eq(snapshot_tree(ws_a), before_a)

    // 2. Cross-workspace call fails with WorkspaceMismatch (422).
    guard post_hosted_tool_json(
        server_url,
        iso_token.to_text(),
        "/api/tools/call",
        @app.ToolCallRequest::{
          tool: "read_document_text",
          arguments: { "path": Json::string("README.md") },
          allow_writes: false,
          workspace: Some(ws_ref_b),
        }.to_json(),
      )
      is JsonReply(status=422, body=mismatch_body) else {
      fail("expected 422 WorkspaceMismatch")
    }
    let mismatch_reply : @app.ToolCallReply = @json.from_json(mismatch_body)
    assert_true(
      mismatch_reply is Err(error={ code: WorkspaceMismatch, .. }, ..),
      msg=mismatch_body.stringify(),
    )

    // 3. ExternalOnly tool is refused with ToolNotExposed (422) for hosted token.
    guard post_hosted_tool_json(
        server_url,
        iso_token.to_text(),
        "/api/tools/call",
        @app.ToolCallRequest::{
          tool: "list_agent_providers",
          arguments: {},
          allow_writes: false,
          workspace: None,
        }.to_json(),
      )
      is JsonReply(status=422, body=ext_body) else {
      fail("expected 422 ToolNotExposed")
    }
    let ext_reply : @app.ToolCallReply = @json.from_json(ext_body)
    assert_true(
      ext_reply is Err(error={ code: ToolNotExposed, .. }, ..),
      msg=ext_body.stringify(),
    )

    // 4. Token is rejected with HTTP 403 on /control/* and /api/agents/*.
    let raw_tok = iso_token.to_text()
    let addr = @socket.Addr::parse("127.0.0.1:\{running.port.to_int()}")
    let send_raw_status = async fn(req_text : String) -> Int32 {
      let sock = @socket.Tcp::connect(addr)
      defer sock.close()
      sock.write(@utf8.encode(req_text))
      let buf : Array[Byte] = []
      let (st, _, _) = read_one_http_response(sock, buf)
      st
    }
    let ctrl_st = send_raw_status(
      "POST /control/call?command=app_info&request=%7B%7D HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Tool-Token: \{raw_tok}\r\nConnection: close\r\n\r\n",
    )
    assert_eq(ctrl_st, 403)
    let stream_st = send_raw_status(
      "GET /api/agents/sessions/sess-sec-1/stream?after=0 HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Tool-Token: \{raw_tok}\r\nConnection: close\r\n\r\n",
    )
    assert_eq(stream_st, 403)
    place.machine.tool_tokens.revoke(iso_token)

    // 5. Revoked token is rejected with HTTP 403 on /api/tools/call.
    let revoked_st = send_raw_status(
      "POST /api/tools/call HTTP/1.1\r\nHost: 127.0.0.1:\{running.port.to_int()}\r\nX-Mission-Control-Tool-Token: \{raw_tok}\r\nContent-Type: application/json\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}",
    )
    assert_eq(revoked_st, 403)

    // 6. Fresh token succeeds for 32 calls (with workspace injected) and fails on 33rd with PolicyDenied.
    let ro_token = place.machine.tool_tokens.issue(
      session_id~,
      turn_id=@agents_core.TurnId("turn-2"),
      workspace=ws_ref_a,
      mutation_policy=ReadOnly,
    )
    for i = 0; i < 32; i = i + 1 {
      guard post_hosted_tool_json(
          server_url,
          ro_token.to_text(),
          "/api/tools/call",
          @app.ToolCallRequest::{
            tool: "read_document_text",
            arguments: { "path": Json::string("README.md") },
            allow_writes: false,
            workspace: None,
          }.to_json(),
        )
        is JsonReply(status=200, body=ok_body) else {
        fail("expected 200 on call #\{i + 1}")
      }
      assert_true(ok_body.stringify().contains("Workspace A"))
    }
    guard post_hosted_tool_json(
        server_url,
        ro_token.to_text(),
        "/api/tools/call",
        @app.ToolCallRequest::{
          tool: "read_document_text",
          arguments: { "path": Json::string("README.md") },
          allow_writes: false,
          workspace: None,
        }.to_json(),
      )
      is JsonReply(status=422, body=limit_body) else {
      fail("expected 422 PolicyDenied on 33rd call")
    }
    let limit_reply : @app.ToolCallReply = @json.from_json(limit_body)
    assert_true(
      limit_reply is Err(error={ code: PolicyDenied, .. }, ..),
      msg=limit_body.stringify(),
    )
    place.machine.tool_tokens.revoke(ro_token)

    // 7. Non-loopback URL is rejected by @app.LoopbackServerUrl smart constructor.
    let parse_loopback = fn(raw : String) -> @app.LoopbackServerUrl? {
      Some(@app.LoopbackServerUrl(raw)) catch {
        _ => None
      }
    }
    assert_true(parse_loopback("http://example.com:8080") is None)
    assert_true(parse_loopback("https://127.0.0.1:8080") is None)
    assert_true(parse_loopback("http://127.0.0.1:8080") is Some(_))
    assert_true(parse_loopback("http://[::1]:8080") is Some(_))
  })
}
