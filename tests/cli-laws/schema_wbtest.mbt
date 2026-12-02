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
/// schemas use: `type`, `enum`, `minimum`, `required`, `properties` and
/// `items`. Unknown object fields are allowed, as the contract says.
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
  if s.get("enum") is Some(Array(allowed)) && !allowed.contains(value) {
    out.push("\{at}: \{value.stringify()} is not in the enum")
  }
  if s.get("minimum") is Some(Number(min, ..)) &&
    value is Number(d, ..) &&
    d < min {
    out.push("\{at}: \{d} is less than \{min}")
  }
  if value is Object(fields) {
    if s.get("required") is Some(Array(required)) {
      for key in required {
        if key is String(k) && !fields.contains(k) {
          out.push("\{at}: \{k} is missing")
        }
      }
    }
    let properties = match s.get("properties") {
      Some(Object(p)) => p
      _ => Map([])
    }
    for key, item in fields {
      match properties.get(key) {
        Some(p) => out.append(schema_problems(p, item, "\{at}.\{key}"))
        // The writer must not write a field that the schema does not declare.
        None => out.push("\{at}: \{key} is not in the schema")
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
