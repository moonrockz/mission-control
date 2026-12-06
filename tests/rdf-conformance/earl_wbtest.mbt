// The EARL report of the conformance suite (design RDF-5).
//
// The report gives the result of this implementation for each test of the vendored copies of the W3C test files,
// at the commits that `w3c/LOCK.toml` pins. It is not an official W3C conformance report: the vendored files are
// a subset of the W3C suites, and a subset is a derivative work.

///|
/// The name of the environment variable that gives the version of the implementation to `EARL report is
/// written when asked`. The task `test:rdf-conformance` reads the version from `pkgs/rdf/moon.mod` and sets
/// the variable.
let earl_version_variable : String = "RDF_CONFORMANCE_EARL_VERSION"

///|
/// The line before the report in the output of the test that prints it.
let earl_begin : String = "-----BEGIN EARL REPORT-----"

///|
/// The line after the report in the output of the test that prints it.
let earl_end : String = "-----END EARL REPORT-----"

///|
let earl_ns : String = "http://www.w3.org/ns/earl#"

///|
/// The IRI of the implementation that the report describes.
let earl_subject : String = "https://github.com/moonrockz/mission-control/tree/main/pkgs/rdf"

///|
/// The IRI of the assertor of the report.
let earl_assertor : String = "https://github.com/moonrockz/mission-control"

///|
/// The commit that `LOCK.toml` records for the source `source`, for example `rdf-tests`. The lock has one
/// table `[sources.<source>]` for each source, and that table has the line `commit = "<sha>"`.
fn lock_commit(lock : String, source : String) -> String raise {
  let header = "[sources.\{source}]"
  let mut in_table = false
  for line in lock.split("\n") {
    let line = line.trim().to_owned()
    if line.has_prefix("[") {
      in_table = line == header
      continue
    }
    if in_table && line.has_prefix("commit = \"") && line.has_suffix("\"") {
      let sha = line["commit = \"".length():line.length() - 1].to_owned()
      guard sha.length() > 0 else { fail("the commit of \{source} is empty") }
      return sha
    }
  }
  fail("LOCK.toml has no commit for \{source}")
}

///|
/// The pinned commits of `w3c/rdf-tests` and `w3c/json-ld-api`, from the embedded lock file.
fn pinned_commits() -> (String, String) raise {
  let lock = read_embedded("LOCK.toml")
  (lock_commit(lock, "rdf-tests"), lock_commit(lock, "json-ld-api"))
}

///|
/// A Turtle string literal with the text `text`.
fn turtle_string(text : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for c in text {
    match c {
      '\\' => buf.write_string("\\\\")
      '"' => buf.write_string("\\\"")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(c)
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// A Turtle IRI reference with the IRI `text`. The report refuses an IRI that needs an escape.
fn turtle_iri(text : String) -> String raise {
  for c in text {
    if c.to_int() <= 0x20 ||
      c == '<' ||
      c == '>' ||
      c == '"' ||
      c == '{' ||
      c == '}' ||
      c == '|' ||
      c == '^' ||
      c == '`' ||
      c == '\\' {
      fail("the IRI <\{text}> has a character that Turtle needs to escape")
    }
  }
  "<\{text}>"
}

///|
/// The EARL outcome of `outcome`. An excluded test is `earl:inapplicable`, and a test that did not pass, or an
/// excluded test that passed, is `earl:failed`.
fn earl_outcome(outcome : Outcome) -> String {
  match outcome {
    Passed => "earl:passed"
    Failed(_) | ExcludedButPassed => "earl:failed"
    Excluded => "earl:inapplicable"
  }
}

///|
/// The text of the `earl:info` of the excluded test `test_case`, or `None` when the test is not excluded.
fn exclusion_info(test_case : ManifestTest) -> String? {
  for e in exclusions {
    if e.manifest == test_case.manifest && e.test_name == test_case.name {
      return Some("\{e.feature}: \{e.reason}")
    }
  }
  None
}

///|
/// The EARL report as Turtle, for the `results` of the suites: the name of the manifest, the test and its
/// outcome. It has one `earl:Assertion` for each result, and a `doap:Project` for the implementation with its
/// `version`. The comment and `dct:source` of the project name the pinned commits of the test suites.
fn earl_report(
  results : Array[(String, ManifestTest, Outcome)],
  version : String,
) -> String raise {
  let (rdf_tests_commit, json_ld_commit) = pinned_commits()
  let buf = StringBuilder()
  buf.write_string("@prefix earl: <\{earl_ns}> .\n")
  buf.write_string("@prefix doap: <http://usefulinc.com/ns/doap#> .\n")
  buf.write_string("@prefix dct: <http://purl.org/dc/terms/> .\n")
  buf.write_string(
    "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n\n",
  )
  let comment = "Results of moonrockz/rdf \{version} for the vendored copies of the W3C test files at w3c/rdf-tests commit \{rdf_tests_commit} and w3c/json-ld-api commit \{json_ld_commit}. The vendored files are a subset of the W3C test suites, so this is a derivative work and not an official W3C conformance report."
  buf.write_string(
    "\{turtle_iri(earl_subject)} a doap:Project, earl:TestSubject, earl:Software ;\n",
  )
  buf.write_string("  doap:name \"moonrockz/rdf\" ;\n")
  buf.write_string(
    "  doap:release [ doap:revision \{turtle_string(version)} ] ;\n",
  )
  buf.write_string(
    "  dct:source <https://github.com/w3c/rdf-tests/tree/\{rdf_tests_commit}>, <https://github.com/w3c/json-ld-api/tree/\{json_ld_commit}> ;\n",
  )
  buf.write_string("  rdfs:comment \{turtle_string(comment)} .\n\n")
  buf.write_string("\{turtle_iri(earl_assertor)} a earl:Assertor ;\n")
  buf.write_string(
    "  rdfs:label \"moonrockz/mission-control conformance suite\" .\n",
  )
  for item in results {
    let (_, test_case, outcome) = item
    buf.write_string("\n[] a earl:Assertion ;\n")
    buf.write_string("  earl:assertedBy \{turtle_iri(earl_assertor)} ;\n")
    buf.write_string("  earl:subject \{turtle_iri(earl_subject)} ;\n")
    buf.write_string("  earl:test \{turtle_iri(test_case.id)} ;\n")
    buf.write_string("  earl:mode earl:automatic ;\n")
    buf.write_string(
      "  earl:result [ a earl:TestResult ; earl:outcome \{earl_outcome(outcome)}",
    )
    if outcome is Excluded && exclusion_info(test_case) is Some(info) {
      buf.write_string(" ; earl:info \{turtle_string(info)}")
    }
    buf.write_string(" ] .\n")
  }
  buf.to_string()
}

///|
/// The results of all tests of the six manifests, with the exclusion table applied.
fn all_results() -> Array[(String, ManifestTest, Outcome)] raise {
  let results : Array[(String, ManifestTest, Outcome)] = []
  let suites : Array[(String, Array[ManifestTest])] = []
  for item in turtle_family {
    suites.push((item.0, suite_tests(item.0)))
  }
  for item in rdf_xml_suites {
    suites.push((item.0, suite_tests(item.0)))
  }
  suites.push(("toRdf", to_rdf_tests()))
  for item in suites {
    for test_case in item.1 {
      results.push((item.0, test_case, run_test(test_case)))
    }
  }
  results
}

///|
/// The number of tests of the six manifests at the pinned commits.
fn total_test_count() -> Int32 {
  let mut total = to_rdf_count
  for item in turtle_family {
    total += item.1
  }
  for item in rdf_xml_suites {
    total += item.1
  }
  total
}

///|
test "the lock gives the commit of each source" {
  let lock =
    #|[sources.a]
    #|repository = "https://example.org/a"
    #|commit = "aaaa"
    #|
    #|[sources.b]
    #|commit = "bbbb"
  assert_eq(lock_commit(lock, "a"), "aaaa")
  assert_eq(lock_commit(lock, "b"), "bbbb")
  assert_true(
    try {
      ignore(lock_commit(lock, "c"))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "the embedded lock gives the pinned commits" {
  let (rdf_tests_commit, json_ld_commit) = pinned_commits()
  assert_eq(rdf_tests_commit.length(), 40)
  assert_eq(json_ld_commit.length(), 40)
  assert_true(rdf_tests_commit.has_prefix("5d724d7"))
  assert_true(json_ld_commit.has_prefix("fd4f7eb"))
}

///|
test "a Turtle string escapes the quote, the backslash and the line end" {
  assert_eq(turtle_string("a\"b\\c\nd"), "\"a\\\"b\\\\c\\nd\"")
}

///|
test "EARL report parses and has one assertion per test" {
  let results = all_results()
  assert_eq(results.length(), total_test_count())
  assert_eq(results.length(), 1461)
  let report = earl_report(results, "9.8.7")
  let data = @rdf.parse_rdf(report, Turtle)
  let assertions = data.match_quads(
    predicate=Some(iri(rdf_ns + "type")),
    object=Some(IriObject(iri(earl_ns + "Assertion"))),
  )
  assert_eq(assertions.length(), total_test_count())
  // Each test has one assertion.
  let tests = data.match_quads(predicate=Some(iri(earl_ns + "test")))
  assert_eq(tests.length(), total_test_count())
  let ids : Map[String, Bool] = Map([])
  for q in tests {
    guard q.object() is IriObject(test_iri) else {
      fail("an earl:test that is not an IRI")
    }
    ids[test_iri.as_str()] = true
  }
  assert_eq(ids.length(), total_test_count())
  for item in results {
    assert_true(ids.contains(item.1.id), msg=item.1.id)
  }
  // The outcomes are the outcomes of the results.
  let passed = data.match_quads(
    predicate=Some(iri(earl_ns + "outcome")),
    object=Some(IriObject(iri(earl_ns + "passed"))),
  )
  let inapplicable = data.match_quads(
    predicate=Some(iri(earl_ns + "outcome")),
    object=Some(IriObject(iri(earl_ns + "inapplicable"))),
  )
  let failed = data.match_quads(
    predicate=Some(iri(earl_ns + "outcome")),
    object=Some(IriObject(iri(earl_ns + "failed"))),
  )
  assert_eq(
    passed.length(),
    results.iter().filter(fn(r) { r.2 is Passed }).count(),
  )
  assert_eq(
    inapplicable.length(),
    results.iter().filter(fn(r) { r.2 is Excluded }).count(),
  )
  assert_eq(
    failed.length(),
    results
    .iter()
    .filter(fn(r) { r.2 is Failed(_) || r.2 is ExcludedButPassed })
    .count(),
  )
  // The project has its name, its version and the pinned commits.
  let subject : @rdf.Subject = IriSubject(iri(earl_subject))
  guard object_of(data, subject, "http://usefulinc.com/ns/doap#name")
    is Some(LiteralObject(name)) else {
    fail("the project has no doap:name")
  }
  assert_eq(name.lexical(), "moonrockz/rdf")
  guard object_of(data, subject, "http://usefulinc.com/ns/doap#release")
    is Some(BlankObject(release)) else {
    fail("the project has no doap:release")
  }
  guard object_of(
      data,
      BlankSubject(release),
      "http://usefulinc.com/ns/doap#revision",
    )
    is Some(LiteralObject(revision)) else {
    fail("the release has no doap:revision")
  }
  assert_eq(revision.lexical(), "9.8.7")
  let (rdf_tests_commit, json_ld_commit) = pinned_commits()
  let sources = data
    .match_quads(
      subject=Some(subject),
      predicate=Some(iri("http://purl.org/dc/terms/source")),
    )
    .map(fn(q) { q.object() })
  assert_true(
    sources.contains(
      IriObject(
        iri("https://github.com/w3c/rdf-tests/tree/\{rdf_tests_commit}"),
      ),
    ),
  )
  assert_true(
    sources.contains(
      IriObject(
        iri("https://github.com/w3c/json-ld-api/tree/\{json_ld_commit}"),
      ),
    ),
  )
  guard object_of(data, subject, "http://www.w3.org/2000/01/rdf-schema#comment")
    is Some(LiteralObject(comment)) else {
    fail("the project has no rdfs:comment")
  }
  assert_true(
    comment.lexical().contains("not an official W3C conformance report"),
  )
  assert_true(comment.lexical().contains(rdf_tests_commit))
  assert_true(comment.lexical().contains(json_ld_commit))
}

///|
test "EARL report maps the outcomes" {
  let t = to_rdf_tests()[0]
  let report = earl_report(
    [("toRdf", t, Passed), ("toRdf", t, Failed("x")), ("toRdf", t, Excluded)],
    "1.0.0",
  )
  assert_true(report.contains("earl:outcome earl:passed"))
  assert_true(report.contains("earl:outcome earl:failed"))
  assert_true(report.contains("earl:outcome earl:inapplicable"))
  assert_false(report.contains("earl:outcome earl:passed ;"))
}

///|
/// Prints the EARL report between two marker lines, when the environment gives the version. The task
/// `test:rdf-conformance -- --earl <file>` sets the version, runs this test and writes the report to the file.
test "EARL report is written when asked" {
  guard @env.get_env_var(earl_version_variable) is Some(version) else { return }
  let report = earl_report(all_results(), version)
  println(earl_begin)
  println(report)
  println(earl_end)
}
