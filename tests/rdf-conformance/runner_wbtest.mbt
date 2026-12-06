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
/// The documents for the remote contexts of the JSON-LD tests: each vendored `.jsonld` file of the JSON-LD
/// API tests, at its URL under `https://w3c.github.io/json-ld-api/tests/`.
fn json_ld_context_documents() -> @rdf.ContextDocuments {
  let pairs : Array[(String, String)] = []
  let prefix = json_ld_folder + "/"
  for path in embedded_paths() {
    if path.has_prefix(prefix) &&
      path.has_suffix(".jsonld") &&
      embedded_text(path) is Some(text) {
      pairs.push((json_ld_base + path[prefix.length():].to_owned(), text))
    }
  }
  @rdf.ContextDocuments(pairs)
}

///|
let json_ld_contexts : @rdf.ContextDocuments = json_ld_context_documents()

///|
/// Reads the action text of `test_case` with its base IRI. The readers of the other formats ignore the
/// context documents of the JSON-LD suite and `expand_context`.
fn read_action(
  test_case : ManifestTest,
  text : String,
  expand_context : String?,
) -> @rdf.Dataset raise @rdf.RdfParseError {
  @rdf.parse_rdf(
    text,
    test_case.format,
    base=test_case.base,
    contexts=json_ld_contexts,
    expand_context?,
  )
}

///|
/// The outcome of `test_case` without the exclusion table.
fn check(test_case : ManifestTest) -> Outcome {
  let text = read_embedded(test_case.action) catch {
    error => return Failed("\{error}")
  }
  let expand_context = match test_case.json_ld {
    Some({ expand_context: Some(path), .. }) =>
      Some(read_embedded(path) catch { error => return Failed("\{error}") })
    _ => None
  }
  let parsed : Result[@rdf.Dataset, @rdf.RdfParseError] = Ok(
    read_action(test_case, text, expand_context),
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
        match (test_case.expect_error, error) {
          (Some(code), JsonLd(Processing(code=actual, ..))) if actual != code =>
            Failed(
              "the reader raised the error code `\{actual}`, but the test expects `\{code}`: \{describe(error)}",
            )
          _ => Passed
        }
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
  check_jsonld_round_trip(expected)
}

///|
/// The outcome of the JSON-LD writer round trip for the default graph of `expected`: the output of
/// `serialize_jsonld` must parse to a dataset that is isomorphic to the graph. The writer supports the default
/// graph only.
fn check_jsonld_round_trip(expected : @rdf.Dataset) -> Outcome {
  let triples = expected.triples_in(DefaultGraph)
  let written = @rdf.serialize_jsonld(triples)
  let reread = @rdf.parse_rdf(written, JsonLd) catch {
    error =>
      return Failed(
        "the JSON-LD writer output of the default graph does not parse: \{describe(error)}\n\{written}",
      )
  }
  let want = @rdf.Dataset::from_triples(triples.iter().collect())
  if @support.first_difference(reread, want) is Some(difference) {
    return Failed(
      "the JSON-LD writer round trip of the default graph is not isomorphic (a is the read output, b is the expected graph): \{difference}\n\{written}",
    )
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
