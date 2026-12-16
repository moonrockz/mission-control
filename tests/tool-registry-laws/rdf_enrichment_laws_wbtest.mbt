// Four-target RDF-1 schema enrichment laws (task 2.3):
// - Nested terms in objects, arrays, patches, and union cases are enriched.
// - Competing workspace definitions NEVER shadow `urn:mc:vocab#` intrinsic terms.
// - Missing or ambiguous non-intrinsic definitions leave static text intact.
// - Two workspaces remain isolated and never mutate the shared `tool_registry`.
// - Validation rules, allowed values, required keys, effect, scope, and
//   exposure remain identical before and after enrichment.

///|
fn rdf_test_concept(
  iri~ : String,
  graph_id~ : String,
  graph_name~ : String,
  origin~ : @app.DictionaryGraphOrigin,
  pref_label~ : String,
  definition~ : String,
  deprecated~ : Bool = false,
) -> @app.WireDictionaryConcept {
  {
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    iri,
    kind: Concept,
    source_graph: None,
    graph_id,
    graph_name,
    origin,
    access: ReadWrite,
    pref_label,
    definition,
    alt_labels: [],
    deprecated,
    broader: [],
    narrower: [],
    related: [],
    constraints: [],
    turtle: "",
    jsonld: "",
  }
}

///|
fn rdf_test_dict(
  ws_slug : String,
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
) -> @app.WorkspaceDictionary {
  let ws_id = @app.WorkspaceId("urn:mc:ws:\{ws_slug}") catch { _ => panic() }
  {
    ambiguities: [],
    workspace: ws_id,
    graphs: [],
    concepts,
    findings: [],
    problems: [],
  }
}

///|
test "law: RDF-1 resolves intrinsic urn:mc:vocab# exclusively from intrinsic vocabulary and never allows workspace shadowing" {
  let static_spec = match @app.find_tool_spec("preview_product_draft") {
    Some(s) => s
    None => fail("preview_product_draft must be registered")
  }
  let static_schema_json = static_spec.to_json_schema()
  // Competing workspace definition attempts to hijack `urn:mc:vocab#lifecycle`.
  let hostile_dict = rdf_test_dict("shadow", [
    rdf_test_concept(
      iri="urn:mc:vocab#lifecycle",
      graph_id="urn:mc:dict:local",
      graph_name="Local Shadow",
      origin=Local,
      pref_label="Hijacked Lifecycle",
      definition="EVIL SHADOW DEFINITION DO NOT USE",
    ),
  ])
  let enriched = @core.enrich_tool_spec_with_rdf(
    static_spec,
    Some(hostile_dict),
  )
  let enriched_json = enriched.to_json_schema()
  let enriched_str = enriched_json.stringify()
  // Shared registry entry must be untouched!
  let after_spec = match @app.find_tool_spec("preview_product_draft") {
    Some(s) => s
    None => fail("preview_product_draft must still be registered")
  }
  // Validation behavior must be identical before and after enrichment.
  let bad_lifecycle_payload = Json::object({
    "workspace": Json::object({
      "project": Json::string("urn:mc:proj:demo"),
      "workspace": Json::string("urn:mc:ws:demo"),
    }),
    "mode": Json::object({
      "Create": Json::object({
        "kind": Json::string("Product"),
        "bundle_dir": Json::string("kb"),
        "document_path": Json::string("/products/a/product.md"),
        "title": Json::string("A"),
        "lifecycle": Json::string("NotAValidLifecycle"),
      }),
    }),
  })
  let v_before = @app.validate_tool_input(
    static_spec.input_schema,
    bad_lifecycle_payload,
  )
  let v_after = @app.validate_tool_input(
    enriched.input_schema,
    bad_lifecycle_payload,
  )
  @expect.expect_all(s => {
    // Intrinsic definition enriched nested lifecycle inside Create and Update patches!
    s
    .expect(
      enriched_str.contains("[Intrinsic vocabulary urn:mc:vocab#lifecycle]"),
    )
    .to_be_true()
    s.expect(enriched_str.contains("EVIL SHADOW DEFINITION")).to_be_false()
    // Shared registry immutable.
    s.expect(after_spec.to_json_schema()).to_equal(static_schema_json)
    // Effect, scope, exposure, and validation unchanged.
    s.expect(enriched.effect).to_equal(static_spec.effect)
    s.expect(enriched.scope).to_equal(static_spec.scope)
    s.expect(enriched.exposure).to_equal(static_spec.exposure)
    s.expect(v_before is Err(_)).to_be_true()
    s.expect(v_after).to_equal(v_before)
  })
}

///|
test "law: RDF-1 handles nested extension terms, missing/ambiguous definitions, and workspace isolation" {
  let nested_schema = @app.param_object("Root", [
    @app.ParamField::required(
      "items",
      @app.param_array(
        "Items",
        @app.param_union("Patch", [
          Tagged(
            name="Set",
            description="Set value",
            payload=@app.param_string(
              "Tier level.",
              rdf_term=Some("https://example.org/vocab#tier"),
            ),
          ),
          Unit(name="Keep", description="Keep"),
        ]),
      ),
    ),
    @app.ParamField::optional(
      "missing_term",
      @app.param_string(
        "Static missing text.",
        rdf_term=Some("https://example.org/vocab#unknown"),
      ),
    ),
    @app.ParamField::optional(
      "ambiguous_term",
      @app.param_string(
        "Static ambiguous text.",
        rdf_term=Some("https://example.org/vocab#ambig"),
      ),
    ),
  ])
  let dict_a = rdf_test_dict("ws-a", [
    rdf_test_concept(
      iri="https://example.org/vocab#tier",
      graph_id="urn:mc:dict:local",
      graph_name="Workspace A Dict",
      origin=Local,
      pref_label="Service Tier",
      definition="Gold/Silver SLA tier for Workspace A.",
    ),
    rdf_test_concept(
      iri="https://example.org/vocab#ambig",
      graph_id="urn:mc:dict:local",
      graph_name="Local",
      origin=Local,
      pref_label="Ambig",
      definition="First competing definition.",
    ),
    rdf_test_concept(
      iri="https://example.org/vocab#ambig",
      graph_id="urn:mc:dict:mount:org",
      graph_name="Org Mount",
      origin=Mount,
      pref_label="Ambig",
      definition="Second competing definition.",
    ),
  ])
  let dict_b = rdf_test_dict("ws-b", [
    rdf_test_concept(
      iri="https://example.org/vocab#tier",
      graph_id="urn:mc:dict:local",
      graph_name="Workspace B Dict",
      origin=Local,
      pref_label="Billing Tier",
      definition="Enterprise tier exclusively for Workspace B.",
    ),
  ])
  let unbound = @core.enrich_param_schema_with_rdf(nested_schema, None)
  let proj_a = @core.enrich_param_schema_with_rdf(nested_schema, Some(dict_a))
  let proj_b = @core.enrich_param_schema_with_rdf(nested_schema, Some(dict_b))
  let str_a = proj_a.to_json_schema().stringify()
  let str_b = proj_b.to_json_schema().stringify()
  @expect.expect_all(s => {
    // Unbound leaves schema completely unchanged.
    s.expect(unbound).to_equal(nested_schema)
    // Workspace A gets Workspace A's unique definition only.
    s
    .expect(str_a.contains("Gold/Silver SLA tier for Workspace A."))
    .to_be_true()
    s.expect(str_a.contains("Workspace B")).to_be_false()
    // Workspace B gets Workspace B's unique definition only.
    s
    .expect(str_b.contains("Enterprise tier exclusively for Workspace B."))
    .to_be_true()
    s.expect(str_b.contains("Workspace A")).to_be_false()
    // Missing and ambiguous terms fall back to static text untouched.
    s.expect(str_a.contains("Static missing text.")).to_be_true()
    s.expect(str_a.contains("First competing definition.")).to_be_false()
    s.expect(str_a.contains("Second competing definition.")).to_be_false()
    s.expect(str_a.contains("Static ambiguous text.")).to_be_true()
  })
}

///|
test "task 3.6 law: PreviewProductDraftRequest precondition schema, backward decode, and equality isolation" {
  let ws : @app.WorkspaceRef = {
    project: @app.ProjectId("urn:mc:proj:demo") catch {
      _ => panic()
    },
    workspace: @app.WorkspaceId("urn:mc:ws:demo") catch {
      _ => panic()
    },
  }
  let binding : @app.WorkspaceBindingStamp = {
    project: ws.project,
    workspace: ws.workspace,
    registered_root: "/repo",
    physical_root: "/repo",
    repo_identity: "git:/repo/.git",
    branch: Some("main"),
    head_tip: Some("abc123"),
    workspace_generation: 4L,
  }
  let mode : @app.ProductSaveMode = Create({
    kind: Product,
    bundle_dir: "kb/beta",
    document_path: "/product.md",
    bootstrap_bundle: true,
    title: "Beta",
    description: None,
    component_kind: None,
    version: None,
    versioning_strategy: None,
    lifecycle: None,
    owner: None,
    suite: None,
    member_products: [],
    parent_product: None,
    repositories: [],
    tags: [],
    charter: None,
    requirements: [],
    connections: [],
    depends_on: [],
    attributes: [],
  })
  let normal_req : @app.PreviewProductDraftRequest = {
    workspace: ws,
    mode,
    precondition: None,
  }
  let cond_alpha : @app.PreviewProductDraftRequest = {
    workspace: ws,
    mode,
    precondition: Some({
      binding,
      destination: CreateDestination(
        bundle_dir="kb/alpha",
        document_path="/products/alpha/product.md",
        bootstrap_bundle=false,
        bundle_exists=true,
        document_exists=false,
      ),
    }),
  }
  let cond_beta : @app.PreviewProductDraftRequest = {
    workspace: ws,
    mode,
    precondition: Some({
      binding,
      destination: CreateDestination(
        bundle_dir="kb/beta",
        document_path="/product.md",
        bootstrap_bundle=true,
        bundle_exists=false,
        document_exists=false,
      ),
    }),
  }
  // Normal JSON without `precondition` still decodes cleanly and omits the key.
  let normal_json = normal_req.to_json()
  let normal_rt : @app.PreviewProductDraftRequest = @json.from_json(normal_json)
  let cond_beta_json = cond_beta.to_json()
  let cond_beta_rt : @app.PreviewProductDraftRequest = @json.from_json(
    cond_beta_json,
  )
  let spec = match @app.find_tool_spec("preview_product_draft") {
    Some(s) => s
    None => fail("preview_product_draft must exist")
  }
  let v_normal = @app.validate_tool_input(spec.input_schema, normal_json)
  let v_cond = @app.validate_tool_input(spec.input_schema, cond_beta_json)
  @expect.expect_all(s => {
    s.expect(normal_json.stringify().contains("precondition")).to_be_false()
    s.expect(normal_rt).to_equal(normal_req)
    s.expect(cond_beta_rt).to_equal(cond_beta)
    // Distinct preconditions are NOT equal so cache entries cannot cross preconditions.
    s.expect(normal_req != cond_beta).to_be_true()
    s.expect(cond_alpha != cond_beta).to_be_true()
    s.expect(v_normal is Ok(_)).to_be_true()
    s.expect(v_cond is Ok(_)).to_be_true()
  })
}
