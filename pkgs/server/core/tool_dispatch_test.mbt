///|
fn sample_ws_a() -> @app.WorkspaceRef {
  {
    project: @app.ProjectId("urn:mc:proj:demo-12345678") catch {
      _ => abort("valid urn")
    },
    workspace: @app.WorkspaceId("urn:mc:ws:demo-main-12345678") catch {
      _ => abort("valid urn")
    },
  }
}

///|
fn sample_ws_b() -> @app.WorkspaceRef {
  {
    project: @app.ProjectId("urn:mc:proj:other-87654321") catch {
      _ => abort("valid urn")
    },
    workspace: @app.WorkspaceId("urn:mc:ws:other-main-87654321") catch {
      _ => abort("valid urn")
    },
  }
}

///|
test "list_tools_for_caller filters by surface, allow_writes, namespace, and tag" {
  // External ReadOnly: 21 HostedAndExternal ReadOnly + 23 ExternalOnly ReadOnly = 44
  let ext_ro = @core.list_tools_for_caller(ExternalCaller, {
    allow_writes: false,
    namespace_filter: None,
    tag: None,
  })
  assert_eq(ext_ro.tools.length(), 44)
  assert_true(ext_ro.tools.iter().any(fn(t) { t.id == "list_workspace_work" }))
  assert_true(
    ext_ro.tools.iter().any(fn(t) { t.id == "list_workspace_reviews" }),
  )
  assert_true(
    ext_ro.tools.iter().any(fn(t) { t.id == "read_workspace_decision" }),
  )
  assert_true(ext_ro.tools.iter().any(fn(t) { t.id == "state_store_status" }))
  assert_false(
    ext_ro.tools.iter().any(fn(t) { t.id == "submit_review_response" }),
  )
  for t in ext_ro.tools {
    assert_eq(t.effect, ReadOnly)
    assert_true(t.exposure != InternalRpcOnly)
  }
  // External with allow_writes=true: all 60 exposed tools
  let ext_rw = @core.list_tools_for_caller(ExternalCaller, {
    allow_writes: true,
    namespace_filter: None,
    tag: None,
  })
  assert_eq(ext_rw.tools.length(), 60)
  for
    blocked in [
      "attest_record", "attest_revoke", "attest_publish", "release_promote", "flag_set",
      "flag_enable", "flag_disable", "flag_publish",
    ] {
    assert_false(ext_rw.tools.iter().any(fn(t) { t.id == blocked }))
  }
  assert_false(
    ext_rw.tools.iter().any(fn(t) { t.id == "submit_review_response" }),
  )
  // Hosted ReadOnly: 21 HostedAndExternal ReadOnly (ignores allow_writes=true)
  let hosted_ro = @core.list_tools_for_caller(
    HostedCaller(bound_workspace=sample_ws_a(), max_effect=ReadOnly),
    { allow_writes: true, namespace_filter: None, tag: None, },
  )
  assert_eq(hosted_ro.tools.length(), 21)
  assert_false(
    hosted_ro.tools.iter().any(fn(t) { t.id == "list_workspace_work" }),
  )
  assert_false(
    hosted_ro.tools.iter().any(fn(t) { t.id == "list_workspace_reviews" }),
  )
  assert_false(
    hosted_ro.tools.iter().any(fn(t) { t.id == "submit_review_response" }),
  )
  assert_false(
    hosted_ro.tools.iter().any(fn(t) { t.id == "state_store_status" }),
  )
  for t in hosted_ro.tools {
    assert_eq(t.exposure, HostedAndExternal)
    assert_eq(t.effect, ReadOnly)
  }
  // Hosted WorkspaceMutation with allow_writes=true: 27 HostedAndExternal tools
  let hosted_rw = @core.list_tools_for_caller(
    HostedCaller(bound_workspace=sample_ws_a(), max_effect=WorkspaceMutation),
    { allow_writes: true, namespace_filter: None, tag: None, },
  )
  assert_eq(hosted_rw.tools.length(), 27)
  assert_true(hosted_rw.tools.iter().any(t => t.id == "contribute_feedback"))
  assert_false(hosted_rw.tools.iter().any(t => t.id == "improvements"))
  // Namespace and tag filters
  let prod_tools = @core.list_tools_for_caller(ExternalCaller, {
    allow_writes: false,
    namespace_filter: Some("products"),
    tag: Some("preview"),
  })
  assert_eq(prod_tools.tools.length(), 1)
  assert_eq(prod_tools.tools[0].id, "preview_product_draft")
}

///|
test "describe_tool_for_caller strips workspace for hosted callers and blocks internal tools" {
  let ext_desc = @core.describe_tool_for_caller(ExternalCaller, {
    tool: "read_document_text",
    format: JsonSchema,
    workspace: None,
  })
  guard ext_desc is Ok(d1) else { fail("expected ok") }
  guard d1.json_schema is Some(Object(s1)) else { fail("expected schema") }
  guard s1.get("properties") is Some(Object(p1)) else { fail("expected props") }
  assert_true(p1.contains("workspace"))
  assert_true(p1.contains("path"))

  let hosted_desc = @core.describe_tool_for_caller(
    HostedCaller(bound_workspace=sample_ws_a(), max_effect=ReadOnly),
    { tool: "read_document_text", format: JsonSchema, workspace: None, },
  )
  guard hosted_desc is Ok(d2) else { fail("expected ok") }
  guard d2.json_schema is Some(Object(s2)) else { fail("expected schema") }
  guard s2.get("properties") is Some(Object(p2)) else { fail("expected props") }
  assert_false(p2.contains("workspace"))
  assert_true(p2.contains("path"))

  // ExternalOnly blocked for hosted caller
  let blocked_ext = @core.describe_tool_for_caller(
    HostedCaller(bound_workspace=sample_ws_a(), max_effect=WorkspaceMutation),
    { tool: "save_workspace_workflow", format: TypeScript, workspace: None, },
  )
  assert_true(blocked_ext is Err({ code: ToolNotExposed, .. }))
  // InternalRpcOnly blocked for external caller
  let blocked_internal = @core.describe_tool_for_caller(ExternalCaller, {
    tool: "stop_app",
    format: JsonSchema,
    workspace: None,
  })
  assert_true(blocked_internal is Err({ code: ToolNotExposed, .. }))
  // Unknown tool
  let unknown = @core.describe_tool_for_caller(ExternalCaller, {
    tool: "no_such_tool",
    format: JsonSchema,
    workspace: None,
  })
  assert_true(unknown is Err({ code: UnknownTool, .. }))
}

///|
test "prepare_tool_call enforces policy, workspace binding, unwrapping, and validation" {
  let ws_a = sample_ws_a()
  let ws_b = sample_ws_b()
  // Default allow_writes=false refuses EVERY WorkspaceMutation tool
  for spec in @app.tool_registry {
    if spec.effect == WorkspaceMutation && spec.exposure != InternalRpcOnly {
      let res = @core.prepare_tool_call(ExternalCaller, {
        tool: spec.id,
        arguments: Json::object({}),
        allow_writes: false,
        workspace: Some(ws_a),
      })
      assert_true(
        res is Err({ code: PolicyDenied, .. }),
        msg="expected PolicyDenied for \{spec.id}",
      )
    }
    if spec.exposure == InternalRpcOnly {
      let res = @core.prepare_tool_call(ExternalCaller, {
        tool: spec.id,
        arguments: Json::object({}),
        allow_writes: true,
        workspace: Some(ws_a),
      })
      assert_true(
        res is Err({ code: ToolNotExposed, .. }),
        msg="expected ToolNotExposed for \{spec.id}",
      )
    }
  }
  // ScalarField unwrapping on list_workspaces
  let lw = @core.prepare_tool_call(ExternalCaller, {
    tool: "list_workspaces",
    arguments: Json::object({
      "project": Json::string(ws_a.project.to_string()),
    }),
    allow_writes: false,
    workspace: None,
  })
  assert_eq(
    lw,
    Ok({
      command_name: "list_workspaces",
      wire_request: Json::string(ws_a.project.to_string()),
    }),
  )
  // External workspace injection from envelope
  let rd = @core.prepare_tool_call(ExternalCaller, {
    tool: "read_document_text",
    arguments: Json::object({ "path": Json::string("README.md") }),
    allow_writes: false,
    workspace: Some(ws_a),
  })
  assert_eq(
    rd,
    Ok({
      command_name: "read_document_text",
      wire_request: Json::object({
        "path": Json::string("README.md"),
        "workspace": ws_a.to_json(),
      }),
    }),
  )
  // Missing workspace -> WorkspaceRequired
  let missing_ws = @core.prepare_tool_call(ExternalCaller, {
    tool: "read_document_text",
    arguments: Json::object({ "path": Json::string("README.md") }),
    allow_writes: false,
    workspace: None,
  })
  assert_true(missing_ws is Err({ code: WorkspaceRequired, .. }))
  // Conflicting workspace -> WorkspaceMismatch
  let conflict_ws = @core.prepare_tool_call(ExternalCaller, {
    tool: "read_document_text",
    arguments: Json::object({
      "workspace": ws_b.to_json(),
      "path": Json::string("README.md"),
    }),
    allow_writes: false,
    workspace: Some(ws_a),
  })
  assert_true(conflict_ws is Err({ code: WorkspaceMismatch, .. }))
  // Hosted caller pins workspace and rejects mismatched workspace
  let hosted_ok = @core.prepare_tool_call(
    HostedCaller(bound_workspace=ws_a, max_effect=ReadOnly),
    {
      tool: "list_products",
      arguments: Json::object({}),
      allow_writes: false,
      workspace: None,
    },
  )
  assert_eq(
    hosted_ok,
    Ok({ command_name: "list_products", wire_request: ws_a.to_json(), }),
  )
  let hosted_mismatch = @core.prepare_tool_call(
    HostedCaller(bound_workspace=ws_a, max_effect=ReadOnly),
    {
      tool: "list_products",
      arguments: ws_b.to_json(),
      allow_writes: false,
      workspace: None,
    },
  )
  assert_true(hosted_mismatch is Err({ code: WorkspaceMismatch, .. }))
  // Hosted ReadOnly cannot call WorkspaceMutation even with allow_writes=true
  let hosted_write_denied = @core.prepare_tool_call(
    HostedCaller(bound_workspace=ws_a, max_effect=ReadOnly),
    {
      tool: "add_dictionary_concept",
      arguments: Json::object({
        "pref_label": Json::string("Tool"),
        "definition": Json::string("Def"),
        "alt_labels": Json::array([]),
      }),
      allow_writes: true,
      workspace: None,
    },
  )
  assert_true(hosted_write_denied is Err({ code: PolicyDenied, .. }))
  // Missing required field -> ValidationError with field path
  let bad_args = @core.prepare_tool_call(ExternalCaller, {
    tool: "read_document_text",
    arguments: Json::object({}),
    allow_writes: false,
    workspace: Some(ws_a),
  })
  assert_true(
    bad_args is Err({ code: ValidationError, field: Some("path"), .. }),
  )
}
