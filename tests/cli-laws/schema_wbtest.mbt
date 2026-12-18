///|
/// Release v0.14.0 wrote `delivery.run`, `delivery.parked_run` and `product`
/// on the line 0.1, and the command now writes them on the line 0.2 (design
/// REC-10). The `0.1.json` file of each type keeps the bytes of v0.14.0 for
/// the readers of the line 0.1. Each digest is the SHA-256 of
/// `git show v0.14.0:apps/cli/schemas/<type>/0.1.json`. `.gitattributes`
/// gives these files LF line ends on each system.
test "the 0.1 schemas of the delivery and product records keep the bytes of v0.14.0" {
  let pinned = [
    (
      "delivery.run", "f16dcc5879a2219be53afa76425196a462121c4ad15d9fd3b5618b5a566dce23",
    ),
    (
      "delivery.parked_run", "e4fdcf3e0917937029d89113fe679621980fa80354af48f792a797a7fd948f52",
    ),
    (
      "product", "cc392a8f3a719f14ddf794484852f8d67c2e388faa6c02ca498e23ca7f7c030b",
    ),
  ]
  // Each file whose bytes differ from v0.14.0, with its digest.
  let changed : Array[(String, String)] = []
  for item in pinned {
    let (key, digest) = item
    let path = "../apps/cli/schemas/\{key}/0.1.json"
    let bytes = @fs.read_file_to_bytes(path) catch {
      _ => abort("cannot read \{path}")
    }
    let actual = @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
    if actual != digest {
      changed.push((path, actual))
    }
  }
  assert_eq(changed, [])
}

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
/// schemas use: `type`, `const`, `enum`, `minimum`, `maximum`, `required`, `properties`,
/// `minProperties`, `maxProperties`, `additionalProperties`, `dependencies`
/// (a list of keys for a key), `oneOf`, `allOf` (`if` and `then`, see
/// `then_problems`), `items` and `maxItems`.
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
  if s.get("maximum") is Some(Number(max, ..)) &&
    value is Number(d, ..) &&
    d > max {
    out.push("\{at}: \{d} is greater than \{max}")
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
            // A partial oneOf branch can explicitly leave other properties to its parent.
            None if s.get("additionalProperties") is Some(True) => ()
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
  // A rule of `allOf` with `if` and `then` adds the rules of `then` when each
  // property of `if` holds.
  if value is Object(fields) && s.get("allOf") is Some(Array(rules)) {
    for rule in rules {
      guard rule is Object(r) &&
        r.get("if") is Some(condition) &&
        r.get("then") is Some(Object(then)) else {
        continue
      }
      if condition_holds(condition, fields) {
        out.append(then_problems(then, fields, at))
      }
    }
  }
  if value is Array(items) {
    if s.get("maxItems") is Some(Number(max, ..)) &&
      items.length().to_double() > max {
      out.push("\{at}: has more than \{max.to_int()} items")
    }
    if s.get("items") is Some(item_schema) {
      for i, item in items {
        out.append(schema_problems(item_schema, item, "\{at}[\{i}]"))
      }
    }
  }
  out
}

///|
/// The problems of the fields of an object against the `then` of a rule whose
/// condition holds: each key of `required` is present; the keys of `required`
/// in `not` are not all present; and each property of `properties` that is
/// present has no problem against its sub-schema. The properties of `then` add
/// rules to the properties of the schema, so a field that `then` does not name
/// is not a problem here (design REC-8).
fn then_problems(
  then : Map[String, Json],
  fields : Map[String, Json],
  at : String,
) -> Array[String] {
  let out = []
  if then.get("required") is Some(Array(required)) {
    for key in required {
      if key is String(k) && !fields.contains(k) {
        out.push("\{at}: \{k} is missing")
      }
    }
  }
  if then.get("not") is Some(Object(negated)) &&
    negated.get("required") is Some(Array(forbidden)) {
    let keys : Array[String] = []
    for key in forbidden {
      if key is String(k) {
        keys.push(k)
      }
    }
    if !keys.is_empty() && keys.iter().all(k => fields.contains(k)) {
      for k in keys {
        out.push("\{at}: \{k} is not allowed")
      }
    }
  }
  if then.get("properties") is Some(Object(properties)) {
    for key, property in properties {
      if fields.get(key) is Some(item) {
        out.append(schema_problems(property, item, "\{at}.\{key}"))
      }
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
test "the schema check reads then and maxItems" {
  let rule = @json.parse(
    (
      #|{"type":"object","properties":{"kind":{"type":"string"},"suite":{"type":"string"},"list":{"type":"array"}},"allOf":[{"if":{"required":["kind"],"properties":{"kind":{"const":"C"}}},"then":{"not":{"required":["suite"]},"properties":{"list":{"maxItems":0}}}}]}
    ),
  )
  let problems = (text : String) => {
    schema_problems(rule, @json.parse(text), "x")
  }
  let short = @json.parse(
    (
      #|{"type":"array","maxItems":1}
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(schema_problems(short, @json.parse("[1,2]"), "a"), label="maxItems")
    .to_equal(["a: has more than 1 items"])
    s
    .expect(
      schema_problems(short, @json.parse("[1]"), "a"),
      label="in maxItems",
    )
    .to_equal([])
    s
    .expect(problems("{\"kind\":\"C\",\"list\":[]}"), label="then holds")
    .to_equal([])
    s
    .expect(problems("{\"kind\":\"C\"}"), label="absent property of then")
    .to_equal([])
    s
    .expect(problems("{\"kind\":\"C\",\"suite\":\"s\"}"), label="not required")
    .to_equal(["x: suite is not allowed"])
    s
    .expect(problems("{\"kind\":\"C\",\"list\":[1]}"), label="property of then")
    .to_equal(["x.list: has more than 0 items"])
    s
    .expect(
      problems("{\"kind\":\"D\",\"suite\":\"s\",\"list\":[1]}"),
      label="condition does not hold",
    )
    .to_equal([])
  })
}

///|
/// The fields of a `product` payload before `member_products`, with `kind` and
/// the optional fields in `extra`.
fn product_payload(
  kind~ : String,
  extra~ : String = "",
  members~ : String = "[]",
  charter~ : String = "\"Missing\"",
  connections~ : String = "[]",
  components~ : String = "[]",
) -> Json {
  let text = "{\"project\":\"urn:mc:proj:demo-01234567\",\"workspace\":\"urn:mc:ws:demo-01234567\",\"kind\":\{kind},\"title\":\"t\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/p.md\"\{extra},\"member_products\":\{members},\"attributes\":[],\"charter\":\{charter},\"requirements\":[],\"connections\":\{connections},\"components\":\{components},\"problem_count\":0}"
  @json.parse(text) catch {
    _ => abort("not JSON: \{text}")
  }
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
test "the product schema enforces wrapper unions" {
  let schema = schema_of(ProductType)
  let item = "{\"title\":\"c\",\"description\":\"\",\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\",\"problem_count\":0"
  let suite = ",\"suite\":{\"title\":\"s\",\"bundle_label\":\"kb/x\",\"document_path\":\"/s.md\"}"
  let one_member = "[{\"title\":\"m\",\"bundle_label\":\"kb/x\",\"document_path\":\"/m.md\"}]"
  let example = @json.parse(
    (
      #|{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Suite","title":"Office","description":"Suite","bundle_label":"kb/office","document_path":"/suite.md","version":"365","versioning_strategy":{"Custom":"yearly"},"lifecycle":"Active","owner":"it","member_products":[{"title":"Word","bundle_label":"kb/office","document_path":"/word.md"}],"attributes":[{"key":"x-tier","value":"enterprise"}],"charter":{"Present":{"source":"InlineSection","title":"Office","body":"Charter body.","why_it_exists":"Reason"}},"requirements":[{"title":"v1","bundle_label":"kb/office","document_path":"/reqs/v1.md","version":"1.0.0","date":"2026-12-09","status":"stable"}],"connections":[{"target_title":"Auth","target_bundle":"kb/auth","target_path":"/product.md","target_kind":"Product","relation":"calls","protocol":"HTTPS"}],"components":[{"title":"Editor","description":"UI","bundle_label":"kb/office","document_path":"/editor.md","problem_count":0,"kind":"ui","lifecycle":"Active"}],"problem_count":1}
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(
      schema_problems(
        schema,
        product_payload(
          kind="\"product\"",
          extra=",\"versioning_strategy\":\"semver\",\"lifecycle\":\"active\"",
          charter="{\"status\":\"present\",\"source\":\"inline\",\"title\":\"t\",\"body\":\"b\"}",
          connections="[{\"target_title\":\"a\",\"target_bundle\":\"kb/x\",\"target_path\":\"a\",\"target_kind\":\"unresolved\",\"relation\":\"depends_on\"}]",
          components="[\{item},\"lifecycle\":\"active\"}]",
        ),
        "p",
      ),
      label="old product",
    )
    .to_equal([
      "p.kind: \"product\" is not in the enum", "p.versioning_strategy: matched 0 branches of oneOf, expected 1",
      "p.lifecycle: matched 0 branches of oneOf, expected 1", "p.charter: matched 0 branches of oneOf, expected 1",
      "p.connections[0].target_kind: \"unresolved\" is not in the enum", "p.components[0].lifecycle: matched 0 branches of oneOf, expected 1",
    ])
    s
    .expect(
      schema_problems(
        schema,
        product_payload(kind="\"Component\"", extra=suite),
        "p",
      ),
      label="component with a suite",
    )
    .to_equal(["p: suite is not allowed"])
    s
    .expect(
      schema_problems(
        schema,
        product_payload(kind="\"Component\"", members=one_member),
        "p",
      ),
      label="component with a member product",
    )
    .to_equal(["p.member_products: has more than 0 items"])
    s
    .expect(
      schema_problems(
        schema,
        product_payload(kind="\"Component\"", components="[\{item}}]"),
        "p",
      ),
      label="component with a component",
    )
    .to_equal(["p.components: has more than 0 items"])
    s
    .expect(schema_problems(schema, example, "p"), label="worked example")
    .to_equal([])
    s
    .expect(
      schema_problems(
        schema,
        product_payload(
          kind="\"Product\"",
          extra=suite +
            ",\"versioning_strategy\":\"DateBased\",\"lifecycle\":{\"Custom\":\"beta\"}",
          members=one_member,
          charter="{\"Present\":{\"source\":{\"LinkedDocument\":{\"bundle_label\":\"kb/x\",\"document_path\":\"/c.md\"}},\"title\":\"t\",\"body\":\"b\"}}",
          components="[\{item},\"versioning_strategy\":\"SemVer\"}]",
        ),
        "p",
      ),
      label="linked charter",
    )
    .to_equal([])
    s
    .expect(
      schema_problems(schema, product_payload(kind="\"Component\""), "p"),
      label="standalone component",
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

///|
fn sample_assessment() -> Json {
  let input =
    #|{"format":1,"files":[{"side":"candidate","repo":"trial","revision":"a","id":"urn:mc:res:01jf2m00000000000000000000","path":"a.mbt","language":"moonbit","package_name":"demo","targets":["js"],"text":"fn hello() { 1 }"}]}
  @analysis.Collection::parse(@utf8.encode(input)).assess() catch {
    e => abort(Show::to_string(e))
  }
}

///|
test "dry.report schema and reader agree on the assessment format and score" {
  let schema = schema_of(DryReportType)
  let valid = sample_assessment()
  let cases : Array[Json] = [
    Json::object({}),
    { "format": [] },
    { "format": 99, "change_score": 101 },
  ]
  guard valid is Object(data) else { fail("expected a source assessment") }
  for
    (field, bad) in (
      [
        ("format", 99),
        ("mode", "gate"),
        ("coverage", "unknown"),
        ("withheld", -1),
        ("change_score", 101),
        ("change_score", -1),
        ("change_score", 1.5),
        ("files", false),
      ] : Array[(String, Json)]) {
    let altered = data.copy()
    altered[field] = bad
    cases.push(Json::object(altered))
  }
  for report in cases {
    let payload : Json = { "assessment": report }
    assert_false(schema_problems(schema, payload, "dry.report").is_empty())
    let line = @output.Line::Line(DryReport(report)).to_text()
    let refused = try @output.Line::parse(line) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg=line)
  }
  for score in ([0, 100, Json::null()] : Array[Json]) {
    let altered = data.copy()
    altered["change_score"] = score
    let report = Json::object(altered)
    let line = @output.Line::Line(DryReport(report))
    assert_eq(schema_problems(schema, { "assessment": report }, "dry.report"), [])
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
}

///|
test "decision.replay schema and reader agree on replay evidence and verification variants" {
  let schema = schema_of(DecisionReplayType)
  for
    v in (
      [
        @app.DecisionReplayVerification::Verified,
        PolicyVersionMismatch(
          recorded="fnv1a64:0000000000000001",
          current="fnv1a64:0000000000000002",
        ),
        InputDigestMismatch(
          recorded="fnv1a64:0000000000000003",
          computed="fnv1a64:0000000000000004",
        ),
        VerdictDrift(details=["allow drifted"]),
      ] : Array[@app.DecisionReplayVerification]) {
    let rec : @output.Record = DecisionReplay({
      item_slug: Some("demo"),
      verification: v,
      evidence: {
        policy_id: "mc.decisions/1",
        policy_digest: "fnv1a64:1111111111111111",
        input_digest: "fnv1a64:2222222222222222",
        canonical_input_json: "{\"score\":95}",
        allow: true,
        advisory_only_dry: true,
        mandatory_checks: [],
        advisory_checks: [],
        blocking_reasons: [],
        advisory_reasons: [],
        reviews_summary: {
          configured: false,
          problem_count: 0,
          required_count: 0,
          satisfied_count: 0,
          pending_count: 0,
          blocked_count: 0,
          approvals_complete: true,
          effective_tier: 0,
          missing_approvals: [],
        },
      },
    })
    let line = @output.Line::Line(rec)
    guard line.to_json() is Object(obj) &&
      obj.get("decision.replay") is Some(payload) else {
      fail("expected decision.replay payload")
    }
    assert_eq(schema_problems(schema, payload, "decision.replay"), [])
    assert_eq(@output.Line::parse(line.to_text()), line)
  }
}

///|
test "work.actions schema requires exactly one of saved ID or preview reference" {
  let schema = schema_of(WorkActionsType)
  let id = @app.WorkItemRef("work-actions-" + "a".repeat(64))
  for saved in [true, false] {
    for preview in [true, false] {
      let record : @output.Record = WorkActions({
        id: if saved {
          Some(id)
        } else {
          None
        },
        actions: {
          url: "https://github.com/example/calendar/actions/runs/9001/attempts/1",
          repository_id: "12",
          run_id: "9001",
          attempt: "1",
          workflow_id: "8",
          name: "Calendar",
          head_sha: "a".repeat(40),
          status: "completed",
          conclusion: "failure",
          confirmation: if preview {
            Some("b".repeat(64))
          } else {
            None
          },
        },
        observed_at: @app.UnixMillis(42L),
        promotion: None,
        delivery: None,
      })
      assert_eq(
        schema_problems(schema, record.payload(), "work.actions").is_empty(),
        saved != preview,
      )
    }
  }
}

///|
test "planning.milestone 0.1 schema accepts older 0.1.0 records without counterparts and describes counterpart counts" {
  let schema = schema_of(PlanningMilestoneType)
  guard schema
    is {
      "properties": { "work": { "description": String(work_desc), .. }, .. },
      ..
    } else {
    fail("expected planning.milestone work description")
  }
  assert_true(work_desc.contains("counterpart"))
  let older_line =
    #|{"v":"0.1.0","planning.milestone":{"project":"urn:mc:proj:search-11223344","workspace":"urn:mc:ws:00000001","scope":"Private","document":{"title":"Self-corrections","name":"kb/plans:/self-corrections.md","bundle_label":"kb/plans","document_path":"/self-corrections.md"},"conditions":["One condition."],"products":[],"roadmaps":[],"status":"open","work":{"Counted":{"efforts":[],"work_items":1,"pull_requests":0,"merged_pull_requests":0}}}}
  let parsed = @output.Line::parse(older_line)
  guard parsed.record() is PlanningMilestone(record) else {
    fail("expected PlanningMilestone")
  }
  assert_eq(record.item.counterparts, [])
  guard @json.parse(older_line) is { "planning.milestone": payload, .. } else {
    fail("expected payload")
  }
  assert_eq(schema_problems(schema, payload, "planning.milestone"), [])
}
