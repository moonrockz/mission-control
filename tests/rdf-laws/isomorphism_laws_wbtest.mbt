// Laws for the dataset isomorphism helper in `tests/rdf-support`.

///|
fn iri(raw : String) -> @rdf.Iri {
  @rdf.Iri(raw) catch {
    _ => abort("valid iri")
  }
}

///|
fn bnode(label : String) -> @rdf.BlankNodeId {
  @rdf.BlankNodeId(label) catch {
    _ => abort("valid blank node label")
  }
}

///|
/// A small random dataset. Blank nodes can be subjects, objects and graph
/// names. The pools are small, so quads often share nodes.
#derive(Debug)
priv struct DatasetSeed {
  words : Array[UInt32]
}

///|
impl @quickcheck.Arbitrary for DatasetSeed with fn arbitrary(size, state) {
  { words: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for DatasetSeed with fn shrink(self) {
  @shrink.Shrink::shrink(self.words).map(w => { words: w, })
}

///|
fn pick_index(word : UInt32, shift : Int32, modulo : Int32) -> Int32 {
  ((word >> shift) % modulo.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn quad_of_word(word : UInt32) -> @rdf.Quad {
  let predicate = iri("https://example.org/p\{pick_index(word, 0, 2)}")
  let subject = if pick_index(word, 2, 3) == 0 {
    @rdf.Subject::IriSubject(
      iri("https://example.org/s\{pick_index(word, 4, 2)}"),
    )
  } else {
    @rdf.Subject::BlankSubject(bnode("n\{pick_index(word, 6, 4)}"))
  }
  let object = match pick_index(word, 8, 3) {
    0 =>
      @rdf.ObjectTerm::IriObject(
        iri("https://example.org/o\{pick_index(word, 10, 2)}"),
      )
    1 =>
      @rdf.ObjectTerm::LiteralObject(
        @rdf.Literal::Plain("v\{pick_index(word, 12, 2)}"),
      )
    _ => @rdf.ObjectTerm::BlankObject(bnode("n\{pick_index(word, 14, 4)}"))
  }
  let graph = match pick_index(word, 16, 4) {
    0 => @rdf.GraphName::NamedGraph(iri("https://example.org/g"))
    1 => @rdf.GraphName::BlankGraph(bnode("n\{pick_index(word, 18, 4)}"))
    _ => @rdf.GraphName::DefaultGraph
  }
  @rdf.Quad(graph~, subject~, predicate~, object~)
}

///|
fn dataset_of(seed : DatasetSeed) -> @rdf.Dataset {
  @rdf.Dataset(seed.words.map(quad_of_word))
}

///|
/// Reverses the quad order before the dataset is built.
fn reversed(d : @rdf.Dataset) -> @rdf.Dataset {
  let quads : Array[@rdf.Quad] = []
  for q in d.quads() {
    quads.push(q)
  }
  quads.rev_in_place()
  @rdf.Dataset(quads)
}

///|
/// A ground quad that the generated datasets never contain.
fn fresh_ground_quad() -> @rdf.Quad {
  @rdf.Quad(
    graph=@rdf.GraphName::DefaultGraph,
    subject=@rdf.Subject::IriSubject(iri("https://example.org/fresh")),
    predicate=iri("https://example.org/fresh-p"),
    object=@rdf.ObjectTerm::IriObject(iri("https://example.org/fresh-o")),
  )
}

///|
/// A blank node cycle of `size` nodes with labels `<prefix>0` and up.
fn cycle(prefix : String, size : Int32) -> Array[@rdf.Quad] {
  let quads : Array[@rdf.Quad] = []
  for i in 0..<size {
    quads.push(
      @rdf.Quad(
        graph=@rdf.GraphName::DefaultGraph,
        subject=@rdf.Subject::BlankSubject(bnode("\{prefix}\{i}")),
        predicate=iri("https://example.org/next"),
        object=@rdf.ObjectTerm::BlankObject(bnode("\{prefix}\{(i + 1) % size}")),
      ),
    )
  }
  quads
}

///|
test "law: isomorphic is reflexive" {
  @expect.for_all(
    (input : DatasetSeed) => {
      let d = dataset_of(input)
      @expect.expect_all(s => s.expect(@support.isomorphic(d, d)).to_be_true())
    },
    count=80U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0101UL,
  )
}

///|
test "law: isomorphic is symmetric" {
  @expect.for_all(
    (pair : (DatasetSeed, DatasetSeed)) => {
      let a = dataset_of(pair.0)
      let b = dataset_of(pair.1)
      @expect.expect_all(s => {
        s.expect(@support.isomorphic(a, b)).to_equal(@support.isomorphic(b, a))
      })
    },
    count=80U,
    max_size=6U,
    max_shrinks=100U,
    seed=0x1493_0102UL,
  )
}

///|
test "law: a dataset is isomorphic to its relabelled copy" {
  @expect.for_all(
    (input : DatasetSeed) => {
      let d = dataset_of(input)
      let r = d.relabel_blank_nodes("r")
      @expect.expect_all(s => {
        s.expect(@support.isomorphic(d, r)).to_be_true()
        s.expect(@support.isomorphic(r, d)).to_be_true()
        s.expect(@support.first_difference(d, r)).to_equal(None)
      })
    },
    count=80U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0103UL,
  )
}

///|
test "law: isomorphic ignores the quad order" {
  @expect.for_all(
    (input : DatasetSeed) => {
      let d = dataset_of(input)
      let flipped = reversed(d.relabel_blank_nodes("q"))
      @expect.expect_all(s => {
        s.expect(@support.isomorphic(d, flipped)).to_be_true()
      })
    },
    count=80U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0104UL,
  )
}

///|
test "law: an added ground quad breaks isomorphism" {
  @expect.for_all(
    (input : DatasetSeed) => {
      let d = dataset_of(input)
      let bigger = d.with_quad(fresh_ground_quad())
      @expect.expect_all(s => {
        s.expect(@support.isomorphic(d, bigger)).to_be_false()
        s.expect(@support.isomorphic(bigger, d)).to_be_false()
        s.expect(@support.first_difference(d, bigger) is Some(_)).to_be_true()
      })
    },
    count=80U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0105UL,
  )
}

///|
test "two 6-cycles are not isomorphic to a 6-cycle and two 3-cycles" {
  let two_sixes = @rdf.Dataset(cycle("a", 6) + cycle("b", 6))
  let mixed = @rdf.Dataset(cycle("c", 6) + cycle("d", 3) + cycle("e", 3))
  @expect.expect_all(s => {
    s.expect(@support.isomorphic(two_sixes, mixed)).to_be_false()
    s.expect(@support.isomorphic(mixed, two_sixes)).to_be_false()
    s
    .expect(@support.first_difference(two_sixes, mixed) is Some(_))
    .to_be_true()
  })
}

///|
test "a renamed 6-cycle pair stays isomorphic and uses blank graph names" {
  let base = cycle("a", 6) + cycle("b", 6)
  let d = @rdf.Dataset(base)
  let e = @rdf.Dataset(cycle("x", 6) + cycle("y", 6))
  let in_graph = @rdf.Dataset(
    base.map(q => {
      @rdf.Quad(
        graph=@rdf.GraphName::BlankGraph(bnode("a0")),
        subject=q.subject(),
        predicate=q.predicate(),
        object=q.object(),
      )
    }),
  )
  @expect.expect_all(s => {
    s.expect(@support.isomorphic(d, e)).to_be_true()
    s.expect(@support.isomorphic(d, in_graph)).to_be_false()
  })
}

///|
test "law: first_difference names the added ground quad" {
  @expect.for_all(
    (input : DatasetSeed) => {
      let d = dataset_of(input)
      let extra = fresh_ground_quad()
      let text = "<https://example.org/fresh> <https://example.org/fresh-p> <https://example.org/fresh-o> @default"
      @expect.expect_all(s => {
        match @support.first_difference(d, d.with_quad(extra)) {
          Some(m) => s.expect(m.contains(text)).to_be_true()
          None => s.expect(false).to_be_true()
        }
        match @support.first_difference(d.with_quad(extra), d) {
          Some(m) => s.expect(m.contains(text)).to_be_true()
          None => s.expect(false).to_be_true()
        }
      })
    },
    count=80U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0106UL,
  )
}
