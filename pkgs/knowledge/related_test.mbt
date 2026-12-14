///|
fn related_bundle(files : Array[(String, String)]) -> @okf.Knowledge raise {
  @okf.discover(
    @okf.DocumentSet::of_texts(
      [("index.md", "---\nokf_version: \"0.3\"\n---\n")] + files,
    ),
  )
}

///|
test "a restricted report keeps the target documents and the non-document findings" {
  let k = related_bundle([
    ("a.md", "---\ntype: Note\n---\nSee [gone](/gone.md).\n"),
    ("b.md", "---\ntype: Note\ntitle: B\n---\n"),
  ])
  let label = k.bundles()[0].label()
  let unknown = @knowledge.RuleName("no-such-rule")
  let report = @knowledge.validate(
    k,
    [@knowledge.advisory()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=@knowledge.ValidationConfig(disabled=[unknown]),
  )
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  let b : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/b.md"), }
  let has = (r : @knowledge.Report, rule : String, path : String?) => {
    r
    .findings()
    .iter()
    .any(f => f.rule.to_string() == rule && f.subject.path_text() == path)
  }
  assert_true(has(report, "link-broken", Some("/a.md")))
  assert_true(has(report, "validation-config-unknown-rule", None))
  let only_b = report.restrict([b])
  assert_false(has(only_b, "link-broken", Some("/a.md")))
  assert_true(has(only_b, "validation-config-unknown-rule", None))
  assert_true(
    only_b
    .findings()
    .iter()
    .all(f => {
      f.subject.bundle() is None || f.subject.path_text() == Some("/b.md")
    }),
  )
  // Counts and the fail result use the kept findings only.
  assert_eq(only_b.count(Error), 0)
  assert_true(report.restrict([a]).count(Warning) >= 1)
}

///|
test "pack findings sort after the config and before documents" {
  let issue = @knowledge.Issue::pack("rules/decisions.yaml", "bad", line=3)
  assert_eq(issue.subject.path_text(), Some("rules/decisions.yaml"))
  let k = related_bundle([("a.md", "---\ntype: Note\n---\n")])
  let label = k.bundles()[0].label()
  let a_path = @okf.BundlePath("/a.md")
  let rule = @knowledge.Rule::Rule(@knowledge.RuleName("pack-check"), Error, _ => {
    [
      @knowledge.Issue::in_bundle({ bundle: label, path: a_path, }, "document"),
      @knowledge.Issue::pack("rules/decisions.yaml", "pack", line=3),
    ]
  })
  let report = @knowledge.validate(
    k,
    [@knowledge.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=@knowledge.ValidationConfig(
      overrides=[(@knowledge.RuleName("validation-config-unknown-rule"), Error)],
      disabled=[@knowledge.RuleName("no-such-rule")],
    ),
  )
  let errors = report
    .findings()
    .iter()
    .filter(f => f.severity is Error)
    .map(f => f.subject)
    .collect()
  assert_eq(errors, [
    ConfigSubject,
    PackSubject("rules/decisions.yaml"),
    InBundle(label, @okf.BundlePath("/a.md")),
  ])
}

///|
test "merged reports keep each finding once, in order" {
  let k = related_bundle([
    ("a.md", "---\ntype: Note\n---\nSee [gone](/gone.md).\n"),
  ])
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let one = @knowledge.validate(k, [@knowledge.advisory()], clock)
  let two = @knowledge.validate(
    k,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    clock,
  )
  let merged = @knowledge.Report::merge([one, two])
  assert_eq(merged.findings().length(), two.findings().length())
  assert_eq(merged.findings().iter().collect(), two.findings().iter().collect())
}

///|
/// The findings of `rule` for one note, from a rule that reports `issues` of
/// that note.
fn findings_of_issues(
  issues : (@okf.DocKey) -> Array[@knowledge.Issue],
) -> ReadOnlyArray[@knowledge.Finding] raise {
  let k = related_bundle([("a.md", "---\ntype: Note\n---\n")])
  let key : @okf.DocKey = {
    bundle: k.bundles()[0].label(),
    path: @okf.BundlePath("/a.md"),
  }
  let rule = @knowledge.Rule::Rule(@knowledge.RuleName("note-check"), Warning, _ => {
    issues(key)
  })
  let report = @knowledge.validate(
    k,
    [@knowledge.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  ReadOnlyArray::from_array(report.of_rule(@knowledge.RuleName("note-check")))
}

///|
test "Findings: finding with points" {
  let two = @knowledge.Points("2")
  let found = findings_of_issues(key => {
    [
      @knowledge.Issue::in_bundle(key, "PAY-1042 is still open", points=two),
      @knowledge.Issue::in_bundle(key, "the fix names no ticket"),
    ]
  })
  @expect.expect(found.iter().map(f => (f.message, f.points)).collect()).to_equal([
      ("PAY-1042 is still open", Some(two)),
      ("the fix names no ticket", None),
    ],
  )
}

///|
test "Finding order: findings that differ only in the hint" {
  let in_order = (hints : Array[String]) => {
    findings_of_issues(key => {
      hints.map(hint => {
        @knowledge.Issue::in_bundle(key, "the fix names no ticket", hint~)
      })
    })
    .iter()
    .map(f => f.hint)
    .collect()
  }
  @expect.expect_all(s => {
    s.expect(in_order(["a", "b"])).to_equal([Some("a"), Some("b")])
    s.expect(in_order(["b", "a"])).to_equal([Some("a"), Some("b")])
  })
}

///|
test "Finding order: findings that differ only in the points" {
  let two = @knowledge.Points("2")
  let three = @knowledge.Points("3")
  let in_order = (points : Array[@knowledge.Points?]) => {
    findings_of_issues(key => {
      points.map(points => {
        @knowledge.Issue::in_bundle(key, "the fix names no ticket", points?)
      })
    })
    .iter()
    .map(f => f.points)
    .collect()
  }
  @expect.expect_all(s => {
    // A finding with no points is before a finding with points.
    s.expect(in_order([None, Some(two)])).to_equal([None, Some(two)])
    s.expect(in_order([Some(two), None])).to_equal([None, Some(two)])
    // Two findings with points have the order of the points.
    s
    .expect(in_order([Some(three), None, Some(two)]))
    .to_equal([None, Some(two), Some(three)])
  })
}

///|
test "Finding order: a finding without a hint is before a finding with a hint" {
  let found = findings_of_issues(key => {
    [
      @knowledge.Issue::in_bundle(key, "the fix names no ticket", hint="a"),
      @knowledge.Issue::in_bundle(key, "the fix names no ticket"),
    ]
  })
  @expect.expect(found.iter().map(f => f.hint).collect()).to_equal([
    None,
    Some("a"),
  ])
}
