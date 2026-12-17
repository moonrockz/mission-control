// Acceptance tests for RDF-1 workspace-bound describe enrichment (task 2.3):
// exercises `describe_tool_for_caller_with_dictionary` across bound/unbound
// callers, cross-workspace hosted refusal, TypeScript & JSON Schema outputs,
// and unchanged registry exposure/validation.

///|
test "RDF-1 acceptance: bound preview_product_draft describe enriches nested parameters while unbound stays static and cross-workspace is refused" {
  let ws_a : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:alpha") catch {
      _ => panic()
    },
    workspace: @app.WorkspaceId("urn:mc:ws:alpha") catch {
      _ => panic()
    },
  }
  let ws_b : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:beta") catch {
      _ => panic()
    },
    workspace: @app.WorkspaceId("urn:mc:ws:beta") catch {
      _ => panic()
    },
  }
  let dict_a : @app.WorkspaceDictionary = {
    ambiguities: [],
    workspace: ws_a.workspace,
    graphs: [],
    concepts: [
      {
        iri: "urn:mc:vocab#lifecycle",
        kind: Concept,
        source_graph: None,
        graph_id: "urn:mc:dict:local",
        graph_name: "local",
        origin: Local,
        access: ReadWrite,
        pref_label: "Spoofed Lifecycle",
        definition: "Must never override intrinsic lifecycle.",
        alt_labels: [],
        deprecated: false,
        exact_matches: [],
        different_from: [],
        builtin_ancestor: None,
        broader: [],
        narrower: [],
        related: [],
        constraints: [],
        turtle: "",
        jsonld: "",
      },
    ],
    findings: [],
    problems: [],
  }
  // 1. Unbound external describe performs no enrichment and keeps static schema.
  let unbound_res = @core.describe_tool_for_caller(ExternalCaller, {
    tool: "preview_product_draft",
    format: JsonSchema,
    workspace: None,
  })
  guard unbound_res is Ok(unbound_desc) else { fail("expected unbound Ok") }
  guard unbound_desc.json_schema is Some(unbound_json) else {
    fail("expected json_schema")
  }
  // 2. Bound hosted describe enriches nested `urn:mc:vocab#` fields from intrinsic vocabulary
  //    in both JSON Schema and TypeScript projections, rejecting spoofed workspace override.
  let hosted = @core.ToolCallerSurface::HostedCaller(
    bound_workspace=ws_a,
    max_effect=ReadOnly,
  )
  let bound_json_res = @core.describe_tool_for_caller_with_dictionary(
    hosted,
    { tool: "preview_product_draft", format: JsonSchema, workspace: None, },
    dictionary=Some(dict_a),
  )
  let bound_ts_res = @core.describe_tool_for_caller_with_dictionary(
    hosted,
    { tool: "preview_product_draft", format: TypeScript, workspace: None, },
    dictionary=Some(dict_a),
  )
  guard bound_json_res is Ok(bound_desc) && bound_ts_res is Ok(bound_ts) else {
    fail("expected bound Ok")
  }
  guard bound_desc.json_schema is Some(bound_json) else {
    fail("expected bound json_schema")
  }
  guard bound_ts.typescript_decl is Some(ts_text) else {
    fail("expected typescript_decl")
  }
  // 3. Hosted caller requesting a different workspace is refused with WorkspaceMismatch.
  let cross_ws_res = @core.describe_tool_for_caller_with_dictionary(
    hosted,
    {
      tool: "preview_product_draft",
      format: JsonSchema,
      workspace: Some(ws_b),
    },
    dictionary=Some(dict_a),
  )
  let unbound_ts_res = @core.describe_tool_for_caller(hosted, {
    tool: "preview_product_draft",
    format: TypeScript,
    workspace: None,
  })
  guard unbound_ts_res is Ok(unbound_ts) &&
    unbound_ts.typescript_decl is Some(unbound_ts_text) else {
    fail("expected unbound ts")
  }
  let unbound_str = unbound_json.stringify()
  let bound_str = bound_json.stringify()
  @expect.expect_all(s => {
    s.expect(unbound_str.contains("[Intrinsic vocabulary")).to_be_false()
    s
    .expect(bound_str.contains("[Intrinsic vocabulary urn:mc:vocab#lifecycle]"))
    .to_be_true()
    s
    .expect(bound_str.contains("[Intrinsic vocabulary urn:mc:vocab#owner]"))
    .to_be_true()
    s
    .expect(bound_str.contains("Must never override intrinsic lifecycle."))
    .to_be_false()
    // TypeScript type signature stays byte-for-byte identical after RDF enrichment!
    s.expect(ts_text).to_equal(unbound_ts_text)
    s.expect(cross_ws_res is Err({ code: WorkspaceMismatch, .. })).to_be_true()
  })
}
