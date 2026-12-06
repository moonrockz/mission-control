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
