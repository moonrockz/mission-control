///|
/// The scenario state of the vocabulary projection acceptance suite. Each
/// scenario owns its World.
struct VocabularyWorld {
  mut dataset : @rdf.Dataset?
  mut terms : ReadOnlyArray[@rdf.VocabularyTerm]
}

///|
fn VocabularyWorld::VocabularyWorld() -> VocabularyWorld {
  { dataset: None, terms: [], }
}

///|
fn VocabularyWorld::term(
  self : VocabularyWorld,
  iri : String,
) -> @rdf.VocabularyTerm raise {
  for t in self.terms {
    if t.iri().as_str() == iri {
      return t
    }
  }
  fail("the projection has no term for \{iri}")
}

///|
impl @moonspec.World for VocabularyWorld with fn configure(self, setup) {
  setup.given1("the RDF file {string}", (name : String) => {
    let path = "rdf-acceptance/fixtures/" + name
    let format = @rdf.RdfFormat::of_path(path).unwrap_or(@rdf.RdfFormat::Turtle)
    let base = @rdf.Iri("https://mission-control.local/files/workspace/" + name)
    self.dataset = Some(
      @rdf.parse_rdf(@fs.read_file_to_string(path), format, base~),
    )
  })
  setup.when0("the vocabulary terms are projected", () => {
    guard self.dataset is Some(dataset) else { fail("read a file first") }
    self.terms = @rdf.extract_vocabulary_terms(dataset)
  })
  setup.then2("the projection has {int} terms of kind {string}", (
    count : Int32,
    kind : String,
  ) => {
    let found = self.terms
      .iter()
      .filter(t => Show::to_string(t.kind()) == kind)
      .count()
    @expect.expect(found).to_equal(count)
  })
  setup.then1("the projection has {int} terms", (count : Int32) => {
    @expect.expect(self.terms.length()).to_equal(count)
  })
  setup.then2("the term {string} has the label {string}", (
    iri : String,
    label : String,
  ) => @expect.expect(self.term(iri).label()).to_equal(label))
  setup.then2("the term {string} has the broader link {string}", (
    iri : String,
    target : String,
  ) => {
    let broader = self.term(iri).broader().iter().map(i => i.as_str()).collect()
    @expect.expect(broader.contains(target)).to_be_true()
  })
  setup.then2("the term {string} has {int} broader links", (
    iri : String,
    count : Int32,
  ) => @expect.expect(self.term(iri).broader().length()).to_equal(count))
}

///|
async test "vocabulary projection acceptance scenarios" {
  @moonspec.run_or_fail(
    () => VocabularyWorld::VocabularyWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "rdf-acceptance/features/vocabulary.feature",
      ),
    ]),
  )
}
