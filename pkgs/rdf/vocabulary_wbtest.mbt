// Tests for the vocabulary term projection.

///|
let prefixes : String =
  #|@prefix ex: <https://example.org/> .
  #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
  #|@prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  #|

///|
fn terms_of(ttl : String) -> ReadOnlyArray[VocabularyTerm] raise Error {
  extract_vocabulary_terms(parse_rdf(prefixes + ttl, RdfFormat::Turtle))
}

///|
fn term_for(
  terms : ReadOnlyArray[VocabularyTerm],
  name : String,
) -> VocabularyTerm raise Error {
  let iri = ex(name)
  for t in terms {
    if t.iri() == iri {
      return t
    }
  }
  fail("no term for \{name}")
}

///|
test "Concept and class kinds" {
  let terms = terms_of(
    "ex:Loan a owl:Class .\n" +
    "ex:hasLender a owl:ObjectProperty .\n" +
    "ex:CreditCard a skos:Concept .",
  )
  @expect.expect_all(s => {
    s.expect(terms.length()).to_equal(3)
    s.expect(term_for(terms, "Loan").kind()).to_equal(Class)
    s.expect(term_for(terms, "hasLender").kind()).to_equal(Property)
    s.expect(term_for(terms, "CreditCard").kind()).to_equal(Concept)
  })
}

///|
test "Blank node class is not a term" {
  let terms = terms_of("[] a owl:Class .")
  @expect.expect(terms.length()).to_equal(0)
}

///|
test "RDFS label and comment fill the term" {
  let terms = terms_of(
    "ex:Loan a owl:Class ; rdfs:label \"Darlehen\"@de, \"loan\"@en ;\n" +
    "  rdfs:comment \"A debt contract.\"@en ; rdfs:subClassOf ex:Contract .",
  )
  let loan = term_for(terms, "Loan")
  @expect.expect_all(s => {
    s.expect(loan.label()).to_equal("loan")
    s.expect(loan.definition()).to_equal("A debt contract.")
    s.expect(loan.broader().iter().collect()).to_equal([ex("Contract")])
  })
}

///|
test "Label falls back to the IRI local name" {
  let terms = extract_vocabulary_terms(
    parse_rdf(
      prefixes +
      "<https://example.org/fibo/InterestRate> a owl:Class .\n" +
      "<urn:x:Opaque> a owl:Class .",
      RdfFormat::Turtle,
    ),
  )
  @expect.expect_all(s => {
    s.expect(terms.length()).to_equal(2)
    s.expect(terms[0].label()).to_equal("InterestRate")
    s.expect(terms[1].label()).to_equal("urn:x:Opaque")
  })
}

///|
test "English label wins" {
  let terms = terms_of(
    "ex:Loan a owl:Class ; rdfs:label \"Darlehen\"@de, \"loan\"@en, \"prêt\"@fr .",
  )
  @expect.expect(term_for(terms, "Loan").label()).to_equal("loan")
}

///|
test "Untagged label wins over other languages" {
  let terms = terms_of(
    "ex:Loan a owl:Class ; rdfs:label \"Darlehen\"@de, \"Loan\" .",
  )
  @expect.expect(term_for(terms, "Loan").label()).to_equal("Loan")
}

///|
test "first value in dataset order when no en or untagged label" {
  // Both values have the same length, so the dataset order is the order of
  // their text: "AAA" comes before "BBB", whatever their language tags are.
  let terms = terms_of(
    "ex:Loan a owl:Class ; rdfs:label \"BBB\"@de, \"AAA\"@fr .",
  )
  @expect.expect(term_for(terms, "Loan").label()).to_equal("AAA")
}

///|
test "kind order" {
  let terms = terms_of(
    "ex:A a owl:Class, skos:Concept .\n" +
    "ex:B a owl:ObjectProperty, owl:Class .",
  )
  @expect.expect_all(s => {
    s.expect(term_for(terms, "A").kind()).to_equal(Concept)
    s.expect(term_for(terms, "B").kind()).to_equal(Class)
  })
}

///|
test "subject with only skos:prefLabel is a Concept" {
  let terms = terms_of("ex:Thing skos:prefLabel \"Thing\"@en .")
  @expect.expect(term_for(terms, "Thing").kind()).to_equal(Concept)
}

///|
test "subject with an unrelated type or label only is no term" {
  let terms = terms_of("ex:Thing a ex:Other ; rdfs:label \"Thing\" .")
  @expect.expect(terms.length()).to_equal(0)
}

///|
test "to_quads keeps original predicates" {
  let ds = parse_rdf(
    prefixes +
    "ex:Loan a owl:Class ; rdfs:label \"loan\"@en ; rdfs:subClassOf ex:Contract .\n" +
    "ex:Contract a owl:Class .",
    RdfFormat::Turtle,
  )
  let loan = term_for(extract_vocabulary_terms(ds), "Loan")
  let predicates = loan.to_quads().map(q => q.predicate().as_str())
  @expect.expect(loan.to_quads().length()).to_equal(3)
  @expect.expect(
    predicates.contains("http://www.w3.org/2000/01/rdf-schema#subClassOf"),
  ).to_be_true()
  @expect.expect(
    loan.to_quads().all(q => q.subject() == IriSubject(ex("Loan"))),
  ).to_be_true()
}

///|
test "broader keeps first-seen order, drops duplicates and blank objects" {
  let terms = terms_of(
    "ex:Loan a owl:Class ; rdfs:subClassOf ex:B, ex:A, [ a owl:Restriction ] ; skos:broader ex:C, ex:A .",
  )
  let broader = term_for(terms, "Loan").broader().iter().collect()
  // Dataset order puts the predicate `skos:broader` before `rdfs:subClassOf`
  // and sorts the objects of each predicate, so the order is A, C, B.
  let ordered = [
    "https://example.org/A", "https://example.org/C", "https://example.org/B",
  ]
  @expect.expect(broader.map(i => i.as_str())).to_equal(ordered)
}

///|
test "deprecated, alt labels, hidden labels and constraints" {
  let terms = terms_of(
    "ex:Loan a skos:Concept ; owl:deprecated true ;\n" +
    "  skos:altLabel \"credit\" ; skos:hiddenLabel \"lone\" ;\n" +
    "  skos:definition \"A loan.\" .",
  )
  let loan = term_for(terms, "Loan")
  @expect.expect_all(s => {
    s.expect(loan.deprecated()).to_be_true()
    s.expect(loan.alt_labels().iter().collect()).to_equal(["credit"])
    s.expect(loan.hidden_labels().iter().collect()).to_equal(["lone"])
    s.expect(loan.definition()).to_equal("A loan.")
  })
}

///|
test "terms are ordered by graph, then IRI in character order" {
  let ds = parse_rdf(
    prefixes + "ex:B a owl:Class .\nex:AA a owl:Class .\nex:a a owl:Class .",
    RdfFormat::Turtle,
  )
  let names = extract_vocabulary_terms(ds).map(t => t.iri().as_str())
  @expect.expect(names.iter().collect()).to_equal([
    "https://example.org/AA", "https://example.org/B", "https://example.org/a",
  ])
}

///|
test "one term for each IRI in each graph" {
  let trig = prefixes +
    "ex:g1 { ex:Loan a owl:Class . }\nex:g2 { ex:Loan a owl:Class . }"
  let terms = extract_vocabulary_terms(parse_rdf(trig, RdfFormat::TriG))
  @expect.expect(terms.length()).to_equal(2)
  @expect.expect(terms[0].graph() != terms[1].graph()).to_be_true()
}

///|
test "graphs are ordered default first, then in character order" {
  let trig = prefixes +
    "ex:Loan a owl:Class .\nex:gb { ex:Loan a owl:Class . }\nex:ga { ex:Loan a owl:Class . }\nex:gaa { ex:Loan a owl:Class . }"
  let terms = extract_vocabulary_terms(parse_rdf(trig, RdfFormat::TriG))
  let graphs = terms.iter().map(t => t.graph()).collect()
  @expect.expect(graphs).to_equal([
    DefaultGraph,
    NamedGraph(ex("ga")),
    NamedGraph(ex("gaa")),
    NamedGraph(ex("gb")),
  ])
}

///|
test "graph_runs gives each graph one run in canonical order" {
  let trig = prefixes +
    "ex:gb { ex:B a owl:Class . ex:A a owl:Class . }\n" +
    "ex:A a owl:Class .\n" +
    "_:g { ex:C a owl:Class . }\n" +
    "ex:ga { ex:A a owl:Class ; rdfs:label \"a\" . }\n" +
    "ex:gb { ex:C a owl:Class . }"
  let ds = parse_rdf(trig, RdfFormat::TriG)
  let runs = ds.graph_runs()
  @expect.expect_all(s => {
    s.expect(runs.map(run => run.0)).to_equal(ds.graph_names().iter().collect())
    s.expect(runs.length()).to_equal(4)
    for run in runs {
      s
      .expect(run.1)
      .to_equal(ds.match_quads(graph=Some(run.0)).iter().collect())
    }
  })
}

///|
test "subject_runs gives each IRI subject one run in dataset order" {
  let ds = parse_rdf(
    prefixes +
    "ex:B a owl:Class ; rdfs:label \"b\" .\n" +
    "ex:A a owl:Class .\n" +
    "[] a owl:Class .\n" +
    "ex:A rdfs:label \"a\" .",
    RdfFormat::Turtle,
  )
  let runs = subject_runs(ds.quads().iter().collect())
  @expect.expect_all(s => {
    s.expect(runs.map(run => run.0)).to_equal([ex("A"), ex("B")])
    for run in runs {
      s
      .expect(run.1)
      .to_equal(
        ds.match_quads(subject=Some(IriSubject(run.0))).iter().collect(),
      )
    }
  })
}

///|
test "many graphs give one term each, ordered by graph" {
  let quads : Array[Quad] = []
  let count = 500
  for i in 0..<count {
    let graph = NamedGraph(ex("g\{count - 1 - i}"))
    quads.push(
      Quad(
        graph~,
        subject=IriSubject(ex("T")),
        predicate=Iri::rdf_type(),
        object=IriObject(Iri::owl_class()),
      ),
    )
  }
  let ds = Dataset(quads)
  let expected = quads.map(q => q.graph())
  expected.sort_by(compare_graphs)
  let terms = extract_vocabulary_terms(ds)
  @expect.expect_all(s => {
    s.expect(ds.graph_names().length()).to_equal(count)
    s.expect(terms.iter().map(t => t.graph()).collect()).to_equal(expected)
  })
}
