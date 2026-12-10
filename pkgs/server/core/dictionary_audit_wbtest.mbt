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
    constraints: [],
    turtle: "",
    jsonld: "",
  }
}

///|
test "audit_terms_of keeps the terms that can give a finding" {
  let deprecated = audit_terms_of(
    wb_concept("CC#", ["Card No", "x", " PAN "], true),
  )
  let synonyms = audit_terms_of(wb_concept("Ledger", ["Book", "y"], false))
  assert_true(
    deprecated
    is Some(
      DeprecatedLabels([("CC#", "cc#"), ("Card No", "card no"), ("PAN", "pan")]),
    ),
  )
  assert_true(
    synonyms is Some(AltLabels(pref_lower="ledger", alts=[("Book", "book")])),
  )
  assert_true(audit_terms_of(wb_concept("Key", [], false)) is None)
  assert_true(audit_terms_of(wb_concept("Key", ["k"], false)) is None)
  assert_true(audit_terms_of(wb_concept("K", [], true)) is None)
}
