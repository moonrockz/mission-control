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
/// `minProperties`, `maxProperties`, `additionalProperties`, `oneOf`, `allOf`
/// (`if`/`then`/`required`), and `items`.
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
  // when each property of `if` holds.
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
/// True when each property of `condition` is in `fields`, and its value has no
/// problem against the sub-schema of the property, such as a `const`.
fn condition_holds(condition : Json, fields : Map[String, Json]) -> Bool {
  guard condition is Object(c) &&
    c.get("properties") is Some(Object(properties)) else {
    return false
  }
  for key, property in properties {
    guard fields.get(key) is Some(value) &&
      schema_problems(property, value, key).is_empty() else {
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
test "the delivery schemas enforce wrapper unions" {
  let run_schema = schema_of(DeliveryRunType)
  let parked_schema = schema_of(DeliveryParkedRunType)
  let problems = (schema, text : String, at : String) => {
    schema_problems(schema, @json.parse(text), at)
  }
  @expect.expect_all(s => {
    s
    .expect(
      problems(
        run_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"a","kind":"campaign","health":"off_plan","branch":"a","tasks":[],"size":{"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"state":"none"}}
        ),
        "run",
      ),
      label="old delivery.run",
    )
    .to_equal([
      "run.kind: \"campaign\" is not in the enum", "run.health: \"off_plan\" is not in the enum",
      "run.pull_request: matched 0 branches of oneOf, expected 1",
    ])
    s
    .expect(
      problems(
        run_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"a","kind":"Campaign","health":"OffPlan","branch":"a","tasks":[],"size":{"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Open":{"number":121,"title":"t","draft":false,"url":"u","head_branch":"a"}}}
        ),
        "run",
      ),
      label="Open with head_branch",
    )
    .to_equal(["run.pull_request: matched 0 branches of oneOf, expected 1"])
    s
    .expect(
      problems(
        run_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"a","kind":"Campaign","health":"OffPlan","branch":"a","tasks":[],"size":{"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":{"Open":{"number":121,"title":"t","draft":false,"url":"u"}}}
        ),
        "run",
      ),
      label="Open",
    )
    .to_equal([])
    s
    .expect(
      problems(
        parked_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":"merged","merged_pull_request":96}
        ),
        "parked",
      ),
      label="old delivery.parked_run",
    )
    .to_equal([
      "parked.reason: matched 0 branches of oneOf, expected 1", "parked: merged_pull_request is not in the schema",
    ])
    s
    .expect(
      problems(
        parked_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"add-x","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":5}}
        ),
        "parked",
      ),
      label="merged change with no branch",
    )
    .to_equal(["parked: branch is missing"])
    s
    .expect(
      problems(
        parked_schema,
        (
          #|{"project":"urn:mc:proj:docs-01234567","name":"add-docx-format-adapter","last_commit_at":"2026-11-25T10:00:00.000Z","reason":"Idle"}
        ),
        "parked",
      ),
      label="idle change on the base",
    )
    .to_equal([])
  })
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
