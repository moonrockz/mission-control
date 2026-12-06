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
/// The tests of the manifest of `suite`.
fn suite_tests(suite : String) -> Array[ManifestTest] raise {
  read_rdf_manifest(
    "rdf-tests/rdf/rdf11/\{suite}/manifest.ttl",
    "\{rdf_tests_base}\{suite}/",
  )
}

///|
test "W3C RDF 1.1 Turtle family manifests" {
  let problems : Array[String] = []
  for item in turtle_family {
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
