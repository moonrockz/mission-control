// The conformance fixtures of the outline call. `kits/contract/README.md`
// states the form of a fixture, and `mise run extension:fixtures` writes the
// files of `kits/contract/v1/outline` into `fixtures.generated.mbt`.

///|
/// The file of each fixture and the scenario of the capability
/// `resource/extensions` that it has.
let fixture_scenarios : ReadOnlyArray[(String, String)] = [
  ("byte-order-mark.json", "Byte order mark"),
  ("bytes-not-utf8.json", "Bytes that are not UTF-8"),
  (
    "character-outside-the-bmp.json", "Character outside the Basic Multilingual Plane",
  ),
  ("custom-kind-without-a-name.json", "Custom kind without a name"),
  ("custom-kind.json", "Custom kind"),
  ("end-before-the-start.json", "End before the start"),
  ("integer-in-a-different-form.json", "Integer in a different form"),
  ("key-two-times.json", "Two kinds in one part"),
  ("negative-start.json", "Negative start"),
  ("nesting-over-the-limit.json", "Two million nested arrays"),
  ("null-title.json", "Null title"),
  ("number-with-a-fraction.json", "Number with a fraction"),
  ("one-part-not-valid.json", "One part that is not valid"),
  ("outline-at-the-depth-limit.json", "Outline at the limit of its depth"),
  ("part-outside-its-parent.json", "Part outside its parent"),
  ("part-without-a-selector.json", "Part without a selector"),
  ("parts-too-deep.json", "Parts that are too deep"),
  ("range-after-the-end-of-the-text.json", "Range after the end of the text"),
  ("reply-of-the-example.json", "Reply of the example"),
  ("reply-too-large.json", "Reply that is too large"),
  ("scheme-name-not-valid.json", "Scheme name that is not valid"),
  ("section-without-a-title.json", "Section without a title"),
  ("selector-in-a-named-scheme.json", "Selector in a named scheme"),
  ("tag-field.json", "Tag field"),
  ("title-on-a-paragraph.json", "Title on a paragraph"),
  ("title-that-is-a-number.json", "Title that is a number"),
  ("too-many-parts.json", "Too many parts"),
  ("two-case-forms.json", "The two forms"),
  ("two-sections-in-their-order.json", "Two sections in their order"),
  ("unknown-key.json", "Unknown key"),
]

///|
/// The result that a fixture expects, or that the reader gave.
#derive(Eq, Debug)
priv enum FixtureResult {
  /// The fixed text of each part of the outline.
  Parts(Array[String])
  /// The fixed text of the error.
  Fault(String)
}

///|
/// A conformance fixture, read from its JSON text.
priv struct Fixture {
  /// The request, as a JSON value.
  request : Json
  media_type : @view.MediaType
  text : String
  /// The reply as a JSON value, for a fixture that does not give its bytes.
  reply_value : Json?
  reply : Bytes
  limits : @extension.ReplyLimits
  expected : FixtureResult
}

///|
fn fixture_field(
  file : String,
  fields : Map[String, Json],
  key : String,
) -> Json raise {
  guard fields.get(key) is Some(value) else {
    fail("\{file}: the fixture has no key \{key}")
  }
  value
}

///|
fn fixture_string(file : String, json : Json, place : String) -> String raise {
  guard json is String(text) else { fail("\{file}: \{place} is not a text") }
  text
}

///|
/// The limit `key` of a fixture, or `default` for a fixture without it.
fn fixture_limit(
  file : String,
  limits : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise {
  match limits.get(key) {
    None => default
    Some(Number(value, ..)) => value.to_int()
    Some(_) => fail("\{file}: the limit \{key} is not a number")
  }
}

///|
fn Fixture::parse(file : String, text : String) -> Fixture raise {
  let json = @json.parse(text) catch {
    _ => fail("\{file}: the fixture is not a JSON document")
  }
  guard json is Object(fields) else {
    fail("\{file}: the fixture is not an object")
  }
  let request = fixture_field(file, fields, "request")
  guard request is Object(request_fields) else {
    fail("\{file}: the request is not an object")
  }
  let media_type_text = fixture_string(
    file,
    fixture_field(file, request_fields, "media_type"),
    "the media type",
  )
  let media_type = @view.MediaType(media_type_text) catch {
    _ => fail("\{file}: the media type is not valid")
  }
  let resource_text = fixture_string(
    file,
    fixture_field(file, request_fields, "text"),
    "the text of the request",
  )
  let (reply_value, reply) = match
    (fields.get("reply"), fields.get("reply_base64")) {
    (Some(value), None) => (Some(value), @utf8.encode(value.stringify()))
    (None, Some(String(encoded))) => {
      let bytes = @base64.decode(encoded) catch {
        _ => fail("\{file}: reply_base64 is not Base64")
      }
      (None, bytes)
    }
    _ =>
      fail("\{file}: the fixture needs reply or reply_base64, and not the two")
  }
  let limits = match fields.get("limits") {
    None => @extension.ReplyLimits::default()
    Some(Object(limit_fields)) => {
      for key, _ in limit_fields {
        guard key is ("bytes" | "parts" | "depth") else {
          fail("\{file}: the limits have the key \{key}")
        }
      }
      @extension.ReplyLimits(
        bytes=fixture_limit(
          file,
          limit_fields,
          "bytes",
          @extension.DEFAULT_REPLY_BYTES,
        ),
        parts=fixture_limit(
          file,
          limit_fields,
          "parts",
          @extension.DEFAULT_REPLY_PARTS,
        ),
        depth=fixture_limit(
          file,
          limit_fields,
          "depth",
          @extension.DEFAULT_REPLY_DEPTH,
        ),
      ) catch {
        _ => fail("\{file}: the limits are not valid")
      }
    }
    Some(_) => fail("\{file}: the limits are not an object")
  }
  let expected = match fixture_field(file, fields, "expected") {
    { "Outline": Array(lines), .. } => {
      let texts = []
      for line in lines {
        texts.push(fixture_string(file, line, "a part of the expected outline"))
      }
      Parts(texts)
    }
    { "Error": String(error), .. } => Fault(error)
    _ => fail("\{file}: expected has no Outline and no Error")
  }
  {
    request,
    media_type,
    text: resource_text,
    reply_value,
    reply,
    limits,
    expected,
  }
}

///|
/// The JSON value of bytes that the library wrote.
fn written_json(file : String, bytes : Bytes) -> Json raise {
  let text = @utf8.decode(bytes) catch {
    _ => fail("\{file}: the library wrote bytes that are not UTF-8")
  }
  @json.parse(text) catch {
    _ => fail("\{file}: the library wrote a text that is not JSON")
  }
}

///|
test "conformance: the fixtures have one file for each scenario" {
  let files = outline_fixtures.map(fixture => fixture.0)
  let expected = fixture_scenarios.map(fixture => fixture.0)
  @expect.expect(files).to_equal(expected)
}

///|
test "conformance: the reader gives the expected result of each fixture" {
  let results : Array[(String, FixtureResult)] = []
  let expected : Array[(String, FixtureResult)] = []
  for entry in outline_fixtures {
    let (file, text) = entry
    let fixture = Fixture::parse(file, text)
    let found = match read_reply(fixture.reply, fixture.text, fixture.limits) {
      Read(outline) => Parts(outline_lines(outline))
      Refused(error) => Fault(error)
    }
    results.push((file, found))
    expected.push((file, fixture.expected))
  }
  @expect.expect_all(s => {
    for index, result in results {
      s.expect(result).to_equal(expected[index])
    }
  })
}

///|
test "conformance: the writer of a request gives the request of each fixture" {
  let different : Array[String] = []
  for entry in outline_fixtures {
    let (file, text) = entry
    let fixture = Fixture::parse(file, text)
    let request = @extension.outline_request(
      fixture.media_type,
      @text.DocumentText::of_document_text(fixture.text),
    )
    if written_json(file, request) != fixture.request {
      different.push(file)
    }
  }
  @expect.expect(different).to_equal([])
}

///|
test "conformance: the writer of a reply gives the reply of each fixture with an outline" {
  // A guest in MoonBit writes its reply with `outline_reply`. For a fixture
  // that gives its reply as a JSON value and expects an outline, the writer
  // gives that value for the outline that the reader made.
  let different : Array[String] = []
  let mut compared = 0
  for entry in outline_fixtures {
    let (file, text) = entry
    let fixture = Fixture::parse(file, text)
    guard fixture.reply_value is Some(reply_value) else { continue }
    guard read_reply(fixture.reply, fixture.text, fixture.limits)
      is Read(outline) else {
      continue
    }
    compared += 1
    if written_json(file, @extension.outline_reply(outline)) != reply_value {
      different.push(file)
    }
  }
  @expect.expect_all(s => {
    s.expect(different).to_equal([])
    s.expect(compared).to_equal(7)
  })
}
