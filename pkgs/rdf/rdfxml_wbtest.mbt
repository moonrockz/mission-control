// Tests for the RDF/XML reader.

///|
fn rdfs_iri(name : String) -> Iri raise Error {
  Iri("http://www.w3.org/2000/01/rdf-schema#\{name}")
}

///|
/// Puts `body` inside `rdf:RDF` with the rdf, rdfs, owl, xsd and ex
/// namespaces. The `rdf:RDF` start tag is on line 1.
fn in_rdf(body : String) -> String {
  "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:rdfs=\"http://www.w3.org/2000/01/rdf-schema#\" xmlns:owl=\"http://www.w3.org/2002/07/owl#\" xmlns:xsd=\"http://www.w3.org/2001/XMLSchema#\" xmlns:ex=\"https://example.org/\">\n" +
  body +
  "\n</rdf:RDF>\n"
}

///|
fn rdfxml_error(text : String, base? : Iri) -> RdfXmlParseError? {
  match parse_error(text, RdfFormat::RdfXml, base?) {
    Some(RdfXml(e)) => Some(e)
    _ => None
  }
}

///|
fn rdfxml_error_detail(text : String) -> String {
  match rdfxml_error(text) {
    Some(Grammar(detail~, ..)) => detail
    Some(other) => "other error: \{@debug.to_string(other)}"
    None => "no error"
  }
}

///|
test "OWL class in RDF/XML" {
  let xml = in_rdf(
    "<owl:Class rdf:about=\"https://example.org/Loan\"><rdfs:label xml:lang=\"en\">loan</rdfs:label><rdfs:subClassOf rdf:resource=\"https://example.org/Contract\"/></owl:Class>",
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let loan = IriSubject(ex("Loan"))
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(3)
    s
    .expect(single_object(ds, loan, Iri::rdf_type()))
    .to_equal(Some(IriObject(owl_iri("Class"))))
    s
    .expect(single_object(ds, loan, rdfs_iri("label")))
    .to_equal(Some(LiteralObject(LangString(value="loan", lang=LangTag::en()))))
    s
    .expect(single_object(ds, loan, rdfs_iri("subClassOf")))
    .to_equal(Some(IriObject(ex("Contract"))))
  })
}

///|
test "malformed XML is refused" {
  let xml =
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:owl="http://www.w3.org/2002/07/owl#">
    #|
    #|  <owl:Class rdf:about="https://example.org/Loan">
    #|
    #|</rdf:RDF>
  let err = parse_error(xml, RdfFormat::RdfXml)
  @expect.expect_all(s => {
    s.expect(err is Some(RdfXml(Xml(line=4, ..)))).to_equal(true)
    s.expect(err.map(e => e.line())).to_equal(Some(4))
  })
}

///|
test "an error in an end tag gives the line of the element that it closes" {
  // The end tag on line 4 has the correct name, but text after it. Non-ASCII
  // text before the end tag checks the offsets.
  let xml =
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:ex="https://example.org/">
    #|  <rdf:Description rdf:about="https://example.org/a"><ex:p>Währung 𝄞
    #|  </ex:p junk></rdf:Description>
    #|</rdf:RDF>
  let err = parse_error(xml, RdfFormat::RdfXml)
  @expect.expect_all(s => {
    s.expect(err is Some(RdfXml(Xml(line=3, ..)))).to_equal(true)
    s.expect(err.map(e => e.line())).to_equal(Some(3))
  })
}

///|
test "CRLF line ends give the correct error line" {
  let lf =
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:ex="https://example.org/">
    #|  <rdf:Description rdf:about="https://example.org/a" rdf:resource="https://example.org/b"/>
    #|</rdf:RDF>
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let lf_error = parse_error(lf, RdfFormat::RdfXml)
  let crlf_error = parse_error(crlf, RdfFormat::RdfXml)
  let unclosed = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">\r\n\r\n<rdf:Description>\r\n</rdf:RDF>\r\n"
  @expect.expect_all(s => {
    s.expect(lf_error is Some(RdfXml(Grammar(_)))).to_equal(true)
    s.expect(lf_error.map(e => e.line())).to_equal(Some(3))
    s.expect(crlf_error.map(e => e.line())).to_equal(Some(3))
    s
    .expect(parse_error(unclosed, RdfFormat::RdfXml).map(e => e.line()))
    .to_equal(Some(3))
  })
}

///|
test "CRLF line ends give the same RDF/XML dataset" {
  let lf = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:p>one
      #|two</ex:p>
      #|</rdf:Description>
    ),
  )
  let crlf = lf.replace_all(old="\n", new="\r\n")
  let from_lf = parse_rdf(lf, RdfFormat::RdfXml)
  let from_crlf = parse_rdf(crlf, RdfFormat::RdfXml)
  @expect.expect_all(s => {
    s.expect(from_crlf == from_lf).to_equal(true)
    s
    .expect(single_object(from_lf, IriSubject(ex("a")), ex("p")))
    .to_equal(Some(LiteralObject(Plain("one\ntwo"))))
  })
}

///|
test "fragment against the caller base" {
  let xml = in_rdf("<owl:Class rdf:about=\"#Loan\"/>")
  let ds = parse_rdf(
    xml,
    RdfFormat::RdfXml,
    base=Iri("https://example.org/terms.rdf"),
  )
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s
    .expect(ds.quads()[0].subject())
    .to_equal(IriSubject(Iri("https://example.org/terms.rdf#Loan")))
  })
}

///|
test "relative reference without a base" {
  let xml = in_rdf("\n<owl:Class rdf:about=\"#Loan\"/>")
  @expect.expect_all(s => {
    s
    .expect(rdfxml_error(xml))
    .to_equal(Some(NoBase(line=3, reference="#Loan")))
  })
}

///|
test "parseType Collection and Resource" {
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/A">
      #|  <owl:unionOf rdf:parseType="Collection">
      #|    <rdf:Description rdf:about="https://example.org/B"/>
      #|    <rdf:Description rdf:about="https://example.org/C"/>
      #|  </owl:unionOf>
      #|  <ex:empty rdf:parseType="Collection"/>
      #|  <ex:amount rdf:parseType="Resource">
      #|    <ex:value>10</ex:value>
      #|    <ex:currency rdf:resource="https://example.org/EUR"/>
      #|  </ex:amount>
      #|</rdf:Description>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let a = IriSubject(ex("A"))
  guard single_object(ds, a, owl_iri("unionOf")) is Some(BlankObject(l1)) else {
    fail("no list head")
  }
  guard single_object(ds, BlankSubject(l1), rdf_iri("rest"))
    is Some(BlankObject(l2)) else {
    fail("no second list cell")
  }
  guard single_object(ds, a, ex("amount")) is Some(BlankObject(amount)) else {
    fail("no parseType Resource node")
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(9)
    s
    .expect(single_object(ds, BlankSubject(l1), rdf_iri("first")))
    .to_equal(Some(IriObject(ex("B"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("first")))
    .to_equal(Some(IriObject(ex("C"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("rest")))
    .to_equal(Some(IriObject(rdf_iri("nil"))))
    s
    .expect(single_object(ds, a, ex("empty")))
    .to_equal(Some(IriObject(rdf_iri("nil"))))
    s
    .expect(single_object(ds, BlankSubject(amount), ex("value")))
    .to_equal(Some(LiteralObject(Plain("10"))))
    s
    .expect(single_object(ds, BlankSubject(amount), ex("currency")))
    .to_equal(Some(IriObject(ex("EUR"))))
  })
}

///|
test "rdf:li counts per node" {
  let xml = in_rdf(
    (
      #|<rdf:Seq rdf:about="https://example.org/s1">
      #|  <rdf:li>a</rdf:li>
      #|  <rdf:li rdf:resource="https://example.org/b"/>
      #|  <rdf:li rdf:parseType="Resource">
      #|    <rdf:li>inner</rdf:li>
      #|  </rdf:li>
      #|</rdf:Seq>
      #|<rdf:Bag rdf:about="https://example.org/s2">
      #|  <rdf:li>c</rdf:li>
      #|</rdf:Bag>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let s1 = IriSubject(ex("s1"))
  guard single_object(ds, s1, rdf_iri("_3")) is Some(BlankObject(third)) else {
    fail("no rdf:_3 node")
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(7)
    s
    .expect(single_object(ds, s1, rdf_iri("_1")))
    .to_equal(Some(LiteralObject(Plain("a"))))
    s
    .expect(single_object(ds, s1, rdf_iri("_2")))
    .to_equal(Some(IriObject(ex("b"))))
    s
    .expect(single_object(ds, BlankSubject(third), rdf_iri("_1")))
    .to_equal(Some(LiteralObject(Plain("inner"))))
    s
    .expect(single_object(ds, IriSubject(ex("s2")), rdf_iri("_1")))
    .to_equal(Some(LiteralObject(Plain("c"))))
  })
}

///|
test "rdf:ID reifies the statement and a duplicate ID is refused" {
  let base = Iri("https://example.org/doc")
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:p rdf:ID="st1">v</ex:p>
      #|</rdf:Description>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml, base~)
  let statement = IriSubject(Iri("https://example.org/doc#st1"))
  let duplicate = in_rdf(
    (
      #|<rdf:Description rdf:ID="x"/>
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:p rdf:ID="x">v</ex:p>
      #|</rdf:Description>
    ),
  )
  let other_base = in_rdf(
    (
      #|<rdf:Description rdf:ID="x"/>
      #|<rdf:Description rdf:ID="x" xml:base="https://example.org/other"/>
    ),
  )
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(5)
    s
    .expect(single_object(ds, statement, Iri::rdf_type()))
    .to_equal(Some(IriObject(rdf_iri("Statement"))))
    s
    .expect(single_object(ds, statement, rdf_iri("subject")))
    .to_equal(Some(IriObject(ex("a"))))
    s
    .expect(single_object(ds, statement, rdf_iri("predicate")))
    .to_equal(Some(IriObject(ex("p"))))
    s
    .expect(single_object(ds, statement, rdf_iri("object")))
    .to_equal(Some(LiteralObject(Plain("v"))))
    s
    .expect(rdfxml_error(duplicate, base~) is Some(Grammar(line=4, ..)))
    .to_equal(true)
    s
    .expect(parse_rdf(other_base, RdfFormat::RdfXml, base~).length())
    .to_equal(0)
    s
    .expect(rdfxml_error(in_rdf("<rdf:Description rdf:ID=\"1a\"/>"), base~))
    .to_equal(
      Some(Grammar(line=2, detail="rdf:ID value \"1a\" is not an XML NCName")),
    )
  })
}

///|
test "xml:lang and xml:base scopes" {
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a" xml:lang="en-GB" ex:attr="colour">
      #|  <ex:p>colour</ex:p>
      #|  <ex:q xml:lang="">none</ex:q>
      #|  <ex:r rdf:datatype="http://www.w3.org/2001/XMLSchema#integer">7</ex:r>
      #|  <ex:t></ex:t>
      #|</rdf:Description>
      #|<rdf:Description xml:base="https://example.org/dir/doc" rdf:about="b">
      #|  <ex:u rdf:resource="#frag" xml:base="../other/"/>
      #|</rdf:Description>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let a = IriSubject(ex("a"))
  let en_gb = LangTag("en-GB")
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, a, ex("attr")))
    .to_equal(Some(LiteralObject(LangString(value="colour", lang=en_gb))))
    s
    .expect(single_object(ds, a, ex("p")))
    .to_equal(Some(LiteralObject(LangString(value="colour", lang=en_gb))))
    s
    .expect(single_object(ds, a, ex("q")))
    .to_equal(Some(LiteralObject(Plain("none"))))
    s
    .expect(single_object(ds, a, ex("r")))
    .to_equal(
      Some(LiteralObject(Typed(value="7", datatype=Iri::xsd_integer()))),
    )
    s
    .expect(single_object(ds, a, ex("t")))
    .to_equal(Some(LiteralObject(LangString(value="", lang=en_gb))))
    s
    .expect(
      single_object(ds, IriSubject(Iri("https://example.org/dir/b")), ex("u")),
    )
    .to_equal(Some(IriObject(Iri("https://example.org/other/#frag"))))
  })
}

///|
test "RDF/XML literals match the Turtle reader" {
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:s rdf:datatype="http://www.w3.org/2001/XMLSchema#string">x</ex:s>
      #|  <ex:l xml:lang="de">y</ex:l>
      #|  <ex:p>z</ex:p>
      #|  <ex:d rdf:datatype="http://www.w3.org/2001/XMLSchema#decimal">1.5</ex:d>
      #|</rdf:Description>
    ),
  )
  let ttl =
    #|@prefix ex: <https://example.org/> .
    #|@prefix xsd: <http://www.w3.org/2001/XMLSchema#> .
    #|ex:a ex:s "x"^^xsd:string ; ex:l "y"@de ; ex:p "z" ; ex:d 1.5 .
  @expect.expect_all(s => {
    s
    .expect(parse_rdf(xml, RdfFormat::RdfXml))
    .to_equal(parse_rdf(ttl, RdfFormat::Turtle))
  })
}

///|
test "parseType Literal keeps the inner XML as written" {
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:note rdf:parseType="Literal">Käse <b xmlns="http://www.w3.org/1999/xhtml">bold</b> &amp; <!-- c -->more</ex:note>
      #|  <ex:empty rdf:parseType="Literal"/>
      #|  <ex:other rdf:parseType="Unknown"><i>x</i></ex:other>
      #|</rdf:Description>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let a = IriSubject(ex("a"))
  let xml_literal = (value : String) => {
    LiteralObject(Typed(value~, datatype=rdf_iri("XMLLiteral")))
  }
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, a, ex("note")))
    .to_equal(
      Some(
        xml_literal(
          "Käse <b xmlns=\"http://www.w3.org/1999/xhtml\">bold</b> &amp; <!-- c -->more",
        ),
      ),
    )
    s.expect(single_object(ds, a, ex("empty"))).to_equal(Some(xml_literal("")))
    s
    .expect(single_object(ds, a, ex("other")))
    .to_equal(Some(xml_literal("<i>x</i>")))
  })
}

///|
test "parseType Literal declares the in-scope namespaces it uses" {
  let with_default =
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:ex="https://example.org/"
    #|         xmlns="http://www.w3.org/1999/xhtml">
    #|  <rdf:Description rdf:about="https://example.org/a">
    #|    <ex:p rdf:parseType="Literal"><b>x</b><ex:q/></ex:p>
    #|  </rdf:Description>
    #|</rdf:RDF>
  let xml = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:inside rdf:parseType="Literal"><ex:r xmlns:ex="https://example.org/"><ex:s/></ex:r></ex:inside>
      #|  <ex:child rdf:parseType="Literal"><a:r xmlns:a="urn:a"><ex:s/></a:r> tail</ex:child>
      #|  <ex:attr rdf:parseType="Literal"><span ex:note="n">t</span></ex:attr>
      #|  <ex:unused rdf:parseType="Literal"><ex:q/></ex:unused>
      #|  <ex:undeclared rdf:parseType="Literal"><i xmlns="">x</i></ex:undeclared>
      #|</rdf:Description>
    ),
  )
  let a = IriSubject(ex("a"))
  let xml_literal = (value : String) => {
    Some(LiteralObject(Typed(value~, datatype=rdf_iri("XMLLiteral"))))
  }
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  @expect.expect_all(s => {
    s
    .expect(
      single_object(parse_rdf(with_default, RdfFormat::RdfXml), a, ex("p")),
    )
    .to_equal(
      xml_literal(
        "<b xmlns=\"http://www.w3.org/1999/xhtml\">x</b><ex:q xmlns:ex=\"https://example.org/\"/>",
      ),
    )
    s
    .expect(single_object(ds, a, ex("inside")))
    .to_equal(
      xml_literal("<ex:r xmlns:ex=\"https://example.org/\"><ex:s/></ex:r>"),
    )
    s
    .expect(single_object(ds, a, ex("child")))
    .to_equal(
      xml_literal(
        "<a:r xmlns:ex=\"https://example.org/\" xmlns:a=\"urn:a\"><ex:s/></a:r> tail",
      ),
    )
    s
    .expect(single_object(ds, a, ex("attr")))
    .to_equal(
      xml_literal(
        "<span xmlns:ex=\"https://example.org/\" ex:note=\"n\">t</span>",
      ),
    )
    s
    .expect(single_object(ds, a, ex("unused")))
    .to_equal(xml_literal("<ex:q xmlns:ex=\"https://example.org/\"/>"))
    s
    .expect(single_object(ds, a, ex("undeclared")))
    .to_equal(xml_literal("<i xmlns=\"\">x</i>"))
  })
}

///|
test "property attributes, nodeID and empty property elements" {
  let xml = in_rdf(
    (
      #|<ex:Thing rdf:nodeID="n1" ex:name="widget" rdf:type="https://example.org/Part">
      #|  <ex:link rdf:nodeID="n1"/>
      #|  <ex:made ex:by="acme"/>
      #|  <ex:blank/>
      #|</ex:Thing>
    ),
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  guard single_object(ds, BlankSubject(BlankNodeId("n1")), ex("made"))
    is Some(BlankObject(made)) else {
    fail("no ex:made node")
  }
  let n1 = BlankSubject(BlankNodeId("n1"))
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(7)
    s
    .expect(
      ds.match_quads(subject=Some(n1), predicate=Some(Iri::rdf_type())).length(),
    )
    .to_equal(2)
    s
    .expect(single_object(ds, n1, ex("name")))
    .to_equal(Some(LiteralObject(Plain("widget"))))
    s
    .expect(single_object(ds, n1, ex("link")))
    .to_equal(Some(BlankObject(BlankNodeId("n1"))))
    s
    .expect(single_object(ds, BlankSubject(made), ex("by")))
    .to_equal(Some(LiteralObject(Plain("acme"))))
    s
    .expect(single_object(ds, n1, ex("blank")))
    .to_equal(Some(LiteralObject(Plain(""))))
  })
}

///|
test "a node element without rdf:RDF" {
  let xml = "<ex:Thing xmlns:ex=\"https://example.org/\" xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" rdf:about=\"https://example.org/t\"/>"
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("t")), Iri::rdf_type()))
    .to_equal(Some(IriObject(ex("Thing"))))
  })
}

///|
test "forbidden RDF/XML names are refused" {
  @expect.expect_all(s => {
    s
    .expect(rdfxml_error_detail(in_rdf("<rdf:li/>")))
    .to_equal("rdf:li is not allowed as a node element")
    s
    .expect(
      rdfxml_error_detail(
        in_rdf("<rdf:Description><rdf:Description/></rdf:Description>"),
      ),
    )
    .to_equal("rdf:Description is not allowed as a property element")
    s
    .expect(
      rdfxml_error_detail(
        in_rdf("<rdf:Description rdf:aboutEach=\"https://example.org/a\"/>"),
      ),
    )
    .to_equal("rdf:aboutEach is not allowed as an attribute")
    s
    .expect(rdfxml_error_detail(in_rdf("<rdf:Description rdf:li=\"x\"/>")))
    .to_equal("rdf:li is not allowed as an attribute")
    s
    .expect(
      rdfxml_error_detail(
        in_rdf(
          "<rdf:Description><ex:p rdf:bagID=\"b\">v</ex:p></rdf:Description>",
        ),
      ),
    )
    .to_equal("rdf:bagID is not allowed as an attribute")
    s
    .expect(
      rdfxml_error_detail(
        in_rdf(
          "<rdf:Description rdf:about=\"https://example.org/a\" rdf:nodeID=\"n\"/>",
        ),
      ),
    )
    .to_equal(
      "a node element has more than one of rdf:ID, rdf:nodeID and rdf:about",
    )
    s
    .expect(
      rdfxml_error_detail(in_rdf("<rdf:Description>text</rdf:Description>")),
    )
    .to_equal("text is not allowed here")
  })
}

///|
test "RDF 1.2 syntax is refused" {
  let triple = in_rdf(
    (
      #|<rdf:Description rdf:about="https://example.org/a">
      #|  <ex:p rdf:parseType="Triple"><rdf:Description rdf:about="https://example.org/b"/></ex:p>
      #|</rdf:Description>
    ),
  )
  let version = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" rdf:version=\"1.2\"/>"
  let direction = in_rdf(
    "<rdf:Description xmlns:its=\"http://www.w3.org/2005/11/its\" its:version=\"2.0\" its:dir=\"ltr\"/>",
  )
  @expect.expect_all(s => {
    s
    .expect(rdfxml_error_detail(triple))
    .to_equal("RDF 1.2 rdf:parseType=\"Triple\" is not supported")
    s
    .expect(rdfxml_error_detail(version))
    .to_equal("RDF 1.2 rdf:version is not supported")
    s
    .expect(rdfxml_error_detail(direction))
    .to_equal("RDF 1.2 its:version is not supported")
  })
}

///|
/// Puts `body` inside `rdf:RDF` after an internal DTD subset that declares
/// entities for namespaces, as OWL tools write RDF/XML. The `rdf:RDF` start
/// tag is on line 6.
fn with_entities(body : String) -> String {
  "<?xml version=\"1.0\"?>\n<!DOCTYPE rdf:RDF [\n  <!ENTITY ex \"https://example.org/\">\n  <!ENTITY long \"https://example.org/a/long/namespace/for/the/entity/expansion/test/\">\n]>\n" +
  in_rdf(body)
}

///|
test "entity references that expand to more than 262,144 characters" {
  // FIBO MarketsIndividuals.rdf has 40,649 references to namespace entities.
  let body = StringBuilder()
  for i in 0..<5000 {
    body.write_string("<owl:Class rdf:about=\"&long;C\{i}\"/>\n")
  }
  let ds = parse_rdf(with_entities(body.to_string()), RdfFormat::RdfXml)
  let last = IriSubject(
    Iri(
      "https://example.org/a/long/namespace/for/the/entity/expansion/test/C4999",
    ),
  )
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(5000)
    s
    .expect(single_object(ds, last, Iri::rdf_type()))
    .to_equal(Some(IriObject(owl_iri("Class"))))
  })
}

///|
test "entity references in comments, CDATA and escaped text stay as written" {
  let xml = with_entities(
    "<rdf:Description rdf:about=\"&ex;a\"><!-- &ex; --><rdfs:label>&amp;ex;</rdfs:label><rdfs:comment><![CDATA[&ex;b]]></rdfs:comment><rdfs:seeAlso rdf:resource=\"&ex;b\"/><ex:p>x &ex; y</ex:p></rdf:Description>",
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let a = IriSubject(ex("a"))
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(4)
    s
    .expect(single_object(ds, a, rdfs_iri("label")))
    .to_equal(Some(LiteralObject(Plain("&ex;"))))
    s
    .expect(single_object(ds, a, rdfs_iri("comment")))
    .to_equal(Some(LiteralObject(Plain("&ex;b"))))
    s
    .expect(single_object(ds, a, rdfs_iri("seeAlso")))
    .to_equal(Some(IriObject(ex("b"))))
    s
    .expect(single_object(ds, a, ex("p")))
    .to_equal(Some(LiteralObject(Plain("x https://example.org/ y"))))
  })
}

///|
test "an error after entity references has its line" {
  let xml = with_entities(
    "<owl:Class rdf:about=\"&long;A\"/>\n<owl:Class rdf:about=\"&ex;B\">\n<rdfs:label>B</rdfs:label>\n",
  )
  // Line 6 is rdf:RDF, line 8 has the element that is not closed.
  let err = parse_error(xml, RdfFormat::RdfXml)
  assert_eq(err.map(e => e.line()), Some(8))
}

///|
/// Puts `body` inside `rdf:RDF` after an internal DTD subset that declares
/// the entity `n` for an element local name and `at` for an attribute name.
/// The `rdf:RDF` start tag is on line 6.
fn with_name_entities(body : String) -> String {
  "<?xml version=\"1.0\"?>\n<!DOCTYPE rdf:RDF [\n  <!ENTITY n \"Description\">\n  <!ENTITY at \"rdf:about\">\n]>\n" +
  in_rdf(body)
}

///|
test "entity references in element and attribute names are refused" {
  // XML 1.0 4.4: a general entity reference is recognized only in content
  // and in attribute values.
  let in_element_name = with_name_entities(
    "<rdf:Description rdf:about=\"https://example.org/a\"/>\n<rdf:&n; rdf:about=\"https://example.org/b\"><ex:p>v</ex:p></rdf:Description>",
  )
  let in_attribute_name = with_name_entities(
    "<rdf:Description rdf:about=\"https://example.org/a\"/>\n<rdf:Description &at;=\"https://example.org/b\"><ex:p>v</ex:p></rdf:Description>",
  )
  @expect.expect_all(s => {
    s
    .expect(rdfxml_error(in_element_name) is Some(Xml(line=8, ..)))
    .to_equal(true)
    s
    .expect(rdfxml_error(in_attribute_name) is Some(Xml(line=8, ..)))
    .to_equal(true)
  })
}

///|
test "entity references expand in attribute values that contain >" {
  let xml = with_entities(
    "<rdf:Description rdf:about='&ex;a' ex:q=\"x>y &ex;z\" ex:r='&ex;\"r'/>",
  )
  let ds = parse_rdf(xml, RdfFormat::RdfXml)
  let a = IriSubject(ex("a"))
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(2)
    s
    .expect(single_object(ds, a, ex("q")))
    .to_equal(Some(LiteralObject(Plain("x>y https://example.org/z"))))
    s
    .expect(single_object(ds, a, ex("r")))
    .to_equal(Some(LiteralObject(Plain("https://example.org/\"r"))))
  })
}
