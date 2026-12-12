// Tests of the wire form of a requirements specification: the role with its
// baseline, and the change of a requirement.

///|
/// The message of the decode error for the JSON text, or `None` when the text
/// decodes.
fn[T : @json.FromJson] decode_error(
  text : String,
  _type_of : (T) -> Unit,
) -> String? raise {
  let json = @json.parse(text)
  try {
    let _ : T = @json.from_json(json)
  } catch {
    error => Some(error.to_string())
  } noraise {
    _ => None
  }
}

///|
fn spec_document(role : @app.WireArtifactRole) -> @app.WirePacketDocument {
  {
    step: 1,
    role,
    title: "Scoring",
    path: "openspec/specs/scoring/spec.md",
    summary: "",
    review: None,
    source_lines: [],
    requirements: [],
    tasks: [],
  }
}

///|
test "wire role of a requirements specification: round trip of the two baselines" {
  let proposed : @app.WireArtifactRole = RequirementsSpecification(Proposed)
  let current : @app.WireArtifactRole = RequirementsSpecification(Current)
  assert_json(proposed, "{\"RequirementsSpecification\":\"Proposed\"}")
  assert_json(current, "{\"RequirementsSpecification\":\"Current\"}")
  for role in [proposed, current] {
    let doc = spec_document(role)
    let decoded : @app.WirePacketDocument = @json.from_json(
      @json.parse(doc.to_json().stringify()),
    )
    assert_eq(decoded, doc)
  }
  assert_eq(proposed.label(), "Requirements specification")
  assert_eq(current.label(), "Requirements specification")
  assert_eq(proposed.baseline().map(b => b.label()), Some("Proposed"))
  assert_eq(current.baseline().map(b => b.label()), Some("Current"))
  assert_eq(@app.WireArtifactRole::Design.baseline(), None)
}

///|
test "wire role: the role strings of an earlier version fail with their name" {
  for name in ["SpecDelta", "MainSpec"] {
    let doc = spec_document(Proposal).to_json()
    guard doc is Object(members) else { fail("a document is an object") }
    members["role"] = Json::string(name)
    let message = decode_error(Json::object(members).stringify(), (
      _ : @app.WirePacketDocument,
    ) => ())
    assert_true(message is Some(text) && text.contains(name), msg=name)
  }
  assert_true(
    refuses("{\"RequirementsSpecification\":\"Main\"}", (
      _ : @app.WireArtifactRole,
    ) => ()),
  )
  assert_true(
    refuses("{\"SpecDelta\":\"Proposed\"}", (_ : @app.WireArtifactRole) => ()),
  )
}

///|
test "wire requirement: a modified requirement has the member change and no kind" {
  let requirement : @app.WireRequirement = {
    change: Some(Modified),
    title: "Score floor",
    text: "The score SHALL be at least 80.",
    scenarios: [],
  }
  assert_json(
    requirement, "{\"change\":\"Modified\",\"title\":\"Score floor\",\"text\":\"The score SHALL be at least 80.\",\"scenarios\":[]}",
  )
  guard requirement.to_json() is Object(members) else {
    fail("a requirement is an object")
  }
  assert_false(members.contains("kind"))
}

///|
test "wire requirement: each change without a payload is its constructor name" {
  assert_json(@app.WireRequirementChange::Added, "\"Added\"")
  assert_json(@app.WireRequirementChange::Modified, "\"Modified\"")
  assert_json(@app.WireRequirementChange::Removed, "\"Removed\"")
  assert_eq(@app.WireRequirementChange::Added.label(), "Added")
  assert_eq(@app.WireRequirementChange::Modified.label(), "Modified")
  assert_eq(@app.WireRequirementChange::Removed.label(), "Removed")
  assert_eq(
    @app.WireRequirementChange::Renamed(from="Minimum score").label(),
    "Renamed",
  )
}

///|
test "wire requirement: no change is an absent member, and null reads as no change" {
  let requirement : @app.WireRequirement = {
    change: None,
    title: "Score floor",
    text: "The score SHALL be at least 80.",
    scenarios: [],
  }
  assert_json(
    requirement, "{\"title\":\"Score floor\",\"text\":\"The score SHALL be at least 80.\",\"scenarios\":[]}",
  )
  let from_null : @app.WireRequirement = @json.from_json(
    @json.parse(
      "{\"change\":null,\"title\":\"Score floor\",\"text\":\"The score SHALL be at least 80.\",\"scenarios\":[]}",
    ),
  )
  assert_eq(from_null, requirement)
  assert_eq(from_null.change, None)
}

///|
test "wire requirement: a renamed requirement holds the earlier title" {
  let requirement : @app.WireRequirement = {
    change: Some(Renamed(from="Minimum score")),
    title: "Score floor",
    text: "",
    scenarios: [],
  }
  assert_json(
    requirement, "{\"change\":{\"Renamed\":{\"from\":\"Minimum score\"}},\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
  )
  assert_true(
    refuses("{\"Renamed\":{}}", (_ : @app.WireRequirementChange) => ()),
  )
  assert_true(
    refuses("{\"Moved\":{\"from\":\"Minimum score\"}}", (
      _ : @app.WireRequirementChange,
    ) => ()),
  )
}

///|
test "wire requirement: the string Renamed of an earlier version fails with its name" {
  let message = decode_error(
    "{\"change\":\"Renamed\",\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
    (_ : @app.WireRequirement) => (),
  )
  assert_true(message is Some(text) && text.contains("Renamed"))
  assert_true(
    refuses(
      "{\"kind\":\"Added\",\"change\":7,\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
      (_ : @app.WireRequirement) => (),
    ),
  )
}

///|
test "wire requirement: the member kind of an earlier version fails with its name" {
  let names_the_members = (message : String?) => {
    message is Some(text) &&
    text.contains("`kind`") &&
    text.contains("`change`")
  }
  // The form of the release 0.13.0. A reader that ignores `kind` gives a
  // requirement with no change.
  let earlier = decode_error(
    "{\"kind\":\"Modified\",\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
    (_ : @app.WireRequirement) => (),
  )
  assert_true(names_the_members(earlier), msg="kind only")
  // The two members together, and a `kind` with no value.
  let both = decode_error(
    "{\"kind\":\"Added\",\"change\":\"Added\",\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
    (_ : @app.WireRequirement) => (),
  )
  assert_true(names_the_members(both), msg="kind and change")
  let null_kind = decode_error(
    "{\"kind\":null,\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}",
    (_ : @app.WireRequirement) => (),
  )
  assert_true(names_the_members(null_kind), msg="null kind")
  // A requirement in a document of a reading packet.
  let doc = spec_document(RequirementsSpecification(Proposed)).to_json()
  guard doc is Object(members) else { fail("a document is an object") }
  members["requirements"] = @json.parse(
    "[{\"kind\":\"Modified\",\"title\":\"Score floor\",\"text\":\"\",\"scenarios\":[]}]",
  )
  let in_document = decode_error(Json::object(members).stringify(), (
    _ : @app.WirePacketDocument,
  ) => ())
  assert_true(names_the_members(in_document), msg="in a document")
}
