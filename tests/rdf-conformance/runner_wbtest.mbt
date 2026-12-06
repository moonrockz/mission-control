// Runs one W3C test and counts the outcomes of a manifest.

///|
/// The outcome of one W3C test.
priv enum Outcome {
  Passed
  /// The test did not pass. The text tells why.
  Failed(String)
  /// The test is in the exclusion table and did not pass.
  Excluded
  /// The test is in the exclusion table but passed. The suite fails, so that the table stays current.
  ExcludedButPassed
}

///|
/// Whether `error` is the parse error of `format`.
fn is_error_of(error : @rdf.RdfParseError, format : @rdf.RdfFormat) -> Bool {
  match (error, format) {
    (Turtle(_), Turtle)
    | (TriG(_), TriG)
    | (NTriples(_), NTriples)
    | (NQuads(_), NQuads)
    | (JsonLd(_), JsonLd)
    | (RdfXml(_), RdfXml) => true
    _ => false
  }
}

///|
fn graph_text(graph : @rdf.GraphName) -> String {
  match graph {
    DefaultGraph => "the default graph"
    NamedGraph(i) => "<\{i.as_str()}>"
    BlankGraph(b) => "_:\{b.as_str()}"
  }
}

///|
fn describe(error : @rdf.RdfParseError) -> String {
  "line \{error.line()}: \{error.message()}"
}

///|
/// Runs `test_case` and gives its outcome. A test in `table` gives `Excluded`, or `ExcludedButPassed` when it passes.
fn run_test(
  test_case : ManifestTest,
  table~ : ArrayView[Exclusion] = exclusions,
) -> Outcome {
  let outcome = check(test_case)
  let excluded = table
    .iter()
    .any(fn(e) {
      e.manifest == test_case.manifest && e.test_name == test_case.name
    })
  match (excluded, outcome) {
    (true, Passed) => ExcludedButPassed
    (true, _) => Excluded
    (false, _) => outcome
  }
}

///|
/// The outcome of `test_case` without the exclusion table.
fn check(test_case : ManifestTest) -> Outcome {
  let text = read_embedded(test_case.action) catch {
    error => return Failed("\{error}")
  }
  let parsed : Result[@rdf.Dataset, @rdf.RdfParseError] = Ok(
    @rdf.parse_rdf(text, test_case.format, base=test_case.base),
  ) catch {
    error => Err(error)
  }
  match (test_case.test_type, parsed) {
    (PositiveSyntax, Ok(_)) => Passed
    (PositiveSyntax | Eval, Err(error)) =>
      Failed("the reader raised an error: \{describe(error)}")
    (NegativeSyntax | NegativeEval, Ok(_)) =>
      Failed("the reader read the action, but the test expects a parse error")
    (NegativeSyntax | NegativeEval, Err(error)) =>
      if is_error_of(error, test_case.format) {
        Passed
      } else {
        Failed(
          "the reader raised the error of another format: \{describe(error)}",
        )
      }
    (Eval, Ok(actual)) =>
      check_eval(test_case, actual) catch {
        error => Failed("\{error}")
      }
  }
}

///|
/// The outcome of an evaluation test whose action gave `actual`: the dataset must be isomorphic to the
/// expected result, and each graph of the expected result must survive a round trip through `serialize_turtle`.
fn check_eval(test_case : ManifestTest, actual : @rdf.Dataset) -> Outcome raise {
  guard test_case.result is Some(result) else {
    return Failed("the evaluation test has no mf:result")
  }
  guard @rdf.RdfFormat::of_path(result) is Some(result_format) else {
    return Failed("\{result} has no known format")
  }
  let result_text = read_embedded(result)
  let expected = @rdf.parse_rdf(result_text, result_format) catch {
    error =>
      return Failed("the expected result does not parse: \{describe(error)}")
  }
  if @support.first_difference(actual, expected) is Some(difference) {
    return Failed(
      "the dataset is not isomorphic to the expected result (a is the action, b is \{result}): \{difference}",
    )
  }
  for graph in expected.graph_names() {
    let triples = expected.triples_in(graph)
    let written = @rdf.serialize_turtle(triples)
    let reread = @rdf.parse_rdf(written, Turtle, graph~) catch {
      error =>
        return Failed(
          "the Turtle writer output of graph \{graph_text(graph)} does not parse: \{describe(error)}\n\{written}",
        )
    }
    let want = @rdf.Dataset::from_triples(triples.iter().collect(), graph~)
    if @support.first_difference(reread, want) is Some(difference) {
      return Failed(
        "the Turtle writer round trip of graph \{graph_text(graph)} is not isomorphic (a is the read output, b is the expected graph): \{difference}\n\{written}",
      )
    }
  }
  Passed
}

///|
/// The line of the report for `manifest`: `<manifest>: <p> passed, <f> failed, <e> excluded`. An excluded
/// test that passed counts as failed.
fn summary(manifest : String, outcomes : ArrayView[Outcome]) -> String {
  let mut passed = 0
  let mut failed = 0
  let mut excluded = 0
  for outcome in outcomes {
    match outcome {
      Passed => passed += 1
      Failed(_) | ExcludedButPassed => failed += 1
      Excluded => excluded += 1
    }
  }
  "\{manifest}: \{passed} passed, \{failed} failed, \{excluded} excluded"
}
