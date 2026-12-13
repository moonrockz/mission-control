///|
fn make_claude_request(
  prompt : String,
  policy : @core.MutationPolicy,
  handle~ : @core.ExternalSessionHandle? = None,
  model~ : String? = None,
  system_context~ : String = "",
  schema~ : @json.Json? = None,
) -> @core.TurnRequest raise {
  let ctx = @core.ContextPacket(
    action_id=@core.ActionId::general(),
    target=@core.Workspace(workspace_id="ws-1"),
    prompt=@core.PromptText(prompt),
    system_context~,
    output_schema=schema,
  )
  let model_opt = match model {
    Some(m) => Some(@core.ModelName(m))
    None => None
  }
  @core.TurnRequest(
    turn_id=@core.TurnId("turn-1"),
    context=ctx,
    mutation_policy=policy,
    working_dir=@core.WorkingDir("/repo"),
    model=model_opt,
    external_handle=handle,
  )
}

///|
test "Claude build_args enforces ReadOnly isolation, tools allow-list, and -- prompt separator" {
  let req = make_claude_request("-review docs with spaces", ReadOnly)
  let args = @claude.build_args(req)
  let arr = args.iter().collect()
  let len = arr.length()
  guard len >= 2 else { fail("expected at least 2 args") }
  @expect.expect_all(s => {
    s.expect(arr.contains("--restricted")).to_be_true()
    s.expect(arr.contains("--strict-mcp-config")).to_be_true()
    s.expect(arr.contains("--disable-slash-commands")).to_be_true()
    s.expect(arr.contains("--include-partial-messages")).to_be_true()
    s.expect(arr.contains("--tools")).to_be_true()
    s.expect(arr.contains("Read,Glob,Grep")).to_be_true()
    s.expect(arr.contains("--permission-mode")).to_be_false()
    s.expect(arr[len - 2]).to_equal("--")
    s.expect(arr[len - 1]).to_equal("-review docs with spaces")
  })
}

///|
test "Claude build_args supports WorkspaceWrite, resume, model, schema, and rejects IsolatedWorktree" {
  let handle = @core.ExternalSessionHandle("sess-123")
  let schema : @json.Json = { "type": "object" }
  let req = make_claude_request(
    "edit file",
    WorkspaceWrite,
    handle=Some(handle),
    model=Some("sonnet"),
    schema=Some(schema),
  )
  let args = @claude.build_args(req).iter().collect()
  let mut resume_idx = -1
  let mut sep_idx = -1
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == "--resume" {
      resume_idx = i
    }
    if args[i] == "--" {
      sep_idx = i
    }
  }
  guard resume_idx >= 0 &&
    resume_idx + 1 < sep_idx &&
    sep_idx + 1 < args.length() else {
    fail("expected --resume <handle> before -- <prompt>")
  }
  let wt_req = make_claude_request("isolate me", IsolatedWorktree)
  let rejected = try {
    let _ = @claude.build_args(wt_req)
    false
  } catch {
    @claude.UnsupportedMutationPolicy(IsolatedWorktree) => true
    @claude.UnsupportedMutationPolicy(_) => false
  }
  @expect.expect_all(s => {
    s
    .expect(args.contains("Read,Edit,Write,MultiEdit,NotebookEdit,Glob,Grep"))
    .to_be_true()
    s.expect(args.contains("--permission-mode")).to_be_true()
    s.expect(args.contains("acceptEdits")).to_be_true()
    s.expect(args.contains("--model")).to_be_true()
    s.expect(args.contains("sonnet")).to_be_true()
    s.expect(args.contains("--json-schema")).to_be_true()
    s.expect(args[resume_idx + 1]).to_equal("sess-123")
    s.expect(args[sep_idx + 1]).to_equal("edit file")
    s.expect(rejected).to_be_true()
  })
}

///|
test "Claude classifier reconciles stream_event deltas without duplication, preserves tool input and tool_result names, and handles multi-message turns" {
  let clf = @claude.ClaudeStreamClassifier()
  let lines : Array[String] = [
    "{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"claude-sess-9\",\"cwd\":\"/repo\"}",
    "{\"type\":\"future_heartbeat\",\"extra\":123}", "{\"type\":\"stream_event\",\"session_id\":\"claude-sess-9\",\"event\":{\"type\":\"message_start\",\"message\":{\"id\":\"msg_1\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"thinking\",\"thinking\":\"\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"thinking_delta\",\"thinking\":\"checking docs\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"Hello \"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"text_delta\",\"text\":\"world\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_start\",\"index\":2,\"content_block\":{\"type\":\"tool_use\",\"id\":\"tu_1\",\"name\":\"Read\"}}}",
    "{\"type\":\"stream_event\",\"event\":{\"type\":\"message_stop\"}}", "{\"type\":\"assistant\",\"session_id\":\"claude-sess-9\",\"message\":{\"id\":\"msg_1\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"checking docs\"},{\"type\":\"text\",\"text\":\"Hello world\"},{\"type\":\"tool_use\",\"id\":\"tu_1\",\"name\":\"Read\",\"input\":{\"file_path\":\"README.md\"}}]}}",
    "{\"type\":\"user\",\"message\":{\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"tu_1\",\"content\":\"ok\"}]}}",
    // Subsequent assistant message WITHOUT id and without stream_event deltas must NOT be suppressed
     "{\"type\":\"assistant\",\"session_id\":\"claude-sess-9\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\" Done!\"}]}}",
    "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"session_id\":\"claude-sess-9\",\"result\":\"Hello world Done!\",\"structured_output\":{\"verdict\":\"ok\",\"count\":2},\"total_cost_usd\":0.0125,\"usage\":{\"input_tokens\":100,\"cache_read_input_tokens\":40,\"output_tokens\":25}}",
  ]
  let emitted_text = StringBuilder()
  let mut handle_count = 0
  let mut reasoning_count = 0
  let tool_events : Array[(String, @core.ToolActivityStatus, String)] = []
  let mut notice_count = 0
  for line in lines {
    for item in clf.feed_line(line) {
      match item {
        TextDelta(t) => emitted_text.write_string(t)
        ReasoningDelta(_) => reasoning_count += 1
        ExternalHandleObserved(_) => handle_count += 1
        ToolActivity(name~, status~, detail~) =>
          tool_events.push((name, status, detail))
        DiagnosticNotice(_) => notice_count += 1
        WorktreeObserved(_) | McpServerStatusObserved(..) => ()
      }
    }
  }
  let outcome = clf.finish(exit_code=0)
  let expected_cost = @numerics.Decimal::Decimal("0.0125")
  let expected_handle = @core.ExternalSessionHandle("claude-sess-9")
  let expected_cwd = @core.WorkingDir("/repo")
  guard outcome.usage() is Some(u) else { fail("expected usage") }
  guard tool_events.length() == 3 else {
    fail("expected 3 tool events (Started, Invoked, Completed)")
  }
  @expect.expect_all(s => {
    s.expect(emitted_text.to_string()).to_equal("Hello world Done!")
    s.expect(handle_count).to_equal(1)
    s.expect(reasoning_count).to_equal(1)
    s.expect(tool_events[0]).to_equal(("Read", @core.Started, ""))
    s
    .expect(tool_events[1])
    .to_equal(("Read", @core.Invoked, "{\"file_path\":\"README.md\"}"))
    s.expect(tool_events[2]).to_equal(("Read", @core.Completed, "ok"))
    s.expect(notice_count).to_equal(1)
    s.expect(outcome.status()).to_equal(@core.Completed)
    s.expect(outcome.answer()).to_equal("Hello world Done!")
    s.expect(outcome.external_handle()).to_equal(Some(expected_handle))
    s.expect(outcome.effective_working_dir()).to_equal(Some(expected_cwd))
    s.expect(outcome.structured_output() is Some(_)).to_be_true()
    s.expect(u.scope()).to_equal(@core.TurnDelta)
    s.expect(u.input_tokens()).to_equal(140L)
    s.expect(u.cached_input_tokens()).to_equal(40L)
    s.expect(u.output_tokens()).to_equal(25L)
    s.expect(u.cost_usd()).to_equal(Some(expected_cost))
  })
}

///|
test "Claude classifier extracts error details from real error_during_execution result line" {
  let clf = @claude.ClaudeStreamClassifier()
  let _ = clf.feed_line(
    "{\"type\":\"result\",\"subtype\":\"error_during_execution\",\"is_error\":true,\"session_id\":\"00000000-0000-0000-0000-000000000000\",\"total_cost_usd\":0,\"usage\":{\"input_tokens\":0,\"cache_creation_input_tokens\":0,\"cache_read_input_tokens\":0,\"output_tokens\":0},\"errors\":[\"No conversation found with session ID: 00000000-0000-0000-0000-000000000000\"]}",
  )
  let outcome = clf.finish(exit_code=1)
  @expect.expect(outcome.status()).to_equal(
    @core.Failed(
      "No conversation found with session ID: 00000000-0000-0000-0000-000000000000",
    ),
  )
}

///|
test "Claude build_args emits --mcp-config, exact --allowedTools, and stdin_prompt mode while preserving isolation" {
  let req_mcp = @core.TurnRequest(
    turn_id=@core.TurnId("turn-mcp"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("check scorecard"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir("/repo"),
    mcp_config_path=Some(@core.WorkingDir("/private/mc-mcp.json")),
    allowed_mcp_tools=[
      "mcp__mission-control__read_scorecard", "mcp__mission-control__read_document_text",
    ],
  )
  let args = @claude.build_args(req_mcp).iter().collect()
  assert_true(args.contains("--restricted"))
  assert_true(args.contains("--strict-mcp-config"))
  assert_true(args.contains("--disable-slash-commands"))
  assert_true(args.contains("--mcp-config"))
  assert_true(args.contains("/private/mc-mcp.json"))
  assert_true(args.contains("--allowedTools"))
  assert_true(
    args.contains(
      "mcp__mission-control__read_scorecard,mcp__mission-control__read_document_text",
    ),
  )
  assert_eq(args[args.length() - 2], "--")
  assert_eq(args[args.length() - 1], "check scorecard")

  // Stdin prompt omits positional `-- <prompt>` so large bridge rounds never hit argv limits.
  let req_stdin = @core.TurnRequest(
    turn_id=@core.TurnId("turn-stdin"),
    context=@core.ContextPacket(
      action_id=@core.ActionId::general(),
      target=@core.Workspace(workspace_id="ws-1"),
      prompt=@core.PromptText("bridge round prompt"),
    ),
    mutation_policy=ReadOnly,
    working_dir=@core.WorkingDir("/repo"),
    stdin_prompt=true,
  )
  let stdin_args = @claude.build_args(req_stdin).iter().collect()
  assert_false(stdin_args.contains("--"))
  assert_false(stdin_args.contains("bridge round prompt"))
  assert_false(stdin_args.contains("--mcp-config"))
  assert_false(stdin_args.contains("--allowedTools"))
}

///|
test "Claude stream classifier observes connected, failed, and empty enterprise-blocked mcp_servers fixtures" {
  // Recorded real-CLI fixture: enterprise policy excludes mission-control (`mcp_servers: []`, exit 0).
  let clf_blocked = @claude.ClaudeStreamClassifier()
  let blocked_items = clf_blocked.feed_line(
    "{\"type\":\"system\",\"subtype\":\"init\",\"cwd\":\"/repo\",\"session_id\":\"sess-blocked\",\"mcp_servers\":[]}",
  )
  assert_true(
    blocked_items
    .iter()
    .any(i => i == @core.McpServerStatusObserved(servers=[])),
  )

  // Recorded real-CLI fixture: connected server executing mcp__mission-control__read_scorecard.
  let clf_ok = @claude.ClaudeStreamClassifier()
  let ok_items = clf_ok.feed_line(
    "{\"type\":\"system\",\"subtype\":\"init\",\"cwd\":\"/repo\",\"session_id\":\"sess-ok\",\"mcp_servers\":[{\"name\":\"mission-control\",\"status\":\"connected\"}]}",
  )
  assert_true(
    ok_items
    .iter()
    .any(i => {
      i ==
      @core.McpServerStatusObserved(servers=[("mission-control", "connected")])
    }),
  )
  let call_items = clf_ok.feed_line(
    "{\"type\":\"assistant\",\"message\":{\"id\":\"m1\",\"content\":[{\"type\":\"tool_use\",\"id\":\"tu_1\",\"name\":\"mcp__mission-control__read_scorecard\",\"input\":{\"target\":\"Workspace\"}}]}}",
  )
  assert_true(
    call_items
    .iter()
    .any(i => {
      i
      is @core.ToolActivity(
        name="mcp__mission-control__read_scorecard",
        status=Invoked,
        ..
      )
    }),
  )

  // Recorded real-CLI fixture: root-object bridge envelope structured_output on resumed session.
  let clf_bridge = @claude.ClaudeStreamClassifier()
  let _ = clf_bridge.feed_line(
    "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"session_id\":\"sess-resumed\",\"result\":\"\",\"structured_output\":{\"kind\":\"tool_calls\",\"calls\":[{\"tool\":\"read_scorecard\",\"arguments_json\":\"{\\\"target\\\":\\\"Workspace\\\"}\"}],\"final_answer\":null,\"final_structured_json\":null},\"total_cost_usd\":0.002,\"usage\":{\"input_tokens\":50,\"output_tokens\":20}}",
  )
  let out = clf_bridge.finish(exit_code=0)
  assert_eq(out.status(), @core.Completed)
  assert_true(out.structured_output() is Some(_))
}

///|
test "Claude keeps hosted orientation separate from the user prompt" {
  let system_context = "Mission Control | general | Read-only\nWorkspace: 世界"
  let req = make_claude_request("inspect", ReadOnly, system_context~)
  let args = @claude.build_args(req)
  assert_true(args.contains("--append-system-prompt"))
  assert_true(args.contains(system_context))
  assert_eq(args[args.length() - 1], "inspect")
}
