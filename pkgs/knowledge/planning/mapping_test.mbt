// The counterparts of a milestone (`map-github-milestones`, tasks 1.2 to 1.4).

///|
let seven : String = "https://github.com/acme/billing/milestone/7"

///|
fn milestone_text(fields : String) -> String {
  "---\ntype: Milestone\ntitle: T\n\{fields}---\n\n\{good_body}"
}

///|
fn addresses_of(fields : String) -> Array[String] raise {
  @planning.Milestone::of_document(first_document(milestone_text(fields))).maps_to
  .iter()
  .map(address => address.to_string())
  .collect()
}

///|
fn address(text : String) -> @planning.MappedAddress raise {
  guard @planning.MappedAddress::parse(text) is Some(address) else {
    fail("not an address: \{text}")
  }
  address
}

///|
test "an address is https with a host and a path" {
  for
    text in [
      seven, "HTTPS://github.com/a/b/milestone/1", "https://jira.example:8443/browse/X",
      "https://a/b", "https://a/b?c=d#e",
    ] {
    assert_eq(
      @planning.MappedAddress::parse(" \{text} ").map(a => a.to_string()),
      Some(text),
    )
  }
  for
    text in [
      "", "Sprint 12", "http://github.com/a/b/milestone/1", "https://", "https://github.com",
      "https://github.com/", "https:///a", "https://me@github.com/a", "https://me:key@github.com/a",
      "https://a?b/c", "https://a#b/c", "https://a/?b", "https://a/#b", "https://a/b c",
      "https://a/b\nc", "https://a/b\u{7f}", "https://a\\b/c", "javascript:alert(1)",
    ] {
    assert_true(@planning.MappedAddress::parse(text) is None, msg=text)
  }
  let longest = "https://a/" + "b".repeat(2038)
  assert_true(@planning.MappedAddress::parse(longest) is Some(_))
  assert_true(@planning.MappedAddress::parse(longest + "b") is None)
}

///|
test "a milestone has the correct addresses of its document in their order" {
  let other = "https://tracker.example/versions/3"
  assert_eq(addresses_of(""), [])
  assert_eq(addresses_of("maps_to:\n"), [])
  assert_eq(addresses_of("maps_to: []\n"), [])
  assert_eq(addresses_of("maps_to: Sprint 12\n"), [])
  assert_eq(addresses_of("maps_to: \{seven}\n"), [seven])
  assert_eq(
    addresses_of(
      "maps_to:\n  - \{other}\n  - Sprint 12\n  - \{seven}\n  - \{other}\n",
    ),
    [other, seven],
  )
}

///|
test "validation reports only an address that is not correct" {
  let with_fields = (type_name : String, fields : String) => {
    [
      root_index("A"),
      file(
        "kb/A/m.md",
        type_name,
        "id: m\nowner: Team\n\{fields}",
        body=good_body,
      ),
    ]
  }
  for
    fields in [
      "",
      "maps_to:\n",
      "maps_to: []\n",
      "maps_to: \"\"\n",
      "maps_to: \{seven}\n",
      "maps_to: https://tracker.example/versions/3\n",
    ] {
    assert_eq(findings(with_fields("Milestone", fields)), [], msg=fields)
  }
  let types = type_index()
  for name in ["Milestone", "Release Gate"] {
    let found = findings(
      with_fields(name, "maps_to: [\{seven}, Sprint 12, {a: b}]\n"),
      types~,
    )
    assert_eq(found.length(), 2)
    for text in ["Sprint 12", "<not a text>"] {
      assert_true(
        found
        .iter()
        .any(line => {
          line.has_prefix(
            "milestone-invalid-mapping Warning:6 maps_to `\{text}` is not",
          )
        }),
        msg=text,
      )
    }
  }
}

///|
test "the profile knows the field" {
  let profile : &@knowledge.Profile = @planning.PlanningProfile()
  assert_true(
    profile
    .vocabulary()
    .iter()
    .any(definition => definition.key.to_string() == "maps_to"),
  )
  let profiles : Array[&@knowledge.Profile] = [
    @planning.PlanningProfile(),
    @product.ProductProfile(),
  ]
  let files = [
    root_index("A"),
    file(
      "kb/A/m.md",
      "Milestone",
      "id: m\nowner: Team\nmaps_to: \{seven}\n",
      body=good_body,
    ),
  ]
  let report = @knowledge.validate(
    knowledge_of(files, profiles),
    [],
    @okf.FixedClock::at("2026-12-16"),
    profiles~,
  )
  assert_false(
    report
    .findings()
    .iter()
    .any(finding => {
      finding.rule.to_string() == "frontmatter-unknown-key" ||
      finding.rule.to_string() == "milestone-invalid-mapping"
    }),
  )
}

///|
test "an edit adds and removes the field and keeps each other byte" {
  let text = "\u{feff}---\r\ntype: Milestone # the kind\r\nx-own:   [ 1,2 ]\r\n---\r\n\r\nText \r\n"
  let added = @planning.edit_mapping(text, add=[address(seven)])
  assert_true(added.is_changed())
  assert_eq(added.before, [])
  assert_eq(added.after, ["maps_to: [\"\{seven}\"]"])
  assert_eq(
    added.text,
    "\u{feff}---\r\ntype: Milestone # the kind\r\nx-own:   [ 1,2 ]\r\nmaps_to: [\"\{seven}\"]\r\n---\r\n\r\nText \r\n",
  )
  let same = @planning.edit_mapping(added.text, add=[address(seven)])
  assert_false(same.is_changed())
  assert_eq(same.text, added.text)
  let removed = @planning.edit_mapping(added.text, remove=[address(seven)])
  assert_eq(removed.after, [])
  assert_eq(removed.text, text)
}

///|
test "an edit keeps an entry that is not an address" {
  let text = milestone_text(
    "maps_to:\n  - Sprint 12\n  - \{seven}\nowner: Team\n",
  )
  let edited = @planning.edit_mapping(text, remove=[address(seven)])
  assert_eq(edited.before, ["maps_to:", "  - Sprint 12", "  - \{seven}"])
  assert_eq(edited.after, ["maps_to: [Sprint 12]"])
  assert_eq(edited.text, milestone_text("maps_to: [Sprint 12]\nowner: Team\n"))
}

///|
test "an edit refuses a document that it cannot change safely" {
  let refused : (String) -> Bool? raise = text => {
    let added = address(seven)
    try {
      ignore(@planning.edit_mapping(text, add=[added]))
      None
    } catch {
      err => Some(err is @planning.EntryIsNotText)
    }
  }
  for
    text in [
      "# No fields\n", "---\ntype: Milestone\n", "---\nmaps_to: a\nmaps_to: b\n---\n",
    ] {
    assert_true(refused(text) is Some(false), msg=text)
  }
  for text in ["---\nmaps_to: {a: b}\n---\n", "---\nmaps_to: [[a]]\n---\n"] {
    assert_true(refused(text) is Some(true), msg=text)
  }
}
