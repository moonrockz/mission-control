// Tests for the private parts of the prose term audit.

///|
fn wb_concept(
  label : String,
  alt_labels : Array[String],
  deprecated : Bool,
) -> @app.WireDictionaryConcept {
  {
    iri: "https://example.org/c",
    kind: Concept,
    source_graph: None,
    graph_id: "urn:mc:dict:local",
    graph_name: "Local Dictionary",
    origin: Local,
    access: ReadWrite,
    pref_label: label,
    definition: "",
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    deprecated,
    broader: [],
    narrower: [],
    related: [],
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "",
  }
}

///|
/// The audit labels of one concept of the wire.
fn wb_labels(concept : @app.WireDictionaryConcept) -> AuditLabels? {
  audit_labels_of(audit_terms([concept])[0])
}

///|
test "audit_labels_of keeps the labels that can give a finding" {
  let deprecated = wb_labels(wb_concept("CC#", ["Card No", "x", " PAN "], true))
  let synonyms = wb_labels(wb_concept("Ledger", ["Book", "y"], false))
  assert_true(
    deprecated
    is Some(
      DeprecatedLabels([("CC#", "cc#"), ("Card No", "card no"), ("PAN", "pan")]),
    ),
  )
  assert_true(
    synonyms is Some(AltLabels(pref_lower="ledger", alts=[("Book", "book")])),
  )
  assert_true(wb_labels(wb_concept("Key", [], false)) is None)
  assert_true(wb_labels(wb_concept("Key", ["k"], false)) is None)
  assert_true(wb_labels(wb_concept("K", [], true)) is None)
}
