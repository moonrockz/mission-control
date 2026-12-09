// Unit and boundary tests for the encoding and for the outline request and
// reply of `moonrockz/resource/extension`.

///|
let example_text : String = "Fixes\nNo crash on start."

///|
let example_reply : String =
  #|{
  #|  "parts": [
  #|    {
  #|      "kind": { "Section": { "level": 1 } },
  #|      "title": "Fixes",
  #|      "selector": { "TextSpan": { "start": 0, "end": 24 } },
  #|      "parts": [
  #|        { "kind": "Paragraph", "selector": { "TextSpan": { "start": 6, "end": 24 } } }
  #|      ]
  #|    }
  #|  ]
  #|}

///|
fn team_notes() -> @view.MediaType {
  @view.MediaType("text/x-team-notes") catch {
    _ => abort("valid test media type")
  }
}

///|
fn doc(text : String) -> @text.DocumentText {
  @text.DocumentText::of_document_text(text)
}

///|
fn make_range(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("valid test range")
  }
}

///|
fn limits(
  bytes~ : Int32 = @extension.DEFAULT_REPLY_BYTES,
  parts~ : Int32 = @extension.DEFAULT_REPLY_PARTS,
  depth~ : Int32 = @extension.DEFAULT_REPLY_DEPTH,
) -> @extension.ReplyLimits {
  @extension.ReplyLimits(bytes~, parts~, depth~) catch {
    _ => abort("valid test limits")
  }
}

///|
/// The outcome of a read of a reply, in a fixed text form: the parts of the
/// outline, or the name and the data of the error.
fn read(
  reply : String,
  text~ : String = example_text,
  limits~ : @extension.ReplyLimits = @extension.ReplyLimits::default(),
) -> String {
  read_bytes(@utf8.encode(reply), text~, limits~)
}

///|
fn read_bytes(
  reply : Bytes,
  text~ : String = example_text,
  limits~ : @extension.ReplyLimits = @extension.ReplyLimits::default(),
) -> String {
  let outline = @extension.read_outline_reply(reply, doc(text), limits~) catch {
    error => return error_text(error)
  }
  outline_text(outline)
}

///|
fn error_text(error : @extension.OutlineReplyError) -> String {
  match error {
    Document(TooManyBytes(bytes~, limit~)) => "TooManyBytes \{bytes} \{limit}"
    Document(NotUtf8) => "NotUtf8"
    Document(NotJson(..)) => "NotJson"
    Document(NestedTooDeep(limit~)) => "NestedTooDeep \{limit}"
    NullValue(place~) => "NullValue \{place}"
    WrongValue(place~, expected~) =>
      "WrongValue \{place} " +
      (match expected {
        Object => "Object"
        Array => "Array"
        Text => "Text"
        Integer => "Integer"
      })
    UnknownKey(place~, key~) => "UnknownKey \{place} \{key}"
    MissingKey(place~, key~) => "MissingKey \{place} \{key}"
    UnknownCase(place~, name~) => "UnknownCase \{place} \{name}"
    WrongCaseForm(place~) => "WrongCaseForm \{place}"
    TooManyParts(limit~) => "TooManyParts \{limit}"
    PartsTooDeep(place~, limit~) => "PartsTooDeep \{place} \{limit}"
    InvalidRange(place~, start~, end~, rule~) =>
      "InvalidRange \{place} \{start} \{end} " +
      (match rule {
        NegativeStart => "NegativeStart"
        EndBeforeStart => "EndBeforeStart"
        OutsideText => "OutsideText"
        InsideSurrogatePair => "InsideSurrogatePair"
      })
    InvalidSchemeName(place~, name~, rule~) =>
      "InvalidSchemeName \{place} \{name} " +
      (match rule {
        Empty => "Empty"
        InvalidCharacter => "InvalidCharacter"
      })
    InvalidOutline(rule) =>
      "InvalidOutline " +
      (match rule {
        NegativeTextLength(..) => "NegativeTextLength"
        InvalidLevel(key~, level~) => "InvalidLevel \{key} \{level}"
        EmptyCustomKind(key~) => "EmptyCustomKind \{key}"
        MissingSectionTitle(key~) => "MissingSectionTitle \{key}"
        UnexpectedTitle(key~) => "UnexpectedTitle \{key}"
        UnexpectedPartKey(..) => "UnexpectedPartKey"
        RangePastTextEnd(key~, ..) => "RangePastTextEnd \{key}"
        RangeOutsideParent(key~, ..) => "RangeOutsideParent \{key}"
        RangeOutOfOrder(key~, ..) => "RangeOutOfOrder \{key}"
      })
  }
}

///|
fn kind_text(kind : @view.PartKind) -> String {
  match kind {
    Section(level~) => "Section \{level}"
    Heading(level~) => "Heading \{level}"
    Custom(name) => "Custom \{name}"
    Paragraph => "Paragraph"
    List => "List"
    ListItem => "ListItem"
    Table => "Table"
    CodeBlock => "CodeBlock"
    Quote => "Quote"
  }
}

///|
/// One line for each part, in the order of the outline: the key, the kind, the
/// selector and the title.
fn outline_text(outline : @view.Outline) -> String {
  let buf = StringBuilder()
  for part in outline.all_parts() {
    buf.write_string("\{part.key()} \{kind_text(part.kind())}")
    match part.selector() {
      TextSpan(range) => buf.write_string(" \{range.start()}-\{range.end()}")
      Scheme(scheme, value) => buf.write_string(" \{scheme}:\{value}")
    }
    if part.title() is Some(title) {
      buf.write_string(" \"\{title}\"")
    }
    buf.write_char('\n')
  }
  buf.to_string()
}

///|
fn span(start : Int32, end : Int32) -> String {
  "{\"TextSpan\":{\"start\":\{start},\"end\":\{end}}}"
}

///|
fn paragraph(start : Int32, end : Int32) -> String {
  "{\"kind\":\"Paragraph\",\"selector\":\{span(start, end)}}"
}

///|
fn one_part(part : String) -> String {
  "{\"parts\":[\{part}]}"
}

///|
fn repeat_text(text : String, count : Int32) -> String {
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(text)
  }
  buf.to_string()
}

///|
/// A reply with sections that are nested `depth` deep, each with the range 0
/// to 1.
fn nested_sections(depth : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"parts\":[")
  for level in 0..<depth {
    buf.write_string(
      "{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"s\",\"selector\":\{span(0, 1)}",
    )
    if level + 1 < depth {
      buf.write_string(",\"parts\":[")
    }
  }
  for level in 0..<depth {
    buf.write_char('}')
    if level + 1 < depth {
      buf.write_char(']')
    }
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
test "the outline request of the example has the media type and the text" {
  let request = @extension.outline_request(team_notes(), doc(example_text))
  let expected = "{\"media_type\":\"text/x-team-notes\",\"text\":\"Fixes\\nNo crash on start.\"}"
  @expect.expect(request == @utf8.encode(expected)).to_be_true()
}

///|
test "two requests for one text have equal bytes" {
  let first = @extension.outline_request(team_notes(), doc(example_text))
  let second = @extension.outline_request(team_notes(), doc(example_text))
  @expect.expect(first == second).to_be_true()
}

///|
test "a request text escapes the characters that JSON does not allow" {
  let buf = StringBuilder()
  @extension.write_json_text(
    buf, "a\"b\\c\n\r\t\u{08}\u{0C}\u{01}\u{1F} é😀",
  )
  @expect.expect(buf.to_string()).to_equal(
    "\"a\\\"b\\\\c\\n\\r\\t\\b\\f\\u0001\\u001f é😀\"",
  )
}

///|
test "a lone surrogate of the text is U+FFFD in the request" {
  // A high surrogate with no low surrogate, then ` ok`.
  let buf = StringBuilder()
  buf.write_string(lone_surrogate(0xD83D))
  buf.write_string(" ok")
  let text = doc(buf.to_string())
  let request = @extension.outline_request(team_notes(), text)
  let expected = "{\"media_type\":\"text/x-team-notes\",\"text\":\"\u{FFFD} ok\"}"
  // The position 2 to 4 in the request is the same position in the resource.
  let outline = @extension.read_outline_reply(
    @utf8.encode(one_part(paragraph(2, 4))),
    text,
  )
  let slice = match outline.parts()[0].selector() {
    TextSpan(range) => text.slice(range)
    Scheme(_, _) => "a scheme"
  }
  @expect.expect_all(s => {
    s.expect(request == @utf8.encode(expected)).to_be_true()
    s.expect(text.length()).to_equal(4)
    s.expect(slice).to_equal("ok")
  })
}

///|
test "a low surrogate with no high surrogate gives the same bytes on each target" {
  let buf = StringBuilder()
  buf.write_string("a")
  buf.write_string(lone_surrogate(0xDE00))
  buf.write_string("b")
  let request = @extension.outline_request(team_notes(), doc(buf.to_string()))
  // The bytes of the request, written out: U+FFFD is EF BF BD in UTF-8.
  let expected : Bytes = b"{\"media_type\":\"text/x-team-notes\",\"text\":\"a\xEF\xBF\xBDb\"}"
  @expect.expect(request == expected).to_be_true()
}

///|
test "the reply of the example gives a section and a paragraph" {
  @expect.expect(read(example_reply)).to_equal(
    (
      #|0 Section 1 0-24 "Fixes"
      #|0.0 Paragraph 6-24
      #|
    ),
  )
}

///|
test "a reply gives each kind and each selector of the contract" {
  let reply =
    #|{"parts":[
    #|  {"kind":{"Heading":{"level":2}},"selector":{"TextSpan":{"start":0,"end":1}}},
    #|  {"kind":"List","selector":{"TextSpan":{"start":1,"end":4}},"parts":[
    #|    {"kind":"ListItem","selector":{"TextSpan":{"start":1,"end":2}}}
    #|  ]},
    #|  {"kind":"Table","selector":{"TextSpan":{"start":4,"end":5}}},
    #|  {"kind":"CodeBlock","selector":{"TextSpan":{"start":5,"end":6}}},
    #|  {"kind":"Quote","selector":{"TextSpan":{"start":6,"end":7}}},
    #|  {"kind":{"Custom":{"name":"slide"}},"selector":{"Scheme":{"scheme":"office.selector/1","value":"slide[2]"}}},
    #|  {"kind":{"Section":{"level":2}},"title":"End","selector":{"TextSpan":{"start":7,"end":24}}}
    #|]}
  @expect.expect(read(reply)).to_equal(
    (
      #|0 Heading 2 0-1
      #|1 List 1-4
      #|1.0 ListItem 1-2
      #|2 Table 4-5
      #|3 CodeBlock 5-6
      #|4 Quote 6-7
      #|5 Custom slide office.selector/1:slide[2]
      #|6 Section 2 7-24 "End"
      #|
    ),
  )
}

///|
test "a reply without parts gives an empty outline" {
  @expect.expect_all(s => {
    s.expect(read("{\"parts\":[]}")).to_equal("")
    s.expect(read("{}")).to_equal("MissingKey $ parts")
    s.expect(read("[]")).to_equal("WrongValue $ Object")
    s.expect(read("{\"parts\":{}}")).to_equal("WrongValue $.parts Array")
  })
}

///|
test "a range of a reply counts code points" {
  // `😀` is one code point and two UTF-16 code units.
  let text = doc("😀 ok")
  let outline = @extension.read_outline_reply(
    @utf8.encode(one_part(paragraph(2, 4))),
    text,
  )
  let slice = match outline.parts()[0].selector() {
    TextSpan(range) => text.slice(range)
    Scheme(_, _) => "a scheme"
  }
  @expect.expect(slice).to_equal("ok")
}

///|
test "the reader refuses a key and a value that the contract does not have" {
  @expect.expect_all(s => {
    s
    .expect(
      read(
        "{\"parts\":[{\"kind\":\"Paragraph\",\"origin\":\"x\",\"selector\":\{span(0, 5)}}]}",
      ),
    )
    .to_equal("UnknownKey $.parts[0] origin")
    s
    .expect(read("{\"parts\":[],\"version\":1}"))
    .to_equal("UnknownKey $ version")
    s
    .expect(
      read(
        "{\"parts\":[{\"kind\":\"Paragraph\",\"title\":null,\"selector\":\{span(0, 5)}}]}",
      ),
    )
    .to_equal("NullValue $.parts[0].title")
    s.expect(read("{\"parts\":null}")).to_equal("NullValue $.parts")
    s.expect(read("null")).to_equal("NullValue $")
    s
    .expect(read("{\"parts\":[{\"selector\":\{span(0, 5)}}]}"))
    .to_equal("MissingKey $.parts[0] kind")
    s
    .expect(read("{\"parts\":[{\"kind\":\"Paragraph\"}]}"))
    .to_equal("MissingKey $.parts[0] selector")
    s
    .expect(
      read(
        "{\"parts\":[{\"kind\":\"Paragraph\",\"title\":7,\"selector\":\{span(0, 5)}}]}",
      ),
    )
    .to_equal("WrongValue $.parts[0].title Text")
  })
}

///|
test "the reader refuses bytes that are not one JSON document in UTF-8" {
  @expect.expect_all(s => {
    s.expect(read_bytes(b"\xFF\xFE")).to_equal("NotUtf8")
    s.expect(read_bytes(b"{\"parts\":[\xED\xA0\x80]}")).to_equal("NotUtf8")
    s.expect(read("{\"parts\":[")).to_equal("NotJson")
    s.expect(read("{\"parts\":[]} {\"parts\":[]}")).to_equal("NotJson")
    s.expect(read("")).to_equal("NotJson")
    s.expect(read("{\"parts\":[\"\\ud800\"]}")).to_equal("NotJson")
  })
}

///|
test "the reader takes the last value of a key that an object has two times" {
  let reply = "{\"parts\":[{\"kind\":\"List\",\"kind\":\"Paragraph\",\"selector\":\{span(0, 5)}}]}"
  @expect.expect(read(reply)).to_equal("0 Paragraph 0-5\n")
}

///|
test "the reader refuses a reply that is nested more than 128 deep" {
  // 2000000 arrays, each inside the one before it: 4000000 bytes, which is
  // below the default limit for the bytes.
  let deep = repeat_text("[", 2000000) + repeat_text("]", 2000000)
  let at_limit = repeat_text("[", 128) + repeat_text("]", 128)
  let above_limit = repeat_text("[", 129) + repeat_text("]", 129)
  let in_a_string = "{\"parts\":[],\"x\":\"\{repeat_text("[{", 200)}\\\"[[\"}"
  @expect.expect_all(s => {
    s.expect(read(deep)).to_equal("NestedTooDeep 128")
    s.expect(read(at_limit)).to_equal("WrongValue $ Object")
    s.expect(read(above_limit)).to_equal("NestedTooDeep 128")
    // A bracket inside a string is not a level of the nesting.
    s.expect(read(in_a_string)).to_equal("UnknownKey $ x")
  })
}

///|
test "an outline at the limit of its depth is below the limit of the nesting" {
  let outline = @extension.read_outline_reply(
    @utf8.encode(nested_sections(32)),
    doc(example_text),
  )
  @expect.expect_all(s => {
    s.expect(outline.all_parts().length()).to_equal(32)
    s.expect(outline.all_parts()[31].key().depth()).to_equal(32)
  })
}

///|
test "the reader reads the two forms of a case and refuses each other form" {
  let section = "{\"kind\":{\"Section\":{\"level\":2}},\"title\":\"T\",\"selector\":\{span(5, 9)}}"
  @expect.expect_all(s => {
    s
    .expect(read("{\"parts\":[\{paragraph(0, 5)},\{section}]}"))
    .to_equal("0 Paragraph 0-5\n1 Section 2 5-9 \"T\"\n")
    // A tag field in place of the wrapper form.
    s
    .expect(
      read(
        one_part(
          "{\"kind\":{\"kind\":\"section\",\"level\":2},\"selector\":\{span(0, 5)}}",
        ),
      ),
    )
    .to_equal("WrongCaseForm $.parts[0].kind")
    s
    .expect(read(one_part("{\"kind\":\"Section\",\"selector\":\{span(0, 5)}}")))
    .to_equal("WrongCaseForm $.parts[0].kind")
    s
    .expect(
      read(one_part("{\"kind\":{\"Paragraph\":{}},\"selector\":\{span(0, 5)}}")),
    )
    .to_equal("WrongCaseForm $.parts[0].kind")
    s
    .expect(read(one_part("{\"kind\":{},\"selector\":\{span(0, 5)}}")))
    .to_equal("WrongCaseForm $.parts[0].kind")
    s
    .expect(read(one_part("{\"kind\":7,\"selector\":\{span(0, 5)}}")))
    .to_equal("WrongCaseForm $.parts[0].kind")
    s
    .expect(read(one_part("{\"kind\":\"Chapter\",\"selector\":\{span(0, 5)}}")))
    .to_equal("UnknownCase $.parts[0].kind Chapter")
    s
    .expect(
      read(one_part("{\"kind\":\"paragraph\",\"selector\":\{span(0, 5)}}")),
    )
    .to_equal("UnknownCase $.parts[0].kind paragraph")
    s
    .expect(
      read(one_part("{\"kind\":\"Paragraph\",\"selector\":\"TextSpan\"}")),
    )
    .to_equal("WrongCaseForm $.parts[0].selector")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":\"Paragraph\",\"selector\":{\"Line\":{\"start\":0,\"end\":5}}}",
        ),
      ),
    )
    .to_equal("UnknownCase $.parts[0].selector Line")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":{\"Section\":{\"level\":1,\"depth\":2}},\"title\":\"T\",\"selector\":\{span(0, 5)}}",
        ),
      ),
    )
    .to_equal("UnknownKey $.parts[0].kind.Section depth")
  })
}

///|
test "the reader refuses a number that is not a 32-bit integer" {
  let with_start = (start : String) => {
    one_part(
      "{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":\{start},\"end\":5}}}",
    )
  }
  @expect.expect_all(s => {
    s.expect(read(with_start("0.0"))).to_equal("0 Paragraph 0-5\n")
    s
    .expect(read(with_start("0.5")))
    .to_equal("WrongValue $.parts[0].selector.TextSpan.start Integer")
    s
    .expect(read(with_start("4294967302")))
    .to_equal("WrongValue $.parts[0].selector.TextSpan.start Integer")
    s
    .expect(read(with_start("\"0\"")))
    .to_equal("WrongValue $.parts[0].selector.TextSpan.start Integer")
  })
}

///|
test "a reply that breaks an outline rule gives no outline" {
  let section = (title : String) => {
    "{\"kind\":{\"Section\":{\"level\":1}},\{title}\"selector\":\{span(0, 10)}}"
  }
  @expect.expect_all(s => {
    s
    .expect(read(one_part(paragraph(-1, 4))))
    .to_equal("InvalidRange $.parts[0].selector.TextSpan -1 4 NegativeStart")
    s
    .expect(read(one_part(paragraph(9, 4))))
    .to_equal("InvalidRange $.parts[0].selector.TextSpan 9 4 EndBeforeStart")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":\"Paragraph\",\"selector\":{\"Scheme\":{\"scheme\":\"a b\",\"value\":\"x\"}}}",
        ),
      ),
    )
    .to_equal(
      "InvalidSchemeName $.parts[0].selector.Scheme.scheme a b InvalidCharacter",
    )
    s
    .expect(
      read(
        one_part(
          "{\"kind\":\"Paragraph\",\"selector\":{\"Scheme\":{\"scheme\":\"\",\"value\":\"x\"}}}",
        ),
      ),
    )
    .to_equal("InvalidSchemeName $.parts[0].selector.Scheme.scheme  Empty")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":\"Paragraph\",\"title\":\"Intro\",\"selector\":\{span(0, 5)}}",
        ),
      ),
    )
    .to_equal("InvalidOutline UnexpectedTitle 0")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":{\"Custom\":{\"name\":\"\"}},\"selector\":\{span(0, 5)}}",
        ),
      ),
    )
    .to_equal("InvalidOutline EmptyCustomKind 0")
    // The text has 24 code points.
    s
    .expect(read(one_part(paragraph(6, 30))))
    .to_equal("InvalidOutline RangePastTextEnd 0")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"T\",\"selector\":\{span(0, 10)},\"parts\":[\{paragraph(8, 14)}]}",
        ),
      ),
    )
    .to_equal("InvalidOutline RangeOutsideParent 0.0")
    s
    .expect(read(one_part(section(""))))
    .to_equal("InvalidOutline MissingSectionTitle 0")
    s
    .expect(read(one_part(section("\"title\":\"T\","))))
    .to_equal("0 Section 1 0-10 \"T\"\n")
    s
    .expect(
      read(
        one_part(
          "{\"kind\":{\"Section\":{\"level\":0}},\"title\":\"T\",\"selector\":\{span(0, 10)}}",
        ),
      ),
    )
    .to_equal("InvalidOutline InvalidLevel 0 0")
    s
    .expect(read("{\"parts\":[\{paragraph(5, 10)},\{paragraph(0, 5)}]}"))
    .to_equal("InvalidOutline RangeOutOfOrder 1")
    // Only the second part breaks a rule, and the caller gets no part.
    s
    .expect(read("{\"parts\":[\{paragraph(0, 5)},\{paragraph(9, 4)}]}"))
    .to_equal("InvalidRange $.parts[1].selector.TextSpan 9 4 EndBeforeStart")
  })
}

///|
test "two sections at the top have the part keys of their order" {
  let section = (start : Int32, end : Int32) => {
    "{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"T\",\"selector\":\{span(start, end)}}"
  }
  @expect.expect(read("{\"parts\":[\{section(0, 10)},\{section(10, 24)}]}")).to_equal(
    "0 Section 1 0-10 \"T\"\n1 Section 1 10-24 \"T\"\n",
  )
}

///|
test "the reader refuses a reply above a limit" {
  let many = StringBuilder()
  many.write_string("{\"parts\":[")
  for index in 0..<50001 {
    if index > 0 {
      many.write_char(',')
    }
    many.write_string(paragraph(0, 0))
  }
  many.write_string("]}")
  // 1001 bytes that are not JSON: the error is the limit, so the reader did
  // not parse them.
  let large = repeat_text("x", 1001)
  @expect.expect_all(s => {
    s.expect(read(many.to_string())).to_equal("TooManyParts 50000")
    s
    .expect(
      read(
        "{\"parts\":[\{paragraph(0, 0)},\{paragraph(0, 0)},\{paragraph(0, 0)}]}",
        limits=limits(parts=2),
      ),
    )
    .to_equal("TooManyParts 2")
    s
    .expect(read(nested_sections(33)).has_prefix("PartsTooDeep $.parts[0]"))
    .to_be_true()
    s.expect(read(nested_sections(33)).has_suffix(" 32")).to_be_true()
    s
    .expect(read(nested_sections(3), limits=limits(depth=2)))
    .to_equal("PartsTooDeep $.parts[0].parts[0].parts 2")
    s
    .expect(read(large, limits=limits(bytes=1000)))
    .to_equal("TooManyBytes 1001 1000")
    s
    .expect(read(repeat_text("x", 1000), limits=limits(bytes=1000)))
    .to_equal("NotJson")
  })
}

///|
test "each limit of a reply is 1 or more" {
  let rule = (bytes : Int32, parts : Int32, depth : Int32) => {
    let found : @extension.ReplyLimitKind? = try {
      ignore(@extension.ReplyLimits(bytes~, parts~, depth~))
      None
    } catch {
      InvalidReplyLimit(limit~, ..) => Some(limit)
    }
    found
  }
  let defaults = @extension.ReplyLimits::default()
  @expect.expect_all(s => {
    s.expect(rule(1, 1, 1)).to_equal(None)
    s.expect(rule(0, 1, 1)).to_equal(Some(Bytes))
    s.expect(rule(1, 0, 1)).to_equal(Some(Parts))
    s.expect(rule(1, 1, 0)).to_equal(Some(Depth))
    s.expect(defaults.bytes().value()).to_equal(4194304)
    s.expect(defaults.parts()).to_equal(50000)
    s.expect(defaults.depth()).to_equal(32)
    s.expect(defaults).to_equal(limits())
  })
}

///|
test "the writer of a reply gives the outline back through the reader" {
  let text = doc(example_text)
  let outline = @extension.read_outline_reply(@utf8.encode(example_reply), text)
  let written = @extension.outline_reply(outline)
  let expected = "{\"parts\":[{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"Fixes\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":24}},\"parts\":[{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":6,\"end\":24}}}]}]}"
  @expect.expect_all(s => {
    s.expect(written == @utf8.encode(expected)).to_be_true()
    s.expect(@extension.read_outline_reply(written, text)).to_equal(outline)
    s
    .expect(@extension.outline_reply(@view.Outline::empty_for(text)))
    .to_satisfy(bytes => bytes == b"{\"parts\":[]}")
  })
}

///|
test "a caller gets the outline of the example through a call port" {
  // A port in a different package gives the reply of the example for each
  // request. The caller writes the request, calls the port and reads the
  // reply.
  let port : FixedPort = {
    answer: Ok(@utf8.encode(example_reply)),
    stopped: None,
    calls: Ref(0),
  }
  let text = doc(example_text)
  let request = @extension.outline_request(team_notes(), text)
  let reply = (port : &@extension.ExtensionPort).call(
    @extension.ExportName::outline(),
    request,
  )
  let outline = @extension.read_outline_reply(reply, text)
  @expect.expect_all(s => {
    s
    .expect(outline_text(outline))
    .to_equal("0 Section 1 0-24 \"Fixes\"\n0.0 Paragraph 6-24\n")
    s.expect(port.calls.val).to_equal(1)
    s.expect(make_range(0, 24).length()).to_equal(24)
  })
}

///|
test "a reply at a limit gives an outline" {
  // The value at each limit is accepted, and one more is refused: the test
  // "the reader refuses a reply above a limit" has that side.
  let three = "{\"parts\":[\{paragraph(0, 1)},\{paragraph(1, 2)},\{paragraph(2, 3)}]}"
  let exact = one_part(paragraph(0, 5))
  let exact_bytes = @utf8.encode(exact).length()
  @expect.expect_all(s => {
    s
    .expect(read(three, limits=limits(parts=3)))
    .to_equal("0 Paragraph 0-1\n1 Paragraph 1-2\n2 Paragraph 2-3\n")
    s.expect(read(three, limits=limits(parts=2))).to_equal("TooManyParts 2")
    s
    .expect(read(nested_sections(2), limits=limits(depth=2)))
    .to_equal("0 Section 1 0-1 \"s\"\n0.0 Section 1 0-1 \"s\"\n")
    s
    .expect(read(exact, limits=limits(bytes=exact_bytes)))
    .to_equal("0 Paragraph 0-5\n")
    s
    .expect(read(exact, limits=limits(bytes=exact_bytes - 1)))
    .to_equal("TooManyBytes \{exact_bytes} \{exact_bytes - 1}")
  })
}

///|
test "the place of an error has no text of the guest" {
  // The name of a case is a text of the guest. An error keeps at most 1024
  // code points of it, and the place of the error does not have it.
  let long_name = repeat_text("x", 5000)
  let kind_error = read(
    one_part("{\"kind\":{\"\{long_name}\":7},\"selector\":\{span(0, 5)}}"),
  )
  let selector_error = read(
    one_part("{\"kind\":\"Paragraph\",\"selector\":{\"\{long_name}\":[1]}}"),
  )
  let cut = repeat_text("x", 1024)
  @expect.expect_all(s => {
    s.expect(kind_error).to_equal("UnknownCase $.parts[0].kind \{cut}")
    s.expect(selector_error).to_equal("UnknownCase $.parts[0].selector \{cut}")
    // A case of the contract with a value that is not an object.
    s
    .expect(
      read(one_part("{\"kind\":{\"Section\":7},\"selector\":\{span(0, 5)}}")),
    )
    .to_equal("WrongValue $.parts[0].kind.Section Object")
    s
    .expect(
      read(
        one_part("{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":[0,5]}}"),
      ),
    )
    .to_equal("WrongValue $.parts[0].selector.TextSpan Object")
    s
    .expect(
      read(one_part("{\"kind\":{\"Custom\":null},\"selector\":\{span(0, 5)}}")),
    )
    .to_equal("NullValue $.parts[0].kind.Custom")
  })
}

///|
/// A call port of an extension with some exports. It gives the same reply for
/// each export that it has, and it keeps the name of each export that a
/// caller asked for.
priv struct NamedPort {
  exports : Array[String]
  reply : Bytes
  asked : Array[String]
}

///|
impl @extension.ExtensionPort for NamedPort with fn call(
  self,
  export_name,
  _request,
) {
  self.asked.push(export_name.as_str())
  if self.exports.contains(export_name.as_str()) {
    self.reply
  } else {
    raise NoExport(export_name)
  }
}

///|
impl @extension.ExtensionPort for NamedPort with fn stop_reason(_self) {
  None
}

///|
fn call_text(
  port : &@extension.ExtensionPort,
  limits~ : @extension.ReplyLimits = @extension.ReplyLimits::default(),
) -> String {
  let outline = @extension.request_outline(
    port,
    team_notes(),
    doc(example_text),
    limits~,
  ) catch {
    CallFailed(NoExport(export_name)) =>
      return "CallFailed NoExport \{export_name}"
    CallFailed(_) => return "CallFailed"
    ReplyRefused(error) => return "ReplyRefused \{error_text(error)}"
  }
  outline_text(outline)
}

///|
test "request_outline calls the export outline_v1 one time and reads the reply" {
  let port : NamedPort = {
    exports: ["outline_v1"],
    reply: @utf8.encode(example_reply),
    asked: [],
  }
  @expect.expect_all(s => {
    s
    .expect(call_text(port))
    .to_equal("0 Section 1 0-24 \"Fixes\"\n0.0 Paragraph 6-24\n")
    s.expect(port.asked).to_equal(["outline_v1"])
  })
}

///|
test "request_outline calls no other export of an extension of a later version" {
  let port : NamedPort = {
    exports: ["outline_v2"],
    reply: @utf8.encode(example_reply),
    asked: [],
  }
  @expect.expect_all(s => {
    s.expect(call_text(port)).to_equal("CallFailed NoExport outline_v1")
    s.expect(port.asked).to_equal(["outline_v1"])
  })
}

///|
test "request_outline gives the error of the reader for a refused reply" {
  let port : NamedPort = {
    exports: ["outline_v1"],
    reply: @utf8.encode(one_part(paragraph(9, 4))),
    asked: [],
  }
  let stopped : FixedPort = {
    answer: Err(Stopped(FailedCalls)),
    stopped: Some(FailedCalls),
    calls: Ref(0),
  }
  @expect.expect_all(s => {
    s
    .expect(call_text(port))
    .to_equal(
      "ReplyRefused InvalidRange $.parts[0].selector.TextSpan 9 4 EndBeforeStart",
    )
    // The caller gives its limits to the reader.
    s
    .expect(call_text(port, limits=limits(bytes=10)))
    .to_satisfy(text => text.has_prefix("ReplyRefused TooManyBytes "))
    s.expect(call_text(stopped)).to_equal("CallFailed")
  })
}
