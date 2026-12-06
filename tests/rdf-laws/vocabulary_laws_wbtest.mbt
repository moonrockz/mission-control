// Property-based laws for the vocabulary term projection.

///|
fn vocabulary_dataset(seed : ConceptSeed) -> @rdf.Dataset {
  let first = make_concept(seed)
  let second = make_concept({
    a: seed.b,
    b: seed.c,
    c: seed.a,
    flags: seed.flags ^ 1U,
  })
  @rdf.Dataset(@rdf.concept_to_quads(first) + @rdf.concept_to_quads(second))
}

///|
test "law: a SKOS-only dataset gives terms that match its SkosConcepts" {
  @expect.for_all(
    (input : ConceptSeed) => {
      let dataset = vocabulary_dataset(input)
      let concepts = @rdf.extract_skos_concepts(dataset)
      let terms = @rdf.extract_vocabulary_terms(dataset)
      @expect.expect(terms.length()).to_equal(concepts.length())
      // `extract_skos_concepts` orders by the derived `Iri` compare, so the
      // law pairs a term and a concept by IRI.
      for c in concepts {
        guard terms.iter().find_first(t => t.iri() == c.iri()) is Some(t) else {
          fail("no term for \{c.iri()}")
        }
        @expect.expect_all(s => {
          s.expect(t.iri()).to_equal(c.iri())
          s.expect(t.graph()).to_equal(c.graph())
          s.expect(t.kind()).to_equal(Concept)
          s.expect(t.label()).to_equal(c.pref_label())
          s.expect(t.definition()).to_equal(c.definition())
          s.expect(t.alt_labels()).to_equal(c.alt_labels())
          s.expect(t.broader()).to_equal(c.broader())
          s.expect(t.narrower()).to_equal(c.narrower())
          s.expect(t.related()).to_equal(c.related())
          s.expect(t.deprecated()).to_equal(c.deprecated())
        })
      }
    },
    count=60U,
    max_size=16U,
    max_shrinks=100U,
    seed=0x1493_0201UL,
  )
}

///|
test "law: projection is the same under any quad order" {
  @expect.for_all(
    (input : ConceptSeed) => {
      let quads = vocabulary_dataset(input).quads().iter().collect()
      let reversed = quads.rev()
      // A rotation by a seed-dependent offset gives a second, different order.
      let offset = pick(input.flags, quads.length())
      let rotated = quads[offset:].to_owned() + quads[:offset].to_owned()
      let expected = @rdf.extract_vocabulary_terms(@rdf.Dataset(quads))
      @expect.expect_all(s => {
        s
        .expect(@rdf.extract_vocabulary_terms(@rdf.Dataset(reversed)))
        .to_equal(expected)
        s
        .expect(@rdf.extract_vocabulary_terms(@rdf.Dataset(rotated)))
        .to_equal(expected)
      })
    },
    count=60U,
    max_size=16U,
    max_shrinks=100U,
    seed=0x1493_0202UL,
  )
}
