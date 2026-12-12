///|
/// The checked-in schema of a record type.
fn schema_of(t : @output.RecordType) -> Json {
  let path = "../apps/cli/schemas/\{t.key()}/\{t.version().line_name()}.json"
  @json.parse(@fs.read_file_to_string(path)) catch {
    _ => abort("cannot read \{path}")
  }
}

///|
fn json_type(value : Json) -> String {
  match value {
    Null => "null"
    True | False => "boolean"
    Number(d, ..) =>
      if d == d.to_int().to_double() {
        "integer"
      } else {
        "number"
      }
    String(_) => "string"
    Array(_) => "array"
    Object(_) => "object"
  }
}

///|
/// The problems of `value` against the subset of draft-07 that the record
/// schemas use: `type`, `const`, `enum`, `minimum`, `required`, `properties`,
/// `minProperties`, `maxProperties`, `additionalProperties`, `dependencies`
/// (a list of keys for a key), `oneOf`, `allOf` (`if`/`then`/`required`), and
/// `items`.
fn schema_problems(schema : Json, value : Json, at : String) -> Array[String] {
  let out = []
  guard schema is Object(s) else {
    return ["\{at}: the schema is not an object"]
  }
  match s.get("type") {
    Some(String(t)) => {
      let actual = json_type(value)
      if !(actual == t || (t == "number" && actual == "integer")) {
        out.push("\{at}: \{actual} is not \{t}")
        return out
      }
    }
    _ => ()
  }
  if s.get("const") is Some(expected) && value != expected {
    out.push("\{at}: \{value.stringify()} is not \{expected.stringify()}")
  }
  if s.get("enum") is Some(Array(allowed)) && !allowed.contains(value) {
    out.push("\{at}: \{value.stringify()} is not in the enum")
  }
  if s.get("minimum") is Some(Number(min, ..)) &&
    value is Number(d, ..) &&
    d < min {
    out.push("\{at}: \{d} is less than \{min}")
  }
  if value is Object(fields) {
    if s.get("minProperties") is Some(Number(min, ..)) &&
      fields.length().to_double() < min {
      out.push("\{at}: has fewer than \{min.to_int()} properties")
    }
    if s.get("maxProperties") is Some(Number(max, ..)) &&
      fields.length().to_double() > max {
      out.push("\{at}: has more than \{max.to_int()} properties")
    }
    if s.get("required") is Some(Array(required)) {
      for key in required {
        if key is String(k) && !fields.contains(k) {
          out.push("\{at}: \{k} is missing")
        }
      }
    }
    // A field of `dependencies` needs each field of its list.
    if s.get("dependencies") is Some(Object(dependencies)) {
      for key, needed in dependencies {
        guard fields.contains(key) && needed is Array(names) else { continue }
        for name in names {
          if name is String(n) && !fields.contains(n) {
            out.push("\{at}: \{key} needs \{n}")
          }
        }
      }
    }
    match s.get("properties") {
      Some(Object(properties)) =>
        for key, item in fields {
          match properties.get(key) {
            Some(p) => out.append(schema_problems(p, item, "\{at}.\{key}"))
            // The writer must not write a field that the schema does not declare.
            None => out.push("\{at}: \{key} is not in the schema")
          }
        }
      _ =>
        if s.get("additionalProperties") is Some(False) {
          for key, _ in fields {
            out.push("\{at}: \{key} is not in the schema")
          }
        }
    }
  }
  if s.get("oneOf") is Some(Array(branches)) {
    let mut matches = 0
    for branch in branches {
      if schema_problems(branch, value, at).is_empty() {
        matches += 1
      }
    }
    if matches != 1 {
      out.push("\{at}: matched \{matches} branches of oneOf, expected 1")
    }
  }
  // A rule of `allOf` with `if` and `then` adds the required keys of `then`
  // when each `const` of `if` holds.
  if value is Object(fields) && s.get("allOf") is Some(Array(rules)) {
    for rule in rules {
      guard rule is Object(r) &&
        r.get("if") is Some(condition) &&
        r.get("then") is Some(Object(then)) &&
        then.get("required") is Some(Array(required)) else {
        continue
      }
      if condition_holds(condition, fields) {
        for key in required {
          if key is String(k) && !fields.contains(k) {
            out.push("\{at}: \{k} is missing")
          }
        }
      }
    }
  }
  if value is Array(items) && s.get("items") is Some(item_schema) {
    for i, item in items {
      out.append(schema_problems(item_schema, item, "\{at}[\{i}]"))
    }
  }
  out
}

///|
/// True when each property of `condition` with a `const` has that value in `fields`.
fn condition_holds(condition : Json, fields : Map[String, Json]) -> Bool {
  guard condition is Object(c) &&
    c.get("properties") is Some(Object(properties)) else {
    return false
  }
  for key, property in properties {
    if property is Object(p) &&
      p.get("const") is Some(expected) &&
      fields.get(key) != Some(expected) {
      return false
    }
  }
  true
}

///|
test "every field of every schema has x-since" {
  @expect.expect_all(s => {
    for t in @output.record_types {
      guard schema_of(t) is Object(schema) &&
        schema.get("properties") is Some(Object(properties)) else {
        s.expect(t.key(), label="schema has properties").to_equal("")
        continue
      }
      for key, property in properties {
        s
        .expect(
          property is Object(p) && p.get("x-since") is Some(String(_)),
          label="\{t.key()}.\{key}",
        )
        .to_equal(true)
      }
    }
  })
}

///|
test "law: every written record matches the schema of its type" {
  let schemas = @output.record_types
    .iter()
    .map(t => (t.key(), schema_of(t)))
    .collect()
  @expect.for_all(
    (input : RecordCase) => {
      let record = input.record()
      let key = record.record_type().key()
      guard schemas.iter().find_first(p => p.0 == key) is Some((_, schema)) else {
        @expect.expect(key, label="schema").to_equal("a known record type")
        return
      }
      @expect.expect(schema_problems(schema, record.payload(), key)).to_equal([])
    },
    count=500,
    max_size=20,
    max_shrinks=200,
    seed=3005,
  )
}

///|
test "the schema check enforces wrapper unions and refuses legacy discriminator forms" {
  let problem_schema = schema_of(WorkspaceSourceProblemType)
  let legacy_problem = @json.parse(
    (
      #|{"workspace":"urn:mc:ws:payments-a1b2c3d4","kind":"discovery_limit_reached","strategy":"okf-scan","container":"workspace","limit":32,"limit_kind":"depth"}
    ),
  )
  assert_false(
    schema_problems(problem_schema, legacy_problem, "problem").is_empty(),
  )
  let missing_limit = @json.parse(
    (
      #|{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace"}}}
    ),
  )
  assert_eq(schema_problems(problem_schema, missing_limit, "problem"), [
    "problem.problem: matched 0 branches of oneOf, expected 1",
  ])
  let valid_problem = @json.parse(
    (
      #|{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"ConfigTooLarge":{"origin":"/code/mission-control.toml"}}}
    ),
  )
  assert_eq(schema_problems(problem_schema, valid_problem, "problem"), [])
  let workspace_schema = schema_of(WorkspaceType)
  let legacy_position = @json.parse(
    (
      #|{"id":"urn:mc:ws:docs-89abcdef","project":"urn:mc:proj:docs-01234567","name":"docs","backend":"git","folder":"Present","position":{"kind":"on_line","line":"main","revision":"0123456789abcdef0123456789abcdef01234567"},"path":"/work/docs","default":true}
    ),
  )
  assert_eq(schema_problems(workspace_schema, legacy_position, "workspace"), [
    "workspace.position: matched 0 branches of oneOf, expected 1",
  ])
}

///|
test "the schema of dictionary.write accepts each change in the wrapper form and refuses a flat action field" {
  let schema = schema_of(DictionaryWriteType)
  let stage = "https://mission-control.local/dict/stage"
  let changes : Array[@core.DictionaryChange] = [
    Add(iri=stage, label="Stage"),
    Alias(iri=stage, label="Stage", alt_label="workflow state"),
    Deprecate(iri=stage, label="Stage", replaced_by=None),
    Deprecate(
      iri=stage,
      label="Stage",
      replaced_by=Some("https://mission-control.local/dict/place"),
    ),
    Format(canonical=true),
    Format(canonical=false),
  ]
  for change in changes {
    let record = @output.Record::DictionaryWrite({
      file: ".mission-control/dictionary/local.ttl",
      changed: true,
      change,
    })
    assert_eq(schema_problems(schema, record.payload(), "write"), [])
  }
  let flat = @json.parse(
    (
      #|{"file":".mission-control/dictionary/local.ttl","changed":true,"action":"add","iri":"https://mission-control.local/dict/stage","label":"Stage"}
    ),
  )
  assert_false(schema_problems(schema, flat, "write").is_empty())
  let flat_in_change = @json.parse(
    (
      #|{"file":".mission-control/dictionary/local.ttl","changed":true,"change":{"action":"add","iri":"https://mission-control.local/dict/stage","label":"Stage"}}
    ),
  )
  assert_eq(schema_problems(schema, flat_in_change, "write"), [
    "write.change: matched 0 branches of oneOf, expected 1",
  ])
  let two_cases = @json.parse(
    (
      #|{"file":".mission-control/dictionary/local.ttl","changed":true,"change":{"Add":{"iri":"https://mission-control.local/dict/stage","label":"Stage"},"Format":{"canonical":true}}}
    ),
  )
  assert_eq(schema_problems(schema, two_cases, "write"), [
    "write.change: matched 0 branches of oneOf, expected 1",
  ])
  let check_without_canonical = @json.parse(
    (
      #|{"file":".mission-control/dictionary/local.ttl","changed":false,"change":{"Format":{}}}
    ),
  )
  assert_eq(schema_problems(schema, check_without_canonical, "write"), [
    "write.change: matched 0 branches of oneOf, expected 1",
  ])
}

///|
test "the schema of dictionary.finding needs a line number from 1" {
  let schema = schema_of(DictionaryFindingType)
  let line_zero = @json.parse(
    (
      #|{"file":"docs/guide.md","line":0,"label":"workflow state","kind":"NonPreferred","iri":"https://mission-control.local/dict/stage","excerpt":"A workflow state."}
    ),
  )
  assert_eq(schema_problems(schema, line_zero, "finding"), [
    "finding.line: 0 is less than 1",
  ])
  let wrong_kind = @json.parse(
    (
      #|{"file":"docs/guide.md","line":3,"label":"workflow state","kind":"non_preferred","iri":"https://mission-control.local/dict/stage","excerpt":"A workflow state."}
    ),
  )
  assert_false(schema_problems(schema, wrong_kind, "finding").is_empty())
}

///|
test "the schema of dictionary.finding has the preferred label and its IRI together, or none of the two" {
  let schema = schema_of(DictionaryFindingType)
  let finding = (extra : String) => {
    @json.parse(
      "{\"file\":\"docs/guide.md\",\"line\":3,\"label\":\"workflow state\",\"kind\":\"NonPreferred\",\"iri\":\"https://mission-control.local/dict/stage\",\"excerpt\":\"A workflow state.\"\{extra}}",
    )
  }
  let label =
    #|,"preferred":"Stage"
  let iri =
    #|,"preferred_iri":"https://mission-control.local/dict/stage"
  assert_eq(schema_problems(schema, finding(""), "finding"), [])
  assert_eq(schema_problems(schema, finding(label + iri), "finding"), [])
  assert_eq(schema_problems(schema, finding(label), "finding"), [
    "finding: preferred needs preferred_iri",
  ])
  assert_eq(schema_problems(schema, finding(iri), "finding"), [
    "finding: preferred_iri needs preferred",
  ])
  // The reader of the record refuses the same two records.
  for extra in [label, iri] {
    let line = "{\"v\":\"0.1.0\",\"dictionary.finding\":\{finding(extra).stringify()}}"
    let refused = try @output.Line::parse(line) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg=line)
  }
}

///|
test "the schema check finds a wrong field" {
  let schema = schema_of(SummaryType)
  let wrong = @json.parse(
    (
      #|{"errors":-1,"warnings":"x","info":0,"fails":true,"extra":1}
    ),
  )
  assert_eq(schema_problems(schema, wrong, "summary"), [
    "summary: checked is missing", "summary.errors: -1 is less than 0", "summary.warnings: string is not integer",
    "summary: extra is not in the schema",
  ])
}

///|
test "every workspace.source and workspace.source.problem variant matches its 0.3 schema" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-a1b2c3d4")
  let src_id = @app.SourceId("urn:mc:src:openspec-a1b2c3d4")
  let name = @app.SourceName("shared")
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml")
  let source_schema = schema_of(WorkspaceSourceType)
  let problem_schema = schema_of(WorkspaceSourceProblemType)
  let source_cases : Array[@app.WorkspaceSource] = [
    InTree({
      id: src_id,
      name,
      adapter: @app.AdapterId::openspec(),
      role: Intent,
      location: Subpath(@app.TreePath("openspec")),
      path: "/code/payments/openspec",
      access: ReadWrite,
      status: Available,
    }),
    InTree({
      id: src_id,
      name,
      adapter: @app.AdapterId("notes"),
      role: KnowledgeBase,
      location: WorkspaceRoot,
      path: "/code/payments",
      access: ReadWrite,
      status: EscapesWorkspace,
    }),
    InTree({
      id: src_id,
      name,
      adapter: @app.AdapterId::dictionary(),
      role: Dictionary,
      location: Subpath(@app.TreePath(".mission-control/dictionary")),
      path: "/code/payments/.mission-control/dictionary",
      access: ReadWrite,
      status: Unavailable("timed out"),
    }),
    Mounted(
      Resolved({
        id: src_id,
        name,
        kind: @app.MountKind::folder(),
        role: KnowledgeBase,
        target: "/org/pci-kb",
        resolved_path: "/org/pci-kb",
        access: ReadOnly,
        trust: UserMount,
        origin,
        status: Available,
      }),
    ),
    Mounted(
      Resolved({
        id: src_id,
        name,
        kind: @app.MountKind::folder(),
        role: Policy,
        target: "/org/missing",
        resolved_path: "/org/missing",
        access: ReadWrite,
        trust: SystemMount,
        origin,
        status: Missing,
      }),
    ),
    Mounted(
      Resolved({
        id: src_id,
        name,
        kind: @app.MountKind::folder(),
        role: Dictionary,
        target: "shared/glossary",
        resolved_path: "/code/payments/shared/glossary",
        access: ReadOnly,
        trust: ProjectMount,
        origin,
        status: Unavailable("is a file"),
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: Some(@app.MountKind::folder()),
        role: Some(KnowledgeBase),
        target: Some("../secrets"),
        trust: ProjectMount,
        origin,
        reason: InvalidPath(
          InvalidTreePath(text="../secrets", rule=PathTraversal),
        ),
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: Some(@app.MountKind::folder()),
        role: Some(Dictionary),
        target: Some("docs"),
        trust: LocalMount,
        origin,
        reason: WriteAccessNotAllowed,
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: Some(@app.MountKind::folder()),
        role: Some(Dictionary),
        target: Some("shared/link"),
        trust: ProjectMount,
        origin,
        reason: EscapesWorkspace,
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: Some(@app.MountKind::folder()),
        role: Some(KnowledgeBase),
        target: Some("local-kb"),
        trust: ProjectMount,
        origin,
        reason: ShadowsTrustedMount,
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: Some(@app.MountKind("s3")),
        role: Some(Policy),
        target: Some("policy"),
        trust: ProjectMount,
        origin,
        reason: UnknownMountKind(@app.MountKind("s3")),
      }),
    ),
    Mounted(
      Refused({
        id: src_id,
        name,
        kind: None,
        role: None,
        target: None,
        trust: ProjectMount,
        origin,
        reason: InvalidEntry("missing kind"),
      }),
    ),
    Bundle({
      id: src_id,
      name,
      kind: Okf(version="0.3"),
      container: Workspace,
      location: Subpath(@app.TreePath("kb/finance")),
      path: "/code/payments/kb/finance",
      access: ReadWrite,
      status: Available,
      found_by: [@app.StrategyId::okf_scan()],
    }),
    Bundle({
      id: src_id,
      name,
      kind: Folder,
      container: Mount(@app.SourceId("urn:mc:src:org-kb-0a1b2c3d")),
      location: Root,
      path: "/org/pci-kb",
      access: ReadOnly,
      status: EscapesContainer,
      found_by: [@app.StrategyId::declared(), @app.StrategyId::legacy()],
    }),
    Bundle({
      id: src_id,
      name,
      kind: Folder,
      container: Workspace,
      location: Subpath(@app.TreePath("docs")),
      path: "/code/payments/docs",
      access: ReadWrite,
      status: Unavailable("not a folder"),
      found_by: [@app.StrategyId::legacy()],
    }),
  ]
  for source in source_cases {
    let rec = @output.Record::WorkspaceSource({ workspace: ws_id, source, })
    let line = @output.Line::Line(rec)
    assert_eq(
      schema_problems(source_schema, rec.payload(), "workspace.source"),
      [],
    )
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
  let problem_cases : Array[@app.SourceProblem] = [
    ConfigReadFailed(origin~, reason="permission denied"),
    ConfigParseFailed(origin~, reason="syntax error"),
    ConfigTooLarge(origin~),
    InvalidMountName(origin~, name="Bad Name", rule=InvalidStart),
    InvalidBundleEntry(origin~, name="fx", reason="path is not relative"),
    InvalidDiscoverySetting(origin~, key="okf-scan", reason="is not a boolean"),
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Workspace,
      limit=Folders(8192),
    ),
    DiscoveryLimitReached(
      strategy=@app.StrategyId::okf_scan(),
      container=Mount(@app.SourceId("urn:mc:src:org-kb-0a1b2c3d")),
      limit=Depth(32),
    ),
    DiscoveryLimitReached(
      strategy=@app.StrategyId::legacy(),
      container=Workspace,
      limit=Names(64),
    ),
    DiscoveryScopeUnreadable(
      strategy=@app.StrategyId::legacy(),
      container=Mount(@app.SourceId("urn:mc:src:org-kb-0a1b2c3d")),
      reason="timed out",
    ),
  ]
  for problem in problem_cases {
    let rec = @output.Record::WorkspaceSourceProblem({
      workspace: ws_id,
      problem,
    })
    let line = @output.Line::Line(rec)
    assert_eq(
      schema_problems(problem_schema, rec.payload(), "workspace.source.problem"),
      [],
    )
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
}

///|
test "intent sync schemas enforce constructor-wrapper unions and structured partial_sync_failure" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-a1b2c3d4")
  let link : @app.WireSyncLink = {
    product_urn: "urn:mc:product:billing",
    intent_id: "billing-alerts",
    product_path: "kb/billing/alerts.md",
    portable_uri: "mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md",
    framework: @app.AdapterId::openspec(),
    target_workspace: "billing-service",
    origin_path: "openspec/changes/add-billing-alerts",
    product_fingerprint: "fnv1a64:0123456789abcdef",
    framework_fingerprint: "fnv1a64:fedcba9876543210",
  }
  let status_schema = schema_of(IntentSyncStatusType)
  let plan_schema = schema_of(IntentSyncPlanType)
  let conflict_schema = schema_of(IntentSyncConflictType)
  let result_schema = schema_of(IntentSyncResultType)
  let error_schema = schema_of(ErrorType)
  let drift_cases : Array[@app.WireDriftState] = [
    InSync,
    ProductChanged,
    FrameworkChanged,
    BothChanged,
    MissingProduct,
    MissingFramework,
    PeerWorkspaceUnavailable(
      uri=link.portable_uri,
      reason="target workspace is not checked out",
    ),
  ]
  for drift in drift_cases {
    let rec = @output.Record::IntentSyncStatus({
      workspace: ws_id,
      item: {
        link,
        drift,
        current_product_fingerprint: Some("fnv1a64:0123456789abcdef"),
        current_framework_fingerprint: None,
        product_exact_digest: Some("fnv1a64:0123456789abcdef:100"),
        framework_exact_digest: None,
        relocated_product_path: None,
        relocation_candidate: None,
      },
    })
    let line = @output.Line::Line(rec)
    assert_eq(schema_problems(status_schema, rec.payload(), "status"), [])
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
  let legacy_drift = @json.parse(
    (
      #|{"workspace":"urn:mc:ws:payments-a1b2c3d4","item":{"link":{"product_urn":"urn:mc:product:billing","intent_id":"billing-alerts","product_path":"kb/billing/alerts.md","portable_uri":"mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md","framework":"openspec","target_workspace":"billing-service","origin_path":"openspec/changes/add-billing-alerts","product_fingerprint":"fnv1a64:0123456789abcdef","framework_fingerprint":"fnv1a64:fedcba9876543210"},"drift":{"kind":"peer_workspace_unavailable","uri":"mc-intent:x","reason":"gone"}}}
    ),
  )
  assert_false(
    schema_problems(status_schema, legacy_drift, "status").is_empty(),
  )
  let plan_rec = @output.Record::IntentSyncPlan({
    workspace: ws_id,
    operation: "reconcile",
    link,
    drift: Some(BothChanged),
    draft_digest: Some("fnv1a64:7b2e19c4081a3d55:412"),
    product_exact_digest: Some("fnv1a64:0123456789abcdef:240"),
    framework_exact_digest: Some("fnv1a64:fedcba9876543210:518"),
    writes: [
      {
        workspace_role: FrameworkWorkspace,
        path: "openspec/changes/add-billing-alerts/proposal.md",
        write_kind: UpdateFile,
        content: "# Proposal\n",
      },
    ],
    expected_tokens: [
      {
        workspace_role: ProductWorkspace,
        path: "kb/billing/alerts.md",
        expected_digest: Some("fnv1a64:0123456789abcdef:240"),
      },
    ],
    approval_required: true,
    dry_run: true,
  })
  assert_eq(schema_problems(plan_schema, plan_rec.payload(), "plan"), [])
  let conflict_rec = @output.Record::IntentSyncConflict({
    workspace: ws_id,
    product_path: link.product_path,
    conflict: {
      section: Scope,
      summary: "Both sides modified scope",
      product_excerpt: "product",
      framework_excerpt: "framework",
    },
  })
  assert_eq(
    schema_problems(conflict_schema, conflict_rec.payload(), "conflict"),
    [],
  )
  let result_rec = @output.Record::IntentSyncResult({
    workspace: ws_id,
    operation: "reconcile",
    link,
    written_files: ["kb/billing/alerts.md"],
    draft_digest: Some("fnv1a64:7b2e19c4081a3d55:412"),
  })
  assert_eq(schema_problems(result_schema, result_rec.payload(), "result"), [])
  let partial_err = @output.Record::Error({
    message: "write failed on tasks.md",
    path: None,
    partial_sync_failure: Some({
      succeeded_files: ["proposal.md"],
      rolled_back_files: ["proposal.md"],
      remaining_files: ["tasks.md"],
      reason: "injected failure",
      recovery_action: "re-run intent sync after inspecting workspace",
    }),
  })
  assert_eq(schema_problems(error_schema, partial_err.payload(), "error"), [])
  assert_eq(
    @output.Line::parse(@output.Line::Line(partial_err).to_text()),
    @output.Line::Line(partial_err),
  )
}
