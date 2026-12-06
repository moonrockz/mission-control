// Tests for the Turtle, TriG, N-Triples and N-Quads reader.

///|
fn ex(name : String) -> Iri raise Error {
  Iri("https://example.org/\{name}")
}

///|
fn rdf_iri(name : String) -> Iri raise Error {
  Iri("http://www.w3.org/1999/02/22-rdf-syntax-ns#\{name}")
}

///|
fn owl_iri(name : String) -> Iri raise Error {
  Iri("http://www.w3.org/2002/07/owl#\{name}")
}

///|
fn xsd_iri(name : String) -> Iri raise Error {
  Iri("http://www.w3.org/2001/XMLSchema#\{name}")
}

///|
/// The object of the one quad with `subject` and `predicate`, or `None` when
/// the dataset has no such quad or more than one.
fn single_object(
  ds : Dataset,
  subject : Subject,
  predicate : Iri,
) -> ObjectTerm? {
  let found = ds.match_quads(subject=Some(subject), predicate=Some(predicate))
  if found.length() == 1 {
    Some(found[0].object())
  } else {
    None
  }
}

///|
fn parse_error(
  text : String,
  format : RdfFormat,
  base? : Iri,
) -> RdfParseError? {
  try {
    ignore(parse_rdf(text, format, base?))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "OWL restriction in Turtle" {
  let ttl =
    #|@prefix ex: <https://example.org/> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|ex:Loan rdfs:subClassOf [ a owl:Restriction ; owl:onProperty ex:hasLender ; owl:someValuesFrom ex:Lender ] .
  let ds = parse_rdf(ttl, RdfFormat::Turtle)
  let sub_class_of = Iri("http://www.w3.org/2000/01/rdf-schema#subClassOf")
  guard single_object(ds, IriSubject(ex("Loan")), sub_class_of)
    is Some(BlankObject(node)) else {
    fail("no blank node object of rdfs:subClassOf")
  }
  let restriction = BlankSubject(node)
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(4)
    s
    .expect(single_object(ds, restriction, Iri::rdf_type()))
    .to_equal(Some(IriObject(owl_iri("Restriction"))))
    s
    .expect(single_object(ds, restriction, owl_iri("onProperty")))
    .to_equal(Some(IriObject(ex("hasLender"))))
    s
    .expect(single_object(ds, restriction, owl_iri("someValuesFrom")))
    .to_equal(Some(IriObject(ex("Lender"))))
  })
}

///|
test "collection and relative IRI" {
  let ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@base <https://example.org/> . <A> owl:unionOf ( <B> <C> ) .
  let ds = parse_rdf(ttl, RdfFormat::Turtle)
  guard single_object(ds, IriSubject(ex("A")), owl_iri("unionOf"))
    is Some(BlankObject(l1)) else {
    fail("no list head")
  }
  guard single_object(ds, BlankSubject(l1), rdf_iri("rest"))
    is Some(BlankObject(l2)) else {
    fail("no second list cell")
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(5)
    s
    .expect(single_object(ds, BlankSubject(l1), rdf_iri("first")))
    .to_equal(Some(IriObject(ex("B"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("first")))
    .to_equal(Some(IriObject(ex("C"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("rest")))
    .to_equal(Some(IriObject(rdf_iri("nil"))))
  })
}

///|
test "TriG default and named graph blocks" {
  let trig =
    #|<https://example.org/s1> <https://example.org/p> "a" .
    #|<https://example.org/g1> { <https://example.org/s2> <https://example.org/p> "b" . }
    #|{ <https://example.org/s3> <https://example.org/p> "c" }
    #|GRAPH <https://example.org/g2> { <https://example.org/s4> <https://example.org/p> "d" }
  let target = NamedGraph(Iri("urn:mc:graph:target"))
  let ds = parse_rdf(trig, RdfFormat::TriG, graph=target)
  let p = ex("p")
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(4)
    s
    .expect(ds.triples_in(target).iter().collect())
    .to_equal([
      Triple(
        subject=IriSubject(ex("s1")),
        predicate=p,
        object=LiteralObject(Plain("a")),
      ),
      Triple(
        subject=IriSubject(ex("s3")),
        predicate=p,
        object=LiteralObject(Plain("c")),
      ),
    ])
    s
    .expect(ds.triples_in(NamedGraph(ex("g1"))).iter().collect())
    .to_equal([
      Triple(
        subject=IriSubject(ex("s2")),
        predicate=p,
        object=LiteralObject(Plain("b")),
      ),
    ])
    s
    .expect(ds.triples_in(NamedGraph(ex("g2"))).iter().collect())
    .to_equal([
      Triple(
        subject=IriSubject(ex("s4")),
        predicate=p,
        object=LiteralObject(Plain("d")),
      ),
    ])
  })
}

///|
test "TriG blank graph name" {
  let ds = parse_rdf(
    "_:g { <https://example.org/s> <https://example.org/p> \"o\" . }",
    RdfFormat::TriG,
  )
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s.expect(ds.quads()[0].graph() is BlankGraph(_)).to_equal(true)
    s
    .expect(ds.quads()[0].triple())
    .to_equal(
      Triple(
        subject=IriSubject(ex("s")),
        predicate=ex("p"),
        object=LiteralObject(Plain("o")),
      ),
    )
  })
}

///|
test "TriG blank node labels have document scope" {
  let trig =
    #|<https://example.org/g1> { _:b <https://example.org/p> "1" . }
    #|<https://example.org/g2> { _:b <https://example.org/p> "2" . }
  let ds = parse_rdf(trig, RdfFormat::TriG)
  let subjects = ds.quads().iter().map(q => q.subject()).collect()
  @expect.expect_all(s => {
    s.expect(subjects.length()).to_equal(2)
    s.expect(subjects[0]).to_equal(subjects[1])
    s.expect(subjects[0] is BlankSubject(_)).to_equal(true)
  })
}

///|
test "TriG refuses nested graphs and a dot after a block" {
  @expect.expect_all(s => {
    s
    .expect(
      parse_error(
        "<https://e/g1> { <https://e/g2> { <https://e/s> <https://e/p> <https://e/o> } }",
        RdfFormat::TriG,
      )
      is Some(TriG(_)),
    )
    .to_equal(true)
    s
    .expect(
      parse_error(
        "<https://e/g> { <https://e/s> <https://e/p> <https://e/o> } .",
        RdfFormat::TriG,
      )
      is Some(TriG(_)),
    )
    .to_equal(true)
    s
    .expect(
      parse_error(
        "<https://e/g> { <https://e/s> <https://e/p> <https://e/o> }",
        RdfFormat::Turtle,
      )
      is Some(Turtle(_)),
    )
    .to_equal(true)
  })
}

///|
test "N-Quads graph label" {
  let ds = parse_rdf(
    "<https://example.org/s> <https://example.org/p> \"o\" <https://example.org/g> .",
    RdfFormat::NQuads,
  )
  @expect.expect(ds.triples_in(NamedGraph(ex("g"))).iter().collect()).to_equal([
    Triple(
      subject=IriSubject(ex("s")),
      predicate=ex("p"),
      object=LiteralObject(Plain("o")),
    ),
  ])
}

///|
test "N-Triples refuses prefixed names" {
  @expect.expect(
    parse_error("ex:s <p> <o> .", RdfFormat::NTriples) is Some(NTriples(_)),
  ).to_equal(true)
}

///|
test "N-Triples and N-Quads refuse Turtle features" {
  let cases : Array[(String, RdfFormat)] = [
    ("<https://e/s> <https://e/p> 1 .", RdfFormat::NTriples),
    ("<https://e/s> <https://e/p> 'o' .", RdfFormat::NTriples),
    ("<https://e/s> <https://e/p> \"\"\"o\"\"\" .", RdfFormat::NTriples),
    ("<https://e/s> <https://e/p> <o> .", RdfFormat::NTriples),
    ("<https://e/s> <https://e/p> [] .", RdfFormat::NTriples),
    (
      "<https://e/s> <https://e/p> <https://e/o>, <https://e/o2> .",
      RdfFormat::NTriples,
    ),
    (
      "<https://e/s> <https://e/p> <https://e/o> <https://e/g> .",
      RdfFormat::NTriples,
    ),
    (
      "<https://e/s> <https://e/p> <https://e/o> . <https://e/s> <https://e/p> <https://e/o2> .",
      RdfFormat::NTriples,
    ),
    ("<https://e/s> <https://e/p>\n<https://e/o> .", RdfFormat::NTriples),
    ("@prefix ex: <https://e/> .", RdfFormat::NTriples),
    ("<https://e/s> <https://e/p> <https://e/o> \"g\" .", RdfFormat::NQuads),
    ("<https://e/s> <https://e/p> <https://e/o> <g> .", RdfFormat::NQuads),
    (
      "<https://e/s> <https://e/p> <https://e/o> <https://e/g> <https://e/h> .",
      RdfFormat::NQuads,
    ),
  ]
  @expect.expect_all(s => {
    for c in cases {
      s
      .expect((c.0, refused_by_reader_of(parse_error(c.0, c.1), c.1)))
      .to_equal((c.0, true))
    }
  })
}

///|
/// Returns `true` when `error` is the parse error of the reader of `format`.
fn refused_by_reader_of(error : RdfParseError?, format : RdfFormat) -> Bool {
  match (format, error) {
    (NTriples, Some(NTriples(_))) => true
    (NQuads, Some(NQuads(_))) => true
    _ => false
  }
}

///|
test "relative reference without a base" {
  let doc = "<Loan> a <https://example.org/Class> ."
  let ds = parse_rdf(doc, RdfFormat::Turtle, base=Iri("https://example.org/"))
  @expect.expect_all(s => {
    s
    .expect(
      parse_error(doc, RdfFormat::Turtle)
      is Some(Turtle(NoBase(line=1, reference="Loan"))),
    )
    .to_equal(true)
    s
    .expect(ds.quads().iter().map(q => q.subject()).collect())
    .to_equal([IriSubject(ex("Loan"))])
  })
}

///|
test "N-Triples error on line three" {
  let lf = "<https://e/s> <https://e/p> <https://e/o> .\n<https://e/s> <https://e/p> <https://e/o2> .\n<https://e/s> <https://e/p> <https://e/o3>\n"
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let lf_error = parse_error(lf, RdfFormat::NTriples)
  let crlf_error = parse_error(crlf, RdfFormat::NTriples)
  @expect.expect_all(s => {
    s.expect(lf_error is Some(NTriples(_))).to_equal(true)
    s.expect(lf_error.map(e => e.line())).to_equal(Some(3))
    s.expect(crlf_error is Some(NTriples(_))).to_equal(true)
    s.expect(crlf_error.map(e => e.line())).to_equal(Some(3))
  })
}

///|
test "N-Triples error on line three with CR line ends" {
  let cr = "<https://e/s> <https://e/p> <https://e/o> .\r<https://e/s> <https://e/p> <https://e/o2> .\r<https://e/s> <https://e/p> <https://e/o3>\r"
  let error = parse_error(cr, RdfFormat::NTriples)
  @expect.expect_all(s => {
    s.expect(error is Some(NTriples(_))).to_equal(true)
    s.expect(error.map(e => e.line())).to_equal(Some(3))
  })
}

///|
test "CRLF line ends give the same Turtle dataset" {
  let lf =
    #|# Loan terms
    #|@prefix ex: <https://example.org/> .
    #|PREFIX owl: <http://www.w3.org/2002/07/owl#>
    #|ex:Loan a owl:Class ; # a class
    #|  ex:hasPart [ ex:amount 10 ; ex:currency "EUR" ] ;
    #|  ex:label "loan"@en .
    #|ex:Lender a owl:Class .
    #|
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let from_lf = parse_rdf(lf, RdfFormat::Turtle)
  let from_crlf = parse_rdf(crlf, RdfFormat::Turtle)
  @expect.expect_all(s => {
    s.expect(from_lf.length()).to_equal(6)
    s.expect(from_crlf == from_lf).to_equal(true)
  })
}

///|
test "CRLF line ends give the same N-Triples dataset" {
  let lf =
    #|# Loan terms
    #|<https://e/Loan> <https://e/p> _:b0 . # first
    #|
    #|_:b0 <https://e/amount> "10"^^<http://www.w3.org/2001/XMLSchema#integer> .
    #|_:b0 <https://e/label> "loan"@en .
    #|
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let from_lf = parse_rdf(lf, RdfFormat::NTriples)
  let from_crlf = parse_rdf(crlf, RdfFormat::NTriples)
  @expect.expect_all(s => {
    s.expect(from_lf.length()).to_equal(3)
    s.expect(from_crlf == from_lf).to_equal(true)
  })
}

///|
test "CRLF in a long literal stays in the value" {
  let lf = "@prefix ex: <https://example.org/> .\nex:s ex:p \"\"\"a\nb\"\"\" .\n"
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let from_lf = parse_rdf(lf, RdfFormat::Turtle)
  let from_crlf = parse_rdf(crlf, RdfFormat::Turtle)
  @expect.expect_all(s => {
    s.expect(from_lf.length()).to_equal(1)
    s.expect(from_crlf.length()).to_equal(1)
    s
    .expect(from_crlf.quads()[0].object())
    .to_equal(LiteralObject(Plain("a\r\nb")))
  })
}

///|
test "BOM is ignored" {
  let doc = "\u{FEFF}<https://e/s> <https://e/p> \"o\" ."
  @expect.expect_all(s => {
    s.expect(parse_rdf(doc, RdfFormat::NTriples).length()).to_equal(1)
    s.expect(parse_rdf(doc, RdfFormat::Turtle).length()).to_equal(1)
  })
}

///|
test "single quotes, decimals, doubles, booleans" {
  let ttl =
    #|@prefix ex: <https://example.org/> .
    #|ex:s ex:p 'a', 1.5, 1e3, true .
  let ds = parse_rdf(ttl, RdfFormat::Turtle)
  let objects = ds.quads().iter().map(q => q.object()).collect()
  @expect.expect_all(s => {
    s.expect(objects.length()).to_equal(4)
    s.expect(objects.contains(LiteralObject(Plain("a")))).to_equal(true)
    s
    .expect(
      objects.contains(
        LiteralObject(Typed(value="1.5", datatype=xsd_iri("decimal"))),
      ),
    )
    .to_equal(true)
    s
    .expect(
      objects.contains(
        LiteralObject(Typed(value="1e3", datatype=xsd_iri("double"))),
      ),
    )
    .to_equal(true)
    s
    .expect(
      objects.contains(
        LiteralObject(Typed(value="true", datatype=xsd_iri("boolean"))),
      ),
    )
    .to_equal(true)
  })
}

///|
test "local name escapes, long strings and repeated semicolons" {
  let ttl =
    #|PREFIX ex: <https://example.org/>
    #|ex:a\~b ex:p '''it's
    #|two lines''' ;; ex:q ex:c.d, -7, .5E-2 ; .
  let ds = parse_rdf(ttl, RdfFormat::Turtle)
  let subject = IriSubject(ex("a~b"))
  let q_objects = ds
    .match_quads(subject=Some(subject), predicate=Some(ex("q")))
    .iter()
    .map(q => q.object())
    .collect()
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(4)
    s
    .expect(single_object(ds, subject, ex("p")))
    .to_equal(Some(LiteralObject(Plain("it's\ntwo lines"))))
    s.expect(q_objects.contains(IriObject(ex("c.d")))).to_equal(true)
    s
    .expect(
      q_objects.contains(
        LiteralObject(Typed(value="-7", datatype=xsd_iri("integer"))),
      ),
    )
    .to_equal(true)
    s
    .expect(
      q_objects.contains(
        LiteralObject(Typed(value=".5E-2", datatype=xsd_iri("double"))),
      ),
    )
    .to_equal(true)
  })
}

///|
test "fresh blank labels avoid document labels" {
  let ttl =
    #|<https://e/s> <https://e/p> [ <https://e/q> "x" ] .
    #|_:gen0 <https://e/p> "a" .
    #|_:gen1 <https://e/p> "b" .
    #|_:gen2 <https://e/p> "c" .
  let ds = parse_rdf(ttl, RdfFormat::Turtle)
  let subjects : Array[Subject] = []
  for q in ds.quads() {
    if !subjects.contains(q.subject()) {
      subjects.push(q.subject())
    }
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(5)
    s.expect(subjects.length()).to_equal(5)
  })
}

///|
test "non-ASCII blank node labels" {
  let doc =
    #|_:ä <https://e/p> "1" .
    #|_:ä <https://e/p> "2" .
    #|_:ö <https://e/p> "3" .
  let ds = parse_rdf(doc, RdfFormat::NTriples)
  let subject_of = (value : String) => {
    ds
    .match_quads(object=Some(LiteralObject(Plain(value))))
    .iter()
    .map(q => q.subject())
    .collect()
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(3)
    s.expect(subject_of("1")).to_equal(subject_of("2"))
    s.expect(subject_of("1") == subject_of("3")).to_equal(false)
  })
}

///|
test "IRI resolution error names the IRI rule" {
  let error = parse_error(
    "<a\\u0020b> <https://e/p> <https://e/o> .",
    RdfFormat::Turtle,
    base=Iri("https://example.org/"),
  )
  @expect.expect_all(s => {
    s.expect(error is Some(Turtle(InvalidTerm(line=1, ..)))).to_equal(true)
    s
    .expect(error.map(e => e.message().contains("IllegalCharacter")))
    .to_equal(Some(true))
  })
}

///|
test "RDF 1.2 syntax is refused" {
  let base = Iri("https://example.org/")
  @expect.expect_all(s => {
    s
    .expect(
      parse_error("<< <a> <b> <c> >> <p> <o> .", RdfFormat::Turtle, base~)
      is Some(Turtle(_)),
    )
    .to_equal(true)
    s
    .expect(
      parse_error("<a> <b> \"c\"@en--ltr .", RdfFormat::Turtle, base~)
      is Some(Turtle(_)),
    )
    .to_equal(true)
    s
    .expect(
      parse_error("VERSION \"1.2\"", RdfFormat::Turtle, base~)
      is Some(Turtle(_)),
    )
    .to_equal(true)
  })
}
