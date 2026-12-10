// Unit tests for Group 1 contracts: `DictionaryGraphOrigin`, dictionary UI
// config, and `list_products` wire types and comparators.

///|
test "DictionaryGraphOrigin round-trips and legacy JSON infers origin from graph id" {
  let origins : Array[@app.DictionaryGraphOrigin] = [
    Local,
    Mount,
    Bundle,
    Intrinsic,
  ]
  for origin in origins {
    let decoded : @app.DictionaryGraphOrigin = @json.from_json(origin.to_json())
    assert_eq(decoded, origin)
  }
  let raw_intrinsic =
    #|{"id":"urn:mc:dict:intrinsic","name":"Intrinsic","access":"ReadOnly","origin_path":"intrinsic","concept_count":8}
  let legacy_intrinsic : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_intrinsic),
  )
  assert_eq(legacy_intrinsic.origin, Intrinsic)
  let raw_local =
    #|{"id":"urn:mc:dict:local","name":"Local","access":"ReadWrite","origin_path":".mission-control/dictionary","concept_count":0}
  let legacy_local : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_local),
  )
  assert_eq(legacy_local.origin, Local)
  let raw_mount =
    #|{"id":"urn:mc:dict:mount:org","name":"org","access":"ReadOnly","origin_path":"/org","concept_count":1}
  let legacy_mount : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_mount),
  )
  assert_eq(legacy_mount.origin, Mount)
  let raw_bundle =
    #|{"id":"urn:mc:src:kb-1","name":"kb/finance","access":"ReadOnly","origin_path":"kb/finance","concept_count":1}
  let legacy_bundle : @app.WireDictionaryGraph = @json.from_json(
    @json.parse(raw_bundle),
  )
  assert_eq(legacy_bundle.origin, Bundle)
}

///|
test "SaveUiConfigRequest supports dictionary-only save and rejects empty save" {
  let dict_only : @app.SaveUiConfigRequest = {
    workspace: None,
    scope: User,
    nav_panel: None,
    panels: None,
    dictionary: Some({ show_intrinsic: Some(true), }),
  }
  let json_text = dict_only.to_json().stringify()
  assert_false(json_text.contains("nav_panel"))
  assert_false(json_text.contains("panels"))
  let decoded : @app.SaveUiConfigRequest = @json.from_json(
    @json.parse(json_text),
  )
  assert_eq(decoded, dict_only)
  let raw_empty =
    #|{"scope":"User"}
  let empty_ok : Bool = try {
    let _ : @app.SaveUiConfigRequest = @json.from_json(@json.parse(raw_empty))
    true
  } catch {
    _ => false
  }
  assert_false(empty_ok)
  let raw_legacy_ui =
    #|{"nav_panel":"LeftNav","source_kind":"Default","scopes":[],"problems":[]}
  let legacy_ui : @app.WorkspaceUiConfig = @json.from_json(
    @json.parse(raw_legacy_ui),
  )
  assert_eq(legacy_ui.dictionary, { show_intrinsic: false, })
  assert_eq(legacy_ui.dictionary_source_kind, Default)
  assert_eq(legacy_ui.dictionary_source_origin, None)
}

///|
test "WorkspaceProducts available and unavailable replies round-trip through JSON" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:01jf2k00000000000000000001")
  let comp : @app.DeclaredComponent = {
    title: "ledger",
    description: "Accounting ledger service",
    bundle_label: "kb/billing",
    document_path: "/ledger/component.md",
    access: ReadWrite,
    kind: Some("service"),
    version: Some("1.2.0"),
    versioning_strategy: Some(SemVer),
    lifecycle: Some(Active),
    owner: Some("finance-team"),
    repositories: ["https://github.com/org/billing"],
    attributes: [{ key: "x-tier", value: "core", }],
    charter: Present({
      source: InlineSection,
      title: "ledger",
      body: "Maintains immutable ledger entries.",
      why_it_exists: Some("Single source of truth for money movement."),
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    requirements: [
      {
        title: "Ledger v1",
        bundle_label: "kb/billing",
        document_path: "/ledger/reqs/v1.md",
        version: Some("1.0.0"),
        date: Some("2026-12-09"),
        status: Some("stable"),
      },
    ],
    connections: [
      {
        target_title: "auth",
        target_bundle: "kb/auth",
        target_path: "/component.md",
        target_kind: Component,
        relation: "calls",
        protocol: Some("gRPC"),
        description: Some("Verifies service tokens"),
      },
    ],
    problem_count: 0,
  }
  let prod : @app.DeclaredProduct = {
    kind: Suite,
    title: "Microsoft Office",
    description: "Productivity suite",
    bundle_label: "kb/office",
    document_path: "/suite.md",
    access: ReadOnly,
    version: Some("365"),
    versioning_strategy: Some(Custom("annual")),
    lifecycle: Some(Active),
    owner: Some("workplace-it"),
    repositories: [],
    tags: ["office"],
    suite: None,
    member_products: [
      { title: "Word", bundle_label: "kb/office", document_path: "/word.md", },
    ],
    attributes: [
      { key: "x-license-tier", value: "enterprise", },
      { key: "x-subscription", value: "Office 365", },
    ],
    charter: Present({
      source: LinkedDocument(
        bundle_label="kb/office",
        document_path="/charter.md",
      ),
      title: "Office Charter",
      body: "Integrated office apps.",
      why_it_exists: None,
      who_it_serves: None,
      what_it_does_not_do: None,
    }),
    requirements: [],
    connections: [],
    components: [comp],
    problem_count: 1,
  }
  let available : @app.WorkspaceProducts = Available({
    workspace: ws_id,
    products: [prod],
    standalone_components: [],
    findings: [
      {
        rule: "charter-recommended-section",
        severity: Info,
        bundle_label: "kb/office",
        document_path: "/charter.md",
        message: "Charter omits recommended section `Why it exists`.",
      },
    ],
    problems: [],
  })
  let decoded_avail : @app.WorkspaceProducts = @json.from_json(
    @json.parse(available.to_json().stringify()),
  )
  assert_eq(decoded_avail, available)
  let unavailable : @app.WorkspaceProducts = Unavailable("workspace not found")
  let decoded_unavail : @app.WorkspaceProducts = @json.from_json(
    @json.parse(unavailable.to_json().stringify()),
  )
  assert_eq(decoded_unavail, unavailable)
  assert_true(@app.server_commands.contains("list_products"))
}

///|
test "ProductRequirementDoc::compare orders mixed SemVer and non-SemVer transitively" {
  let mk = (version : String?, date : String?) => {
    (
      {
        title: "Req",
        bundle_label: "kb/a",
        document_path: "/r.md",
        version,
        date,
        status: None,
      } : @app.ProductRequirementDoc)
  }
  let v210 = mk(Some("2.10.0"), None)
  let v22 = mk(Some("2.2.0"), None)
  let v215 = mk(Some("2.15"), None)
  assert_true(v210.compare(v22) < 0)
  assert_true(v22.compare(v215) < 0)
  assert_true(v210.compare(v215) < 0)
  let valid_new = mk(None, Some("2026-12-09"))
  let valid_old = mk(None, Some("2026-11-01"))
  let invalid_date = mk(None, Some("Dec 2026"))
  assert_true(valid_new.compare(valid_old) < 0)
  assert_true(valid_old.compare(invalid_date) < 0)
  assert_true(valid_new.compare(invalid_date) < 0)
  // Calendar month lengths and leap years are validated consistently with ProductProfile.
  assert_true(@app.is_valid_iso_date("2024-02-29"))
  assert_false(@app.is_valid_iso_date("2026-02-29"))
  assert_false(@app.is_valid_iso_date("2026-04-31"))
  let jan_valid = mk(None, Some("2026-01-15"))
  let feb_invalid = mk(None, Some("2026-02-31"))
  assert_true(jan_valid.compare(feb_invalid) < 0)
}

///|
test "product wire DTOs reject negative problem_count and empty Custom values" {
  assert_eq(@app.VersioningStrategy::of_text("  "), None)
  assert_eq(@app.ProductLifecycle::of_text(""), None)
  let bad_strat : @app.VersioningStrategy? = Some(
    @json.from_json(@json.parse("{\"Custom\":\"   \"}")),
  ) catch {
    _ => None
  }
  assert_true(bad_strat is None)
  let bad_lc : @app.ProductLifecycle? = Some(
    @json.from_json(@json.parse("{\"Custom\":\"\"}")),
  ) catch {
    _ => None
  }
  assert_true(bad_lc is None)
  let bad_comp_json =
    #|{"title":"A","description":"","bundle_label":"kb/a","document_path":"/c.md","access":"read-write","repositories":[],"attributes":[],"charter":"Missing","requirements":[],"connections":[],"problem_count":-1}
  let bad_comp : @app.DeclaredComponent? = Some(
    @json.from_json(@json.parse(bad_comp_json)),
  ) catch {
    _ => None
  }
  assert_true(bad_comp is None)
}
