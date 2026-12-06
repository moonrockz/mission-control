// Property-based laws for the vocabulary term projection.

///|
fn law_iri(name : String) -> @rdf.Iri {
  @rdf.Iri("https://org.example/glossary#\{name}") catch {
    _ => abort("valid iri")
  }
}

///|
/// The name at `offset` steps after the pick of `word`. Offsets that differ
/// by less than the length of `local_names` give different names.
fn name_at(word : UInt32, offset : Int32) -> String {
  local_names[(pick(word, local_names.length()) + offset) % local_names.length()]
}

///|
fn graph_named(name : String) -> @rdf.GraphName {
  @rdf.GraphName::NamedGraph(
    @rdf.Iri("urn:mc:graph:\{name}") catch {
      _ => abort("valid graph")
    },
  )
}

///|
/// A concept with 2 or 3 alt labels, hidden labels, `broader`, `narrower` and
/// `related` links, and all five constraint kinds, in the graph `graph`.
fn make_rich_concept(
  seed : ConceptSeed,
  graph : @rdf.GraphName,
) -> @rdf.SkosConcept {
  let name = name_at(seed.a, 0)
  let extra = pick(seed.flags, 2)
  let alts = ["Alias-\{name}-1", "Alias-\{name}-2"]
  if extra == 1 {
    alts.push("Alias-\{name}-3")
  }
  @rdf.SkosConcept(
    iri=law_iri(name),
    graph~,
    pref_label=labels[pick(seed.c, labels.length())],
    definition="Definition for \{name}",
    alt_labels=alts,
    hidden_labels=["Hidden-\{name}-1", "Hidden-\{name}-2"],
    deprecated=(seed.flags & 2U) == 2U,
    broader=[
      law_iri(name_at(seed.b, 1)),
      law_iri(name_at(seed.b, 2)),
      law_iri(name_at(seed.b, 3)),
    ],
    narrower=[law_iri(name_at(seed.b, 4)), law_iri(name_at(seed.b, 5))],
    related=[law_iri(name_at(seed.c, 6)), law_iri(name_at(seed.c, 7))],
    constraints=[
      MinLength(pick(seed.flags >> 2, 16) + 1),
      MaxLength(100),
      Pattern("^[A-Z0-9-]+$"),
      Datatype(@rdf.Iri::xsd_string()),
      Note("Note for \{name}"),
    ],
  )
}

///|
/// The same SKOS concepts in two named graphs, with the second concept
/// derived from the same seed.
fn vocabulary_dataset(seed : ConceptSeed) -> @rdf.Dataset {
  let other = { a: seed.c, b: seed.a, c: seed.b, flags: seed.flags ^ 1U, }
  @rdf.Dataset(
    @rdf.concept_to_quads(make_rich_concept(seed, graph_named("one"))) +
    @rdf.concept_to_quads(make_rich_concept(seed, graph_named("two"))) +
    @rdf.concept_to_quads(make_rich_concept(other, graph_named("two"))),
  )
}

///|
fn sorted_strings(items : ReadOnlyArray[String]) -> Array[String] {
  let out = items.iter().collect()
  out.sort()
  out
}

///|
fn sorted_iris(items : ReadOnlyArray[@rdf.Iri]) -> Array[@rdf.Iri] {
  let out = items.iter().collect()
  out.sort_by((a, b) => a.compare(b))
  out
}

///|
/// A dataset with SKOS concepts, a class with labels in four languages, a
/// comment, `rdfs:subClassOf` links and an `owl:Restriction` blank node, and
/// a property with an `rdfs:subPropertyOf` link.
fn mixed_vocabulary_dataset(seed : ConceptSeed) -> @rdf.Dataset {
  let class_name = name_at(seed.a, 5)
  let class_iri = @rdf.IriSubject(law_iri(class_name))
  let property_iri = @rdf.IriSubject(law_iri(name_at(seed.a, 7)))
  let restriction = @rdf.BlankNodeId("r0") catch { _ => abort("valid label") }
  let graph = graph_named("mixed")
  fn quad(subject, predicate, object) {
    @rdf.Quad(graph~, subject~, predicate~, object~)
  }

  fn literal(value : String, tag : String) {
    @rdf.LiteralObject(
      @rdf.LangString(
        value~,
        lang=@rdf.LangTag(tag) catch { _ => abort("valid tag") },
      ),
    )
  }

  let quads = [
    quad(class_iri, @rdf.Iri::rdf_type(), @rdf.IriObject(@rdf.Iri::owl_class())),
    quad(
      class_iri,
      @rdf.Iri::rdfs_label(),
      literal("Darlehen \{class_name}", "de"),
    ),
    quad(class_iri, @rdf.Iri::rdfs_label(), literal("loan \{class_name}", "en")),
    quad(class_iri, @rdf.Iri::rdfs_label(), literal("pret \{class_name}", "fr")),
    quad(
      class_iri,
      @rdf.Iri::rdfs_label(),
      literal("prestito \{class_name}", "it"),
    ),
    quad(class_iri, @rdf.Iri::rdfs_comment(), literal("A contract.", "en")),
    quad(
      class_iri,
      @rdf.Iri::rdfs_sub_class_of(),
      @rdf.IriObject(law_iri(name_at(seed.c, 2))),
    ),
    quad(
      class_iri,
      @rdf.Iri::rdfs_sub_class_of(),
      @rdf.IriObject(law_iri(name_at(seed.c, 3))),
    ),
    quad(
      class_iri,
      @rdf.Iri::rdfs_sub_class_of(),
      @rdf.BlankObject(restriction),
    ),
    quad(
      @rdf.BlankSubject(restriction),
      @rdf.Iri::rdf_type(),
      @rdf.IriObject(law_iri("Restriction")),
    ),
    quad(
      property_iri,
      @rdf.Iri::rdf_type(),
      @rdf.IriObject(@rdf.Iri::owl_object_property()),
    ),
    quad(
      property_iri,
      @rdf.Iri::rdfs_sub_property_of(),
      @rdf.IriObject(law_iri(name_at(seed.b, 5))),
    ),
  ]
  @rdf.Dataset(quads + @rdf.concept_to_quads(make_rich_concept(seed, graph)))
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
      // law pairs a term and a concept by graph and IRI.
      for c in concepts {
        guard terms
          .iter()
          .find_first(t => t.iri() == c.iri() && t.graph() == c.graph())
          is Some(t) else {
          fail("no term for \{c.iri()}")
        }
        // `SkosConcept` sorts its collections and `VocabularyTerm` keeps the
        // dataset order. The law compares the collections as sorted values.
        @expect.expect_all(s => {
          s.expect(t.kind()).to_equal(Concept)
          s.expect(t.label()).to_equal(c.pref_label())
          s.expect(t.definition()).to_equal(c.definition())
          s.expect(t.deprecated()).to_equal(c.deprecated())
          s
          .expect(sorted_strings(t.alt_labels()))
          .to_equal(sorted_strings(c.alt_labels()))
          s
          .expect(sorted_strings(t.hidden_labels()))
          .to_equal(sorted_strings(c.hidden_labels()))
          s.expect(sorted_iris(t.broader())).to_equal(sorted_iris(c.broader()))
          s
          .expect(sorted_iris(t.narrower()))
          .to_equal(sorted_iris(c.narrower()))
          s.expect(sorted_iris(t.related())).to_equal(sorted_iris(c.related()))
          s.expect(t.constraints().length()).to_equal(c.constraints().length())
          s
          .expect(
            {
              let cs = t.constraints().iter().collect()
              cs.sort_by((a, b) => a.compare(b))
              cs
            },
          )
          .to_equal(c.constraints().iter().collect())
          // The generator gives each of these a non-empty value.
          s.expect(c.broader().length() >= 3).to_be_true()
          s.expect(c.hidden_labels().length()).to_equal(2)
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
      let quads = mixed_vocabulary_dataset(input).quads().iter().collect()
      let reversed = quads.rev()
      // A rotation by a seed-dependent offset gives a second, different order.
      let offset = pick(input.flags, quads.length())
      let rotated = quads[offset:].to_owned() + quads[:offset].to_owned()
      let expected = @rdf.extract_vocabulary_terms(@rdf.Dataset(quads))
      let kinds = expected.iter().map(t => t.kind()).collect()
      @expect.expect_all(s => {
        s
        .expect(@rdf.extract_vocabulary_terms(@rdf.Dataset(reversed)))
        .to_equal(expected)
        s
        .expect(@rdf.extract_vocabulary_terms(@rdf.Dataset(rotated)))
        .to_equal(expected)
        // The data has a concept, a class and a property, so the law is not
        // vacuous.
        s.expect(kinds.contains(Concept)).to_be_true()
        s.expect(kinds.contains(Class)).to_be_true()
        s.expect(kinds.contains(Property)).to_be_true()
      })
    },
    count=60U,
    max_size=16U,
    max_shrinks=100U,
    seed=0x1493_0202UL,
  )
}
