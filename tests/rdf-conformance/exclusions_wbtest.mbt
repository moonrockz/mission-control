// The W3C tests that the conformance suite does not require to pass.
//
// Each entry names the manifest, the test (its `mf:name`), the specification feature and the reason. The
// suite runs each excluded test too, and fails when an excluded test passes, so this table stays current.
//
// The Turtle-family manifests (rdf-n-triples, rdf-n-quads, rdf-turtle, rdf-trig) have no exclusions. The
// rdf-xml manifest excludes only the two tests whose expected result needs Exclusive XML Canonicalization of
// a `parseType="Literal"` value (design RDF-4). The toRdf manifest excludes only the tests whose option is
// outside JSON-LD 1.1 toRdf processing (design RDF-5): `specVersion` `json-ld-1.0`, `produceGeneralizedRdf`
// and `rdfDirection`. The name of a toRdf test is the fragment of its id (`te014`), because the `mf:name`
// values of that manifest are not unique. The feature of an entry is the option, and a test checks it. The last six
// entries have the option processingMode json-ld-1.0.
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
  {
    manifest: "toRdf",
    test_name: "te014",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "te026",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "te071",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "te115",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "te116",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter02",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter03",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter24",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter32",
    feature: "specVersion json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "t0118",
    feature: "produceGeneralizedRdf",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "te075",
    feature: "produceGeneralizedRdf",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tdi09",
    feature: "rdfDirection i18n-datatype",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tdi10",
    feature: "rdfDirection i18n-datatype",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tdi13",
    feature: "rdfDirection i18n-datatype",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tdi11",
    feature: "rdfDirection compound-literal",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tdi12",
    feature: "rdfDirection compound-literal",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  // The reader has no processingMode option and always runs in JSON-LD 1.1 mode. These tests need
  // json-ld-1.0 mode. They have none of the three options that the plan names, so the plan owner must confirm these six entries.
  {
    manifest: "toRdf",
    test_name: "tc029",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tep02",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter21",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ter42",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "tpi01",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
  {
    manifest: "toRdf",
    test_name: "ttn01",
    feature: "processingMode json-ld-1.0",
    reason: "outside JSON-LD 1.1 toRdf processing (design RDF-5)",
  },
]
