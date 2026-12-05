// Unit and boundary tests for `moonrockz/rdf`.

///|
fn iri_rule(raw : String) -> IriRule? {
  try {
    ignore(Iri(raw))
    None
  } catch {
    InvalidIri(rule~, ..) => Some(rule)
  }
}

///|
test "Iri smart constructor validates scheme and characters" {
  let ok = Iri("https://org.example/glossary#CreditCardNumber")
  let urn = Iri("urn:mc:graph:payments-local")
  @expect.expect_all(s => {
    s
    .expect(ok.as_str())
    .to_equal("https://org.example/glossary#CreditCardNumber")
    s.expect(urn.as_str()).to_equal("urn:mc:graph:payments-local")
    s.expect(iri_rule("")).to_equal(Some(Empty))
    s.expect(iri_rule("no-scheme")).to_equal(Some(MissingScheme))
    s.expect(iri_rule("1bad:foo")).to_equal(Some(InvalidScheme))
    s
    .expect(iri_rule("https://example.org/a b"))
    .to_equal(Some(IllegalCharacter))
  })
}

///|
test "Turtle and JSON-LD round-trip SKOS concepts with SHACL constraints" {
  let graph = NamedGraph(Iri("urn:mc:graph:pci"))
  let pan = Iri("https://org.example/pci#PAN")
  let masked = Iri("https://org.example/pci#MaskedPAN")
  let concept = SkosConcept(
    iri=pan,
    graph~,
    pref_label="Credit Card Number",
    definition="Primary account number identifying a \"cardholder\" account.",
    alt_labels=["CC#", "PAN"],
    deprecated=false,
    narrower=[masked],
    constraints=[MinLength(13), MaxLength(19), Pattern("^[0-9]{13,19}$")],
  )
  let ds = Dataset(concept_to_quads(concept))
  let triples = ds.triples_in(graph)

  let ttl = serialize_turtle(triples)
  let from_ttl = parse_turtle(ttl, graph~)

  let jld = serialize_jsonld(triples)
  let from_jld = parse_jsonld(jld, graph~)

  let extracted_ttl = extract_skos_concepts(from_ttl)
  let extracted_jld = extract_skos_concepts(from_jld)

  @expect.expect_all(s => {
    s.expect(from_ttl).to_equal(ds)
    s.expect(from_jld).to_equal(ds)
    s.expect(extracted_ttl.length()).to_equal(1)
    s.expect(extracted_ttl[0]).to_equal(concept)
    s.expect(extracted_jld.length()).to_equal(1)
    s.expect(extracted_jld[0]).to_equal(concept)
  })
}

///|
test "parse_turtle reports undeclared prefix with 1-based line number" {
  let err_line : Int32? = try {
    ignore(parse_turtle("\nunknown:Foo a skos:Concept .\n"))
    None
  } catch {
    UndeclaredPrefix(line~, prefix="unknown") => Some(line)
    _ => None
  }
  @expect.expect(err_line).to_equal(Some(2))
}
