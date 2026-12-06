///|
/// The scenario state of the RDF format acceptance suite. Each scenario owns
/// its World.
struct RdfWorld {
  mut text : String
  mut selected : String?
  mut dataset : @rdf.Dataset?
  mut failure : @rdf.RdfParseError?
}

///|
fn RdfWorld::RdfWorld() -> RdfWorld {
  { text: "", selected: None, dataset: None, failure: None, }
}

///|
fn format_name(format : @rdf.RdfFormat) -> String {
  match format {
    Turtle => "Turtle"
    TriG => "TriG"
    NTriples => "N-Triples"
    NQuads => "N-Quads"
    JsonLd => "JSON-LD"
    RdfXml => "RDF/XML"
  }
}

///|
fn format_of_name(name : String) -> @rdf.RdfFormat raise {
  match name {
    "Turtle" => Turtle
    "TriG" => TriG
    "N-Triples" => NTriples
    "N-Quads" => NQuads
    "JSON-LD" => JsonLd
    "RDF/XML" => RdfXml
    _ => fail("unknown format \{name}")
  }
}

///|
fn error_format_name(error : @rdf.RdfParseError) -> String {
  match error {
    Turtle(_) => "Turtle"
    TriG(_) => "TriG"
    NTriples(_) => "N-Triples"
    NQuads(_) => "N-Quads"
    JsonLd(_) => "JSON-LD"
    RdfXml(_) => "RDF/XML"
  }
}

///|
fn RdfWorld::parsed(self : RdfWorld) -> @rdf.Dataset raise {
  match self.dataset {
    Some(dataset) => dataset
    None =>
      match self.failure {
        Some(e) =>
          fail("the document was refused on line \{e.line()}: \{e.message()}")
        None => fail("parse a document first")
      }
  }
}

///|
/// Parses the document of the scenario as the format `name` and keeps the dataset or the failure.
fn RdfWorld::parse(
  self : RdfWorld,
  name : String,
  base~ : @rdf.Iri?,
) -> Unit raise {
  let format = format_of_name(name)
  self.dataset = None
  self.failure = None
  match (Ok(@rdf.parse_rdf(self.text, format, base?)) catch { e => Err(e) }) {
    Ok(dataset) => self.dataset = Some(dataset)
    Err(e) => self.failure = Some(e)
  }
}

///|
impl @moonspec.World for RdfWorld with fn configure(self, setup) {
  setup.given1("the document:", (doc : @moonspec.DocString) => {
    self.text = doc.content
  })
  setup.when1("a caller asks for the format of {string}", (path : String) => {
    self.selected = @rdf.RdfFormat::of_path(path).map(format_name)
  })
  setup.when1("the document is parsed as {string}", (name : String) => {
    self.parse(name, base=None)
  })
  setup.when2("the document is parsed as {string} with the base IRI {string}", (
    name : String,
    base : String,
  ) => {
    let iri = @rdf.Iri(base) catch {
      _ => fail("the base IRI is not valid: \{base}")
    }
    self.parse(name, base=Some(iri))
  })
  setup.then1("the RDF library selects {string}", (name : String) => {
    @expect.expect(self.selected).to_equal(Some(name))
  })
  setup.then0("the RDF library selects no format", () => {
    @expect.expect(self.selected).to_equal(None)
  })
  setup.then1("the dataset is isomorphic to the N-Quads:", (
    doc : @moonspec.DocString,
  ) => {
    let expected = @rdf.parse_rdf(doc.content, @rdf.RdfFormat::NQuads) catch {
      e => fail("the expected N-Quads are not valid: \{e.message()}")
    }
    let actual = self.parsed()
    match @support.first_difference(actual, expected) {
      None => ()
      Some(difference) => fail(difference)
    }
  })
  setup.then1("the dataset has the subject {string}", (subject : String) => {
    let iri = @rdf.Iri(subject) catch {
      _ => fail("the subject is not an IRI: \{subject}")
    }
    let quads = self.parsed().match_quads(subject=Some(IriSubject(iri)))
    @expect.expect(quads.length() > 0).to_be_true()
  })
  setup.then2("the RDF library raises a {string} parse error with line {int}", (
    name : String,
    line : Int32,
  ) => {
    guard self.failure is Some(error) else {
      fail("the document was read without an error")
    }
    @expect.expect_all(s => {
      s.expect(error_format_name(error)).to_equal(name)
      s.expect(error.line()).to_equal(line)
    })
  })
  setup.then2(
    "the RDF library raises a {string} parse error that names {string}",
    (name : String, url : String) => {
      guard self.failure is Some(error) else {
        fail("the document was read without an error")
      }
      @expect.expect_all(s => {
        s.expect(error_format_name(error)).to_equal(name)
        s.expect(error.message().contains(url)).to_be_true()
        s
        .expect(
          match error {
            JsonLd(RemoteContext(url=named)) => named
            _ => ""
          },
        )
        .to_equal(url)
      })
    },
  )
  setup.then1(
    "the dataset contains {int} triple in a graph whose name is a blank node",
    (count : Int32) => {
      let quads = self.parsed().quads()
      @expect.expect_all(s => {
        s.expect(quads.length()).to_equal(count)
        s.expect(quads[0].graph() is BlankGraph(_)).to_be_true()
      })
    },
  )
}

///|
async test "RDF format acceptance scenarios" {
  @moonspec.run_or_fail(
    () => RdfWorld::RdfWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File("rdf-acceptance/features/formats.feature"),
    ]),
  )
}
