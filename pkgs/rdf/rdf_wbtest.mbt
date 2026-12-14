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
test "serialize_turtle writes a full IRI for a local name that Turtle does not allow" {
  // PN_LOCAL cannot start with `-`. It can start with a digit, and it can
  // have `-` after the first character.
  let ds = parse_rdf(
    (
      #|<http://www.w3.org/2004/02/skos/core#-legacy> <http://www.w3.org/2004/02/skos/core#note> "a" .
      #|<http://www.w3.org/2004/02/skos/core#1st> <http://www.w3.org/2004/02/skos/core#a-b> "b" .
    ),
    RdfFormat::NTriples,
  )
  let ttl = serialize_turtle(ds.triples_in(DefaultGraph))
  @expect.expect_all(s => {
    s.expect(parse_turtle(ttl)).to_equal(ds)
    s.expect(ttl.contains("skos:-legacy")).to_equal(false)
    s
    .expect(ttl.contains("<http://www.w3.org/2004/02/skos/core#-legacy>"))
    .to_equal(true)
    s.expect(ttl.contains("skos:1st")).to_equal(true)
    s.expect(ttl.contains("skos:a-b")).to_equal(true)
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

///|
test "parse_turtle decodes \\u and \\U Unicode escapes and rejects invalid escapes" {
  let ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:acc a skos:Concept ;
    #|  skos:prefLabel "\u0041ccount \U0001F680" ;
    #|  skos:definition "Line\nBreak" .
  let ds = parse_turtle(ttl)
  let concepts = extract_skos_concepts(ds)
  assert_eq(concepts.length(), 1)
  assert_eq(concepts[0].pref_label(), "Account 🚀")
  assert_eq(concepts[0].definition(), "Line\nBreak")

  let bad_escape : Result[Dataset, TurtleParseError] = Ok(
    parse_turtle("@prefix ex: <https://example.org/> .\nex:a ex:p \"\\z\" .\n"),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_escape is Err(InvalidTerm(..)))

  let bad_surrogate : Result[Dataset, TurtleParseError] = Ok(
    parse_turtle(
      "@prefix ex: <https://example.org/> .\nex:a ex:p \"\\uD800\" .\n",
    ),
  ) catch {
    err => Err(err)
  }
  assert_true(bad_surrogate is Err(InvalidTerm(..)))
}

///|
test "RdfFormat of extension" {
  @expect.expect_all(s => {
    s.expect(RdfFormat::of_extension("ttl")).to_equal(Some(Turtle))
    s.expect(RdfFormat::of_extension(".trig")).to_equal(Some(TriG))
    s.expect(RdfFormat::of_extension("nt")).to_equal(Some(NTriples))
    s.expect(RdfFormat::of_extension("nq")).to_equal(Some(NQuads))
    s.expect(RdfFormat::of_extension("jsonld")).to_equal(Some(JsonLd))
    s.expect(RdfFormat::of_extension("rdf")).to_equal(Some(RdfXml))
    s.expect(RdfFormat::of_extension("owl")).to_equal(Some(RdfXml))
    s.expect(RdfFormat::of_extension("md")).to_equal(None)
    s.expect(RdfFormat::of_path("FIBO-Accounting.OWL")).to_equal(Some(RdfXml))
    s.expect(RdfFormat::of_path("notes.md")).to_equal(None)
    s.expect(RdfFormat::of_path("😀.ttl")).to_equal(Some(Turtle))
    s.expect(RdfFormat::of_path("a😀b.OWL")).to_equal(Some(RdfXml))
    s.expect(RdfFormat::of_path("😀😀.ttl")).to_equal(Some(Turtle))
    s
    .expect(RdfFormat::of_path("Währung/Geld Betrag.ttl"))
    .to_equal(Some(Turtle))
    s.expect(RdfFormat::of_path("dir.ttl/readme")).to_equal(None)
    s.expect(RdfFormat::of_path("C:\\kb\\x.NQ")).to_equal(Some(NQuads))
  })
}

///|
fn graph_test_quad(graph : GraphName, label : String) -> Quad raise Error {
  Quad(
    graph~,
    subject=BlankSubject(BlankNodeId(label)),
    predicate=Iri("urn:p"),
    object=IriObject(Iri("urn:o")),
  )
}

///|
test "BlankGraph is distinct" {
  let blank = BlankGraph(BlankNodeId("g"))
  let named = NamedGraph(Iri("urn:g"))
  let ds = Dataset([
    graph_test_quad(blank, "a"),
    graph_test_quad(named, "a"),
    graph_test_quad(DefaultGraph, "a"),
  ])
  @expect.expect_all(s => {
    s
    .expect(ds.graph_names().iter().collect())
    .to_equal([DefaultGraph, named, blank])
  })
}

///|
test "relabel_blank_nodes" {
  let ds = Dataset([graph_test_quad(BlankGraph(BlankNodeId("g")), "a")])
  let expected = Dataset([
    graph_test_quad(BlankGraph(BlankNodeId("f1xg")), "f1xa"),
  ])
  let iris = Dataset([graph_test_quad(NamedGraph(Iri("urn:g")), "a")])
  let named = NamedGraph(Iri("urn:g"))
  let with_object = Dataset([
    Quad(
      graph=named,
      subject=BlankSubject(BlankNodeId("s")),
      predicate=Iri("urn:p"),
      object=BlankObject(BlankNodeId("o")),
    ),
  ])
  let with_object_expected = Dataset([
    Quad(
      graph=named,
      subject=BlankSubject(BlankNodeId("f1xs")),
      predicate=Iri("urn:p"),
      object=BlankObject(BlankNodeId("f1xo")),
    ),
  ])
  @expect.expect_all(s => {
    s.expect(ds.relabel_blank_nodes("f1x")).to_equal(expected)
    s
    .expect(iris.relabel_blank_nodes("f1x").graph_names().iter().collect())
    .to_equal([named])
    s
    .expect(with_object.relabel_blank_nodes("f1x"))
    .to_equal(with_object_expected)
  })
}

///|
/// The error of `relabel_blank_nodes` with `prefix`, or `None`.
fn relabel_error(ds : Dataset, prefix : String) -> BlankNodeIdError? {
  try {
    ignore(ds.relabel_blank_nodes(prefix))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "relabel_blank_nodes refuses a prefix that makes an invalid label" {
  let ds = Dataset([graph_test_quad(BlankGraph(BlankNodeId("g")), "a")])
  @expect.expect_all(s => {
    for prefix in ["", " ", "-x", ".x", "a b", "f:x", "é"] {
      s
      .expect(relabel_error(ds, prefix))
      .to_equal(Some(InvalidBlankNodeId(input=prefix)))
    }
    for prefix in ["f1x", "_x", "9", "a.b-", "A_."] {
      s.expect(relabel_error(ds, prefix)).to_equal(None)
    }
  })
}

///|
test "relabeled blank nodes read back from Turtle" {
  let ds = parse_rdf("_:b0 <urn:p> _:b1 .", RdfFormat::Turtle)
  for prefix in ["f1x", "_x", "9", "a.b-", "A_."] {
    let relabeled = ds.relabel_blank_nodes(prefix)
    let text = serialize_turtle(relabeled.triples_in(DefaultGraph))
    let again = parse_rdf(text, RdfFormat::Turtle)
    @expect.expect(again.length()).to_equal(1)
    let labels = again
      .quads()
      .iter()
      .map(q => @debug.to_string(q.subject()))
      .collect()
    @expect.expect(labels[0].contains(prefix)).to_equal(true)
  }
}

///|
test "parse_rdf routes formats" {
  let ds = parse_rdf("<urn:s> <urn:p> <urn:o> .", RdfFormat::Turtle)
  let jsonld = parse_rdf(
    "{\"@id\":\"urn:s\",\"urn:p\":{\"@id\":\"urn:o\"}}",
    RdfFormat::JsonLd,
  )
  let xml = parse_rdf(
    "<rdf:Description xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:u=\"urn:\" rdf:about=\"urn:s\"><u:p rdf:resource=\"urn:o\"/></rdf:Description>",
    RdfFormat::RdfXml,
  )
  let statement = "<urn:s> <urn:p> <urn:o> <urn:g> ."
  let trig = parse_rdf("<urn:g> { <urn:s> <urn:p> <urn:o> }", RdfFormat::TriG)
  let nt = parse_rdf("<urn:s> <urn:p> <urn:o> .", RdfFormat::NTriples)
  let nq = parse_rdf(statement, RdfFormat::NQuads)
  let named = NamedGraph(Iri("urn:g"))
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s.expect(jsonld.length()).to_equal(1)
    s.expect(xml.match_quads(predicate=Some(Iri("urn:p"))).length()).to_equal(1)
    s.expect(trig.triples_in(named).length()).to_equal(1)
    s.expect(nt.triples_in(DefaultGraph).length()).to_equal(1)
    s.expect(nq.triples_in(named).length()).to_equal(1)
    s.expect(parse_rdf("", RdfFormat::NQuads).is_empty()).to_equal(true)
    s
    .expect(parse_error(statement, RdfFormat::NTriples) is Some(NTriples(_)))
    .to_equal(true)
  })
}

///|
test "Dataset::with_quad, merge and filter preserve canonical order and deduplication" {
  let q1 = graph_test_quad(DefaultGraph, "a")
  let q2 = graph_test_quad(DefaultGraph, "b")
  let q3 = graph_test_quad(DefaultGraph, "c")
  let q4 = graph_test_quad(NamedGraph(Iri("urn:g")), "a")
  let d_empty = Dataset::empty()
  let d13 = Dataset([q3, q1])
  let d24 = Dataset([q4, q2])
  let all = d13.merge(d24)
  let keep_all = all.filter(_ => true)
  let drop_all = all.filter(_ => false)
  let only_default = all.filter(q => q.graph() is DefaultGraph)
  let with_dup = all.with_quad(q2)
  @expect.expect_all(s => {
    s.expect(d_empty.with_quad(q2)).to_equal(Dataset([q2]))
    s.expect(d13.with_quad(q2)).to_equal(Dataset([q1, q2, q3]))
    s.expect(physical_equal(with_dup, all)).to_equal(true)
    s.expect(d_empty.merge(d13)).to_equal(d13)
    s.expect(d13.merge(d_empty)).to_equal(d13)
    s.expect(all).to_equal(Dataset([q4, q2, q3, q1]))
    s.expect(all.quads().iter().collect()).to_equal([q1, q2, q3, q4])
    s.expect(physical_equal(keep_all, all)).to_equal(true)
    s.expect(drop_all).to_equal(d_empty)
    s.expect(only_default).to_equal(Dataset([q1, q2, q3]))
  })
}
