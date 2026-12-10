// Laws for the Turtle family readers (Turtle, TriG, N-Triples, N-Quads).
// The helpers `iri`, `bnode` and `pick_index` come from
// `isomorphism_laws_wbtest.mbt`.

///|
/// Pairs of a string value and its escaped form inside a quoted string of
/// N-Triples. The values have quotes, a backslash, a line feed, a tab and
/// non-ASCII characters.
let escaped_values : ReadOnlyArray[(String, String)] = [
  ("plain", "plain"),
  ("with \"quotes\"", "with \\\"quotes\\\""),
  ("back\\slash", "back\\\\slash"),
  ("line 1\nline 2", "line 1\\nline 2"),
  ("tab\there", "tab\\there"),
  ("caf\u{e9} \u{20ac}", "caf\u{e9} \u{20ac}"),
  ("", ""),
]

///|
let language_tags : ReadOnlyArray[String] = ["en", "de", "fr-CA"]

///|
/// A list of random words. Each word gives one triple.
#derive(Debug)
priv struct TripleSeed {
  words : Array[UInt32]
}

///|
impl @quickcheck.Arbitrary for TripleSeed with fn arbitrary(size, state) {
  { words: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for TripleSeed with fn shrink(self) {
  @shrink.Shrink::shrink(self.words).map(w => { words: w, })
}

///|
fn literal_of_word(word : UInt32) -> @rdf.Literal {
  let value = escaped_values[pick_index(word, 12, escaped_values.length())].0
  match pick_index(word, 16, 6) {
    0 => @rdf.Literal::Plain(value)
    // The writer gives the words `true` and `false` for these two literals,
    // and the full form for a boolean with a different text.
    3 => @rdf.Literal::Typed(value="true", datatype=@rdf.Iri::xsd_boolean())
    4 => @rdf.Literal::Typed(value="false", datatype=@rdf.Iri::xsd_boolean())
    5 => @rdf.Literal::Typed(value="1", datatype=@rdf.Iri::xsd_boolean())
    1 =>
      @rdf.Literal::LangString(
        value~,
        lang=@rdf.LangTag(
          language_tags[pick_index(word, 18, language_tags.length())],
        ) catch {
          _ => abort("valid language tag")
        },
      )
    _ => @rdf.Literal::Typed(value="42", datatype=@rdf.Iri::xsd_integer())
  }
}

///|
/// A triple with an IRI or a blank node as subject, and an IRI, a blank node
/// or a literal as object.
fn triple_of_word(word : UInt32) -> @rdf.Triple {
  let subject = if pick_index(word, 0, 3) == 0 {
    @rdf.Subject::BlankSubject(bnode("n\{pick_index(word, 2, 3)}"))
  } else {
    @rdf.Subject::IriSubject(
      iri("https://example.org/s\{pick_index(word, 4, 3)}"),
    )
  }
  let object = match pick_index(word, 6, 3) {
    0 =>
      @rdf.ObjectTerm::IriObject(
        iri("https://example.org/o\{pick_index(word, 8, 3)}"),
      )
    1 => @rdf.ObjectTerm::BlankObject(bnode("n\{pick_index(word, 10, 3)}"))
    _ => @rdf.ObjectTerm::LiteralObject(literal_of_word(word))
  }
  @rdf.Triple(
    subject~,
    predicate=iri("https://example.org/p\{pick_index(word, 20, 3)}"),
    object~,
  )
}

///|
/// One N-Triples line of a triple with no blank node. The line has no graph
/// label, so it is also valid N-Quads, Turtle and TriG.
fn ground_line_of_word(word : UInt32) -> String {
  let subject = "<https://example.org/s\{pick_index(word, 4, 3)}>"
  let predicate = "<https://example.org/p\{pick_index(word, 20, 3)}>"
  let escaped = escaped_values[pick_index(word, 12, escaped_values.length())].1
  let object = match pick_index(word, 6, 2) {
    0 => "<https://example.org/o\{pick_index(word, 8, 3)}>"
    _ =>
      match pick_index(word, 16, 3) {
        0 => "\"\{escaped}\""
        1 =>
          "\"\{escaped}\"@\{language_tags[pick_index(word, 18, language_tags.length())]}"
        _ => "\"42\"^^<http://www.w3.org/2001/XMLSchema#integer>"
      }
  }
  "\{subject} \{predicate} \{object} ."
}

///|
test "law: Turtle and TriG read the Turtle that serialize_turtle writes" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(triple_of_word)
      let expected = @rdf.Dataset::from_triples(triples)
      let text = @rdf.serialize_turtle(
        ReadOnlyArray::makei(triples.length(), i => triples[i]),
      )
      let turtle = @rdf.parse_rdf(text, @rdf.RdfFormat::Turtle) catch {
        e => fail("Turtle read failed: \{e.message()}\n\{text}")
      }
      let trig = @rdf.parse_rdf(text, @rdf.RdfFormat::TriG) catch {
        e => fail("TriG read failed: \{e.message()}\n\{text}")
      }
      @expect.expect_all(s => {
        s.expect(@support.isomorphic(turtle, expected)).to_be_true()
        s.expect(@support.isomorphic(trig, expected)).to_be_true()
      })
    },
    count=60U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0201UL,
  )
}

///|
test "law: N-Triples, N-Quads, Turtle and TriG agree on N-Triples lines" {
  @expect.for_all(
    (input : TripleSeed) => {
      let text = input.words.map(ground_line_of_word).join("\n")
      let nt = @rdf.parse_rdf(text, @rdf.RdfFormat::NTriples) catch {
        e => fail("N-Triples read failed: \{e.message()}\n\{text}")
      }
      let nq = @rdf.parse_rdf(text, @rdf.RdfFormat::NQuads) catch {
        e => fail("N-Quads read failed: \{e.message()}\n\{text}")
      }
      let turtle = @rdf.parse_rdf(text, @rdf.RdfFormat::Turtle) catch {
        e => fail("Turtle read failed: \{e.message()}\n\{text}")
      }
      let trig = @rdf.parse_rdf(text, @rdf.RdfFormat::TriG) catch {
        e => fail("TriG read failed: \{e.message()}\n\{text}")
      }
      @expect.expect_all(s => {
        s.expect(nq).to_equal(nt)
        s.expect(turtle).to_equal(nt)
        s.expect(trig).to_equal(nt)
      })
    },
    count=60U,
    max_size=12U,
    max_shrinks=100U,
    seed=0x1493_0202UL,
  )
}
