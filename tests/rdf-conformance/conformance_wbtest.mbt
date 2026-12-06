// The W3C conformance suites of the RDF readers (design RDF-5).

///|
/// The base IRI of the suite folders of `w3c/rdf-tests`.
let rdf_tests_base : String = "https://w3c.github.io/rdf-tests/rdf/rdf11/"

///|
/// The Turtle-family manifests, each a folder of `w3c/rdf-tests/rdf/rdf11`, with the number of tests at the
/// pinned commit. A change of the pin can change the numbers.
let turtle_family : ReadOnlyArray[(String, Int32)] = [
  ("rdf-n-triples", 70),
  ("rdf-n-quads", 87),
  ("rdf-turtle", 313),
  ("rdf-trig", 357),
]

///|
/// The RDF/XML manifest, a folder of `w3c/rdf-tests/rdf/rdf11`, with the number of tests at the pinned commit.
let rdf_xml_suites : ReadOnlyArray[(String, Int32)] = [("rdf-xml", 166)]

///|
/// The tests of the manifest of `suite`.
fn suite_tests(suite : String) -> Array[ManifestTest] raise {
  read_rdf_manifest(
    "rdf-tests/rdf/rdf11/\{suite}/manifest.ttl",
    "\{rdf_tests_base}\{suite}/",
  )
}

///|
/// Runs each manifest of `family` and fails with the list of the tests that did not pass.
fn run_family(family : ReadOnlyArray[(String, Int32)]) -> Unit raise {
  let problems : Array[String] = []
  for item in family {
    let (suite, count) = item
    let tests = suite_tests(suite)
    guard tests.length() == count else {
      fail("\{suite}: the manifest has \{tests.length()} tests, not \{count}")
    }
    let outcomes = tests.map(fn(t) { (t, run_test(t)) })
    println(summary(suite, outcomes.map(fn(o) { o.1 })))
    for e in exclusions {
      if e.manifest == suite {
        println("  excluded: \{e.test_name} (\{e.feature}): \{e.reason}")
      }
    }
    for item in outcomes {
      match item {
        (t, Failed(reason)) => problems.push("failed: \{t.id}: \{reason}")
        (t, ExcludedButPassed) =>
          problems.push(
            "excluded but passed: \{t.id} (remove it from `exclusions`)",
          )
        (_, Passed | Excluded) => ()
      }
    }
  }
  if problems.length() > 0 {
    fail("\{problems.length()} W3C tests did not pass:\n" + problems.join("\n"))
  }
}

///|
test "W3C RDF 1.1 Turtle family manifests" {
  run_family(turtle_family)
}

///|
test "W3C RDF 1.1 RDF/XML manifest" {
  run_family(rdf_xml_suites)
}

///|
test "exclusion that passes fails the suite" {
  let tests = suite_tests("rdf-turtle")
  guard tests.search_by(fn(t) { t.name == "turtle-syntax-file-01" })
    is Some(index) else {
    fail("turtle-syntax-file-01 is not in the manifest")
  }
  let test_case = tests[index]
  assert_true(run_test(test_case) is Passed)
  let table = [
    {
      manifest: "rdf-turtle",
      test_name: "turtle-syntax-file-01",
      feature: "Turtle grammar",
      reason: "a synthetic exclusion for this test",
    },
  ]
  assert_true(run_test(test_case, table~) is ExcludedButPassed)
  let other = [{ ..table[0], test_name: "turtle-syntax-file-02", }]
  assert_true(run_test(test_case, table=other) is Passed)
}

///|
test "summary counts each outcome" {
  assert_eq(
    summary("rdf-turtle", [
      Passed,
      Passed,
      Failed("x"),
      Excluded,
      ExcludedButPassed,
    ]),
    "rdf-turtle: 2 passed, 2 failed, 1 excluded",
  )
}

///|
test "the manifest reader maps the test types and the base" {
  let tests = suite_tests("rdf-turtle")
  assert_eq(tests.length(), 313)
  guard tests.search_by(fn(t) { t.name == "IRI_subject" }) is Some(index) else {
    fail("IRI_subject is not in the manifest")
  }
  let t = tests[index]
  assert_true(t.test_type is Eval)
  assert_true(t.format is Turtle)
  assert_eq(t.manifest, "rdf-turtle")
  assert_eq(t.action, "rdf-tests/rdf/rdf11/rdf-turtle/IRI_subject.ttl")
  assert_eq(t.result, Some("rdf-tests/rdf/rdf11/rdf-turtle/IRI_spo.nt"))
  assert_eq(
    t.base.as_str(),
    "https://w3c.github.io/rdf-tests/rdf/rdf11/rdf-turtle/IRI_subject.ttl",
  )
  assert_eq(
    t.id,
    "https://w3c.github.io/rdf-tests/rdf/rdf11/rdf-turtle/manifest.ttl#IRI_subject",
  )
}

///|
/// The test `name` of the RDF/XML manifest.
fn xml_test(name : String) -> ManifestTest raise {
  let tests = suite_tests("rdf-xml")
  guard tests.search_by(fn(t) { t.name == name }) is Some(index) else {
    fail("\{name} is not in the manifest")
  }
  tests[index]
}

///|
/// `text` with each line end `\n`. The vendored files can have `\r\n` or `\n`.
fn with_lf(text : String) -> String {
  text.replace_all(old="\r\n", new="\n")
}

///|
/// `text` with each line end `\r\n`.
fn with_crlf(text : String) -> String {
  with_lf(text).replace_all(old="\n", new="\r\n")
}

///|
test "an RDF/XML evaluation input with CRLF line ends gives the same dataset" {
  let t = xml_test("rdf-charmod-uris-test001")
  let text = with_lf(read_embedded(t.action))
  let crlf = with_crlf(text)
  assert_true(crlf != text)
  assert_true(!text.contains("\r"))
  assert_true(crlf.contains("\r\n"))
  let lf_data = @rdf.parse_rdf(text, RdfXml, base=t.base)
  let crlf_data = @rdf.parse_rdf(crlf, RdfXml, base=t.base)
  assert_true(lf_data.length() > 0)
  assert_true(@support.first_difference(crlf_data, lf_data) is None)
}

///|
/// The line of the RDF/XML error of `text`.
fn xml_error_line(text : String, base : @rdf.Iri) -> Int32 raise {
  let parsed : Result[@rdf.Dataset, @rdf.RdfParseError] = Ok(
    @rdf.parse_rdf(text, RdfXml, base~),
  ) catch {
    error => Err(error)
  }
  match parsed {
    Err(e) if is_error_of(e, RdfXml) => e.line()
    _ => fail("the input did not give an RDF/XML error")
  }
}

///|
test "an RDF/XML negative syntax input with CRLF line ends reports the same line" {
  let t = xml_test("rdf-containers-syntax-vs-schema-error001")
  let text = with_lf(read_embedded(t.action))
  let crlf = with_crlf(text)
  assert_true(crlf != text)
  let lf_line = xml_error_line(text, t.base)
  assert_true(lf_line > 1)
  assert_eq(xml_error_line(crlf, t.base), lf_line)
}
