// The one encoding of the kinds of effort (design LED-1 of
// `honor-declared-subtypes`).

///|
fn discovery_track() -> @app.DeclaredEffortKind raise {
  @app.DeclaredEffortKind(
    iri="https://acme.example/terms#DiscoveryTrack",
    label="Discovery Track",
    ancestor=Effort,
  )
}

///|
fn read_kind(text : String) -> @app.WireEffortKind raise {
  @json.from_json(@json.parse(text))
}

///|
fn refusal_of(text : String) -> String {
  let kind = read_kind(text) catch { err => return "\{err}" }
  "accepted as \{@debug.to_string(kind)}"
}

///|
test "each kind of effort has one JSON form that a second reading keeps" {
  let forms : ReadOnlyArray[(String, String)] = [
    ("\"Epic\"", "Epic"),
    ("\"Sprint\"", "Sprint"),
    ("\"Spree\"", "Spree"),
    ("\"FeaturePush\"", "FeaturePush"),
    ("\"Campaign\"", "Campaign"),
    ("\"Workstream\"", "Workstream"),
    (
      "{\"Declared\":{\"iri\":\"https://acme.example/terms#DiscoveryTrack\",\"label\":\"Discovery Track\",\"ancestor\":\"Effort\"}}",
      "Discovery Track",
    ),
    ("\"Roadmap\"", "Roadmap"),
    ("{\"Planned\":{\"quarter\":4}}", "{\"Planned\":{\"quarter\":4}}"),
  ]
  @expect.expect_all(s => {
    for form in forms {
      let (json, label) = form
      let kind = read_kind(json)
      s.expect(kind.label()).to_equal(label)
      s.expect(kind.to_json().stringify()).to_equal(json)
    }
  })
}

///|
test "a declared kind is the value Declared and keeps its ancestor" {
  for ancestor in @app.EffortKindAncestor::all() {
    let kind = @app.DeclaredEffortKind(
      iri="urn:acme:track",
      label="Track",
      ancestor~,
    )
    let wire : @app.WireEffortKind = Declared(kind)
    guard read_kind(wire.to_json().stringify()) is Declared(found) else {
      fail("not a declared kind")
    }
    assert_eq(found.iri(), "urn:acme:track")
    assert_eq(found.label(), "Track")
    assert_eq(found.ancestor(), ancestor)
  }
}

///|
test "the IRI is the identity of a declared kind" {
  let recorded = discovery_track()
  let renamed = @app.DeclaredEffortKind(
    iri=recorded.iri(),
    label="Research Track",
    ancestor=Epic,
  )
  let other = @app.DeclaredEffortKind(
    iri="https://acme.example/terms#Other",
    label=recorded.label(),
    ancestor=Effort,
  )
  assert_eq(recorded, renamed)
  assert_eq(Hash::hash(recorded), Hash::hash(renamed))
  assert_not_eq(recorded, other)
}

///|
test "a constructor of a later version has its keys in order" {
  let first = read_kind("{\"Planned\":{\"b\":[{\"d\":1,\"c\":2}],\"a\":null}}")
  let second = read_kind("{\"Planned\":{\"a\":null,\"b\":[{\"c\":2,\"d\":1}]}}")
  assert_eq(first, second)
  assert_eq(
    first.to_json().stringify(),
    "{\"Planned\":{\"a\":null,\"b\":[{\"c\":2,\"d\":1}]}}",
  )
  // The same text as a text is another kind.
  assert_not_eq(
    first,
    @app.WireEffortKind::of_text(first.to_json().stringify()),
  )
}

///|
test "a damaged declared kind is an error and not an unknown kind" {
  let label201 = "l".repeat(201)
  let iri2049 = "urn:" + "i".repeat(2045)
  let damaged : ReadOnlyArray[(String, String)] = [
    ("{\"Declared\":{\"label\":\"Track\",\"ancestor\":\"Effort\"}}", "iri"),
    ("{\"Declared\":{\"iri\":\"urn:a:b\",\"ancestor\":\"Effort\"}}", "label"),
    ("{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"Track\"}}", "ancestor"),
    (
      "{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"Track\",\"ancestor\":\"Roadmap\"}}",
      "Roadmap",
    ),
    (
      "{\"Declared\":{\"iri\":\"\",\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
      "must not be empty",
    ),
    (
      "{\"Declared\":{\"iri\":\"track\",\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
      "absolute IRI",
    ),
    (
      "{\"Declared\":{\"iri\":\"urn:a b\",\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
      "spaces",
    ),
    (
      "{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"Tr\\nack\",\"ancestor\":\"Effort\"}}",
      "line breaks",
    ),
    (
      "{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"Tr\\u2028ack\",\"ancestor\":\"Effort\"}}",
      "line breaks",
    ),
    (
      "{\"Declared\":{\"iri\":\"urn:a:b\",\"label\":\"\{label201}\",\"ancestor\":\"Effort\"}}",
      "at most 200",
    ),
    (
      "{\"Declared\":{\"iri\":\"\{iri2049}\",\"label\":\"Track\",\"ancestor\":\"Effort\"}}",
      "at most 2048",
    ),
    ("{\"Declared\":\"Track\"}", "Declared"),
  ]
  @expect.expect_all(s => {
    for entry in damaged {
      let (json, expected) = entry
      let refusal = refusal_of(json)
      s.expect(refusal).not().to_contain("accepted as")
      s.expect(refusal).to_contain(expected)
      // A message never has a whole text that is too long.
      s.expect(refusal.length() < 400).to_equal(true)
    }
  })
}

///|
test "a value that is no kind is an error" {
  let values : ReadOnlyArray[String] = [
    "null",
    "true",
    "4",
    "[]",
    "[\"Epic\"]",
    "{}",
    "{\"Planned\":1,\"Other\":2}",
    "\"\"",
    "\"  \"",
    "\"\{"u".repeat(4097)}\"",
    "{\"Planned\":\"\{"u".repeat(4096)}\"}",
  ]
  @expect.expect_all(s => {
    for value in values {
      s.expect(refusal_of(value)).not().to_contain("accepted as")
    }
  })
}

///|
test "the limits of the texts count characters" {
  let kind = @app.DeclaredEffortKind(
    iri="urn:" + "🎯".repeat(2044),
    label="🎯".repeat(200),
    ancestor=Effort,
  )
  assert_eq(kind.label(), "🎯".repeat(200))
  assert_eq(
    @app.WireEffortKind::of_text("🎯".repeat(4096)).label(),
    "🎯".repeat(4096),
  )
}

///|
test "an unknown text with a control character cannot change the terminal" {
  let kind = read_kind("\"Road\\u001b[2Jmap\"")
  assert_eq(kind.label(), "Road\\u001b[2Jmap")
  // The record keeps the text as it is.
  assert_eq(kind, read_kind(kind.to_json().stringify()))
  guard kind is Unknown(unknown) else { fail("not an unknown kind") }
  assert_eq(unknown.text(), "Road\u001b[2Jmap")
}

///|
test "each text that a person wrote is visible for a check" {
  assert_true(@app.WireEffortKind::Epic.free_texts().is_empty())
  let declared : @app.WireEffortKind = Declared(discovery_track())
  let planned = read_kind("{\"Planned\":{\"path\":[\"/opt/secret\",4]}}")
  let expected : ReadOnlyArray[String] = [
    "https://acme.example/terms#DiscoveryTrack", "Discovery Track",
  ]
  assert_eq(declared.free_texts(), expected)
  assert_eq(planned.free_texts(), ["Planned", "path", "/opt/secret"])
}

///|
test "a milestone reference has one JSON form and refuses an id that is not valid" {
  let text = "{\"Milestone\":{\"project\":\"urn:mc:proj:search-11223344\",\"milestone_id\":\"beta\"}}"
  let entity : @app.WireLedgerEntityRef = @json.from_json(@json.parse(text))
  assert_eq(entity.to_json().stringify(), text)
  assert_eq(entity.display(), "milestone:beta")
  assert_eq(entity.project().to_string(), "urn:mc:proj:search-11223344")
  for id in ["", "-a", "kb/beta.md", "a".repeat(65)] {
    let damaged = text.replace(old="\"beta\"", new=Json::string(id).stringify())
    let read : @app.WireLedgerEntityRef? = Some(
      @json.from_json(@json.parse(damaged)),
    ) catch {
      err => {
        assert_true("\{err}".contains("the milestone id"))
        None
      }
    }
    assert_true(read is None)
  }
}
