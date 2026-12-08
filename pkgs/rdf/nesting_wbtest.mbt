// Tests for the nesting limit of the readers. A nesting deeper than the limit
// gives a typed error with a line, not a stack overflow.

///|
/// A Turtle statement whose object has `depth` nested `[ ]`.
fn nested_brackets(depth : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string("<https://example.org/s> <https://example.org/p> ")
  for _ in 0..<depth {
    buf.write_string("[ <https://example.org/p> ")
  }
  buf.write_string("<https://example.org/o>")
  for _ in 0..<depth {
    buf.write_string(" ]")
  }
  buf.write_string(" .\n")
  buf.to_string()
}

///|
/// A Turtle statement whose object has `depth` nested `( )`.
fn nested_collections(depth : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string("<https://example.org/s> <https://example.org/p> ")
  for _ in 0..<depth {
    buf.write_string("( ")
  }
  buf.write_string("1")
  for _ in 0..<depth {
    buf.write_string(" )")
  }
  buf.write_string(" .\n")
  buf.to_string()
}

///|
test "Turtle nesting at the limit parses and one more level is refused" {
  let limit = max_nesting_depth
  @expect.expect_all(s => {
    s
    .expect(parse_error(nested_brackets(limit), RdfFormat::Turtle))
    .to_equal(None)
    s
    .expect(parse_error(nested_brackets(limit + 1), RdfFormat::Turtle))
    .to_equal(Some(Turtle(TooDeep(line=1, limit~))))
    s
    .expect(parse_error(nested_collections(limit), RdfFormat::Turtle))
    .to_equal(None)
    s
    .expect(parse_error(nested_collections(limit + 1), RdfFormat::Turtle))
    .to_equal(Some(Turtle(TooDeep(line=1, limit~))))
    s
    .expect(
      parse_error("\n" + nested_brackets(limit + 1), RdfFormat::TriG).map(e => {
        e.line()
      }),
    )
    .to_equal(Some(2))
    s
    .expect(
      parse_error(nested_brackets(limit + 1), RdfFormat::Turtle).map(e => {
        e.message()
      }),
    )
    .to_equal(Some("nesting deeper than \{limit}"))
  })
}

///|
/// An RDF/XML document with `depth` nested elements: `rdf:RDF`, then
/// `rdf:Description` and `ex:p` in turn. Each start tag is on its own line,
/// so the element at depth `n` is on line `n`.
fn nested_rdfxml(depth : Int32) -> String {
  let names : Array[String] = []
  for i in 0..<depth {
    names.push(
      if i == 0 {
        "rdf:RDF"
      } else if i % 2 == 1 {
        "rdf:Description"
      } else {
        "ex:p"
      },
    )
  }
  let buf = StringBuilder()
  for i, name in names {
    if i == 0 {
      buf.write_string(
        "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:ex=\"https://example.org/\"",
      )
    } else {
      buf.write_string("<\{name}")
    }
    buf.write_string(if i + 1 == depth { "/>" } else { ">" })
    buf.write_char('\n')
  }
  for i = depth - 2; i >= 0; i = i - 1 {
    buf.write_string("</\{names[i]}>")
  }
  buf.write_char('\n')
  buf.to_string()
}

///|
test "RDF/XML nesting at the limit parses and one more level is refused" {
  let limit = max_nesting_depth
  @expect.expect_all(s => {
    s.expect(rdfxml_error(nested_rdfxml(limit))).to_equal(None)
    s
    .expect(rdfxml_error(nested_rdfxml(limit + 1)))
    .to_equal(Some(Xml(line=limit + 1, detail="nesting deeper than \{limit}")))
    s
    .expect(rdfxml_error(nested_rdfxml(limit + 2)))
    .to_equal(Some(Xml(line=limit + 1, detail="nesting deeper than \{limit}")))
  })
}

///|
/// A JSON-LD node with `depth` nested objects. Each object is on its own line.
fn nested_jsonld_nodes(depth : Int32) -> String {
  let buf = StringBuilder()
  for i in 0..<depth {
    buf.write_string("{\"@id\": \"https://example.org/n\{i}\"")
    if i + 1 < depth {
      buf.write_string(", \"https://example.org/p\":\n")
    }
  }
  for _ in 0..<depth {
    buf.write_string("}")
  }
  buf.to_string()
}

///|
/// A JSON-LD node whose property value is a list in a list, with `depth`
/// levels of JSON nesting in all.
fn nested_jsonld_lists(depth : Int32) -> String {
  // The node object is one level, and each `{"@list": [ ]}` is two levels.
  let lists = (depth - 1) / 2
  let buf = StringBuilder()
  buf.write_string(
    "{\"@id\": \"https://example.org/s\", \"https://example.org/p\": ",
  )
  for _ in 0..<lists {
    buf.write_string("{\"@list\": [")
  }
  if (depth - 1) % 2 == 1 {
    buf.write_string("[\"v\"]")
  } else {
    buf.write_string("\"v\"")
  }
  for _ in 0..<lists {
    buf.write_string("]}")
  }
  buf.write_string("}")
  buf.to_string()
}

///|
/// A JSON-LD document with property-scoped contexts nested in its context,
/// with `depth` levels of JSON nesting in all.
fn nested_jsonld_scoped(depth : Int32) -> String {
  // The document object is one level, and each `"@context": {"p": {...}}` is
  // two levels. A `@container` array in the innermost term definition makes
  // an even depth.
  let contexts = (depth - 1) / 2
  let buf = StringBuilder()
  buf.write_string("{")
  for _ in 0..<contexts {
    buf.write_string(
      "\"@context\": {\"p\": {\"@id\": \"https://example.org/p\", ",
    )
  }
  if (depth - 1) % 2 == 1 {
    buf.write_string("\"@container\": [\"@set\"], ")
  }
  buf.write_string("\"@type\": \"@id\"")
  for _ in 0..<contexts {
    buf.write_string("}}")
  }
  buf.write_string(
    ", \"@id\": \"https://example.org/s\", \"p\": \"https://example.org/o\"}",
  )
  buf.to_string()
}

///|
fn json_depth(text : String) -> Int32 {
  let mut depth = 0
  let mut deepest = 0
  let mut in_string = false
  for ch in text {
    if in_string {
      if ch == '"' {
        in_string = false
      }
    } else if ch == '"' {
      in_string = true
    } else if ch == '{' || ch == '[' {
      depth += 1
      if depth > deepest {
        deepest = depth
      }
    } else if ch == '}' || ch == ']' {
      depth -= 1
    }
  }
  deepest
}

///|
test "JSON-LD nesting at the limit parses and one more level is refused" {
  let limit = max_nesting_depth
  let too_deep = (doc : String) => {
    match jsonld_error(doc) {
      Some(JsonLd(InvalidJson(detail~, ..))) =>
        detail == "the nesting is deeper than \{limit}"
      _ => false
    }
  }
  @expect.expect_all(s => {
    s.expect(json_depth(nested_jsonld_nodes(limit))).to_equal(limit)
    s.expect(json_depth(nested_jsonld_lists(limit))).to_equal(limit)
    s.expect(json_depth(nested_jsonld_scoped(limit))).to_equal(limit)
    s.expect(jsonld_error(nested_jsonld_nodes(limit))).to_equal(None)
    s.expect(jsonld_error(nested_jsonld_lists(limit))).to_equal(None)
    s.expect(jsonld_error(nested_jsonld_scoped(limit))).to_equal(None)
    s.expect(too_deep(nested_jsonld_nodes(limit + 1))).to_equal(true)
    s.expect(too_deep(nested_jsonld_lists(limit + 1))).to_equal(true)
    s.expect(too_deep(nested_jsonld_scoped(limit + 1))).to_equal(true)
    s
    .expect(jsonld_error(nested_jsonld_nodes(limit + 1)).map(e => e.line()))
    .to_equal(Some(limit + 1))
  })
}

///|
/// Context documents `c0` to `c<count - 1>`. Each document nests `levels`
/// property-scoped contexts, and the innermost one refers to the next
/// document. The last document refers to no other document.
fn chained_scoped_contexts(
  count : Int32,
  levels : Int32,
  last_levels~ : Int32? = None,
) -> ContextDocuments {
  let docs : Array[(String, String)] = []
  for i in 0..<count {
    let levels = if i + 1 == count {
      last_levels.unwrap_or(levels)
    } else {
      levels
    }
    let buf = StringBuilder()
    buf.write_string("{")
    for _ in 0..<levels {
      buf.write_string(
        "\"@context\": {\"p\": {\"@id\": \"https://example.org/p\", ",
      )
    }
    if i + 1 < count {
      buf.write_string("\"@context\": \"https://example.org/c\{i + 1}\"")
    } else {
      buf.write_string("\"@type\": \"@id\"")
    }
    for _ in 0..<levels {
      buf.write_string("}}")
    }
    buf.write_string("}")
    docs.push(("https://example.org/c\{i}", buf.to_string()))
  }
  ContextDocuments(docs)
}

///|
test "JSON-LD context processing deeper than the limit is refused" {
  let doc = "{\"@context\": \"https://example.org/c0\",\n \"@id\": \"https://example.org/s\", \"p\": \"https://example.org/o\"}"
  let levels = max_nesting_depth / 4
  // The overflow is in the check of a scoped context, so the code is
  // `invalid scoped context` (JSON-LD 1.1 API, 4.2.2 step 21.3).
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc, contexts=chained_scoped_contexts(2, levels)))
    .to_equal(None)
    s
    .expect(jsonld_error(doc, contexts=chained_scoped_contexts(6, levels)))
    .to_equal(Some(JsonLd(Processing(code="invalid scoped context", line=1))))
  })
}

///|
test "JSON-LD context processing accepts 128 open calls and rejects the 129th" {
  let doc = "{\"@context\": \"https://example.org/c0\",\n \"@id\": \"https://example.org/s\", \"p\": \"https://example.org/o\"}"
  // Each document contributes one remote entry and 31 property-scoped
  // entries. Four documents reach 128 open calls. One more scoped entry
  // in the last document reaches 129; every individual JSON document
  // remains below the JSON syntax nesting limit.
  @expect.expect_all(s => {
    s
    .expect(jsonld_error(doc, contexts=chained_scoped_contexts(4, 31)))
    .to_equal(None)
    s
    .expect(
      jsonld_error(
        doc,
        contexts=chained_scoped_contexts(4, 31, last_levels=Some(32)),
      ),
    )
    .to_equal(Some(JsonLd(Processing(code="invalid scoped context", line=1))))
  })
}
