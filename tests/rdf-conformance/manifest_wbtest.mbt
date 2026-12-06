// Reads the W3C RDF test manifests (`manifest.ttl`) from the embedded files.

///|
/// The kind of a W3C test. The manifest gives it with `rdf:type`.
priv enum TestType {
  /// The reader must read the action without an error.
  PositiveSyntax
  /// The reader must refuse the action with its parse error.
  NegativeSyntax
  /// The dataset of the action must be isomorphic to the result.
  Eval
  /// The reader must refuse the action.
  NegativeEval
}

///|
/// One test of a W3C manifest.
priv struct ManifestTest {
  /// The IRI of the test in the manifest.
  id : String
  /// The `mf:name` of the test.
  name : String
  /// The name of the manifest, for example `rdf-turtle`.
  manifest : String
  test_type : TestType
  /// The format of the action file.
  format : @rdf.RdfFormat
  /// The path of the action file under `tests/rdf-conformance/w3c/`.
  action : String
  /// The path of the expected result under `tests/rdf-conformance/w3c/`, for an evaluation test.
  result : String?
  /// The base IRI of the action: the URL of the action file.
  base : @rdf.Iri
  /// The `expectErrorCode` of a JSON-LD negative test: the error code that the reader must give.
  expect_error : String?
  /// The options of a JSON-LD test, or `None` for a test of another suite.
  json_ld : JsonLdOptions?
}

///|
/// The `option` object of a JSON-LD `toRdf` test, as far as the conformance suite uses it. The base IRI
/// option is in `ManifestTest::base`.
priv struct JsonLdOptions {
  /// `option.specVersion`: the version of JSON-LD that the test needs.
  spec_version : String?
  /// `option.processingMode`.
  processing_mode : String?
  /// `option.produceGeneralizedRdf`.
  produce_generalized_rdf : Bool
  /// `option.rdfDirection`.
  rdf_direction : String?
  /// The path under `tests/rdf-conformance/w3c/` of the file that `option.expandContext` names.
  expand_context : String?
}

///|
/// The text of the embedded file at `path` (see `embedded.generated.mbt`), or a failure when the file is not
/// embedded.
fn read_embedded(path : String) -> String raise {
  match embedded_text(path) {
    Some(text) => text
    None =>
      fail(
        "\{path} is not embedded. Run 'mise run rdf:tests:embed' after a change of the suites.",
      )
  }
}

///|
let mf : String = "http://www.w3.org/2001/sw/DataAccess/tests/test-manifest#"

///|
let rdf_ns : String = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

///|
let rdft : String = "http://www.w3.org/ns/rdftest#"

///|
fn iri(text : String) -> @rdf.Iri raise {
  @rdf.Iri(text) catch {
    _ => fail("`\{text}` is not an IRI")
  }
}

///|
fn subject_text(subject : @rdf.Subject) -> String {
  match subject {
    IriSubject(i) => "<\{i.as_str()}>"
    BlankSubject(b) => "_:\{b.as_str()}"
  }
}

///|
/// The single object of `subject` and `predicate`, or `None`.
fn object_of(
  data : @rdf.Dataset,
  subject : @rdf.Subject,
  predicate : String,
) -> @rdf.ObjectTerm? raise {
  let quads = data.match_quads(
    subject=Some(subject),
    predicate=Some(iri(predicate)),
  )
  match quads.length() {
    0 => None
    1 => Some(quads[0].object())
    _ => fail("\{subject_text(subject)} has more than one <\{predicate}>")
  }
}

///|
/// The test type and the format of a type IRI such as `rdft:TestTurtleEval`.
fn parse_test_type(type_iri : String) -> (TestType, @rdf.RdfFormat)? {
  guard type_iri.has_prefix(rdft + "Test") else { return None }
  let rest = type_iri[(rdft + "Test").length():].to_owned()
  let formats : Array[(String, @rdf.RdfFormat)] = [
    ("NTriples", NTriples),
    ("NQuads", NQuads),
    ("Turtle", Turtle),
    ("Trig", TriG),
    ("XML", RdfXml),
  ]
  let types : Array[(String, TestType)] = [
    ("PositiveSyntax", PositiveSyntax),
    ("NegativeSyntax", NegativeSyntax),
    ("Eval", Eval),
    ("NegativeEval", NegativeEval),
  ]
  for format in formats {
    for kind in types {
      if rest == format.0 + kind.0 {
        return Some((kind.1, format.1))
      }
    }
  }
  None
}

///|
/// The path under `tests/rdf-conformance/w3c/` of a file IRI of the manifest. `base` is the IRI of the folder
/// of the manifest and `folder` is its path.
fn file_path(file_iri : String, base : String, folder : String) -> String raise {
  guard file_iri.has_prefix(base) else {
    fail("<\{file_iri}> is not in the folder of the manifest <\{base}>")
  }
  "\{folder}/\{file_iri[base.length():]}"
}

///|
/// The tests of the manifest at `path` (under `tests/rdf-conformance/w3c/`), in the order of `mf:entries`.
/// `base` is the URL of the folder of the manifest, with a final `/`. The base of each test is the URL of its
/// action file, as the manifest requires.
fn read_rdf_manifest(path : String, base : String) -> Array[ManifestTest] raise {
  guard path.rev_split_once("/") is Some((folder_view, file_name)) else {
    fail("\{path} has no folder")
  }
  let folder = folder_view.to_owned()
  let manifest = match folder.rev_split_once("/") {
    Some((_, last)) => last.to_owned()
    None => folder
  }
  let manifest_iri = base + file_name.to_owned()
  let manifest_text = read_embedded(path)
  let manifest_base = iri(manifest_iri)
  let data = @rdf.parse_rdf(manifest_text, Turtle, base=manifest_base) catch {
    error => fail("\{path}: line \{error.line()}: \{error.message()}")
  }
  let entries = manifest_entries(data, manifest_iri) catch {
    Failure(message) => fail("\{path}: \{message}")
    error => fail("\{path}: \{error}")
  }
  let tests : Array[ManifestTest] = []
  for entry in entries {
    tests.push(read_entry(data, entry, base~, folder~, manifest~))
  }
  tests
}

///|
/// The entries of the `mf:entries` list of the manifest `manifest_iri` in `data`, in list order.
///
/// The Turtle reader under test also reads the manifests, so a reader defect must not hide tests. Thus the
/// walk fails when the manifest has no list, when a cell has no `rdf:first` IRI or no `rdf:rest`, when the
/// list has a cycle or has a test twice, and when the number of entries is not the number of subjects that
/// have an `rdft:Test...` type.
fn manifest_entries(
  data : @rdf.Dataset,
  manifest_iri : String,
) -> Array[@rdf.Iri] raise {
  let entries : Array[@rdf.Iri] = []
  let seen_entries : Map[String, Bool] = Map([])
  let seen_cells : Map[String, Bool] = Map([])
  guard object_of(data, IriSubject(iri(manifest_iri)), mf + "entries")
    is Some(first_cell) else {
    fail("<\{manifest_iri}> has no mf:entries")
  }
  let mut node = first_cell
  while true {
    let cell : @rdf.Subject = match node {
      IriObject(i) if i.as_str() == rdf_ns + "nil" => break
      IriObject(i) => IriSubject(i)
      BlankObject(b) => BlankSubject(b)
      LiteralObject(_) => fail("a literal in the list of entries")
    }
    let cell_text = subject_text(cell)
    guard !seen_cells.contains(cell_text) else {
      fail("the list of entries has a cycle at \{cell_text}")
    }
    seen_cells[cell_text] = true
    guard object_of(data, cell, rdf_ns + "first") is Some(IriObject(entry)) else {
      fail("the list cell \{cell_text} has no rdf:first IRI")
    }
    guard !seen_entries.contains(entry.as_str()) else {
      fail("the test <\{entry.as_str()}> is twice in the list of entries")
    }
    seen_entries[entry.as_str()] = true
    entries.push(entry)
    guard object_of(data, cell, rdf_ns + "rest") is Some(rest) else {
      fail(
        "the list cell \{cell_text} has no rdf:rest, so the list does not end with rdf:nil",
      )
    }
    node = rest
  }
  let typed = typed_test_count(data)
  guard entries.length() == typed else {
    fail(
      "the list has \{entries.length()} entries, but \{typed} subjects have an rdft:Test type",
    )
  }
  entries
}

///|
/// The number of subjects in `data` with an `rdf:type` whose IRI starts with `rdft:Test`.
fn typed_test_count(data : @rdf.Dataset) -> Int32 raise {
  let subjects : Map[String, Bool] = Map([])
  for q in data.match_quads(predicate=Some(iri(rdf_ns + "type"))) {
    if q.object() is IriObject(t) && t.as_str().has_prefix(rdft + "Test") {
      subjects[subject_text(q.subject())] = true
    }
  }
  subjects.length()
}

///|
/// The test at `entry` of a manifest.
fn read_entry(
  data : @rdf.Dataset,
  entry : @rdf.Iri,
  base~ : String,
  folder~ : String,
  manifest~ : String,
) -> ManifestTest raise {
  let subject : @rdf.Subject = IriSubject(entry)
  let id = entry.as_str()
  let mut kind : (TestType, @rdf.RdfFormat)? = None
  for
    q in data.match_quads(
      subject=Some(subject),
      predicate=Some(iri(rdf_ns + "type")),
    ) {
    if q.object() is IriObject(t) && parse_test_type(t.as_str()) is Some(k) {
      kind = Some(k)
    }
  }
  guard kind is Some((test_type, format)) else {
    fail("<\{id}> has no known test type")
  }
  guard object_of(data, subject, mf + "name") is Some(LiteralObject(name)) else {
    fail("<\{id}> has no mf:name")
  }
  guard object_of(data, subject, mf + "action") is Some(IriObject(action)) else {
    fail("<\{id}> has no mf:action")
  }
  let result = match object_of(data, subject, mf + "result") {
    Some(IriObject(r)) => Some(file_path(r.as_str(), base, folder))
    Some(_) => fail("<\{id}> has an mf:result that is not an IRI")
    None => None
  }
  {
    id,
    name: name.lexical(),
    manifest,
    test_type,
    format,
    action: file_path(action.as_str(), base, folder),
    result,
    base: action,
    expect_error: None,
    json_ld: None,
  }
}

///|
/// The text of the failure of `manifest_entries` for the Turtle manifest `text`, or the entries when it does
/// not fail.
fn entries_outcome(text : String) -> String {
  try {
    let data = @rdf.parse_rdf(text, Turtle)
    let entries = manifest_entries(data, "http://x.example/m")
    "entries: " + entries.map(fn(e) { e.as_str() }).join(" ")
  } catch {
    Failure(message) => "failure: \{message}"
    error => "error: \{error}"
  }
}

///|
let synthetic_prefixes : String =
  #|@prefix mf: <http://www.w3.org/2001/sw/DataAccess/tests/test-manifest#> .
  #|@prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .
  #|@prefix rdft: <http://www.w3.org/ns/rdftest#> .
  #|<http://x.example/m#a> a rdft:TestTurtleEval .
  #|<http://x.example/m#b> a rdft:TestTurtleEval .
  #|<http://x.example/m> mf:entries _:c1 .
  #|_:c1 rdf:first <http://x.example/m#a> .
  #|

///|
test "the manifest list gives its entries in order" {
  assert_eq(
    entries_outcome(
      synthetic_prefixes +
      "_:c1 rdf:rest _:c2 .\n_:c2 rdf:first <http://x.example/m#b> ; rdf:rest rdf:nil .\n",
    ),
    "entries: http://x.example/m#a http://x.example/m#b",
  )
}

///|
test "a list cell without rdf:rest fails the manifest" {
  let outcome = entries_outcome(
    synthetic_prefixes +
    "_:c1 rdf:rest _:c2 .\n_:c2 rdf:first <http://x.example/m#b> .\n",
  )
  assert_true(outcome.has_prefix("failure: "), msg=outcome)
  assert_true(outcome.contains("rdf:rest"), msg=outcome)
}

///|
test "a cyclic list fails the manifest" {
  let outcome = entries_outcome(
    synthetic_prefixes +
    "_:c1 rdf:rest _:c2 .\n_:c2 rdf:first <http://x.example/m#b> ; rdf:rest _:c1 .\n",
  )
  assert_true(outcome.has_prefix("failure: "), msg=outcome)
  assert_true(outcome.contains("cycle"), msg=outcome)
}

///|
test "a list shorter than the typed tests fails the manifest" {
  let outcome = entries_outcome(
    synthetic_prefixes + "_:c1 rdf:rest rdf:nil .\n",
  )
  assert_true(outcome.has_prefix("failure: "), msg=outcome)
  assert_true(outcome.contains("1 entries"), msg=outcome)
  assert_true(outcome.contains("2 subjects"), msg=outcome)
}

///|
test "a test twice in the list fails the manifest" {
  let outcome = entries_outcome(
    synthetic_prefixes +
    "_:c1 rdf:rest _:c2 .\n_:c2 rdf:first <http://x.example/m#a> ; rdf:rest rdf:nil .\n",
  )
  assert_true(outcome.has_prefix("failure: "), msg=outcome)
  assert_true(outcome.contains("twice"), msg=outcome)
}

///|
/// The base IRI of the JSON-LD API tests (`baseIri` of the `toRdf` manifest).
let json_ld_base : String = "https://w3c.github.io/json-ld-api/tests/"

///|
/// The IRI of the `toRdf` manifest. The test IRIs are `#t...` fragments of it, as in the W3C JSON-LD
/// implementation reports.
let to_rdf_manifest_iri : String = "https://w3c.github.io/json-ld-api/tests/toRdf-manifest"

///|
/// The folder of the vendored JSON-LD API tests under `tests/rdf-conformance/w3c/`.
let json_ld_folder : String = "json-ld-api/tests"

///|
/// The number of tests in the `toRdf` manifest at the pinned commit. A change of the pin can change it.
let to_rdf_count : Int32 = 468

///|
/// The string at `key` of `object`, `None` when it has no such key.
fn json_string(
  object : Map[String, Json],
  key : String,
  owner : String,
) -> String? raise {
  match object.get(key) {
    None => None
    Some(String(text)) => Some(text)
    Some(_) => fail("\{owner} has a \{key} that is not a string")
  }
}

///|
/// The `@type` strings of the JSON object `object`.
fn json_types(object : Map[String, Json]) -> Array[String] {
  match object.get("@type") {
    Some(String(text)) => [text]
    Some(Array(items)) =>
      items
      .iter()
      .filter_map(fn(item) {
        match item {
          String(text) => Some(text)
          _ => None
        }
      })
      .collect()
    _ => []
  }
}

///|
/// The number of objects in `json`, at any depth, with the type `jld:ToRDFTest`. This count is independent of
/// the `sequence` array, so a manifest that has a test outside the array fails the cross-check.
fn typed_to_rdf_count(json : Json) -> Int32 {
  match json {
    Object(object) => {
      let mut count = if json_types(object).contains("jld:ToRDFTest") {
        1
      } else {
        0
      }
      for _, value in object {
        count += typed_to_rdf_count(value)
      }
      count
    }
    Array(items) => {
      let mut count = 0
      for item in items {
        count += typed_to_rdf_count(item)
      }
      count
    }
    _ => 0
  }
}

///|
/// The path under `tests/rdf-conformance/w3c/` of the file that the manifest names with `reference`, a path
/// relative to the base IRI of the manifest.
fn json_ld_path(reference : String) -> String {
  "\{json_ld_folder}/\{reference}"
}

///|
/// The tests of the JSON-LD `toRdf` manifest, in the order of `sequence`. The manifest is read with the plain
/// JSON reader, not with the JSON-LD reader under test, so that a reader defect cannot hide a test.
///
/// The read fails when the number of entries is not `to_rdf_count`, when it is not the number of objects with
/// the type `jld:ToRDFTest`, when an id is twice in the manifest, or when an entry lacks a field that its type
/// needs. The `name` of a test is the fragment of its id (`te014`), because the `name` entries of the
/// manifest are not unique.
fn to_rdf_tests() -> Array[ManifestTest] raise {
  let path = "\{json_ld_folder}/toRdf-manifest.jsonld"
  let json = @json.parse(read_embedded(path)) catch {
    error => fail("\{path}: \{error}")
  }
  guard json is Object(root) else { fail("\{path} is not a JSON object") }
  guard json_string(root, "baseIri", path) is Some(base_text) &&
    base_text == json_ld_base else {
    fail("\{path}: baseIri is not \{json_ld_base}")
  }
  guard root.get("sequence") is Some(Array(entries)) else {
    fail("\{path} has no sequence")
  }
  let typed = typed_to_rdf_count(json)
  guard entries.length() == typed else {
    fail(
      "the sequence has \{entries.length()} entries, but \{typed} objects have the type jld:ToRDFTest",
    )
  }
  guard entries.length() == to_rdf_count else {
    fail("the manifest has \{entries.length()} tests, not \{to_rdf_count}")
  }
  let seen : Map[String, Bool] = Map([])
  let tests : Array[ManifestTest] = []
  for entry in entries {
    guard entry is Object(object) else {
      fail("a sequence entry is not an object")
    }
    let test_case = read_to_rdf_entry(object)
    guard !seen.contains(test_case.id) else {
      fail("the test <\{test_case.id}> is twice in the sequence")
    }
    seen[test_case.id] = true
    tests.push(test_case)
  }
  tests
}

///|
/// The test of one entry of the `toRdf` sequence.
fn read_to_rdf_entry(object : Map[String, Json]) -> ManifestTest raise {
  guard json_string(object, "@id", "a sequence entry") is Some(fragment) &&
    fragment.has_prefix("#") else {
    fail("a sequence entry has no id that is a fragment")
  }
  let name = fragment[1:].to_owned()
  let id = to_rdf_manifest_iri + fragment
  guard json_string(object, "input", id) is Some(input) else {
    fail("<\{id}> has no input")
  }
  let types = json_types(object)
  let expect = json_string(object, "expect", id)
  let expect_error = json_string(object, "expectErrorCode", id)
  let test_type = if types.contains("jld:PositiveEvaluationTest") {
    guard expect is Some(_) && expect_error is None else {
      fail(
        "<\{id}> is an evaluation test and needs expect and no expectErrorCode",
      )
    }
    TestType::Eval
  } else if types.contains("jld:NegativeEvaluationTest") {
    guard expect is None && expect_error is Some(_) else {
      fail("<\{id}> is a negative test and needs expectErrorCode and no expect")
    }
    TestType::NegativeEval
  } else if types.contains("jld:PositiveSyntaxTest") {
    guard expect is None && expect_error is None else {
      fail("<\{id}> is a syntax test and has no expect and no expectErrorCode")
    }
    TestType::PositiveSyntax
  } else {
    fail("<\{id}> has no known test type")
  }
  let mut base_text = json_ld_base + input
  let mut options = {
    spec_version: None,
    processing_mode: None,
    produce_generalized_rdf: false,
    rdf_direction: None,
    expand_context: None,
  }
  match object.get("option") {
    None => ()
    Some(Object(option)) => {
      if json_string(option, "base", id) is Some(base) {
        base_text = base
      }
      let produce = match option.get("produceGeneralizedRdf") {
        None => false
        Some(True) => true
        Some(False) => false
        Some(_) =>
          fail("<\{id}> has a produceGeneralizedRdf that is not a boolean")
      }
      options = {
        spec_version: json_string(option, "specVersion", id),
        processing_mode: json_string(option, "processingMode", id),
        produce_generalized_rdf: produce,
        rdf_direction: json_string(option, "rdfDirection", id),
        expand_context: json_string(option, "expandContext", id).map(
          json_ld_path,
        ),
      }
    }
    Some(_) => fail("<\{id}> has an option that is not an object")
  }
  {
    id,
    name,
    manifest: "toRdf",
    test_type,
    format: JsonLd,
    action: json_ld_path(input),
    result: expect.map(json_ld_path),
    base: iri(base_text),
    expect_error,
    json_ld: Some(options),
  }
}
