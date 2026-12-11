///|
/// The scenario state of the suite for the prefix declarations and the stable
/// Turtle text. Each scenario owns its World.
struct TurtleTextWorld {
  mut document : String
  mut prefix_list : Array[(String, @rdf.Iri)]
  mut declarations : Array[(String, @rdf.Iri)]?
  mut failure : @rdf.TurtleParseError?
  mut text : String?
  mut triples : Array[@rdf.Triple]
}

///|
fn TurtleTextWorld::TurtleTextWorld() -> TurtleTextWorld {
  {
    document: "",
    prefix_list: [],
    declarations: None,
    failure: None,
    text: None,
    triples: [],
  }
}

///|
/// One line for each declaration: the prefix, a space and the namespace IRI.
/// The line of the empty prefix starts with the space.
fn declaration_lines(declarations : Array[(String, @rdf.Iri)]) -> String {
  declarations.map(d => "\{d.0} \{d.1.as_str()}").join("\n")
}

///|
/// Reads the lines that `declaration_lines` writes.
fn declarations_of_lines(text : String) -> Array[(String, @rdf.Iri)] raise {
  let out : Array[(String, @rdf.Iri)] = []
  for line in text.split("\n") {
    let line = line.to_owned()
    guard line.find(" ") is Some(space) else { continue }
    let iri = @rdf.Iri(line[space + 1:].to_owned()) catch {
      _ => fail("the line has no valid IRI: \{line}")
    }
    out.push((line[:space].to_owned(), iri))
  }
  out
}

///|
fn triples_of(dataset : @rdf.Dataset) -> Array[@rdf.Triple] {
  dataset.quads().iter().map(q => q.triple()).collect()
}

///|
fn TurtleTextWorld::ask(self : TurtleTextWorld, base : @rdf.Iri?) -> Unit {
  self.declarations = None
  self.failure = None
  match (Ok(@rdf.turtle_prefixes(self.document, base?)) catch { e => Err(e) }) {
    Ok(declarations) => self.declarations = Some(declarations)
    Err(e) => self.failure = Some(e)
  }
}

///|
fn turtle_error_line(error : @rdf.TurtleParseError) -> Int32 {
  match error {
    UnexpectedEnd(line~, ..) => line
    UnexpectedToken(line~, ..) => line
    UndeclaredPrefix(line~, ..) => line
    InvalidTerm(line~, ..) => line
    NoBase(line~, ..) => line
    TooDeep(line~, ..) => line
  }
}

///|
impl @moonspec.World for TurtleTextWorld with fn configure(self, setup) {
  setup.given1("the Turtle document:", (doc : @moonspec.DocString) => {
    self.document = doc.content
  })
  setup.given1("the list of prefixes:", (doc : @moonspec.DocString) => {
    self.prefix_list = declarations_of_lines(doc.content)
  })
  setup.when0("a caller asks for the prefix declarations", () => self.ask(None))
  setup.when1(
    "a caller asks for the prefix declarations with the base IRI {string}",
    (base : String) => {
      let iri = @rdf.Iri(base) catch {
        _ => fail("the base IRI is not valid: \{base}")
      }
      self.ask(Some(iri))
    },
  )
  setup.when1(
    "the document is written again with its own prefix declarations and the base IRI {string}",
    (base : String) => {
      let iri = @rdf.Iri(base) catch {
        _ => fail("the base IRI is not valid: \{base}")
      }
      let dataset = @rdf.parse_turtle(self.document, base=iri) catch {
        e => fail("the document was refused: \{@debug.to_string(e)}")
      }
      let prefixes = @rdf.turtle_prefixes(self.document, base=iri) catch {
        e => fail("the declarations were refused: \{@debug.to_string(e)}")
      }
      self.triples = triples_of(dataset)
      self.text = Some(
        @rdf.serialize_turtle(
          ReadOnlyArray::from_array(self.triples),
          prefixes~,
        ),
      )
    },
  )
  setup.when0(
    "the triples of the document are serialized with the list of prefixes",
    () => {
      let dataset = @rdf.parse_turtle(self.document) catch {
        e => fail("the document was refused: \{@debug.to_string(e)}")
      }
      self.triples = triples_of(dataset)
      self.text = Some(
        @rdf.serialize_turtle(
          ReadOnlyArray::from_array(self.triples),
          prefixes=self.prefix_list,
        ),
      )
    },
  )
  setup.then1("the prefix declarations are:", (doc : @moonspec.DocString) => {
    guard self.declarations is Some(declarations) else {
      fail(
        "the request gave no declarations: \{@debug.to_string(self.failure)}",
      )
    }
    @expect.expect(declaration_lines(declarations)).to_equal(doc.content)
  })
  setup.then1("the request raises a Turtle parse error with line {int}", (
    line : Int32,
  ) => {
    guard self.failure is Some(error) else {
      fail("the request gave declarations and no error")
    }
    @expect.expect(turtle_error_line(error)).to_equal(line)
  })
  setup.then1("the Turtle text is:", (doc : @moonspec.DocString) => {
    guard self.text is Some(text) else { fail("serialize the triples first") }
    @expect.expect(text).to_equal(doc.content + "\n")
  })
  setup.then0(
    "a parse of the Turtle text without a base IRI gives the same triples",
    () => {
      guard self.text is Some(text) else { fail("serialize the triples first") }
      let again = @rdf.parse_turtle(text) catch {
        e => fail("the text was refused: \{@debug.to_string(e)}")
      }
      @expect.expect(again).to_equal(@rdf.Dataset::from_triples(self.triples))
    },
  )
}

///|
async test "prefix declarations and stable Turtle text scenarios" {
  @moonspec.run_or_fail(
    () => TurtleTextWorld::TurtleTextWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rdf-acceptance/features/turtle_text.feature",
      ),
    ]),
  )
}

///|
fn text_iri(raw : String) -> @rdf.Iri {
  @rdf.Iri(raw) catch {
    _ => abort("valid IRI")
  }
}

///|
test "a triple that the caller gives two times is written one time" {
  let a = @rdf.Triple(
    subject=IriSubject(text_iri("https://a.example/s")),
    predicate=text_iri("https://a.example/p"),
    object=LiteralObject(Plain("one")),
  )
  let b = @rdf.Triple(
    subject=IriSubject(text_iri("https://a.example/s")),
    predicate=text_iri("https://a.example/p"),
    object=LiteralObject(Plain("two")),
  )
  let twice = @rdf.serialize_turtle([a, b, a])
  let once = @rdf.serialize_turtle([a, b])
  @expect.expect_all(s => {
    s.expect(twice).to_equal(once)
    s
    .expect(once)
    .to_equal(
      "<https://a.example/s> <https://a.example/p> \"one\", \"two\" .\n",
    )
  })
}

///|
test "the constructor of a blank node label refuses a leading hyphen" {
  let label_or_refusal = (label : String) => {
    try @rdf.BlankNodeId(label) catch {
      InvalidBlankNodeId(input~) => "refused: \{input}"
    } noraise {
      id => id.as_str()
    }
  }
  @expect.expect_all(s => {
    s.expect(label_or_refusal("-b1")).to_equal("refused: -b1")
    s.expect(label_or_refusal("b-1")).to_equal("b-1")
  })
}

///|
test "a deprecated concept gives its replacement, and text is no replacement" {
  let ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix dcterms: <http://purl.org/dc/terms/> .
    #|@prefix ex: <https://a.example/> .
    #|ex:spec-delta a skos:Concept ; skos:prefLabel "Spec Delta"@en ;
    #|  owl:deprecated true ;
    #|  dcterms:isReplacedBy <https://mission-control.local/ns/artifact-kind#requirements-specification> .
    #|ex:sprint a skos:Concept ; skos:prefLabel "Sprint"@en ;
    #|  owl:deprecated true ;
    #|  dcterms:isReplacedBy "Requirements specification" .
    #|
  let dataset = @rdf.parse_turtle(ttl) catch {
    e => fail("the document was refused: \{@debug.to_string(e)}")
  }
  let terms = @rdf.extract_vocabulary_terms(dataset)
  let replacements = (label : String) => {
    for term in terms {
      if term.label() == label {
        return term.replaced_by().iter().map(i => i.as_str()).collect()
      }
    }
    ["no term \{label}"]
  }
  @expect.expect_all(s => {
    s.expect(terms.iter().all(t => t.deprecated())).to_be_true()
    s
    .expect(replacements("Spec Delta"))
    .to_equal([
      "https://mission-control.local/ns/artifact-kind#requirements-specification",
    ])
    s.expect(replacements("Sprint")).to_equal([])
  })
}
