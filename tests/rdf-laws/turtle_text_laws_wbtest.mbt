// Laws for the text that `serialize_turtle` writes and for the prefix
// declarations that `turtle_prefixes` reads. The helpers `iri`, `bnode`,
// `pick_index`, `TripleSeed`, `escaped_values` and `language_tags` come from
// the other files of this package.

///|
/// Blank node labels at the limits of what `BlankNodeId` accepts: a digit or
/// `_` first, a `-` or a `.` inside, a `-` last, and a label that looks like a
/// label that the reader makes.
let limit_labels : ReadOnlyArray[String] = [
  "n0", "0", "_x", "a-b", "a.b", "a..b", "x-", "gen0", "B_1",
]

///|
/// The prefixes of the laws. `inner` is inside the namespace of `ex`, so the
/// order of the list decides which of the two a term gets.
let law_prefixes : ReadOnlyArray[(String, String)] = [
  ("ex", "https://example.org/"),
  ("inner", "https://example.org/inner/"),
  ("skos", "http://www.w3.org/2004/02/skos/core#"),
  ("xsd", "http://www.w3.org/2001/XMLSchema#"),
  ("unused", "https://unused.example/"),
]

///|
/// A list of the law prefixes in an order that the word decides.
fn prefix_list_of_word(word : UInt32) -> Array[(String, @rdf.Iri)] {
  let pool : Array[(String, @rdf.Iri)] = law_prefixes
    .iter()
    .map(p => (p.0, iri(p.1)))
    .collect()
  let out : Array[(String, @rdf.Iri)] = []
  let mut rest = word
  while !pool.is_empty() {
    let index = (rest % pool.length().reinterpret_as_uint()).reinterpret_as_int()
    out.push(pool.remove(index))
    rest = rest / 5U + 1U
  }
  out
}

///|
/// A triple with terms in the namespaces of the law prefixes, with blank node
/// labels at the limits, and with the literals of `escaped_values`.
fn text_triple_of_word(word : UInt32) -> @rdf.Triple {
  let subject = match pick_index(word, 0, 4) {
    0 =>
      @rdf.Subject::BlankSubject(
        bnode(limit_labels[pick_index(word, 2, limit_labels.length())]),
      )
    1 =>
      @rdf.Subject::IriSubject(
        iri("https://example.org/inner/s\{pick_index(word, 4, 3)}"),
      )
    _ =>
      @rdf.Subject::IriSubject(
        iri("https://example.org/s\{pick_index(word, 4, 3)}"),
      )
  }
  let predicate = match pick_index(word, 22, 3) {
    0 => iri("http://www.w3.org/2004/02/skos/core#related")
    1 => @rdf.Iri::rdf_type()
    _ => iri("https://example.org/p\{pick_index(word, 20, 2)}")
  }
  let object = match pick_index(word, 6, 4) {
    0 =>
      @rdf.ObjectTerm::IriObject(
        iri("https://example.org/inner/o\{pick_index(word, 8, 3)}"),
      )
    1 =>
      @rdf.ObjectTerm::BlankObject(
        bnode(limit_labels[pick_index(word, 10, limit_labels.length())]),
      )
    2 =>
      @rdf.ObjectTerm::IriObject(
        // A local name that a prefixed name cannot have.
        iri("https://example.org/a.b/\{pick_index(word, 8, 3)}"),
      )
    _ => @rdf.ObjectTerm::LiteralObject(literal_of_word(word))
  }
  @rdf.Triple(subject~, predicate~, object~)
}

///|
fn read_only(triples : Array[@rdf.Triple]) -> ReadOnlyArray[@rdf.Triple] {
  ReadOnlyArray::from_array(triples.copy())
}

///|
/// The prefix names of the `@prefix` lines at the start of a text.
fn declared_names(text : String) -> Array[String] {
  let out : Array[String] = []
  for line in text.split("\n") {
    let line = line.to_owned()
    guard line.has_prefix("@prefix ") else { break }
    guard line.find(":") is Some(colon) else { break }
    out.push(line[8:colon].to_owned())
  }
  out
}

///|
/// True when `local` is a local name that the writer puts after a prefix.
fn safe_local(local_part : String) -> Bool {
  !local_part.is_empty() &&
  !local_part.has_prefix("-") &&
  local_part
  .iter()
  .all(c => {
    (c >= 'a' && c <= 'z') ||
    (c >= 'A' && c <= 'Z') ||
    (c >= '0' && c <= '9') ||
    c == '_' ||
    c == '-'
  })
}

///|
/// The names of the prefixes that the triples use, in the order of the list.
/// A term uses the first prefix of the list that can write it.
fn expected_names(
  triples : Array[@rdf.Triple],
  prefixes : Array[(String, @rdf.Iri)],
) -> Array[String] {
  let terms : Array[String] = []
  for t in triples {
    if t.subject() is IriSubject(s) {
      terms.push(s.as_str())
    }
    if t.predicate() != @rdf.Iri::rdf_type() {
      terms.push(t.predicate().as_str())
    }
    match t.object() {
      IriObject(o) => terms.push(o.as_str())
      // The words `true` and `false` have no datatype IRI in the text.
      LiteralObject(Typed(value~, datatype~)) if datatype !=
        @rdf.Iri::xsd_string() &&
        !(datatype == @rdf.Iri::xsd_boolean() &&
        (value == "true" || value == "false")) => terms.push(datatype.as_str())
      _ => ()
    }
  }
  let used : Array[String] = []
  for term in terms {
    for entry in prefixes {
      let ns = entry.1.as_str()
      if term.has_prefix(ns) && safe_local(term[ns.length():].to_owned()) {
        if !used.contains(entry.0) {
          used.push(entry.0)
        }
        break
      }
    }
  }
  prefixes.iter().map(p => p.0).filter(name => used.contains(name)).collect()
}

///|
test "law: the Turtle text is the same for each order of the triples" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(text_triple_of_word)
      let prefixes = prefix_list_of_word(input.words.get(0).unwrap_or(0U))
      let text = @rdf.serialize_turtle(read_only(triples), prefixes~)
      let backwards = triples.rev()
      let rotated = triples.copy()
      if rotated.length() > 1 {
        rotated.push(rotated.remove(0))
      }
      @expect.expect_all(s => {
        s
        .expect(@rdf.serialize_turtle(read_only(backwards), prefixes~))
        .to_equal(text)
        s
        .expect(@rdf.serialize_turtle(read_only(rotated), prefixes~))
        .to_equal(text)
        s.expect(text.contains("\r")).to_be_false()
      })
    },
    count=80U,
    max_size=14U,
    max_shrinks=100U,
    seed=0x1493_0301UL,
  )
}

///|
test "law: a repeated triple and a repeated prefix name do not change the text" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(text_triple_of_word)
      let prefixes = prefix_list_of_word(input.words.get(0).unwrap_or(0U))
      let text = @rdf.serialize_turtle(read_only(triples), prefixes~)
      let twice = triples + triples
      // Each name a second time, with a namespace that no term has.
      let again = prefixes +
        prefixes.map(p => (p.0, iri("https://second.example/\{p.0}/")))
      @expect.expect_all(s => {
        s
        .expect(@rdf.serialize_turtle(read_only(twice), prefixes~))
        .to_equal(text)
        s
        .expect(@rdf.serialize_turtle(read_only(triples), prefixes=again))
        .to_equal(text)
      })
    },
    count=80U,
    max_size=14U,
    max_shrinks=100U,
    seed=0x1493_0302UL,
  )
}

///|
test "law: the declarations are the used prefixes in the order of the list" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(text_triple_of_word)
      let prefixes = prefix_list_of_word(input.words.get(0).unwrap_or(0U))
      let text = @rdf.serialize_turtle(read_only(triples), prefixes~)
      @expect.expect(declared_names(text)).to_equal(
        expected_names(triples, prefixes),
      )
    },
    count=120U,
    max_size=14U,
    max_shrinks=100U,
    seed=0x1493_0303UL,
  )
}

///|
test "law: the Turtle text is a fixed point of parse and serialize" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(text_triple_of_word)
      let prefixes = prefix_list_of_word(input.words.get(0).unwrap_or(0U))
      let text = @rdf.serialize_turtle(read_only(triples), prefixes~)
      let parsed = @rdf.parse_turtle(text) catch {
        e => fail("the text was refused: \{@debug.to_string(e)}\n\{text}")
      }
      let declared = @rdf.turtle_prefixes(text) catch {
        e =>
          fail("the declarations were refused: \{@debug.to_string(e)}\n\{text}")
      }
      let again = parsed.quads().iter().map(q => q.triple()).collect()
      @expect.expect_all(s => {
        // The reader keeps each blank node label, so the datasets are equal
        // and not only isomorphic.
        s.expect(parsed).to_equal(@rdf.Dataset::from_triples(triples))
        s
        .expect(@rdf.serialize_turtle(read_only(again), prefixes~))
        .to_equal(text)
        // The declarations of the text alone give the same text.
        s
        .expect(@rdf.serialize_turtle(read_only(again), prefixes=declared))
        .to_equal(text)
      })
    },
    count=120U,
    max_size=14U,
    max_shrinks=100U,
    seed=0x1493_0304UL,
  )
}

///|
test "law: a blank node label that the constructor accepts keeps its text" {
  @expect.for_all(
    (input : TripleSeed) => {
      // A label from the characters that the constructor permits.
      let alphabet = ['a', 'Z', '0', '9', '_', '-', '.']
      let buf = StringBuilder()
      for word in input.words {
        buf.write_char(alphabet[pick_index(word, 0, alphabet.length())])
      }
      let label = buf.to_string()
      match (Ok(@rdf.BlankNodeId(label)) catch { _ => Err(()) }) {
        Err(_) =>
          // The refused labels are the labels that Turtle cannot write.
          @expect.expect(
            label.is_empty() ||
            label.has_prefix("-") ||
            label.has_prefix(".") ||
            label.has_suffix("."),
          ).to_be_true()
        Ok(id) => {
          let triple = @rdf.Triple(
            subject=BlankSubject(id),
            predicate=iri("https://example.org/p"),
            object=BlankObject(id),
          )
          let text = @rdf.serialize_turtle([triple])
          let parsed = @rdf.parse_turtle(text) catch {
            e => fail("the text was refused: \{@debug.to_string(e)}\n\{text}")
          }
          @expect.expect(parsed).to_equal(@rdf.Dataset::from_triples([triple]))
        }
      }
    },
    count=200U,
    max_size=8U,
    max_shrinks=100U,
    seed=0x1493_0305UL,
  )
}

///|
test "law: the declarations with a base IRI give a text that needs no base" {
  let base = iri(
    "https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl",
  )
  @expect.for_all(
    (input : TripleSeed) => {
      // A document with a relative namespace and relative IRI references.
      let lines = [
        "@prefix : <#> .", "@prefix other: <other.ttl#> .", "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .",
      ]
      for word in input.words {
        let subject = ":s\{pick_index(word, 0, 3)}"
        let object = match pick_index(word, 2, 3) {
          0 => "other:o\{pick_index(word, 4, 3)}"
          1 => "<sibling.ttl#o\{pick_index(word, 4, 3)}>"
          _ => "\"v\{pick_index(word, 4, 3)}\"@en"
        }
        lines.push("\{subject} skos:related \{object} .")
      }
      let document = lines.join("\n")
      let parsed = @rdf.parse_turtle(document, base~) catch {
        e =>
          fail("the document was refused: \{@debug.to_string(e)}\n\{document}")
      }
      let prefixes = @rdf.turtle_prefixes(document, base~) catch {
        e =>
          fail(
            "the declarations were refused: \{@debug.to_string(e)}\n\{document}",
          )
      }
      let triples = parsed.quads().iter().map(q => q.triple()).collect()
      let text = @rdf.serialize_turtle(read_only(triples), prefixes~)
      let again = @rdf.parse_turtle(text) catch {
        e => fail("the text needs a base: \{@debug.to_string(e)}\n\{text}")
      }
      @expect.expect_all(s => {
        s.expect(again).to_equal(parsed)
        s.expect(text.contains("@base")).to_be_false()
      })
    },
    count=60U,
    max_size=10U,
    max_shrinks=100U,
    seed=0x1493_0306UL,
  )
}

///|
/// The first word of each line of a Turtle text that starts a subject, with
/// the word after it.
fn subject_starts(text : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for line in text.split("\n") {
    let line = line.to_owned()
    if line.is_empty() || line.has_prefix(" ") || line.has_prefix("@prefix ") {
      continue
    }
    let words = line.split(" ").map(word => word.to_owned()).collect()
    out.push((words[0], words.get(1).unwrap_or("")))
  }
  out
}

///|
test "law: the subjects are in the order of their characters, and rdf:type is the first predicate" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(text_triple_of_word)
      // With no prefix, the text has each IRI in full.
      let text = @rdf.serialize_turtle(read_only(triples), prefixes=[])
      let iris : Array[String] = []
      let blanks : Array[String] = []
      let typed : Array[String] = []
      for triple in triples {
        let word = match triple.subject() {
          IriSubject(subject) => {
            let word = "<\{subject.as_str()}>"
            if !iris.contains(word) {
              iris.push(word)
            }
            word
          }
          BlankSubject(id) => {
            let word = "_:\{id.as_str()}"
            if !blanks.contains(word) {
              blanks.push(word)
            }
            word
          }
        }
        if triple.predicate() == @rdf.Iri::rdf_type() && !typed.contains(word) {
          typed.push(word)
        }
      }
      // `String::compare` puts a shorter text first. The order of the
      // characters is `lexical_compare`.
      iris.sort_by((a, b) => a.lexical_compare(b))
      blanks.sort_by((a, b) => a.lexical_compare(b))
      let starts = subject_starts(text)
      @expect.expect_all(s => {
        s.expect(starts.map(start => start.0)).to_equal(iris + blanks)
        for start in starts {
          s
          .expect(start.1 == "a", label="\{start.0} in\n\{text}")
          .to_equal(typed.contains(start.0))
        }
      })
    },
    count=120U,
    max_size=14U,
    max_shrinks=100U,
    seed=0x1493_0307UL,
  )
}

///|
/// The triple with a plain literal in place of an `xsd:string` literal.
fn as_plain(triple : @rdf.Triple) -> @rdf.Triple {
  match triple.object() {
    LiteralObject(Typed(value~, datatype~)) if datatype ==
      @rdf.Iri::xsd_string() =>
      @rdf.Triple(
        subject=triple.subject(),
        predicate=triple.predicate(),
        object=LiteralObject(Plain(value)),
      )
    _ => triple
  }
}

///|
/// A triple with one of a few texts as a plain literal, as an `xsd:string`
/// literal or as a literal with a language tag, so that the three kinds meet
/// with one text for one subject.
fn string_triple_of_word(word : UInt32) -> @rdf.Triple {
  let value = ["a", "b", ""][pick_index(word, 0, 3)]
  let literal = match pick_index(word, 2, 3) {
    0 => @rdf.Literal::Plain(value)
    1 => @rdf.Literal::Typed(value~, datatype=@rdf.Iri::xsd_string())
    _ =>
      @rdf.Literal::LangString(
        value~,
        lang=@rdf.LangTag(language_tags[pick_index(word, 4, 2)]) catch {
          _ => abort("valid language tag")
        },
      )
  }
  @rdf.Triple(
    subject=IriSubject(iri("https://example.org/s\{pick_index(word, 6, 2)}")),
    predicate=iri("https://example.org/p"),
    object=LiteralObject(literal),
  )
}

///|
test "law: an xsd:string literal is the plain literal with its text in the Turtle text" {
  @expect.for_all(
    (input : TripleSeed) => {
      let triples = input.words.map(string_triple_of_word)
      // With no prefix, a datatype is in the text in full.
      let text = @rdf.serialize_turtle(read_only(triples), prefixes=[])
      let plain = triples.map(as_plain)
      let parsed = @rdf.parse_turtle(text) catch {
        e => fail("the text was refused: \{@debug.to_string(e)}\n\{text}")
      }
      let again = parsed.quads().iter().map(q => q.triple()).collect()
      @expect.expect_all(s => {
        s
        .expect(@rdf.serialize_turtle(read_only(plain), prefixes=[]))
        .to_equal(text)
        s.expect(text.contains("XMLSchema#string")).to_be_false()
        s.expect(parsed).to_equal(@rdf.Dataset::from_triples(plain))
        s
        .expect(@rdf.serialize_turtle(read_only(again), prefixes=[]))
        .to_equal(text)
      })
    },
    count=120U,
    max_size=10U,
    max_shrinks=100U,
    seed=0x1493_0308UL,
  )
}

///|
/// The text of `objects` as the objects of one subject and one predicate, and
/// the text that the writer gives for the statements that a reader gets from
/// that text.
fn text_and_text_again(objects : Array[@rdf.Literal]) -> (String, String) {
  let triples = objects.map(literal => {
    @rdf.Triple(
      subject=IriSubject(iri("https://example.org/s")),
      predicate=iri("https://example.org/p"),
      object=LiteralObject(literal),
    )
  })
  let text = @rdf.serialize_turtle(read_only(triples), prefixes=[])
  let parsed = @rdf.parse_turtle(text) catch {
    e => abort("the text was refused: \{@debug.to_string(e)}\n\{text}")
  }
  let again = parsed.quads().iter().map(q => q.triple()).collect()
  (text, @rdf.serialize_turtle(read_only(again), prefixes=[]))
}

///|
test "a plain literal and the xsd:string literal with its text are one statement of the text" {
  let (text, again) = text_and_text_again([
    Plain("a"),
    Typed(value="a", datatype=@rdf.Iri::xsd_string()),
  ])
  @expect.expect_all(s => {
    s
    .expect(text)
    .to_equal("<https://example.org/s> <https://example.org/p> \"a\" .\n")
    s.expect(again).to_equal(text)
  })
}

///|
test "an xsd:string literal is before the literal with a language tag and the same text" {
  let (text, again) = text_and_text_again([
    LangString(value="a", lang=@rdf.LangTag("en")),
    Typed(value="a", datatype=@rdf.Iri::xsd_string()),
  ])
  @expect.expect_all(s => {
    s
    .expect(text)
    .to_equal(
      "<https://example.org/s> <https://example.org/p> \"a\", \"a\"@en .\n",
    )
    s.expect(again).to_equal(text)
  })
}
