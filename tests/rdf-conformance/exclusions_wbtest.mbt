// The W3C tests that the conformance suite does not require to pass.
//
// Each entry names the manifest, the test (its `mf:name`), the specification feature and the reason. The
// suite runs each excluded test too, and fails when an excluded test passes, so this table stays current.
//
// The Turtle-family manifests (rdf-n-triples, rdf-n-quads, rdf-turtle, rdf-trig) have no exclusions. The
// rdf-xml manifest excludes only the two tests whose expected result needs Exclusive XML Canonicalization of
// a `parseType="Literal"` value (design RDF-4).
//
// The suite runs on all four targets (wasm, wasm-gc, js and native). The embedded test files do not make a
// target build fail.

///|
/// One excluded W3C test.
priv struct Exclusion {
  /// The name of the manifest, for example `rdf-xml`.
  manifest : String
  /// The `mf:name` of the test.
  test_name : String
  /// The specification feature that the test needs.
  feature : String
  /// Why the reader does not pass the test.
  reason : String
}

///|
/// The excluded W3C tests.
let exclusions : Array[Exclusion] = [
  {
    manifest: "rdf-xml",
    test_name: "xml-canon-test001",
    feature: "parseType Literal canonical form",
    reason: "reader does not apply Exclusive XML Canonicalization (design RDF-4)",
  },
  {
    manifest: "rdf-xml",
    test_name: "xml-canon-test002",
    feature: "parseType Literal canonical form",
    reason: "reader does not apply Exclusive XML Canonicalization (design RDF-4)",
  },
]
