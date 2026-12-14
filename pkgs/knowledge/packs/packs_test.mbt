///|
let example : String =
  #|pack: team-decisions
  #|vocabulary:
  #|  - key: owner
  #|    description: The team that owns the decision
  #|rules:
  #|  - name: decision-needs-owner
  #|    severity: error
  #|    select: { type: Decision }
  #|    require: { fields: [owner, status] }
  #|  - name: unique-decision-titles
  #|    select: { type: Decision }
  #|    unique: title
  #|tests:
  #|  - fixture: fixtures/missing-owner
  #|    expect:
  #|      - { rule: decision-needs-owner, path: /decisions/0001.md }
  #|

///|
fn origin() -> @packs.PackOrigin {
  @packs.PackOrigin("rules/decisions.yaml") catch {
    _ => panic()
  }
}

///|
fn parse(text : String) -> @packs.RulePack raise {
  @packs.RulePack(origin(), text)
}

///|
/// The line and the problem of a text that does not parse.
fn refusal(text : String) -> (Int32, @packs.PackProblem)? {
  try @packs.RulePack(origin(), text) catch {
    PackError(line~, problem~) => Some((line, problem))
  } noraise {
    _ => None
  }
}

///|
fn one_rule(body : String) -> String {
  "pack: p\nrules:\n  - name: r\n" + body
}

///|
test "the example pack parses" {
  let pack = parse(example)
  inspect(pack.name(), content="team-decisions")
  assert_eq(pack.vocabulary().length(), 1)
  assert_eq(pack.rules().length(), 2)
  assert_eq(pack.tests().length(), 1)
  let rule = pack.rules()[0]
  inspect(rule.name(), content="decision-needs-owner")
  assert_eq(rule.severity(), Error)
  assert_eq(rule.line(), 6)
  assert_false(rule.overridable())
  assert_true(rule.check() is Require(_))
  let test_case = pack.tests()[0]
  inspect(test_case.fixture(), content="fixtures/missing-owner")
  assert_eq(test_case.expect().length(), 1)
}

///|
test "a rule without a severity is a warning" {
  let pack = parse(one_rule("    section: Context\n"))
  assert_eq(pack.rules()[0].severity(), Warning)
}

///|
test "severities: error, warn and info" {
  for
    pair in [
      ("error", @knowledge.Severity::Error),
      ("warn", Warning),
      ("info", Info),
    ] {
    let pack = parse(
      one_rule("    severity: \{pair.0}\n    section: Context\n"),
    )
    assert_eq(pack.rules()[0].severity(), pair.1)
  }
  assert_eq(
    refusal(one_rule("    severity: loud\n    section: Context\n")),
    Some((4, InvalidSeverity("loud"))),
  )
}

///|
test "rule names are kebab case and unique in a pack" {
  assert_eq(
    refusal("pack: p\nrules:\n  - name: Decision_Owner\n    section: A\n"),
    Some((3, InvalidRuleName("Decision_Owner"))),
  )
  assert_eq(
    refusal(
      "pack: p\nrules:\n  - name: a\n    section: A\n  - name: a\n    section: B\n",
    ),
    Some((5, DuplicateRule("a"))),
  )
  assert_eq(
    refusal("pack: p\nrules:\n  - section: A\n"),
    Some((3, MissingKey("name"))),
  )
}

///|
test "unknown keys name the key and its line" {
  assert_eq(
    refusal(one_rule("    requires: { fields: [owner] }\n")),
    Some((4, UnknownKey("requires"))),
  )
  assert_eq(refusal("pack: p\nrulez: []\n"), Some((2, UnknownKey("rulez"))))
}

///|
test "each rule has exactly one check" {
  assert_eq(refusal(one_rule("    severity: warn\n")), Some((3, NoCheck("r"))))
  assert_eq(
    refusal(one_rule("    require: { fields: [owner] }\n    unique: title\n")),
    Some((3, SeveralChecks("r", ["require", "unique"]))),
  )
  assert_eq(
    refusal(one_rule("    field: status\n")),
    Some((3, IncompleteOneOf("r"))),
  )
  assert_eq(
    refusal(one_rule("    one-of: [a]\n")),
    Some((3, IncompleteOneOf("r"))),
  )
}

///|
test "link counts are whole numbers and min is at most max" {
  let pack = parse(one_rule("    links: { to: { type: Intent } }\n"))
  guard pack.rules()[0].check() is Links(min~, max~, ..) else { fail("links") }
  assert_eq((min, max), (1, None))
  let exact = parse(
    one_rule("    links: { to: { type: Intent }, min: 2, max: 2 }\n"),
  )
  guard exact.rules()[0].check() is Links(min~, max~, ..) else { fail("links") }
  assert_eq((min, max), (2, Some(2)))
  assert_eq(
    refusal(one_rule("    links: { to: { type: Intent }, min: 3, max: 2 }\n")),
    Some((4, InvalidRange("r"))),
  )
  assert_eq(
    refusal(one_rule("    links: { to: { type: Intent }, min: -1 }\n")),
    Some((4, InvalidCount("min", "-1"))),
  )
}

///|
test "selectors map to filters" {
  let pack = parse(
    one_rule(
      "    select: { type: Decision, status: accepted, tag: api, bundle: design, owner: platform }\n    section: Context\n",
    ),
  )
  let filters = pack.rules()[0].selector().filters()
  assert_eq(filters.length(), 5)
  assert_true(filters[0] is TypeIs(_))
  assert_true(filters[1] is StatusIs(_))
  assert_true(filters[2] is HasTag("api"))
  assert_true(filters[3] is InBundle(_))
  assert_true(filters[4] is FieldIs(_, "platform"))
  assert_eq(
    refusal(one_rule("    select: { bundle: \"a//b\" }\n    section: A\n")),
    Some((4, InvalidSelectorValue("bundle", "a//b"))),
  )
}

///|
test "texts, shapes and YAML errors" {
  assert_eq(refusal(""), Some((1, Empty)))
  assert_eq(refusal("- a\n"), Some((1, WrongShape("the pack", "a mapping"))))
  assert_eq(refusal("rules: []\n"), Some((1, MissingKey("pack"))))
  assert_eq(refusal("pack: \"  \"\n"), Some((1, BlankText("pack"))))
  assert_eq(
    refusal("pack: p\nrules: oops\n"),
    Some((2, WrongShape("rules", "a list"))),
  )
  assert_true(refusal("pack: [unclosed\n") is Some((_, InvalidYaml(_))))
  assert_eq(
    refusal(one_rule("    overridable: yes\n    section: A\n")),
    Some((4, WrongShape("overridable", "true or false"))),
  )
  assert_eq(
    refusal(
      "pack: p\ntests:\n  - fixture: f\n    expect:\n      - { rule: r, path: \"../x.md\" }\n",
    ),
    Some((5, InvalidBundlePath("../x.md"))),
  )
}

///|
test "replaces and overridable are read" {
  let pack = parse(
    one_rule(
      "    replaces: decision-needs-owner\n    overridable: true\n    section: A\n",
    ),
  )
  let rule = pack.rules()[0]
  assert_true(rule.overridable())
  assert_eq(
    rule.replaces().map(n => n.to_string()),
    Some("decision-needs-owner"),
  )
}

///|
test "a pack origin is not blank" {
  let refused = try @packs.PackOrigin(" ") catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(refused)
}
