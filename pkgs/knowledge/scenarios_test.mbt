///|
fn set_of(files : Array[(String, String)]) -> @okf.DocumentSet raise {
  @okf.DocumentSet::of_texts(files)
}

///|
impl @knowledge.Profile for NamedOnly with fn name(_) {
  "named-only"
}

///|
priv struct StateProfile {
  values : Array[String]
}

///|
impl @knowledge.Profile for StateProfile with fn name(self) {
  "state-" + self.values.join("-")
}

///|
impl @knowledge.Profile for StateProfile with fn vocabulary(self) {
  [@okf.KeyDefinition(@okf.FieldKey("state"), values=self.values)]
}

///|
test "an empty profile changes nothing, and conflicting profiles are reported" {
  let set = set_of([
    ("a.md", "---\ntype: Note\n---\n"),
    ("b.md", "# No frontmatter\n"),
  ])
  let plain = @okf.load_bundle(set)
  let with_profile = @knowledge.load_bundle(set, profiles=[NamedOnly::{ }])
  assert_eq(
    with_profile.documents().map(d => d.metadata().keys()),
    plain.documents().map(d => d.metadata().keys()),
  )
  let a : &@knowledge.Profile = StateProfile::{ values: ["open", "closed"], }
  let b : &@knowledge.Profile = StateProfile::{ values: ["Backlog"], }
  assert_eq(@knowledge.profile_conflicts([a, b]), [
    KeyConflict(
      key=@okf.FieldKey("state"),
      first="state-open-closed",
      second="state-Backlog",
    ),
  ])
  assert_eq(@knowledge.profile_conflicts([a, a]), [])
}

///|
test "findings carry their fields and keep a stable order" {
  let k = @okf.discover(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("tables/orders.md", "---\ntitle: Orders\n---\n"),
      ("tables/index.md", "---\ntitle: bad\n---\n"),
      ("log.md", "# Log\n\n## Yesterday\n"),
    ]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let first = @knowledge.validate(k, [@knowledge.okf_v02_conformance()], clock)
  let second = @knowledge.validate(k, [@knowledge.okf_v02_conformance()], clock)
  assert_eq(first.findings(), second.findings())
  let rows = first
    .findings()
    .map(f => {
      (
        f.severity.to_string(),
        f.rule.to_string(),
        f.subject.path_text().unwrap_or(""),
      )
    })
    .iter()
    .collect()
  assert_eq(rows, [
    ("error", "log-undated-section", "/log.md"),
    ("error", "subindex-has-frontmatter", "/tables/index.md"),
    ("error", "concept-missing-type", "/tables/orders.md"),
  ])
}

///|
test "OKF v0.3 conformance and advisory rules cover log frontmatter, x- keys and computations" {
  let k = @okf.Knowledge([
    @okf.load_bundle(
      set_of([
        (
          "index.md", "---\nokf_version: \"0.3\"\ntitle: Demo\ndescription: Demo.\nlicense: Apache-2.0\nx-demo-org: acme\n---\n",
        ),
        ("README.md", "# Readme\n"),
        ("broken.md", "---\ntitle: [bad\n---\n"),
        ("log.md", "---\ntitle: Bad\n---\n## 2026-10-20\n* Update\n"),
        (
          "comp.md",
          (
            #|---
            #|type: Attested Computation
            #|title: Bad Comp
            #|description: Bad Comp
            #|x-demo-key: ok
            #|generated: { by: "agent/1.0", at: "2026-06-25T10:00:00Z" }
            #|verified: { by: "human:alice", at: "2026-06-20T10:00:00Z" }
            #|sources:
            #|  - id: dup
            #|    resource: https://example.com/a
            #|    usage_count: 5
            #|  - id: dup
            #|    resource: https://example.com/b
            #|  - title: missing resource
            #|parameters:
            #|  - { name: p }
            #|executor:
            #|  receipt: not-a-list
            #|---
            #|Claim.[^missing-id]
            #|
            #|[^missing-id]: Missing
          ),
        ),
      ]),
    ),
  ])
  let report = @knowledge.validate(
    k,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @okf.FixedClock::at("2026-10-23T00:00:00Z"),
  )
  let rules = report.findings().map(f => f.rule.to_string()).iter().collect()
  for
    expected in [
      "frontmatter-invalid", "log-has-frontmatter", "markdown-not-concept", "verified-before-change",
      "source-incomplete", "source-duplicate-id", "source-missing-usage-window",
      "citation-unresolved", "computation-missing-runtime", "computation-missing-body",
      "parameter-incomplete", "executor-incomplete", "computation-missing-attester",
    ] {
    assert_true(rules.contains(expected), msg="expected rule \{expected}")
  }
  assert_false(rules.contains("frontmatter-unknown-key"))
  assert_false(rules.contains("index-frontmatter-key"))
  assert_false(rules.contains("license-invalid"))
}

///|
test "derived metadata is marked and does not change the text" {
  let set = set_of([("specs/a/spec.md", "# a Specification\n")])
  let b = @knowledge.load_bundle(set, profiles=[TypeFromPath::{ }])
  guard b.document(@okf.BundlePath("/specs/a/spec.md")) is Some(doc) else {
    fail("no doc")
  }
  assert_eq(doc.concept_type().map(t => t.to_string()), Some("Specification"))
  assert_true(doc.is_derived())
  assert_eq(doc.text(), "# a Specification\n")
}

///|
priv struct TypeFromPath {}

///|
impl @knowledge.Profile for TypeFromPath with fn name(_) {
  "type-from-path"
}

///|
impl @knowledge.Profile for TypeFromPath with fn derive_metadata(_, doc) {
  if doc.path().name() == "spec.md" {
    Some(@okf.Fields([("type", Scalar("Specification"))]))
  } else {
    None
  }
}

///|
priv struct BrokenProfile {}

///|
impl @knowledge.Profile for BrokenProfile with fn name(_) {
  "broken"
}

///|
impl @knowledge.Profile for BrokenProfile with fn severities(_) {
  [(@knowledge.RuleName("Not Kebab"), Warning)]
}

///|
impl @knowledge.Profile for DanglingRef with fn name(_) {
  "dangling"
}

///|
impl @knowledge.Profile for DanglingRef with fn reference_fields(_) {
  [
    {
      key: @okf.FieldKey("decision"),
      kind: RecordRef(register=@okf.RegisterName("decision")),
    },
  ]
}

///|
test "validation reports invalid profiles and unknown config rule names" {
  let k = @okf.discover(
    set_of([("index.md", "---\nokf_version: \"0.2\"\n---\n")]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let config = @knowledge.ValidationConfig(
    overrides=[(@knowledge.RuleName("no-such-rule"), Info)],
    disabled=[@knowledge.RuleName("concept-missing-type")],
  )
  let report = @knowledge.validate(
    k,
    [@knowledge.okf_v02_conformance()],
    clock,
    config~,
    profiles=[BrokenProfile::{ }],
  )
  let rows = report
    .findings()
    .map(f => (f.severity.to_string(), f.rule.to_string(), f.subject))
    .iter()
    .collect()
  assert_eq(rows, [
    ("error", "profile-invalid", ProfileSubject("broken")),
    ("warn", "validation-config-unknown-rule", ConfigSubject),
  ])
  let conflicts = @knowledge.profile_conflicts([DanglingRef::{ }])
  assert_eq(conflicts.length(), 1)
  assert_true(
    conflicts[0]
    is ProfileInvalid(
      profile="dangling",
      error=UnknownRegister(register="decision"),
    ),
  )
}

///|
impl @knowledge.Profile for BadVocabulary with fn name(_) {
  "bad-vocabulary"
}

///|
impl @knowledge.Profile for BadVocabulary with fn vocabulary(_) {
  [@okf.KeyDefinition(@okf.FieldKey("Not A Key"))]
}

///|
impl @knowledge.Profile for BadVocabulary with fn registers(_) {
  [@okf.Register(@okf.RegisterName("Not A Name"), @okf.ConceptType("Other"))]
}

///|
impl @knowledge.Profile for DecisionProfile with fn name(_) {
  "decisions"
}

///|
impl @knowledge.Profile for DecisionProfile with fn registers(_) {
  [@okf.Register(@okf.RegisterName("decision"), @okf.ConceptType("Decision"))]
}

///|
impl @knowledge.Profile for DecisionProfile with fn reference_fields(_) {
  [
    {
      key: @okf.FieldKey("decision"),
      kind: RecordRef(register=@okf.RegisterName("decision")),
    },
  ]
}

///|
test "every failing profile method gives profile-invalid, and other profiles keep their registers" {
  let k = @okf.discover(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("decisions/0001-use-yaml.md", "---\ntype: Decision\n---\n"),
      ("notes/a.md", "---\ntype: Note\ndecision: \"0001\"\n---\n"),
    ]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let profiles : Array[&@knowledge.Profile] = [
    BadVocabulary::{ },
    DecisionProfile::{ },
  ]
  let report = @knowledge.validate(k, [], clock, profiles~)
  assert_eq(
    report.findings().map(f => (f.rule.to_string(), f.subject)).iter().collect(),
    [("profile-invalid", ProfileSubject("bad-vocabulary"))],
  )
  let b = k.bundles()[0]
  guard b.document(@okf.BundlePath("/notes/a.md")) is Some(doc) else {
    fail("no note")
  }
  let refs = @knowledge.typed_references(k, b, doc, profiles~)
  assert_eq(refs.length(), 1)
  assert_eq(refs[0].key, @okf.FieldKey("decision"))
  assert_true(refs[0].target is ToRecord(..))
}

///|
test "the config turns off and changes the severity of built-in rules" {
  let k = @okf.discover(
    set_of([("index.md", "---\nokf_version: \"0.2\"\n---\n")]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let quiet = @knowledge.ValidationConfig(disabled=[
    @knowledge.RuleName("validation-config-unknown-rule"),
    @knowledge.RuleName("link-broke"),
  ])
  assert_eq(
    @knowledge.validate(k, [], clock, config=quiet).findings().length(),
    0,
  )
  let lowered = @knowledge.ValidationConfig(overrides=[
    (@knowledge.RuleName("profile-invalid"), Info),
  ])
  let report = @knowledge.validate(k, [], clock, config=lowered, profiles=[
    BrokenProfile::{ },
  ])
  assert_eq(
    report
    .findings()
    .map(f => (f.severity.to_string(), f.rule.to_string()))
    .iter()
    .collect(),
    [("info", "profile-invalid")],
  )
  assert_eq(report.findings()[0].subject.path_text(), None)
}

///|
priv struct NamedOnly {}

///|
priv struct DanglingRef {}

///|
priv struct BadVocabulary {}

///|
priv struct DecisionProfile {}
