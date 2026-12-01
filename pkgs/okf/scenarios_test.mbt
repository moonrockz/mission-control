///|
fn set_of(files : Array[(String, String)]) -> @okf.DocumentSet raise {
  @okf.DocumentSet::of_texts(files)
}

///|
test "GitHub source URL parts" {
  let p = @okf.GitHubSource(
    "https://github.com/finos/morphir/blob/ab8d5c91/spec/ir.md",
  )
  assert_eq(
    (p.org(), p.repo(), p.commit().to_string(), p.path()),
    ("finos", "morphir", "ab8d5c91", "spec/ir.md"),
  )
  let errors = [
    "https://github.com/finos/morphir/blob/main/x.md", "https://gitlab.com/a/b/blob/ab8d5c91/x.md",
    "https://github.com/finos/morphir/blob/ab8d5c91/", "https://github.com//morphir/blob/ab8d5c91/x.md",
    "https://github.com/finos/morphir/blob/ab8d5c/x.md",
  ].map(url => {
    let e = try @okf.GitHubSource(url) catch {
      e => e
    } noraise {
      _ => fail("parsed \{url}")
    }
    match e {
      NotGitHub(_) => "not-github"
      MissingPart(_) => "missing-part"
      NotACommit(_) => "not-a-commit"
    }
  })
  assert_eq(errors, [
    "not-a-commit", "not-github", "missing-part", "missing-part", "not-a-commit",
  ])
  // 7 and 40 hexadecimal characters are the limits.
  assert_eq(@okf.CommitSha("abcdef0").to_string(), "abcdef0")
  let forty = "a".repeat(40)
  assert_eq(@okf.CommitSha(forty).to_string(), forty)
  let too_long = try @okf.CommitSha("a".repeat(41)) catch {
    _ => None
  } noraise {
    c => Some(c)
  }
  assert_eq(too_long, None)
}

///|
test "document references parse labels and paths at the boundary" {
  let same = @okf.DocRef("/tables/orders.md")
  assert_eq(same.bundle(), None)
  assert_eq(same.path().to_string(), "/tables/orders.md")
  let other = @okf.DocRef("morphir/ir:/names.md")
  assert_eq(other.bundle().map(l => l.to_string()), Some("morphir/ir"))
  let kinds = ["names.md", ":/names.md", "a//b:/names.md", "ir:/../x.md"].map(text => {
    let e = try @okf.DocRef(text) catch {
      e => e
    } noraise {
      _ => fail("parsed \{text}")
    }
    match e {
      NotADocRef(_) => "not-a-ref"
      BadLabel(..) => "bad-label"
      BadPath(..) => "bad-path"
    }
  })
  assert_eq(kinds, ["not-a-ref", "not-a-ref", "bad-label", "bad-path"])
}

///|
test "typed references: a source that points to a concept, and an unresolved one" {
  let k = @okf.discover(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("references/ga4-docs.md", "---\ntype: Reference\n---\n"),
      (
        "tables/events.md", "---\ntype: Table\nsources:\n  - resource: /references/ga4-docs.md\n  - resource: /references/missing.md\n  - resource: all queries in project X\n---\n",
      ),
    ]),
  )
  let b = k.bundles()[0]
  guard b.document(@okf.BundlePath("/tables/events.md")) is Some(doc) else {
    fail("no doc")
  }
  let refs = @okf.typed_references(k, b, doc)
  assert_eq(refs.map(r => r.is_resolved()), [true, false, true])
  assert_true(refs[0].target is ToDocument(_))
  assert_true(refs[2].target is FreeText(_))
}

///|
test "a cross-bundle link resolves and gives a backlink" {
  let k = @okf.discover(
    set_of([
      ("bundles/morphir/ir/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("bundles/morphir/ir/names.md", "---\ntype: Design Note\n---\n"),
      ("bundles/morphir/cli/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      (
        "bundles/morphir/cli/use.md", "---\ntype: Design Note\n---\nSee [names](../ir/names.md).\n",
      ),
    ]),
    under=@okf.StoreDir("bundles"),
  )
  let g = @okf.Graph::build(k)
  let names : @okf.DocKey = {
    bundle: @okf.BundleLabel("morphir/ir"),
    path: @okf.BundlePath("/names.md"),
  }
  assert_eq(g.linked_from(names).map(key => key.to_string()), [
    "morphir/cli:/use.md",
  ])
}

///|
test "a resolver that knows files outside the bundle" {
  let set = set_of([
    ("kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    ("kb/a.md", "---\ntype: Note\n---\nSee [spec](../spec/x.md).\n"),
  ])
  let k = @okf.discover(set)
  assert_eq(@okf.Graph::build(k).broken().length(), 1)
  let resolver : &@okf.LinkResolver = @okf.PathListResolver([
    @okf.StorePath("spec/x.md"),
  ])
  assert_eq(@okf.Graph::build(k, resolver~).broken().length(), 0)
}

///|
test "an ambiguous bare bundle name" {
  let k = @okf.discover(
    set_of([
      ("morphir/ir/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("finos/ir/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    ]),
  )
  guard k.bundle(@okf.BundleLabel("ir")) is Ambiguous(list) else {
    fail("expected an ambiguous lookup")
  }
  assert_eq(list.map(b => b.label().to_string()), ["finos/ir", "morphir/ir"])
  assert_true(k.bundle(@okf.BundleLabel("morphir/ir")) is Found(_))
}

///|
test "padded record IDs and duplicate IDs" {
  let reg = @okf.Register(
    @okf.RegisterName("decision"),
    @okf.ConceptType("Decision Record"),
  )
  let b = @okf.load_bundle(
    set_of([
      ("decisions/42-use-yaml.md", "---\ntype: Decision Record\n---\n"),
      ("decisions/0042-also.md", "---\ntype: Decision Record\n---\n"),
      ("decisions/7-other.md", "---\ntype: decision record\n---\n"),
    ]),
  )
  let records = reg.records(b)
  assert_eq(records.map(r => r.id.map(i => i.to_string()).unwrap_or("")), [
    "0042", "0042", "0007",
  ])
  assert_eq(reg.duplicates(records).map(d => (d.0.to_string(), d.1.length())), [
    ("0042", 2),
  ])
  assert_true(reg.find(records, "42") is Ambiguous(_))
}

///|
priv struct NamedOnly {}

///|
impl @okf.Profile for NamedOnly with fn name(_) {
  "named-only"
}

///|
priv struct StateProfile {
  values : Array[String]
}

///|
impl @okf.Profile for StateProfile with fn name(self) {
  "state-" + self.values.join("-")
}

///|
impl @okf.Profile for StateProfile with fn vocabulary(self) {
  [@okf.KeyDefinition(@okf.FieldKey("state"), values=self.values)]
}

///|
test "an empty profile changes nothing, and conflicting profiles are reported" {
  let set = set_of([
    ("a.md", "---\ntype: Note\n---\n"),
    ("b.md", "# No frontmatter\n"),
  ])
  let plain = @okf.load_bundle(set)
  let with_profile = @okf.load_bundle(set, profiles=[NamedOnly::{ }])
  assert_eq(
    with_profile.documents().map(d => d.metadata().keys()),
    plain.documents().map(d => d.metadata().keys()),
  )
  let a : &@okf.Profile = StateProfile::{ values: ["open", "closed"], }
  let b : &@okf.Profile = StateProfile::{ values: ["Backlog"], }
  assert_eq(@okf.profile_conflicts([a, b]), [
    KeyConflict(
      key=@okf.FieldKey("state"),
      first="state-open-closed",
      second="state-Backlog",
    ),
  ])
  assert_eq(@okf.profile_conflicts([a, a]), [])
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
  let first = @okf.validate(k, [@okf.okf_v02_conformance()], clock)
  let second = @okf.validate(k, [@okf.okf_v02_conformance()], clock)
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
test "a generated root index keeps okf_version" {
  let b = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("a.md", "---\ntype: Note\ntitle: A\n---\n"),
      ("sub/b.md", "---\ntype: Note\n---\n"),
    ]),
  )
  assert_eq(
    @okf.generate_index(b, describe=_ => Some("More notes")),
    "---\nokf_version: \"0.2\"\n---\n\n# Note\n\n* [A](a.md)\n\n# Subdirectories\n\n* [sub](sub/index.md) - More notes\n",
  )
}

///|
test "a generated root index keeps all root frontmatter verbatim and skips non-concepts" {
  let root_fm =
    #|---
    #|okf_version: "0.3"
    #|title: Acme finance
    #|description: Finance metrics.
    #|license: CC-BY-4.0
    #|# keep this comment
    #|x-acme-team: fpa
    #|---
    #|
  let b = @okf.load_bundle(
    set_of([
      ("index.md", root_fm + "# Old\n"),
      ("README.md", "# Readme\n"),
      ("notes.md", "---\ntitle: Untyped\n---\n"),
      ("a.md", "---\ntype: Metric\ntitle: Revenue\n---\n"),
      (".git/config", "ignored\n"),
      (".github/PULL_REQUEST_TEMPLATE.md", "---\ntype: Note\n---\n"),
    ]),
  )
  assert_eq(b.title(), Some("Acme finance"))
  assert_eq(b.description(), Some("Finance metrics."))
  assert_eq(b.license(), Some("CC-BY-4.0"))
  assert_eq(b.concepts().map(d => d.path().to_string()), ["/a.md"])
  assert_eq(b.non_concepts().map(d => d.path().to_string()), [
    "/README.md", "/notes.md",
  ])
  assert_eq(b.assets().length(), 0)
  assert_eq(
    @okf.generate_index(b),
    root_fm + "\n# Metric\n\n* [Revenue](a.md)\n",
  )
}

///|
test "URI percent-decoding and v0.2 path-field bundle-root fallback" {
  let v2 = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      (
        "computations/rev.md", "---\ntype: Attested Computation\nexecutor:\n  resource: skills/run%20bq.md\n---\n",
      ),
      ("skills/run bq.md", "---\ntype: Playbook\n---\n"),
    ]),
  )
  let rev2 = v2.document(@okf.BundlePath("/computations/rev.md")).unwrap()
  let res2 = @okf.resolve_field_path_in_bundle(v2, rev2, "skills/run%20bq.md")
  assert_true(res2.used_v02_fallback)
  assert_eq(
    res2.resolution,
    StoreTarget(
      path=@okf.StorePath("skills/run bq.md"),
      fragment=None,
      escapes=false,
    ),
  )

  let v3 = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "computations/rev.md", "---\ntype: Attested Computation\nexecutor:\n  resource: skills/run%20bq.md\n---\n",
      ),
      ("skills/run bq.md", "---\ntype: Playbook\n---\n"),
    ]),
  )
  let rev3 = v3.document(@okf.BundlePath("/computations/rev.md")).unwrap()
  let res3 = @okf.resolve_field_path_in_bundle(v3, rev3, "skills/run%20bq.md")
  assert_false(res3.used_v02_fallback)
  assert_eq(
    res3.resolution,
    StoreTarget(
      path=@okf.StorePath("computations/skills/run bq.md"),
      fragment=None,
      escapes=false,
    ),
  )
}

///|
test "path fields targeting concepts create graph edges and resolve in typed_references" {
  let set = set_of([
    ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "metrics/legacy.md", "---\ntype: Metric\nstatus: deprecated\nsuperseded_by: /metrics/current.md\n---\n",
    ),
    ("metrics/current.md", "---\ntype: Metric\n---\n"),
    (
      "computations/rev.md", "---\ntype: Attested Computation\nattester:\n  resource: /attesters/check.py\n---\n",
    ),
    ("attesters/check.py", "def check(): return True\n"),
  ])
  let k = @okf.Knowledge([@okf.load_bundle(set)])
  let g = @okf.Graph::build(k)
  let b = k.bundles()[0]
  let current = b.document(@okf.BundlePath("/metrics/current.md")).unwrap()
  let backlinks = g.backlinks(@okf.DocKey::of(b, current))
  assert_eq(backlinks.length(), 1)
  assert_true(
    backlinks[0].link.origin is PathField(field~, ..) &&
    field.to_string() == "superseded_by",
  )
  let rev = b.document(@okf.BundlePath("/computations/rev.md")).unwrap()
  let refs = @okf.typed_references(k, b, rev)
  assert_eq(refs.length(), 1)
  assert_eq(refs[0].target, ToFile(@okf.StorePath("attesters/check.py")))
}

///|
test "attested computation locator and attestability enforce section 10 rules" {
  let set = set_of([
    ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("attesters/sql.py", "def ok(): return True\n"),
    ("queries/rev.sql", "SELECT 1\n"),
    (
      "computations/inline.md",
      (
        #|---
        #|type: Attested Computation
        #|runtime: bigquery
        #|parameters:
        #|  - { name: year, type: integer, required: true }
        #|  - { name: missing_type }
        #|attester:
        #|  resource: /attesters/sql.py
        #|---
        #|## Computation
        #|
        #|```sql
        #|SELECT SUM(amount) FROM orders
        #|```
      ),
    ),
    (
      "computations/file.md",
      (
        #|---
        #|type: Attested Computation
        #|runtime: bigquery
        #|computation: /queries/rev.sql
        #|attester:
        #|  resource: /attesters/sql.py
        #|---
      ),
    ),
    (
      "computations/indented.md",
      (
        #|---
        #|type: Attested Computation
        #|runtime: bigquery
        #|attester:
        #|  resource: /attesters/sql.py
        #|---
        #|# Computation
        #|
        #|    SELECT 1
      ),
    ),
    (
      "computations/no-attester.md",
      (
        #|---
        #|type: Attested Computation
        #|runtime: bigquery
        #|---
        #|# Computation
        #|
        #|```sql
        #|SELECT 1
        #|```
      ),
    ),
  ])
  let b = @okf.load_bundle(set)
  let inline_doc = b
    .document(@okf.BundlePath("/computations/inline.md"))
    .unwrap()
  assert_eq(inline_doc.metadata().parameters().length(), 1)
  assert_true(b.attestability(inline_doc).is_attestable())
  guard b.locate_computation(inline_doc) is Some(Inline(block)) else {
    fail("expected inline block")
  }
  assert_true(block.is_fenced)
  assert_eq(block.language, Some("sql"))

  let file_doc = b.document(@okf.BundlePath("/computations/file.md")).unwrap()
  assert_eq(
    b.locate_computation(file_doc),
    Some(File(@okf.BundlePath("/queries/rev.sql"))),
  )
  assert_true(b.attestability(file_doc).is_attestable())

  let indented_doc = b
    .document(@okf.BundlePath("/computations/indented.md"))
    .unwrap()
  assert_eq(b.locate_computation(indented_doc), None)
  assert_eq(b.attestability(indented_doc), NotAttestable([MissingComputation]))

  let no_att = b
    .document(@okf.BundlePath("/computations/no-attester.md"))
    .unwrap()
  assert_eq(b.attestability(no_att), NotAttestable([MissingAttester]))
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
  let report = @okf.validate(
    k,
    [@okf.okf_v03_conformance(), @okf.advisory()],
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
test "root-only logs report nested logs as ignored" {
  let set = set_of([("log.md", "# Log\n"), ("tables/log.md", "# Log\n")])
  let options = @okf.Options::default().update(nested_logs=RootOnly)
  let b = @okf.load_bundle(set, options~)
  assert_eq(b.logs().map(d => d.path().to_string()), ["/log.md"])
  assert_eq(b.ignored_logs().map(p => p.to_string()).iter().collect(), [
    "/tables/log.md",
  ])
  assert_eq(@okf.load_bundle(set).logs().length(), 2)
}

///|
test "v0.1 timestamp reads as generated.at only with the option" {
  let m = @okf.Metadata("type: A\ntimestamp: 2026-06-12T00:00:00Z\n")
  assert_eq(m.generated(), None)
  let v01 = @okf.Options::default().update(v01_fields=true)
  assert_eq(
    m.generated(options=v01).map(g => g.at),
    Some(Some("2026-06-12T00:00:00Z")),
  )
}

///|
test "derived metadata is marked and does not change the text" {
  let set = set_of([("specs/a/spec.md", "# a Specification\n")])
  let b = @okf.load_bundle(set, profiles=[TypeFromPath::{ }])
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
impl @okf.Profile for TypeFromPath with fn name(_) {
  "type-from-path"
}

///|
impl @okf.Profile for TypeFromPath with fn derive_metadata(_, doc) {
  if doc.path().name() == "spec.md" {
    Some(@okf.Fields([("type", Scalar("Specification"))]))
  } else {
    None
  }
}

///|
test "a bundle at the discovery root has no group" {
  let root = @okf.discover(
    set_of([("index.md", "---\nokf_version: \"0.2\"\n---\n")]),
  )
  assert_eq(
    root
    .bundles()
    .map(b => (b.label().to_string(), b.group().length()))
    .iter()
    .collect(),
    [(".", 0)],
  )
  let under = @okf.discover(
    set_of([
      ("kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("kb/a.md", "---\ntype: A\n---\n"),
    ]),
    under=@okf.StoreDir("kb"),
  )
  assert_eq(
    under
    .bundles()
    .map(b => (b.label().to_string(), b.concepts().length()))
    .iter()
    .collect(),
    [("kb", 1)],
  )
}

///|
test "a concept named like an index is not an index for orphan checks" {
  let k = @okf.discover(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("reindex.md", "---\ntype: Note\n---\nSee [a](/a.md).\n"),
      ("a.md", "---\ntype: Note\n---\n"),
    ]),
  )
  let orphans = @okf.Graph::build(k).orphans(k).map(key => key.path.to_string())
  assert_eq(orphans, ["/reindex.md"])
}

///|
test "a log heading that is not a real date is undated" {
  let b = @okf.load_bundle(
    set_of([
      ("log.md", "# Log\n\n## 2026-13-45\n\n## 2026-02-30\n\n## 2026-10-23\n"),
    ]),
  )
  guard b.root_log() is Some(log) else { fail("no log") }
  assert_eq(
    log.log_model().undated_sections().map(s => s.heading.to_string()),
    ["2026-13-45", "2026-02-30"],
  )
}

///|
priv struct BrokenProfile {}

///|
impl @okf.Profile for BrokenProfile with fn name(_) {
  "broken"
}

///|
impl @okf.Profile for BrokenProfile with fn severities(_) {
  [(@okf.RuleName("Not Kebab"), Warning)]
}

///|
priv struct DanglingRef {}

///|
impl @okf.Profile for DanglingRef with fn name(_) {
  "dangling"
}

///|
impl @okf.Profile for DanglingRef with fn reference_fields(_) {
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
  let config = @okf.ValidationConfig(
    overrides=[(@okf.RuleName("no-such-rule"), Info)],
    disabled=[@okf.RuleName("concept-missing-type")],
  )
  let report = @okf.validate(k, [@okf.okf_v02_conformance()], clock, config~, profiles=[
    BrokenProfile::{ },
  ])
  let rows = report
    .findings()
    .map(f => (f.severity.to_string(), f.rule.to_string(), f.subject))
    .iter()
    .collect()
  assert_eq(rows, [
    ("error", "profile-invalid", ProfileSubject("broken")),
    ("warn", "validation-config-unknown-rule", ConfigSubject),
  ])
  let conflicts = @okf.profile_conflicts([DanglingRef::{ }])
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
priv struct BadVocabulary {}

///|
impl @okf.Profile for BadVocabulary with fn name(_) {
  "bad-vocabulary"
}

///|
impl @okf.Profile for BadVocabulary with fn vocabulary(_) {
  [@okf.KeyDefinition(@okf.FieldKey("Not A Key"))]
}

///|
impl @okf.Profile for BadVocabulary with fn registers(_) {
  [@okf.Register(@okf.RegisterName("Not A Name"), @okf.ConceptType("Other"))]
}

///|
priv struct DecisionProfile {}

///|
impl @okf.Profile for DecisionProfile with fn name(_) {
  "decisions"
}

///|
impl @okf.Profile for DecisionProfile with fn registers(_) {
  [@okf.Register(@okf.RegisterName("decision"), @okf.ConceptType("Decision"))]
}

///|
impl @okf.Profile for DecisionProfile with fn reference_fields(_) {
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
  let profiles : Array[&@okf.Profile] = [
    BadVocabulary::{ },
    DecisionProfile::{ },
  ]
  let report = @okf.validate(k, [], clock, profiles~)
  assert_eq(
    report.findings().map(f => (f.rule.to_string(), f.subject)).iter().collect(),
    [("profile-invalid", ProfileSubject("bad-vocabulary"))],
  )
  let b = k.bundles()[0]
  guard b.document(@okf.BundlePath("/notes/a.md")) is Some(doc) else {
    fail("no note")
  }
  let refs = @okf.typed_references(k, b, doc, profiles~)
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
  let quiet = @okf.ValidationConfig(disabled=[
    @okf.RuleName("validation-config-unknown-rule"),
    @okf.RuleName("link-broke"),
  ])
  assert_eq(@okf.validate(k, [], clock, config=quiet).findings().length(), 0)
  let lowered = @okf.ValidationConfig(overrides=[
    (@okf.RuleName("profile-invalid"), Info),
  ])
  let report = @okf.validate(k, [], clock, config=lowered, profiles=[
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
test "lines keep their line ending, and a last line can have none" {
  let lines = @okf.split_lines("a\r\nb\rc\nd")
  assert_eq(lines.map(l => l.ending), [Some(CrLf), Some(Cr), Some(Lf), None])
  assert_eq(lines.map(l => l.ending_text()), ["\r\n", "\r", "\n", ""])
}

///|
test "generated index sections keep concept type spellings apart" {
  let b = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("a.md", "---\ntype: Decision\ntitle: A\n---\n"),
      ("b.md", "---\ntype: decision\ntitle: B\n---\n"),
    ]),
  )
  let text = @okf.generate_index(b)
  assert_true(text.contains("# Decision\n\n* [A](a.md)"))
  assert_true(text.contains("# decision\n\n* [B](b.md)"))
}

///|
test "directory names with spaces or colons give labels that parse back" {
  let k = @okf.discover(
    set_of([
      ("my notes/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("my notes/a.md", "---\ntype: Note\n---\n"),
      ("a:b/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    ]),
  )
  let labels = k.bundles().iter().map(b => b.label().to_string()).collect()
  labels.sort_by(@okf.lexical_compare)
  assert_eq(labels, ["a-b", "my notes"])
  for b in k.bundles() {
    assert_eq(@okf.BundleLabel(b.label().to_string()), b.label())
  }
  let doc_ref = @okf.DocRef("my notes:/a.md")
  assert_eq(doc_ref.bundle().map(l => l.to_string()), Some("my notes"))
}

///|
test "filters on bundles and statuses ignore letter case" {
  let k = @okf.discover(
    set_of([
      ("ir/index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("ir/a.md", "---\ntype: Note\nstatus: archived\n---\n"),
    ]),
  )
  assert_eq(k.filter([InBundle(@okf.BundleLabel("IR"))]).length(), 1)
  guard @okf.Status::parse("ARCHIVED") is Some(archived) else {
    fail("no status")
  }
  assert_eq(k.filter([StatusIs(archived)]).length(), 1)
}

///|
test "a blank ID field gives no record ID, and a supersedes value that is not an ID is reported" {
  let by_field = @okf.Register(
    @okf.RegisterName("item"),
    @okf.ConceptType("Item"),
    id_rule=FieldValue(@okf.FieldKey("id")),
  )
  let b = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("a.md", "---\ntype: Item\nid: \"   \"\n---\n"),
    ]),
  )
  assert_eq(by_field.records(b).map(r => r.id), [None])
  let decisions = @okf.Register(
    @okf.RegisterName("decision"),
    @okf.ConceptType("Decision"),
    supersedes_key=@okf.FieldKey("supersedes"),
  )
  let b = @okf.load_bundle(
    set_of([
      ("index.md", "---\nokf_version: \"0.2\"\n---\n"),
      ("decisions/0001-a.md", "---\ntype: Decision\nsupersedes: typo\n---\n"),
    ]),
  )
  let issues = decisions.supersession_issues(decisions.records(b))
  assert_eq(issues.length(), 1)
  assert_true(
    issues[0] is UnknownPredecessor(_, id) && id.to_string() == "typo",
  )
}
