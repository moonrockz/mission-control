// Laws of `moonrockz/resource/extension`: the extension name, the request
// and the reply of an outline.

///|
let name_letters : String = "abcdefghijklmnopqrstuvwxyz"

///|
let name_tail : String = "abcdefghijklmnopqrstuvwxyz0123456789"

///|
fn unit_text(alphabet : String, index : Int32) -> String {
  alphabet.unsafe_substring(start=index, end=index + 1)
}

///|
/// An extension name that is valid by construction: a letter, then from 0 to
/// 3 groups of letters and digits with one hyphen before each group but the
/// first. It has at most 1 + 4 * 9 characters.
fn gen_extension_name(seed : UInt32) -> String {
  let buf = StringBuilder()
  buf.write_string(unit_text(name_letters, pick(seed, name_letters.length())))
  let groups = pick(seed >> 5, 4)
  for group in 0..<groups {
    if group > 0 || pick(seed >> 7, 2) == 1 {
      buf.write_char('-')
    }
    let length = pick(seed >> ((group * 3 + 9) % 24), 8) + 1
    for index in 0..<length {
      buf.write_string(
        unit_text(
          name_tail,
          pick(seed >> ((group * 5 + index * 2) % 24), name_tail.length()),
        ),
      )
    }
  }
  buf.to_string()
}

///|
fn extension_name_rule(text : String) -> @extension.ExtensionNameRule? {
  try @extension.ExtensionName(text) catch {
    InvalidExtensionName(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "law: an accepted extension name is equal to its text, and a text with one broken rule raises" {
  @expect.for_all(
    (seed : UInt32) => {
      let text = gen_extension_name(seed)
      let name = @extension.ExtensionName(text) catch {
        _ => abort("generated extension name is valid by construction: \{text}")
      }
      let again = @extension.ExtensionName(name.as_str()) catch {
        _ => abort("the text of a name is a name")
      }
      @expect.expect_all(s => {
        s.expect(name.as_str()).to_equal(text)
        s.expect(again).to_equal(name)
        // One broken rule for each text.
        s
        .expect(extension_name_rule("9" + text))
        .to_equal(Some(@extension.ExtensionNameRule::FirstNotLetter))
        s
        .expect(extension_name_rule("-" + text))
        .to_equal(Some(@extension.ExtensionNameRule::FirstNotLetter))
        s
        .expect(extension_name_rule(text + "-"))
        .to_equal(Some(@extension.ExtensionNameRule::LastIsHyphen))
        s
        .expect(extension_name_rule(text + "--a"))
        .to_equal(Some(@extension.ExtensionNameRule::AdjacentHyphens))
        s
        .expect(extension_name_rule(text + "_a"))
        .to_equal(Some(@extension.ExtensionNameRule::InvalidCharacter))
        s
        .expect(extension_name_rule(text + "A"))
        .to_equal(Some(@extension.ExtensionNameRule::InvalidCharacter))
        s
        .expect(extension_name_rule(text + repeat("a", 65 - text.length())))
        .to_equal(Some(@extension.ExtensionNameRule::TooLong))
        s
        .expect(extension_name_rule(text + repeat("a", 64 - text.length())))
        .to_equal(None)
      })
    },
    seed=0xe106_0001UL,
    count=96U,
    max_size=32U,
  )
}

///|
fn valid_extension_name(text : String) -> @extension.ExtensionName {
  @extension.ExtensionName(text) catch {
    _ => abort("generated extension name is valid by construction: \{text}")
  }
}

///|
/// -1, 0 or 1: the sign of the result of a comparison.
fn sign_of(order : Int32) -> Int32 {
  if order < 0 {
    -1
  } else if order > 0 {
    1
  } else {
    0
  }
}

///|
test "law: the order of extension names is a total order, and a name is before each longer name that starts with it" {
  @expect.for_all(
    (seed : UInt32) => {
      let a = valid_extension_name(gen_extension_name(seed))
      let b = valid_extension_name(gen_extension_name(seed >> 7))
      let c = valid_extension_name(gen_extension_name(seed >> 13))
      // A name with one more letter or digit after the name `a`.
      let longer = valid_extension_name(
        a.as_str() + unit_text(name_tail, pick(seed >> 17, name_tail.length())),
      )
      @expect.expect_all(s => {
        s.expect(a.compare(a)).to_equal(0)
        for pair in [(a, b), (a, c), (b, c), (a, longer)] {
          let (left, right) = pair
          // The order agrees with the equality, and the two directions of a
          // comparison are opposite.
          s.expect(left.compare(right) == 0).to_equal(left == right)
          s
          .expect(sign_of(right.compare(left)))
          .to_equal(-sign_of(left.compare(right)))
        }
        // The order of three names in a row holds for the first and the last.
        let sorted = [a, b, c]
        sorted.sort()
        s.expect(sorted[0].compare(sorted[1]) <= 0).to_equal(true)
        s.expect(sorted[1].compare(sorted[2]) <= 0).to_equal(true)
        s.expect(sorted[0].compare(sorted[2]) <= 0).to_equal(true)
        s.expect(a.compare(longer) < 0).to_equal(true)
        // A name that is before `a` is before the longer name too.
        if b.compare(a) < 0 {
          s.expect(b.compare(longer) < 0).to_equal(true)
        }
      })
    },
    seed=0xe106_0002UL,
    count=256U,
    max_size=32U,
  )
}

///|
let reply_titles : ReadOnlyArray[String] = [
  "Fixes", "", "A \"quoted\" title", "line\nbreak\ttab", "back\\slash", "🚀 launch 𝄞",
  "é界\u{0301}", "\u{01}\u{1F} control",
]

///|
let reply_kinds : ReadOnlyArray[@view.PartKind] = [
  Paragraph,
  List,
  ListItem,
  Table,
  CodeBlock,
  Quote,
  Heading(level=3),
  Custom("slide"),
  Custom("note \"x\""),
]

///|
fn ext_scheme(text : String) -> @view.SelectorScheme {
  @view.SelectorScheme(text) catch {
    _ => abort("valid test selector scheme")
  }
}

///|
/// An outline with sections, each kind of part, titles with characters that
/// JSON escapes, and selectors in a named scheme. It is valid by
/// construction.
fn gen_reply_outline(seed : UInt32) -> (@text.DocumentText, @view.Outline) {
  let root_count = pick(seed, 3) + 1
  let mut cursor = 0
  let drafts : Array[@view.PartDraft] = []
  for r in 0..<root_count {
    let child_count = pick(seed >> ((r * 3 + 1) % 24), 4)
    let section_start = cursor
    cursor += 3
    let children : Array[@view.PartDraft] = []
    for c in 0..<child_count {
      cursor += pick(seed >> ((r * 5 + c * 2) % 24), 3)
      let start = cursor
      cursor += pick(seed >> ((r * 7 + c * 3) % 24), 6)
      let kind = reply_kinds[pick(
          seed >> ((r * 2 + c * 5) % 24),
          reply_kinds.length(),
        )]
      let selector : @view.Selector = if pick(seed >> ((r + c * 7) % 24), 5) ==
        0 {
        Scheme(ext_scheme("office.selector/1"), "slide[\{c}] \"x\"")
      } else {
        TextSpan(v_range(start, cursor))
      }
      children.push(@view.PartDraft(kind~, selector~))
    }
    let title = reply_titles[pick(
        seed >> ((r * 4 + 2) % 24),
        reply_titles.length(),
      )]
    drafts.push(
      @view.PartDraft(
        kind=Section(level=pick(seed >> (r * 6 % 24), 6) + 1),
        title~,
        selector=TextSpan(v_range(section_start, cursor)),
        parts=children[:],
      ),
    )
    cursor += pick(seed >> ((r * 9 + 3) % 24), 3)
  }
  let text = @text.document_text(repeat("a", cursor))
  let outline = @view.Outline::from_drafts(
    text_length=text.length(),
    drafts=drafts[:],
  ) catch {
    _ => abort("generated outline is valid by construction")
  }
  (text, outline)
}

///|
test "law: the reader gives an equal outline for each outline that the writer writes" {
  @expect.for_all(
    (seed : UInt32) => {
      let (text, outline) = gen_reply_outline(seed)
      let reply = @extension.outline_reply(outline)
      let read = @extension.read_outline_reply(reply, text) catch {
        _ => abort("the reader refused a reply of the writer")
      }
      @expect.expect_all(s => {
        s.expect(read).to_equal(outline)
        // Equal outlines give equal bytes.
        s.expect(@extension.outline_reply(read) == reply).to_be_true()
      })
    },
    seed=0xe106_0002UL,
    count=128U,
    max_size=32U,
  )
}

///|
/// The parts of a reply as values that a test can change, so that a law can
/// break one rule.
priv struct ReplyNode {
  mut kind : String
  mut title : String?
  mut selector : String
  children : Array[ReplyNode]
}

///|
fn span_json(start : Int32, end : Int32) -> String {
  "{\"TextSpan\":{\"start\":\{start},\"end\":\{end}}}"
}

///|
fn write_reply_nodes(buf : StringBuilder, nodes : Array[ReplyNode]) -> Unit {
  buf.write_char('[')
  for index, node in nodes {
    if index > 0 {
      buf.write_char(',')
    }
    buf.write_string("{\"kind\":\{node.kind}")
    if node.title is Some(title) {
      buf.write_string(",\"title\":\"\{title}\"")
    }
    buf.write_string(",\"selector\":\{node.selector}")
    if !node.children.is_empty() {
      buf.write_string(",\"parts\":")
      write_reply_nodes(buf, node.children)
    }
    buf.write_char('}')
  }
  buf.write_char(']')
}

///|
/// The ranges of a valid reply: from 2 to 4 sections, each with from 2 to 4
/// paragraphs, and two code points of text after each section.
priv struct ReplyShape {
  text_length : Int32
  /// The start and the end of each section.
  sections : Array[(Int32, Int32)]
  /// The start and the end of each paragraph of each section.
  paragraphs : Array[Array[(Int32, Int32)]]
}

///|
fn gen_reply_shape(seed : UInt32) -> ReplyShape {
  let section_count = pick(seed, 3) + 2
  let mut cursor = 0
  let sections : Array[(Int32, Int32)] = []
  let paragraphs : Array[Array[(Int32, Int32)]] = []
  for r in 0..<section_count {
    let start = cursor
    cursor += 3
    let inner : Array[(Int32, Int32)] = []
    for c in 0..<(pick(seed >> ((r * 3 + 1) % 24), 3) + 2) {
      cursor += pick(seed >> ((r * 5 + c * 2) % 24), 3)
      let paragraph_start = cursor
      cursor += pick(seed >> ((r * 7 + c * 3) % 24), 6) + 2
      inner.push((paragraph_start, cursor))
    }
    sections.push((start, cursor))
    paragraphs.push(inner)
    cursor += 2
  }
  { text_length: cursor, sections, paragraphs, }
}

///|
fn reply_nodes(shape : ReplyShape) -> Array[ReplyNode] {
  let nodes : Array[ReplyNode] = []
  for r, section in shape.sections {
    let children : Array[ReplyNode] = []
    for paragraph in shape.paragraphs[r] {
      children.push({
        kind: "\"Paragraph\"",
        title: None,
        selector: span_json(paragraph.0, paragraph.1),
        children: [],
      })
    }
    nodes.push({
      kind: "{\"Section\":{\"level\":2}}",
      title: Some("Sec \{r}"),
      selector: span_json(section.0, section.1),
      children,
    })
  }
  nodes
}

///|
/// The rule of an outline that a reply breaks, as a text.
fn reply_error_rule(reply : String, text_length : Int32) -> String {
  let text = @text.document_text(repeat("a", text_length))
  try @extension.read_outline_reply(@utf8.encode(reply), text) catch {
    InvalidRange(rule=NegativeStart, ..) => "negative start"
    InvalidRange(rule=EndBeforeStart, ..) => "end before start"
    InvalidSchemeName(..) => "scheme name"
    InvalidOutline(RangePastTextEnd(..)) => "range past the text"
    InvalidOutline(RangeOutsideParent(..)) => "range outside the parent"
    InvalidOutline(RangeOutOfOrder(..)) => "range out of order"
    InvalidOutline(InvalidLevel(..)) => "level below one"
    InvalidOutline(MissingSectionTitle(..)) => "section without a title"
    InvalidOutline(UnexpectedTitle(..)) => "title on a different part"
    InvalidOutline(EmptyCustomKind(..)) => "custom kind without a name"
    _ => "a different error"
  } noraise {
    _ => "an outline"
  }
}

///|
test "law: a reply with one broken outline rule gives a typed error and no outline" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      let shape = gen_reply_shape(seeds.0)
      let nodes = reply_nodes(shape)
      let r = pick(seeds.1, nodes.length())
      let section = nodes[r]
      let c = pick(seeds.1 >> 4, section.children.length())
      let paragraph = section.children[c]
      let (section_start, section_end) = shape.sections[r]
      let (paragraph_start, paragraph_end) = shape.paragraphs[r][c]
      let extra = pick(seeds.1 >> 8, 5) + 1
      let rule = pick(seeds.1 >> 12, 10)
      let expected = match rule {
        0 => {
          paragraph.selector = span_json(-extra, paragraph_end)
          "negative start"
        }
        1 => {
          paragraph.selector = span_json(paragraph_end + extra, paragraph_end)
          "end before start"
        }
        2 => {
          section.selector = span_json(section_start, shape.text_length + extra)
          "range past the text"
        }
        3 => {
          // A section has two code points of text after it, so this range is
          // inside the text and outside the section.
          paragraph.selector = span_json(paragraph_start, section_end + 1)
          "range outside the parent"
        }
        4 => {
          // The last paragraph of a section starts before the end of the
          // paragraph before it.
          let last = section.children.length() - 1
          let (_, last_end) = shape.paragraphs[r][last]
          let (before_start, _) = shape.paragraphs[r][last - 1]
          section.children[last].selector = span_json(before_start, last_end)
          "range out of order"
        }
        5 => {
          section.kind = "{\"Section\":{\"level\":\{1 - extra}}}"
          "level below one"
        }
        6 => {
          section.title = None
          "section without a title"
        }
        7 => {
          paragraph.title = Some("Intro")
          "title on a different part"
        }
        8 => {
          paragraph.kind = "{\"Custom\":{\"name\":\"\"}}"
          "custom kind without a name"
        }
        _ => {
          paragraph.selector = "{\"Scheme\":{\"scheme\":\"a b\",\"value\":\"x\"}}"
          "scheme name"
        }
      }
      let buf = StringBuilder()
      buf.write_string("{\"parts\":")
      write_reply_nodes(buf, nodes)
      buf.write_char('}')
      // The same reply without the change is a valid outline.
      let valid = StringBuilder()
      valid.write_string("{\"parts\":")
      write_reply_nodes(valid, reply_nodes(shape))
      valid.write_char('}')
      @expect.expect_all(s => {
        s
        .expect(reply_error_rule(valid.to_string(), shape.text_length))
        .to_equal("an outline")
        s
        .expect(reply_error_rule(buf.to_string(), shape.text_length))
        .to_equal(expected)
      })
    },
    seed=0xe106_0003UL,
    count=256U,
    max_size=32U,
  )
}

///|
let request_units : ReadOnlyArray[String] = [
  "a", "é", "界", "🚀", "\"", "\\", "\n", "\u{01}", " ",
]

///|
fn lone_unit(unit : Int32) -> String {
  let buf = StringBuilder()
  buf.write_char(unit.unsafe_to_char())
  buf.to_string()
}

///|
test "law: an outline request is valid UTF-8 and JSON, and its text has the code points of the resource" {
  @expect.for_all(
    (seed : UInt32) => {
      // A text with characters that JSON escapes and with surrogates that
      // are not in a pair. `expected` is the same text with U+FFFD in the
      // place of each such surrogate.
      let buf = StringBuilder()
      let expected = StringBuilder()
      for index in 0..<(pick(seed, 24) + 1) {
        let choice = pick(seed >> (index % 24), request_units.length() + 2)
        if choice < request_units.length() {
          buf.write_string(request_units[choice])
          expected.write_string(request_units[choice])
        } else if choice == request_units.length() {
          // A letter after the high surrogate, so that no low surrogate
          // makes a pair with it.
          buf.write_string(lone_unit(0xD83D) + "x")
          expected.write_string("\u{FFFD}x")
        } else {
          buf.write_string(lone_unit(0xDE00))
          expected.write_string("\u{FFFD}")
        }
      }
      let text = @text.DocumentText::of_document_text(buf.to_string())
      let media_type = @view.MediaType("text/x-team-notes") catch {
        _ => abort("valid test media type")
      }
      let request = @extension.outline_request(media_type, text)
      let decoded = @utf8.decode(request) catch {
        _ => abort("the request is not valid UTF-8")
      }
      let json = @json.parse(decoded) catch {
        _ => abort("the request is not JSON")
      }
      let request_text = match json {
        Object(fields) =>
          match (fields.get("media_type"), fields.get("text")) {
            (Some(String("text/x-team-notes")), Some(String(value))) =>
              if fields.length() == 2 {
                Some(value)
              } else {
                None
              }
            _ => None
          }
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(request_text).to_equal(Some(expected.to_string()))
        // Each position of the request is the same position of the resource.
        s
        .expect(
          request_text.map(value => {
            @text.DocumentText::of_document_text(value).length()
          }),
        )
        .to_equal(Some(text.length()))
        s
        .expect(@extension.outline_request(media_type, text) == request)
        .to_be_true()
      })
    },
    seed=0xe106_0004UL,
    count=128U,
    max_size=32U,
  )
}

///|
/// A JSON text with arrays and objects that are nested `depth` deep. Each
/// level has a string with brackets, a quotation mark and a backslash, which
/// are not a part of the nesting.
fn gen_nested_json(seed : UInt32, depth : Int32) -> String {
  let buf = StringBuilder()
  let closers : Array[String] = []
  for level in 0..<depth {
    if pick(seed >> (level % 24), 2) == 0 {
      // An array: the string `[{"]}\` and then the next level.
      buf.write_string("[\"[{\\\"]}\\\\\",")
      closers.push("]")
    } else {
      // An object: the key `a]}"` with the value `{[`, and then the next
      // level as the value of the key `k`.
      buf.write_string("{\"a]}\\\"\":\"{[\",\"k\":")
      closers.push("}")
    }
  }
  buf.write_string("\"leaf ]}\"")
  for index in 0..<depth {
    buf.write_string(closers[depth - 1 - index])
  }
  buf.to_string()
}

///|
test "law: the reader of a reply document refuses a nesting of more than 128, and reads each nesting to 128" {
  @expect.for_all(
    (seeds : (UInt32, UInt32)) => {
      // From 120 to 136 levels: each side of the limit.
      let depth = 120 + pick(seeds.1, 17)
      let text = gen_nested_json(seeds.0, depth)
      let result = try
        @extension.read_reply_document(
          @utf8.encode(text),
          @extension.ByteLimit::default(),
        )
      catch {
        NestedTooDeep(limit~) => "NestedTooDeep \{limit}"
        NotJson(..) => "NotJson"
        NotUtf8 => "NotUtf8"
        TooManyBytes(..) => "TooManyBytes"
      } noraise {
        _ => "document"
      }
      let expected = if depth > 128 { "NestedTooDeep 128" } else { "document" }
      @expect.expect((depth, result)).to_equal((depth, expected))
    },
    seed=0xe106_0005UL,
    count=128U,
    max_size=32U,
  )
}
