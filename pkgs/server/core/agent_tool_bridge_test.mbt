// Pure four-target unit tests for `pkgs/server/core/agent_tool_bridge.mbt`
// (SEC-1, CFG-1, BRG-1).

///|
test "hosted permitted tools are identical for MCP and Non-MCP and cap IsolatedWorktree at ReadOnly" {
  let ro = @core.hosted_permitted_tools(ReadOnly)
  let iso = @core.hosted_permitted_tools(IsolatedWorktree)
  let ww = @core.hosted_permitted_tools(WorkspaceWrite)
  assert_eq(ro, iso)
  assert_true(ro.length() > 0)
  assert_true(ww.length() > ro.length())
  for spec in ro {
    assert_eq(spec.exposure, @app.ToolExposure::HostedAndExternal)
    assert_eq(spec.effect, @app.ToolEffect::ReadOnly)
  }
  for spec in ww {
    assert_eq(spec.exposure, @app.ToolExposure::HostedAndExternal)
    assert_true(
      spec.effect == @app.ToolEffect::ReadOnly ||
      spec.effect == @app.ToolEffect::WorkspaceMutation,
    )
  }
  let mcp_names = @core.hosted_allowed_mcp_tool_names(ReadOnly)
  assert_eq(mcp_names.length(), ro.length())
  for i = 0; i < ro.length(); i = i + 1 {
    assert_eq(mcp_names[i], "mcp__mission-control__\{ro[i].id}")
  }
}

///|
test "hosted_mcp_config_json passes --allow-writes iff WorkspaceWrite and never embeds token value" {
  let cfg_ro = @core.hosted_mcp_config_json(
    program="/abs/mission-control",
    base_args=["mcp"],
    server_url="http://127.0.0.1:3090",
    policy=ReadOnly,
  )
  let cfg_iso = @core.hosted_mcp_config_json(
    program="/abs/mission-control",
    base_args=["mcp"],
    server_url="http://127.0.0.1:3090",
    policy=IsolatedWorktree,
  )
  let cfg_ww = @core.hosted_mcp_config_json(
    program="/abs/mission-control",
    base_args=["mcp"],
    server_url="http://127.0.0.1:3090",
    policy=WorkspaceWrite,
  )
  assert_eq(cfg_ro, cfg_iso)
  assert_true(cfg_ro.stringify().contains("--read-only"))
  assert_false(cfg_ro.stringify().contains("--allow-writes"))
  assert_true(cfg_ww.stringify().contains("--allow-writes"))
  assert_true(cfg_ww.stringify().contains("MISSION_CONTROL_HOSTED_TOOL_TOKEN"))
  assert_true(cfg_ww.stringify().contains("/abs/mission-control"))
}

///|
test "connected-only MCP attachment detection treats empty [] and non-connected statuses as unattached" {
  assert_false(@core.is_mission_control_mcp_connected([]))
  assert_false(@core.is_mission_control_mcp_connected([("other", "connected")]))
  assert_false(
    @core.is_mission_control_mcp_connected([("mission-control", "failed")]),
  )
  assert_false(
    @core.is_mission_control_mcp_connected([("mission-control", "blocked")]),
  )
  assert_true(
    @core.is_mission_control_mcp_connected([("mission-control", "connected")]),
  )
}

///|
test "Hosted Non-MCP bridge schema has object root, zero open objects, and round-4 Final-only enforcement" {
  let tools = @core.hosted_permitted_tools(ReadOnly)
  let s1 = @core.build_hosted_bridge_schema(tools, round=1)
  let s4 = @core.build_hosted_bridge_schema(tools, round=4)
  assert_true(@core.schema_is_provider_strict_object(s1))
  assert_true(@core.schema_is_provider_strict_object(s4))
  assert_true(s1.stringify().contains("\"tool_calls\""))
  assert_false(s4.stringify().contains("\"tool_calls\""))
  assert_true(s4.stringify().contains("\"maxItems\":0"))
}

///|
test "Hosted Non-MCP round results enforce 32 KiB total cap with truncation markers" {
  let big = String::make(25_000, 'z')
  let results : ReadOnlyArray[(String, Result[Json, @app.ToolError])] = [
    ("read_document_text", Ok({ "text": Json::string(big) })),
    ("read_scorecard", Ok({ "text": Json::string(big) })),
  ]
  let formatted = @core.format_hosted_bridge_round_results(1, results)
  assert_true(@utf8.encode(formatted).length() <= 32_768)
  assert_true(formatted.contains("[truncated]"))
}

///|
test "parse_hosted_bridge_call_args rejects invalid JSON, non-objects, and depth > 32" {
  assert_true(@core.parse_hosted_bridge_call_args("") is Ok(Object(_)))
  assert_true(
    @core.parse_hosted_bridge_call_args("{\"path\":\"README.md\"}")
    is Ok(Object(_)),
  )
  assert_true(
    @core.parse_hosted_bridge_call_args("[1,2,3]")
    is Err({ code: ValidationError, .. }),
  )
  assert_true(
    @core.parse_hosted_bridge_call_args("{bad")
    is Err({ code: ValidationError, .. }),
  )
  let deep = "{\"a\":".repeat(35) + "1" + "}".repeat(35)
  assert_true(
    @core.parse_hosted_bridge_call_args(deep)
    is Err({ code: PayloadTooLarge, .. }),
  )
}
