///|
test "tool_registry has exact 1:1 order and name parity with server_commands" {
  assert_eq(@app.tool_registry.length(), 168)
  assert_eq(@app.tool_registry.length(), @app.server_commands.length())
  for i = 0; i < @app.server_commands.length(); i = i + 1 {
    let spec = @app.tool_registry[i]
    assert_eq(spec.id, @app.server_commands[i])
    assert_false(spec.description.trim().is_empty())
    assert_false(spec.namespace_name.trim().is_empty())
    assert_eq(@app.find_tool_spec(spec.id), Some(spec))
  }
  assert_eq(@app.find_tool_spec("nonexistent_tool"), None)
}

///|
test "tool_registry matches the REG-1 classifications and internal trigger operations" {
  let expected : Array[
    (String, @app.ToolEffect, @app.ToolScope, @app.ToolExposure, String),
  ] = [
    ("app_info", ReadOnly, InstanceScoped, ExternalOnly, "server"),
    ("list_projects", ReadOnly, InstanceScoped, ExternalOnly, "projects"),
    (
      "guided_setup",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "projects",
    ),
    (
      "repository_setup",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "projects",
    ),
    (
      "setup_assist",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "projects",
    ),
    ("issue_plan", AdminOrControl, WorkspaceScoped, InternalRpcOnly, "projects"),
    (
      "claude_preferences",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "projects",
    ),
    ("add_project", AdminOrControl, InstanceScoped, InternalRpcOnly, "projects"),
    ("open_project", AdminOrControl, ProjectScoped, InternalRpcOnly, "projects"),
    (
      "remove_project",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "projects",
    ),
    ("show_project", AdminOrControl, ProjectScoped, InternalRpcOnly, "projects"),
    ("list_workspaces", ReadOnly, ProjectScoped, ExternalOnly, "workspaces"),
    (
      "resolve_launch_target",
      ReadOnly,
      InstanceScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "read_workspace_choices",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "bind_workspace",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "bind_existing_branch",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "confirm_workspaces",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "forget_workspace",
      AdminOrControl,
      WorkspaceScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    ("list_tracked_runs", ReadOnly, ProjectScoped, InternalRpcOnly, "runs"),
    ("list_runs", ReadOnly, ProjectScoped, ExternalOnly, "runs"),
    ("start_live_run", AdminOrControl, ProjectScoped, InternalRpcOnly, "runs"),
    ("advance_live_run", AdminOrControl, ProjectScoped, InternalRpcOnly, "runs"),
    ("record_run_step", AdminOrControl, ProjectScoped, InternalRpcOnly, "runs"),
    ("show_live_run", ReadOnly, ProjectScoped, ExternalOnly, "runs"),
    ("list_run_audit", ReadOnly, ProjectScoped, ExternalOnly, "runs"),
    (
      "improvements",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "improvements",
    ),
    (
      "contribute_feedback",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "improvements",
    ),
    ("read_triggers", ReadOnly, ProjectScoped, InternalRpcOnly, "triggers"),
    (
      "preview_trigger_edit",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "triggers",
    ),
    (
      "save_trigger_edit",
      WorkspaceMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "triggers",
    ),
    ("preview_adoption", ReadOnly, ProjectScoped, InternalRpcOnly, "triggers"),
    ("simulate_trigger", ReadOnly, ProjectScoped, InternalRpcOnly, "triggers"),
    (
      "evaluate_trigger",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "triggers",
    ),
    (
      "control_trigger",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "triggers",
    ),
    ("list_products", ReadOnly, WorkspaceScoped, HostedAndExternal, "products"),
    ("list_planning", ReadOnly, WorkspaceScoped, InternalRpcOnly, "planning"),
    (
      "read_milestone_work",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "change_milestone_work",
      WorkspaceMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "record_milestone_result",
      WorkspaceMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "refresh_counterparts",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "list_counterpart_choices",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "preview_milestone_mapping",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "save_milestone_mapping",
      WorkspaceMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "create_github_milestone",
      AdminOrControl,
      WorkspaceScoped,
      InternalRpcOnly,
      "planning",
    ),
    (
      "preview_product_draft",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "products",
    ),
    (
      "save_product_resource",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "products",
    ),
    (
      "archive_product_resource",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "products",
    ),
    (
      "restore_product_resource",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "products",
    ),
    (
      "bin_product_resource",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "products",
    ),
    (
      "purge_product_trash",
      DestructiveMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "products",
    ),
    ("list_profiles", ReadOnly, InstanceScoped, ExternalOnly, "profiles"),
    (
      "open_workspace",
      AdminOrControl,
      WorkspaceScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "list_workspace_sources",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "sources",
    ),
    (
      "list_workspace_intent",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "intent",
    ),
    (
      "intent_sync_status",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "intent",
    ),
    ("adopt_intent", WorkspaceMutation, WorkspaceScoped, ExternalOnly, "intent"),
    (
      "materialize_intent",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "intent",
    ),
    (
      "plan_intent_reconcile",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "intent",
    ),
    (
      "apply_intent_reconcile",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "intent",
    ),
    (
      "list_workspace_dictionary",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "dictionary",
    ),
    (
      "list_workspace_knowledge",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "knowledge",
    ),
    (
      "add_dictionary_concept",
      WorkspaceMutation,
      WorkspaceScoped,
      HostedAndExternal,
      "dictionary",
    ),
    (
      "evaluate_workspace_sdlc",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "sdlc",
    ),
    (
      "save_workspace_workflow",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "sdlc",
    ),
    (
      "list_workflows",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "workflows",
    ),
    ("show_workflow", ReadOnly, WorkspaceScoped, HostedAndExternal, "workflows"),
    (
      "validate_workflows",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "workflows",
    ),
    (
      "inspect_effective_workflow",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "workflows",
    ),
    (
      "list_workspace_comments",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "comments",
    ),
    (
      "read_workspace_source",
      ReadOnly,
      WorkspaceScoped,
      InternalRpcOnly,
      "documents",
    ),
    (
      "read_document_text",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "documents",
    ),
    (
      "read_review_files",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "documents",
    ),
    (
      "read_resource_view",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "documents",
    ),
    (
      "read_scorecard",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "scorecard",
    ),
    ("read_rule_plan", ReadOnly, WorkspaceScoped, HostedAndExternal, "rules"),
    (
      "read_rule_definition",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "rules",
    ),
    (
      "list_workspace_problems",
      ReadOnly,
      WorkspaceScoped,
      HostedAndExternal,
      "problems",
    ),
    (
      "add_comment",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "comments",
    ),
    (
      "set_thread_state",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "comments",
    ),
    (
      "attach_resource",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "comments",
    ),
    (
      "convert_notes_log",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "comments",
    ),
    (
      "create_workspace",
      WorkspaceMutation,
      ProjectScoped,
      ExternalOnly,
      "workspaces",
    ),
    (
      "rename_workspace",
      WorkspaceMutation,
      WorkspaceScoped,
      ExternalOnly,
      "workspaces",
    ),
    (
      "reset_workspace",
      DestructiveMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "delete_workspace",
      DestructiveMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "workspaces",
    ),
    (
      "list_diagnostics",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "diagnostics",
    ),
    (
      "list_activity",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "activity",
    ),
    (
      "list_process_activity",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "activity",
    ),
    ("stop_instance", AdminOrControl, InstanceScoped, InternalRpcOnly, "server"),
    (
      "instance_launch_link",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "server",
    ),
    ("get_ui_config", AdminOrControl, InstanceScoped, InternalRpcOnly, "config"),
    (
      "save_ui_config",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "config",
    ),
    (
      "list_config_files",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "config",
    ),
    (
      "save_config_file",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "config",
    ),
    ("list_agent_providers", ReadOnly, InstanceScoped, ExternalOnly, "agents"),
    ("list_agent_actions", ReadOnly, InstanceScoped, ExternalOnly, "agents"),
    ("list_agent_sessions", ReadOnly, InstanceScoped, ExternalOnly, "agents"),
    ("read_agent_session", ReadOnly, InstanceScoped, ExternalOnly, "agents"),
    (
      "start_agent_session",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "agents",
    ),
    (
      "send_agent_turn",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "agents",
    ),
    (
      "cancel_agent_session",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "agents",
    ),
    (
      "apply_agent_proposal",
      AdminOrControl,
      InstanceScoped,
      InternalRpcOnly,
      "agents",
    ),
    ("stop_app", AdminOrControl, InstanceScoped, InternalRpcOnly, "server"),
    ("list_workspace_work", ReadOnly, WorkspaceScoped, ExternalOnly, "work"),
    (
      "list_workspace_reviews",
      ReadOnly,
      WorkspaceScoped,
      ExternalOnly,
      "reviews",
    ),
    (
      "submit_review_response",
      WorkspaceMutation,
      WorkspaceScoped,
      InternalRpcOnly,
      "reviews",
    ),
    (
      "read_workspace_decision",
      ReadOnly,
      WorkspaceScoped,
      ExternalOnly,
      "decisions",
    ),
    (
      "record_ledger_discovery",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "record_ledger_revision",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "defer_ledger_discovery",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "withdraw_ledger_discovery",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "record_ledger_handoff",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "show_ledger_discovery",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "list_ledger_discoveries",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    ("check_ledger_records", ReadOnly, ProjectScoped, InternalRpcOnly, "ledger"),
    (
      "preview_ledger_repair",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "confirm_ledger_repair",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "undo_ledger_repair",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "prepare_repair_records_prompt",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "apply_repair_suggestion",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "register_ledger_effort",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "add_ledger_link",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "remove_ledger_link",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "record_ledger_observation",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "correct_ledger_fact",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    ("show_ledger_links", ReadOnly, ProjectScoped, InternalRpcOnly, "ledger"),
    (
      "preview_ledger_publication",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "confirm_ledger_publication",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "sync_ledger_publication",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "show_ledger_publication_status",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "query_ledger_handoffs_report",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "query_ledger_progress_report",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "query_ledger_outcomes_report",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "query_ledger_history_report",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "rebuild_ledger_report_index",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "record_ledger_completion",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "manage_ledger_retention_hold",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "preview_ledger_retention",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "confirm_ledger_archive",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "compact_ledger_detail",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "show_ledger_archive_detail",
      ReadOnly,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "restore_ledger_detail",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "ledger",
    ),
    (
      "state_store_status",
      ReadOnly,
      WorkspaceScoped,
      ExternalOnly,
      "state_store",
    ),
    ("attest_list", ReadOnly, ProjectScoped, ExternalOnly, "attest"),
    ("attest_show", ReadOnly, ProjectScoped, ExternalOnly, "attest"),
    ("attest_verify", ReadOnly, ProjectScoped, ExternalOnly, "attest"),
    ("attest_record", AdminOrControl, ProjectScoped, InternalRpcOnly, "attest"),
    ("attest_revoke", AdminOrControl, ProjectScoped, InternalRpcOnly, "attest"),
    ("attest_publish", AdminOrControl, ProjectScoped, InternalRpcOnly, "attest"),
    ("release_status", ReadOnly, ProjectScoped, ExternalOnly, "release"),
    ("release_channels", ReadOnly, ProjectScoped, ExternalOnly, "release"),
    (
      "release_promote",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "release",
    ),
    (
      "release_verify_post_release",
      AdminOrControl,
      ProjectScoped,
      InternalRpcOnly,
      "release",
    ),
    ("flag_list", ReadOnly, ProjectScoped, ExternalOnly, "flag"),
    ("flag_show", ReadOnly, ProjectScoped, ExternalOnly, "flag"),
    ("flag_evaluate", ReadOnly, ProjectScoped, ExternalOnly, "flag"),
    ("flag_set", AdminOrControl, ProjectScoped, InternalRpcOnly, "flag"),
    ("flag_enable", AdminOrControl, ProjectScoped, InternalRpcOnly, "flag"),
    ("flag_disable", AdminOrControl, ProjectScoped, InternalRpcOnly, "flag"),
    ("flag_publish", AdminOrControl, ProjectScoped, InternalRpcOnly, "flag"),
    ("query_intake", ReadOnly, ProjectScoped, InternalRpcOnly, "work"),
    ("change_intake", WorkspaceMutation, ProjectScoped, InternalRpcOnly, "work"),
    ("query_work", ReadOnly, ProjectScoped, InternalRpcOnly, "work"),
    ("change_work", WorkspaceMutation, ProjectScoped, InternalRpcOnly, "work"),
    ("query_mixed_work", ReadOnly, ProjectScoped, InternalRpcOnly, "work"),
    (
      "change_mixed_work",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "work",
    ),
    ("query_work_projects", ReadOnly, ProjectScoped, InternalRpcOnly, "work"),
    (
      "link_work_project",
      WorkspaceMutation,
      ProjectScoped,
      InternalRpcOnly,
      "work",
    ),
  ]
  assert_eq(@app.tool_registry.length(), expected.length())
  let mut exposed_count = 0
  let mut hosted_count = 0
  for i = 0; i < expected.length(); i = i + 1 {
    let spec = @app.tool_registry[i]
    let (id, effect, scope, exposure, ns) = expected[i]
    assert_eq(spec.id, id)
    assert_eq(spec.effect, effect)
    assert_eq(spec.scope, scope)
    assert_eq(spec.exposure, exposure)
    assert_eq(spec.namespace_name, ns)
    if exposure != InternalRpcOnly {
      exposed_count += 1
      if exposure == HostedAndExternal {
        hosted_count += 1
      }
      // Every exposed tool must emit an object root schema in both dialects and projections.
      for
        dialect in [
          @app.JsonSchemaDialect::StandardJsonSchema,
          @app.JsonSchemaDialect::StrictStructuredOutput,
        ] {
        for omit_ws in [false, true] {
          let schema = spec.to_json_schema(
            dialect~,
            omit_bound_workspace=omit_ws,
          )
          guard schema is Object(obj) else {
            fail("expected object schema for \{spec.id}")
          }
          assert_eq(obj.get("type"), Some(Json::string("object")))
        }
      }
    }
  }
  assert_eq(exposed_count, 60)
  assert_eq(hosted_count, 27)
}

///|
test "tool wire DTOs round-trip losslessly and error status/exit tables hold" {
  let list_req : @app.ToolListRequest = {
    allow_writes: true,
    namespace_filter: Some("products"),
    tag: Some("read"),
  }
  let list_rt : @app.ToolListRequest = @json.from_json(list_req.to_json())
  assert_eq(list_rt, list_req)
  let list_default : @app.ToolListRequest = @json.from_json(Json::object({}))
  assert_eq(list_default, {
    allow_writes: false,
    namespace_filter: None,
    tag: None,
  })
  let desc_req : @app.ToolDescribeRequest = {
    tool: "read_scorecard",
    format: TypeScript,
    workspace: None,
  }
  let desc_rt : @app.ToolDescribeRequest = @json.from_json(desc_req.to_json())
  assert_eq(desc_rt, desc_req)
  let desc_default : @app.ToolDescribeRequest = @json.from_json(
    Json::object({ "tool": Json::string("read_scorecard") }),
  )
  assert_eq(desc_default, {
    tool: "read_scorecard",
    format: JsonSchema,
    workspace: None,
  })
  let ws : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:demo-12345678"),
    workspace: @app.WorkspaceId("urn:mc:ws:demo-main-12345678"),
  }
  let call_req : @app.ToolCallRequest = {
    tool: "read_document_text",
    arguments: Json::object({ "path": Json::string("README.md") }),
    allow_writes: false,
    workspace: Some(ws),
  }
  let call_rt : @app.ToolCallRequest = @json.from_json(call_req.to_json())
  assert_eq(call_rt, call_req)
  let call_default : @app.ToolCallRequest = @json.from_json(
    Json::object({ "tool": Json::string("app_info") }),
  )
  assert_eq(call_default, {
    tool: "app_info",
    arguments: Json::object({}),
    allow_writes: false,
    workspace: None,
  })
  let ok_reply = @app.ToolCallReply::Ok(
    tool="app_info",
    result=Json::object({ "version": Json::string("0.15.0") }),
  )
  let ok_rt : @app.ToolCallReply = @json.from_json(ok_reply.to_json())
  assert_eq(ok_rt, ok_reply)
  let err_reply = @app.ToolCallReply::Err(
    tool="add_dictionary_concept",
    error=@app.ToolError(
      PolicyDenied,
      "Writes are disabled.",
      field=Some("allow_writes"),
    ),
  )
  let err_rt : @app.ToolCallReply = @json.from_json(err_reply.to_json())
  assert_eq(err_rt, err_reply)
  assert_eq(@app.ToolErrorCode::UnknownTool.http_status(), 404)
  assert_eq(@app.ToolErrorCode::ValidationError.http_status(), 400)
  assert_eq(@app.ToolErrorCode::WorkspaceRequired.http_status(), 400)
  assert_eq(@app.ToolErrorCode::PayloadTooLarge.http_status(), 413)
  assert_eq(@app.ToolErrorCode::ToolNotExposed.http_status(), 422)
  assert_eq(@app.ToolErrorCode::PolicyDenied.http_status(), 422)
  assert_eq(@app.ToolErrorCode::WorkspaceMismatch.http_status(), 422)
  assert_eq(@app.ToolErrorCode::Refusal.http_status(), 422)
  assert_eq(@app.ToolErrorCode::InternalError.http_status(), 500)
  assert_eq(@app.ToolErrorCode::ValidationError.cli_exit_code(), 2)
  assert_eq(@app.ToolErrorCode::WorkspaceRequired.cli_exit_code(), 2)
  assert_eq(@app.ToolErrorCode::PolicyDenied.cli_exit_code(), 1)
}

///|
test "AgentMcpMode and HostedBridgeEnvelope JSON codecs round-trip cleanly" {
  for
    mode in [
      @app.AgentMcpMode::Off,
      @app.AgentMcpMode::Auto,
      @app.AgentMcpMode::Required,
    ] {
    let rt : @app.AgentMcpMode = @json.from_json(mode.to_json())
    assert_eq(rt, mode)
    assert_eq(@app.AgentMcpMode::of_wire_name(mode.wire_name()), Some(mode))
  }
  assert_eq(@app.AgentMcpMode::default(), Auto)
  assert_eq(@app.AgentMcpMode::of_wire_name("invalid"), None)

  let calls_env : @app.HostedBridgeEnvelope = {
    kind: ToolCalls,
    calls: [
      { tool: "list_workspace_dictionary", arguments_json: "{}", },
      { tool: "read_scorecard", arguments_json: "{\"target\":\"Workspace\"}", },
    ],
    final_answer: None,
    final_structured_json: None,
  }
  let calls_rt : @app.HostedBridgeEnvelope = @json.from_json(
    calls_env.to_json(),
  )
  assert_eq(calls_rt, calls_env)

  let final_env : @app.HostedBridgeEnvelope = {
    kind: Final,
    calls: [],
    final_answer: Some("All checks passed."),
    final_structured_json: Some("{\"summary\":\"ok\"}"),
  }
  let final_rt : @app.HostedBridgeEnvelope = @json.from_json(
    final_env.to_json(),
  )
  assert_eq(final_rt, final_env)
}

///|
test "state_store_status is registered as ReadOnly ExternalOnly in tool_registry" {
  match @app.find_tool_spec("state_store_status") {
    Some(spec) => {
      assert_eq(spec.effect, ReadOnly)
      assert_eq(spec.scope, WorkspaceScoped)
      assert_eq(spec.exposure, ExternalOnly)
      assert_eq(spec.namespace_name, "state_store")
    }
    None => fail("expected state_store_status in tool_registry")
  }
}

///|
test "attestation, release, and feature flag tool exposure matches contracts/tool-registry spec" {
  for
    ro_id in [
      "attest_list", "attest_show", "attest_verify", "release_status", "release_channels",
      "flag_list", "flag_show", "flag_evaluate", "state_store_status",
    ] {
    match @app.find_tool_spec(ro_id) {
      Some(spec) => {
        assert_eq(spec.effect, ReadOnly)
        assert_eq(spec.exposure, ExternalOnly)
      }
      None => fail("expected \{ro_id} in tool_registry")
    }
  }
  for
    mut_id in [
      "attest_record", "attest_revoke", "attest_publish", "release_promote", "release_verify_post_release",
      "flag_set", "flag_enable", "flag_disable", "flag_publish",
    ] {
    match @app.find_tool_spec(mut_id) {
      Some(spec) => {
        assert_eq(spec.effect, AdminOrControl)
        assert_eq(spec.exposure, InternalRpcOnly)
      }
      None => fail("expected \{mut_id} in tool_registry")
    }
  }
}
