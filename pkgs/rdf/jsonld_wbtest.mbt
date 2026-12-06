// Tests for the JSON-LD 1.1 reader.

///|
fn parse_jsonld_text(
  text : String,
  base? : Iri,
  contexts~ : ContextDocuments = ContextDocuments::empty(),
) -> Dataset raise RdfParseError {
  parse_rdf(text, RdfFormat::JsonLd, base?, contexts~)
}

///|
fn jsonld_error(
  text : String,
  contexts~ : ContextDocuments = ContextDocuments::empty(),
) -> RdfParseError? {
  try {
    ignore(parse_jsonld_text(text, contexts~))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "vocabulary mapping and list" {
  let doc =
    #|{
    #|  "@context": {"@vocab": "https://example.org/"},
    #|  "@id": "https://example.org/team",
    #|  "members": {"@list": ["a", "b"]}
    #|}
  let ds = parse_jsonld_text(doc)
  guard single_object(ds, IriSubject(ex("team")), ex("members"))
    is Some(BlankObject(l1)) else {
    fail("no list head for <https://example.org/members>")
  }
  guard single_object(ds, BlankSubject(l1), rdf_iri("rest"))
    is Some(BlankObject(l2)) else {
    fail("no second list cell")
  }
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(5)
    s
    .expect(single_object(ds, BlankSubject(l1), rdf_iri("first")))
    .to_equal(Some(LiteralObject(Plain("a"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("first")))
    .to_equal(Some(LiteralObject(Plain("b"))))
    s
    .expect(single_object(ds, BlankSubject(l2), rdf_iri("rest")))
    .to_equal(Some(IriObject(rdf_iri("nil"))))
  })
}

///|
let schema_doc : String =
  #|{
  #|  "@context": "https://schema.org/",
  #|  "@id": "https://example.org/acme",
  #|  "name": "Acme"
  #|}

///|
test "remote context is refused" {
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(schema_doc))
    .to_equal(Some(JsonLd(RemoteContext(url="https://schema.org/"))))
    s
    .expect(jsonld_error(schema_doc).map(e => e.message()))
    .to_equal(Some("no context document for https://schema.org/"))
  })
}

///|
test "remote context from the map" {
  let contexts = ContextDocuments([
    (
      "https://schema.org/", "{\"@context\":{\"@vocab\":\"https://schema.org/\"}}",
    ),
  ])
  let ds = parse_jsonld_text(schema_doc, contexts~)
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s
    .expect(
      single_object(ds, IriSubject(ex("acme")), Iri("https://schema.org/name")),
    )
    .to_equal(Some(LiteralObject(Plain("Acme"))))
  })
}

///|
test "relative remote context resolves against the base" {
  let doc =
    #|{"@context": "ctx.jsonld", "@id": "item", "name": "x"}
  let contexts = ContextDocuments([
    (
      "https://example.org/data/ctx.jsonld", "{\"@context\":{\"name\":\"https://example.org/name\"}}",
    ),
  ])
  let ds = parse_jsonld_text(
    doc,
    base=Iri("https://example.org/data/doc.jsonld"),
    contexts~,
  )
  @expect.expect_all(s => {
    s
    .expect(
      single_object(
        ds,
        IriSubject(Iri("https://example.org/data/item")),
        ex("name"),
      ),
    )
    .to_equal(Some(LiteralObject(Plain("x"))))
  })
}

///|
test "invalid JSON line" {
  let doc = "{\n  \"@id\": \"https://example.org/a\",\n  \"p\": tru\n}"
  let crlf = "{\r\n  \"@id\": \"https://example.org/a\",\r\n  \"p\": tru\r\n}"
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc) is Some(JsonLd(InvalidJson(line=3, ..))))
    .to_equal(true)
    s.expect(jsonld_error(doc).map(e => e.line())).to_equal(Some(3))
    s.expect(jsonld_error(crlf).map(e => e.line())).to_equal(Some(3))
  })
}

///|
test "processing error carries the code and line" {
  let doc =
    #|{
    #|  "@context": {"@vocab": "https://example.org/"},
    #|  "@id": 5
    #|}
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc))
    .to_equal(Some(JsonLd(Processing(code="invalid @id value", line=3))))
    s.expect(jsonld_error(doc).map(e => e.line())).to_equal(Some(3))
    s
    .expect(jsonld_error(doc).map(e => e.message()))
    .to_equal(Some("invalid @id value"))
  })
}

///|
test "BOM is ignored" {
  let doc = "{\"@id\": \"https://example.org/a\", \"https://example.org/p\": \"v\"}"
  let with_bom = parse_jsonld_text("\u{FEFF}" + doc)
  let without_bom = parse_jsonld_text(doc)
  @expect.expect_all(s => {
    s.expect(with_bom).to_equal(without_bom)
    s.expect(with_bom.length()).to_equal(1)
  })
}

///|
test "named graph with blank id" {
  let doc =
    #|{
    #|  "@id": "_:g",
    #|  "@graph": [{"@id": "https://example.org/s", "https://example.org/p": "o"}]
    #|}
  let ds = parse_jsonld_text(doc)
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s.expect(ds.quads()[0].graph() is BlankGraph(_)).to_equal(true)
    s.expect(ds.quads()[0].subject()).to_equal(IriSubject(ex("s")))
  })
}

///|
test "named graph with IRI id and the target default graph" {
  let doc =
    #|{
    #|  "@context": {"@vocab": "https://example.org/"},
    #|  "@graph": [
    #|    {"@id": "https://example.org/s1", "p": "a"},
    #|    {"@id": "https://example.org/g", "@graph": {"@id": "https://example.org/s2", "p": "b"}}
    #|  ]
    #|}
  let target = NamedGraph(Iri("urn:mc:graph:target"))
  let ds = parse_rdf(doc, RdfFormat::JsonLd, graph=target)
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(2)
    s.expect(ds.match_quads(graph=Some(target)).length()).to_equal(1)
    s
    .expect(ds.match_quads(graph=Some(NamedGraph(ex("g")))).length())
    .to_equal(1)
  })
}

///|
test "native numbers and booleans" {
  let doc =
    #|{
    #|  "@context": {"@vocab": "https://example.org/"},
    #|  "@id": "https://example.org/a",
    #|  "int": 5,
    #|  "whole": 2.0,
    #|  "dec": 1.1,
    #|  "big": 1e21,
    #|  "neg": -0.5,
    #|  "flag": true,
    #|  "typed": {"@value": 3, "@type": "http://www.w3.org/2001/XMLSchema#double"},
    #|  "str": {"@value": "x", "@type": "http://www.w3.org/2001/XMLSchema#string"},
    #|  "lang": {"@value": "Darlehen", "@language": "DE"}
    #|}
  let ds = parse_jsonld_text(doc)
  let a = IriSubject(ex("a"))
  let typed = (value : String, dt : String) => {
    Some(LiteralObject(Typed(value~, datatype=xsd_iri(dt))))
  }
  @expect.expect_all(s => {
    s.expect(single_object(ds, a, ex("int"))).to_equal(typed("5", "integer"))
    s.expect(single_object(ds, a, ex("whole"))).to_equal(typed("2", "integer"))
    s.expect(single_object(ds, a, ex("dec"))).to_equal(typed("1.1E0", "double"))
    s
    .expect(single_object(ds, a, ex("big")))
    .to_equal(typed("1.0E21", "double"))
    s
    .expect(single_object(ds, a, ex("neg")))
    .to_equal(typed("-5.0E-1", "double"))
    s
    .expect(single_object(ds, a, ex("flag")))
    .to_equal(typed("true", "boolean"))
    s
    .expect(single_object(ds, a, ex("typed")))
    .to_equal(typed("3.0E0", "double"))
    s
    .expect(single_object(ds, a, ex("str")))
    .to_equal(Some(LiteralObject(Plain("x"))))
    s
    .expect(single_object(ds, a, ex("lang")))
    .to_equal(
      Some(LiteralObject(LangString(value="Darlehen", lang=LangTag("de")))),
    )
  })
}

///|
test "JSON literal is canonical" {
  let doc =
    #|{
    #|  "@context": {"e": {"@id": "https://example.org/json", "@type": "@json"}},
    #|  "@id": "https://example.org/a",
    #|  "e": [56.0, {"d": true, "10": null, "1": [ ]}]
    #|}
  let ds = parse_jsonld_text(doc)
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("json")))
    .to_equal(
      Some(
        LiteralObject(
          Typed(
            value="[56,{\"1\":[],\"10\":null,\"d\":true}]",
            datatype=rdf_iri("JSON"),
          ),
        ),
      ),
    )
  })
}

///|
test "type coercion, reverse property and relative IRIs" {
  let doc =
    #|{
    #|  "@context": {
    #|    "@base": "https://example.org/base/",
    #|    "ex": "https://example.org/",
    #|    "knows": {"@id": "ex:knows", "@type": "@id"},
    #|    "parent": {"@reverse": "ex:child"}
    #|  },
    #|  "@id": "alice",
    #|  "@type": "ex:Person",
    #|  "knows": "bob",
    #|  "parent": {"@id": "ex:carol"}
    #|}
  let ds = parse_jsonld_text(doc)
  let alice = Iri("https://example.org/base/alice")
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(3)
    s
    .expect(single_object(ds, IriSubject(alice), Iri::rdf_type()))
    .to_equal(Some(IriObject(ex("Person"))))
    s
    .expect(single_object(ds, IriSubject(alice), ex("knows")))
    .to_equal(Some(IriObject(Iri("https://example.org/base/bob"))))
    s
    .expect(single_object(ds, IriSubject(ex("carol")), ex("child")))
    .to_equal(Some(IriObject(alice)))
  })
}

///|
test "relative IRI with no base raises NoBase" {
  let doc =
    #|{
    #|  "https://example.org/p": "v",
    #|  "@id": "relative"
    #|}
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc))
    .to_equal(Some(JsonLd(NoBase(line=3, reference="relative"))))
    s.expect(jsonld_error(doc).map(e => e.line())).to_equal(Some(3))
    s
    .expect(jsonld_error(doc).map(e => e.message()))
    .to_equal(Some("no base IRI for relative"))
    s
    .expect(parse_jsonld_text(doc, base=Iri("https://example.org/")).length())
    .to_equal(1)
  })
}

///|
test "relative IRI after an explicit null base is dropped" {
  let doc =
    #|{
    #|  "@context": {"@base": null},
    #|  "@id": "relative",
    #|  "https://example.org/p": "v"
    #|}
  @expect.expect_all(s => {
    s.expect(parse_jsonld_text(doc).length()).to_equal(0)
    s
    .expect(parse_jsonld_text(doc, base=Iri("https://example.org/")).length())
    .to_equal(0)
  })
}

///|
test "import cycle through a scoped context ends" {
  let contexts = ContextDocuments([
    (
      "https://example.org/b", "{\"@context\":{\"t\":{\"@id\":\"https://example.org/t\",\"@context\":{\"@import\":\"https://example.org/b\"}}}}",
    ),
  ])
  let doc =
    #|{"@context": {"@import": "https://example.org/b"}, "@id": "https://example.org/a", "t": "x"}
  let ds = parse_jsonld_text(doc, contexts~)
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("t")))
    .to_equal(Some(LiteralObject(Plain("x"))))
  })
}

///|
test "import chain longer than the limit stops" {
  let pairs : Array[(String, String)] = []
  for i in 0..<40 {
    pairs.push(
      (
        "https://example.org/c\{i}",
        "{\"@context\":{\"t\":{\"@id\":\"https://example.org/t\",\"@context\":{\"@import\":\"https://example.org/c\{i + 1}\"}}}}",
      ),
    )
  }
  let doc =
    #|{"@context": {"@import": "https://example.org/c0"}, "@id": "https://example.org/a", "t": "x"}
  @expect.expect_all(s => {
    s
    .expect(
      jsonld_error(doc, contexts=ContextDocuments(pairs))
      is Some(JsonLd(Processing(code="invalid scoped context", line=1))),
    )
    .to_equal(true)
  })
}

///|
test "error in an imported context gives the line of @import" {
  let contexts = ContextDocuments([
    (
      "https://example.org/imp", "{\n\"@context\": {\n\n\n\n\n\n  \"bad\": {\"@id\": 5}\n}\n}",
    ),
  ])
  let doc =
    #|{
    #|  "@context": {
    #|    "@import": "https://example.org/imp"
    #|  },
    #|  "@id": "https://example.org/a"
    #|}
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc, contexts~))
    .to_equal(Some(JsonLd(Processing(code="invalid IRI mapping", line=3))))
  })
}

///|
test "invalid local context" {
  let doc =
    #|{"@context": 5, "@id": "https://example.org/a"}
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc))
    .to_equal(Some(JsonLd(Processing(code="invalid local context", line=1))))
  })
}

///|
test "context overflow" {
  let contexts = ContextDocuments([
    ("https://example.org/loop", "{\"@context\": \"https://example.org/loop\"}"),
  ])
  let doc =
    #|{"@context": "https://example.org/loop", "@id": "https://example.org/a"}
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc, contexts~))
    .to_equal(Some(JsonLd(Processing(code="context overflow", line=1))))
  })
}

///|
test "protected term redefinition" {
  let doc =
    #|{
    #|  "@context": [
    #|    {"@protected": true, "name": "https://example.org/name"},
    #|    {"name": "https://example.org/other"}
    #|  ],
    #|  "@id": "https://example.org/a",
    #|  "name": "x"
    #|}
  @expect.expect_all(s => {
    s
    .expect(
      jsonld_error(doc)
      is Some(JsonLd(Processing(code="protected term redefinition", ..))),
    )
    .to_equal(true)
  })
}

///|
test "parse_jsonld_full takes the base and the contexts" {
  let doc =
    #|{"@context": "https://example.org/ctx", "@id": "a", "p": "v"}
  let contexts = ContextDocuments([
    (
      "https://example.org/ctx", "{\"@context\":{\"p\":\"https://example.org/p\"}}",
    ),
  ])
  let ds = parse_jsonld_full(
    doc,
    DefaultGraph,
    Some(Iri("https://example.org/")),
    contexts,
  )
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("p")))
    .to_equal(Some(LiteralObject(Plain("v"))))
  })
}

///|
test "expand_context is the first local context of the document" {
  let doc =
    #|{"@id": "https://example.org/a", "p": "v", "q": "w"}
  let wrapped =
    #|{"@context": {"p": "https://example.org/p"}}
  let ds = parse_jsonld_full(
    doc,
    DefaultGraph,
    None,
    ContextDocuments::empty(),
    expand_context=wrapped,
  )
  @expect.expect_all(s => {
    s.expect(ds.length()).to_equal(1)
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("p")))
    .to_equal(Some(LiteralObject(Plain("v"))))
  })
}

///|
test "expand_context may be the context value itself" {
  let doc =
    #|{"@id": "https://example.org/a", "p": "v"}
  let ds = parse_jsonld_full(
    doc,
    DefaultGraph,
    None,
    ContextDocuments::empty(),
    expand_context="{\"p\": \"https://example.org/p\"}",
  )
  @expect.expect(single_object(ds, IriSubject(ex("a")), ex("p"))).to_equal(
    Some(LiteralObject(Plain("v"))),
  )
}

///|
test "the context of the document overrides expand_context" {
  let doc =
    #|{"@context": {"p": "https://example.org/other"}, "@id": "https://example.org/a", "p": "v"}
  let ds = parse_jsonld_full(
    doc,
    DefaultGraph,
    None,
    ContextDocuments::empty(),
    expand_context="{\"@context\": {\"p\": \"https://example.org/p\"}}",
  )
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("other")))
    .to_equal(Some(LiteralObject(Plain("v"))))
    s.expect(single_object(ds, IriSubject(ex("a")), ex("p"))).to_equal(None)
  })
}

///|
test "expand_context refers to a remote context of the caller" {
  let doc =
    #|{"@id": "https://example.org/a", "p": "v"}
  let contexts = ContextDocuments([
    (
      "https://example.org/ctx", "{\"@context\":{\"p\":\"https://example.org/p\"}}",
    ),
  ])
  let ds = parse_jsonld_full(
    doc,
    DefaultGraph,
    None,
    contexts,
    expand_context="\"https://example.org/ctx\"",
  )
  @expect.expect(single_object(ds, IriSubject(ex("a")), ex("p"))).to_equal(
    Some(LiteralObject(Plain("v"))),
  )
}

///|
test "expand_context that is not JSON raises a processing error" {
  let outcome : JsonLdParseError? = try {
    ignore(
      parse_jsonld_full(
        "{}",
        DefaultGraph,
        None,
        ContextDocuments::empty(),
        expand_context="{",
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  @expect.expect(
    match outcome {
      Some(Processing(code~, ..)) => code
      _ => "no processing error"
    },
  ).to_equal("invalid local context")
}

///|
test "parse_rdf passes expand_context to the JSON-LD reader" {
  let doc =
    #|{"@id": "https://example.org/a", "p": "v"}
  let ds = parse_rdf(
    doc,
    RdfFormat::JsonLd,
    expand_context="{\"@context\": {\"p\": \"https://example.org/p\"}}",
  )
  @expect.expect(single_object(ds, IriSubject(ex("a")), ex("p"))).to_equal(
    Some(LiteralObject(Plain("v"))),
  )
}

///|
test "serialize_jsonld writes a blank node or literal rdf:type object so that it reads back" {
  let ds = parse_rdf(
    (
      #|_:b0 <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> _:b0 .
      #|<https://example.org/s> <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> "a literal" .
      #|<https://example.org/s> <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> <https://example.org/Class> .
    ),
    RdfFormat::NQuads,
  )
  let written = serialize_jsonld(ds.triples_in(DefaultGraph))
  @expect.expect(parse_rdf(written, RdfFormat::JsonLd)).to_equal(ds)
}

///|
/// Context documents `c0` to `c<count>`. In each document but the last, the
/// terms `a` and `b` both have the next document as scoped context, so the
/// check of the scoped contexts doubles at each document.
fn doubling_scoped_contexts(count : Int32) -> ContextDocuments {
  let docs : Array[(String, String)] = []
  for i in 0..<count {
    let next = "https://example.org/c\{i + 1}"
    docs.push(
      (
        "https://example.org/c\{i}",
        "{\"@context\": {\"a\": {\"@id\": \"https://example.org/a\", \"@context\": \"\{next}\"}, \"b\": {\"@id\": \"https://example.org/b\", \"@context\": \"\{next}\"}}}",
      ),
    )
  }
  docs.push(
    (
      "https://example.org/c\{count}",
      "{\"@context\": {\"q\": \"https://example.org/q\"}}",
    ),
  )
  ContextDocuments(docs)
}

///|
let doubling_doc : String =
  #|{"@context": "https://example.org/c0",
  #| "@id": "https://example.org/s", "a": "x"}

///|
/// The error of the expansion of `doc` with a processing budget of `budget`.
fn expansion_error(
  doc : String,
  contexts : ContextDocuments,
  budget : Int32,
) -> JsonLdParseError? {
  let processor = JsonLdProcessor(contexts, budget~)
  try {
    ignore(processor.expand_document(parse_json_text(doc), None, None))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "processing budget stops the doubling check of scoped contexts" {
  @expect.expect_all(s => {
    s
    .expect(expansion_error(doubling_doc, doubling_scoped_contexts(4), 1000))
    .to_equal(None)
    s
    .expect(expansion_error(doubling_doc, doubling_scoped_contexts(10), 1000))
    .to_equal(Some(Processing(code="processing budget exceeded", line=1)))
  })
}

///|
test "default processing budget stops a long doubling chain" {
  @expect.expect(
    jsonld_error(doubling_doc, contexts=doubling_scoped_contexts(19)),
  ).to_equal(
    Some(JsonLd(Processing(code="processing budget exceeded", line=1))),
  )
}

///|
test "empty embedded contexts give the same dataset" {
  let plain =
    #|{"@context": {"@vocab": "https://example.org/", "name": "https://example.org/name"},
    #| "@graph": [
    #|  {"@id": "https://example.org/a", "name": "A", "knows": {"@id": "https://example.org/b", "name": "B"}},
    #|  {"@id": "https://example.org/c", "name": "C"}
    #| ]}
  let with_empty =
    #|{"@context": {"@vocab": "https://example.org/", "name": "https://example.org/name"},
    #| "@graph": [
    #|  {"@context": {}, "@id": "https://example.org/a", "name": "A", "knows": {"@context": [], "@id": "https://example.org/b", "name": "B"}},
    #|  {"@context": {}, "@id": "https://example.org/c", "name": "C"}
    #| ]}
  let expected = parse_jsonld_text(plain)
  @expect.expect_all(s => {
    s.expect(expected.length()).to_equal(4)
    s.expect(parse_jsonld_text(with_empty)).to_equal(expected)
  })
}

///|
test "an embedded context does not change the context of a sibling node" {
  let doc =
    #|{"@context": {"name": "https://example.org/name"},
    #| "@graph": [
    #|  {"@context": {"name": "https://example.org/other"}, "@id": "https://example.org/a", "name": "A"},
    #|  {"@id": "https://example.org/b", "name": "B"}
    #| ]}
  let ds = parse_jsonld_text(doc)
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("a")), ex("other")))
    .to_equal(Some(LiteralObject(Plain("A"))))
    s
    .expect(single_object(ds, IriSubject(ex("b")), ex("name")))
    .to_equal(Some(LiteralObject(Plain("B"))))
    s.expect(ds.length()).to_equal(2)
  })
}

///|
/// A document whose context has the terms `<name>0` to `<name><length>`.
/// Each term but the last has `value(next)` as its value, and the last
/// term is `last`. The node uses `property` with the value `"v"`.
fn term_chain_doc(
  name : String,
  length : Int32,
  value : (String) -> String,
  last : String,
  property : String,
) -> String {
  let doc = StringBuilder()
  doc.write_string("{\"@context\": {")
  for i in 0..<length {
    doc.write_string(
      "\"\{name}\{i}\": \"\{value(name + (i + 1).to_string())}\", ",
    )
  }
  doc.write_string("\"\{name}\{length}\": \"\{last}\"}, ")
  doc.write_string(
    "\"@id\": \"https://example.org/s\", \"\{property}\": \"v\"}",
  )
  doc.to_string()
}

///|
test "a long chain of term aliases does not overflow the stack" {
  let doc = term_chain_doc(
    "t",
    10000,
    next => next,
    "https://example.org/end",
    "t0",
  )
  @expect.expect(
    single_object(parse_jsonld_text(doc), IriSubject(ex("s")), ex("end")),
  ).to_equal(Some(LiteralObject(Plain("v"))))
}

///|
test "a long chain of compact IRI prefixes does not overflow the stack" {
  let doc = term_chain_doc(
    "p",
    10000,
    next => next + ":",
    "https://example.org/",
    "p0:q",
  )
  @expect.expect(
    single_object(parse_jsonld_text(doc), IriSubject(ex("s")), ex("q")),
  ).to_equal(Some(LiteralObject(Plain("v"))))
}

///|
test "a cycle of term aliases gives cyclic IRI mapping at the last term" {
  let doc =
    #|{"@context": {
    #|  "a": "b",
    #|  "b": "a"
    #| },
    #| "@id": "https://example.org/s", "a": "v"}
  @expect.expect(jsonld_error(doc)).to_equal(
    Some(JsonLd(Processing(code="cyclic IRI mapping", line=3))),
  )
}

///|
test "a compact IRI term whose prefix comes later keeps its definition" {
  let doc =
    #|{"@context": {
    #|  "ex:foo": {"@id": "https://example.org/foo", "@type": "@id"},
    #|  "ex": "https://example.org/"
    #| },
    #| "@id": "https://example.org/s", "ex:foo": "ex:bar"}
  @expect.expect(
    single_object(parse_jsonld_text(doc), IriSubject(ex("s")), ex("foo")),
  ).to_equal(Some(IriObject(ex("bar"))))
}

///|
test "a compact IRI term that differs from its later prefix is an error" {
  let doc =
    #|{"@context": {
    #|  "ex:foo": {"@id": "https://example.org/other"},
    #|  "ex": "https://example.org/"
    #| },
    #| "@id": "https://example.org/s"}
  @expect.expect(
    jsonld_error(doc)
    is Some(JsonLd(Processing(code="invalid IRI mapping", ..))),
  ).to_equal(true)
}

///|
test "a type mapping and a reverse property may name later terms" {
  let doc =
    #|{"@context": {
    #|  "knows": {"@id": "rel", "@type": "kind"},
    #|  "knownBy": {"@reverse": "rel"},
    #|  "rel": "https://example.org/knows",
    #|  "kind": "https://example.org/Kind"
    #| },
    #| "@id": "https://example.org/s", "knows": "x",
    #| "knownBy": {"@id": "https://example.org/o"}}
  let ds = parse_jsonld_text(doc)
  @expect.expect_all(s => {
    s
    .expect(single_object(ds, IriSubject(ex("s")), ex("knows")))
    .to_equal(Some(LiteralObject(Typed(value="x", datatype=ex("Kind")))))
    s
    .expect(single_object(ds, IriSubject(ex("o")), ex("knows")))
    .to_equal(Some(IriObject(ex("s"))))
  })
}

///|
test "a reverse property may name a term that comes later" {
  // No other term uses `rel`, so only the reverse property waits for it.
  let doc =
    #|{"@context": {
    #|  "knownBy": {"@reverse": "rel"},
    #|  "rel": "https://example.org/knows"
    #| },
    #| "@id": "https://example.org/s",
    #| "knownBy": {"@id": "https://example.org/o"}}
  @expect.expect(
    single_object(parse_jsonld_text(doc), IriSubject(ex("o")), ex("knows")),
  ).to_equal(Some(IriObject(ex("s"))))
}

///|
test "a compact IRI term with no @id takes the IRI of a prefix that comes later" {
  let doc =
    #|{"@context": {
    #|  "ex:foo": {"@type": "@id"},
    #|  "ex": "https://example.org/"
    #| },
    #| "@id": "https://example.org/s", "ex:foo": "https://example.org/bar"}
  @expect.expect(
    single_object(parse_jsonld_text(doc), IriSubject(ex("s")), ex("foo")),
  ).to_equal(Some(IriObject(ex("bar"))))
}

///|
test "a prefix whose value is a compact IRI term of the prefix gives cyclic IRI mapping" {
  let doc =
    #|{"@context": {
    #|  "ex:foo": {"@id": "https://example.org/foo"},
    #|  "ex": "ex:foo"
    #| },
    #| "@id": "https://example.org/s"}
  @expect.expect(jsonld_error(doc)).to_equal(
    Some(JsonLd(Processing(code="cyclic IRI mapping", line=3))),
  )
}

///|
test "an error of a term that waited for a later term has the line of the term" {
  let doc =
    #|{"@context": {
    #|  "a": {"@id": "b", "@container": "@bogus"},
    #|  "b": "https://example.org/b"
    #| },
    #| "@id": "https://example.org/s"}
  @expect.expect(jsonld_error(doc)).to_equal(
    Some(JsonLd(Processing(code="invalid container mapping", line=2))),
  )
}

///|
test "a protected term that waits for a later term cannot get another IRI" {
  let doc =
    #|{"@context": [
    #|  {"@protected": true, "name": "https://example.org/name"},
    #|  {"name": "alias", "alias": "https://example.org/other"}
    #| ],
    #| "@id": "https://example.org/a", "name": "x"}
  @expect.expect(
    jsonld_error(doc)
    is Some(JsonLd(Processing(code="protected term redefinition", ..))),
  ).to_equal(true)
}

///|
test "a protected term that waits for a later term and keeps its IRI stays protected" {
  // The second context gives `name` the same IRI, which is not an error.
  // The term must stay protected, so the null context is an error.
  let doc =
    #|{"@context": [
    #|  {"@protected": true, "name": "https://example.org/name"},
    #|  {"name": "alias", "alias": "https://example.org/name"},
    #|  null
    #| ],
    #| "@id": "https://example.org/a", "name": "x"}
  @expect.expect(
    jsonld_error(doc)
    is Some(JsonLd(Processing(code="invalid context nullification", ..))),
  ).to_equal(true)
}

///|
test "a chain of term aliases uses one unit of the processing budget for each term" {
  // The context is one unit, and the terms `t0` to `t10` are eleven units.
  let doc = term_chain_doc(
    "t",
    10,
    next => next,
    "https://example.org/end",
    "t0",
  )
  let no_documents = ContextDocuments([])
  @expect.expect_all(s => {
    s.expect(expansion_error(doc, no_documents, 12)).to_equal(None)
    s
    .expect(
      expansion_error(doc, no_documents, 11)
      is Some(Processing(code="processing budget exceeded", ..)),
    )
    .to_equal(true)
  })
}

///|
/// A term definition with the IRI `https://example.org/<name>`.
fn sample_term(name : String, is_protected : Bool) -> TermDef {
  {
    iri: Some("https://example.org/\{name}"),
    prefix: false,
    is_protected,
    reverse: false,
    base_url: None,
    context: None,
    container: [],
    direction: None,
    index: None,
    language: None,
    nest: None,
    type_mapping: None,
  }
}

///|
test "a term map knows when it has a protected term" {
  let empty = TermMap::empty()
  let one = empty.insert("a", sample_term("a", true))
  let two = one.insert("b", sample_term("b", true))
  @expect.expect_all(s => {
    s.expect(empty.has_protected()).to_equal(false)
    s.expect(one.has_protected()).to_equal(true)
    s
    .expect(one.insert("a", sample_term("a", false)).has_protected())
    .to_equal(false)
    s
    .expect(one.insert("a", sample_term("a", true)).has_protected())
    .to_equal(true)
    s.expect(one.remove("a").has_protected()).to_equal(false)
    s.expect(one.remove("other").has_protected()).to_equal(true)
    s.expect(two.remove("a").has_protected()).to_equal(true)
    s.expect(two.remove("a").remove("b").has_protected()).to_equal(false)
    s
    .expect(empty.insert("c", sample_term("c", false)).has_protected())
    .to_equal(false)
    // The maps are persistent: a change does not change the map it starts from.
    s.expect(empty.has_protected()).to_equal(false)
    s.expect(one.get("a").map(d => d.is_protected)).to_equal(Some(true))
  })
}

///|
/// The count that a term map keeps, and the number of protected definitions
/// that the map has.
fn protected_counts(terms : TermMap) -> (Int32, Int32) {
  (
    terms.protected_count,
    terms.map.iter().filter(entry => entry.1.is_protected).count(),
  )
}

///|
test "the count of a term map is the number of its protected definitions" {
  let open = TermMap::empty().insert("a", sample_term("a", false))
  let closed = TermMap::empty().insert("a", sample_term("a", true))
  let both = closed.insert("b", sample_term("b", false))
  @expect.expect_all(s => {
    // A definition in place of an earlier one, for each pair of states.
    s
    .expect(protected_counts(open.insert("a", sample_term("a", false))))
    .to_equal((0, 0))
    s
    .expect(protected_counts(open.insert("a", sample_term("a", true))))
    .to_equal((1, 1))
    s
    .expect(protected_counts(closed.insert("a", sample_term("a", false))))
    .to_equal((0, 0))
    s
    .expect(protected_counts(closed.insert("a", sample_term("a", true))))
    .to_equal((1, 1))
    // The removal of a protected definition, of one that is not protected,
    // and of a term that the map does not have.
    s.expect(protected_counts(both.remove("a"))).to_equal((0, 0))
    s.expect(protected_counts(both.remove("b"))).to_equal((1, 1))
    s.expect(protected_counts(both.remove("other"))).to_equal((1, 1))
  })
}

///|
test "a null context after a protected term is invalid context nullification" {
  let doc =
    #|{"@context": {"@protected": true, "name": "https://example.org/name"},
    #| "@graph": [
    #|  {"@context": null, "@id": "https://example.org/a"}
    #| ]}
  @expect.expect(
    jsonld_error(doc)
    is Some(JsonLd(Processing(code="invalid context nullification", ..))),
  ).to_equal(true)
}

///|
test "a null context after a protected term is replaced keeps no protected term" {
  // The scoped context of `wrap` may override protected terms, so `name` is
  // no longer protected inside it, and the null context there is valid.
  let doc =
    #|{"@context": {"@protected": true, "name": "https://example.org/name",
    #|  "wrap": {"@id": "https://example.org/wrap", "@protected": false,
    #|   "@context": {"name": {"@id": "https://example.org/name", "@protected": false}}}},
    #| "@id": "https://example.org/s",
    #| "wrap": {"@context": [{"wrap": null}, null], "@id": "https://example.org/o"}}
  @expect.expect(jsonld_error(doc)).to_equal(None)
}
