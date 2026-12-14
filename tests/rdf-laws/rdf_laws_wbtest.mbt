// Property-based laws for `moonrockz/rdf` across all four targets
// (`wasm`, `wasm-gc`, `js`, `native`).

///|
fn pick(seed : UInt32, modulo : Int32) -> Int32 {
  (seed % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
let local_names : ReadOnlyArray[String] = [
  "PAN", "MaskedPAN", "IdempotencyKey", "MerchantAccount", "Settlement", "AuditEvent",
  "Chargeback", "TokenVault", "RedactionRule", "LedgerEntry",
]

///|
let labels : ReadOnlyArray[String] = [
  "Primary Account Number", "Masked \"PAN\"", "Idempotency Key", "Merchant Account",
  "Audit\\Event", "Line 1\nLine 2",
]

///|
#derive(Debug)
priv struct ConceptSeed {
  a : UInt32
  b : UInt32
  c : UInt32
  flags : UInt32
}

///|
impl @quickcheck.Arbitrary for ConceptSeed with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
    flags: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for ConceptSeed with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c, self.flags)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
    flags: t.3,
  })
}

///|
fn make_concept(seed : ConceptSeed) -> @rdf.SkosConcept {
  let name = local_names[pick(seed.a, local_names.length())]
  let related_name = local_names[pick(seed.b, local_names.length())]
  let label = labels[pick(seed.c, labels.length())]
  let iri = @rdf.Iri("https://org.example/glossary#\{name}") catch {
    _ => abort("valid iri")
  }
  let rel = @rdf.Iri("https://org.example/glossary#\{related_name}") catch {
    _ => abort("valid iri")
  }
  let graph = @rdf.GraphName::NamedGraph(
    @rdf.Iri("urn:mc:graph:test") catch {
      _ => abort("valid graph")
    },
  )
  let deprecated = (seed.flags & 1U) == 1U
  let min_len = pick(seed.flags >> 1, 16) + 1
  @rdf.SkosConcept(
    iri~,
    graph~,
    pref_label=label,
    definition="Definition for \{name}",
    alt_labels=["Alias-\{name}"],
    deprecated~,
    related=[rel],
    constraints=[MinLength(min_len), Pattern("^[A-Z0-9-]+$")],
  )
}

///|
test "law: Dataset::merge is commutative and idempotent" {
  @expect.for_all(
    (input : ConceptSeed) => {
      let c1 = make_concept(input)
      let c2 = make_concept({
        a: input.b,
        b: input.c,
        c: input.a,
        flags: input.flags ^ 1U,
      })
      let d1 = @rdf.Dataset(@rdf.concept_to_quads(c1))
      let d2 = @rdf.Dataset(@rdf.concept_to_quads(c2))
      let combined : Array[@rdf.Quad] = []
      for q in d1.quads() {
        combined.push(q)
      }
      for q in d2.quads() {
        combined.push(q)
      }
      let merged = d1.merge(d2)
      let first_pred = d1.quads()[0].predicate()
      let filtered = merged.filter(q => q.predicate() == first_pred)
      let expected_filtered = @rdf.Dataset(
        merged.quads().iter().filter(q => q.predicate() == first_pred).collect(),
      )
      let added = d1.with_quad(d2.quads()[0])
      let expected_added = @rdf.Dataset(
        d1.quads().iter().collect() + [d2.quads()[0]],
      )
      @expect.expect_all(s => {
        s.expect(merged).to_equal(d2.merge(d1))
        s.expect(merged).to_equal(@rdf.Dataset(combined))
        s.expect(d1.merge(d1)).to_equal(d1)
        s.expect(filtered).to_equal(expected_filtered)
        s.expect(added).to_equal(expected_added)
        s.expect(added.with_quad(d2.quads()[0])).to_equal(added)
      })
    },
    count=60U,
    max_size=16U,
    seed=0x1493_0001UL,
  )
}

///|
test "law: Turtle serialize -> parse round-trips Dataset and SkosConcept" {
  @expect.for_all(
    (input : ConceptSeed) => {
      let concept = make_concept(input)
      let ds = @rdf.Dataset(@rdf.concept_to_quads(concept))
      let ttl = @rdf.serialize_turtle(ds.triples_in(concept.graph()))
      let parsed = @rdf.parse_turtle(ttl, graph=concept.graph())
      let extracted = @rdf.extract_skos_concepts(parsed)
      @expect.expect_all(s => {
        s.expect(parsed).to_equal(ds)
        s.expect(extracted.length()).to_equal(1)
        s.expect(extracted[0]).to_equal(concept)
      })
    },
    count=60U,
    max_size=16U,
    seed=0x1493_0002UL,
  )
}

///|
test "law: JSON-LD serialize -> parse round-trips Dataset and SkosConcept" {
  @expect.for_all(
    (input : ConceptSeed) => {
      let concept = make_concept(input)
      let ds = @rdf.Dataset(@rdf.concept_to_quads(concept))
      let jld = @rdf.serialize_jsonld(ds.triples_in(concept.graph()))
      let parsed = @rdf.parse_jsonld(jld, graph=concept.graph())
      let extracted = @rdf.extract_skos_concepts(parsed)
      @expect.expect_all(s => {
        s.expect(parsed).to_equal(ds)
        s.expect(extracted.length()).to_equal(1)
        s.expect(extracted[0]).to_equal(concept)
      })
    },
    count=60U,
    max_size=16U,
    seed=0x1493_0003UL,
  )
}
