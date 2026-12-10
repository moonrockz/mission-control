///|
fn related_bundle(files : Array[(String, String)]) -> @okf.Knowledge raise {
  @okf.discover(
    @okf.DocumentSet::of_texts(
      [("index.md", "---\nokf_version: \"0.3\"\n---\n")] + files,
    ),
  )
}

///|
fn names(keys : Array[@okf.DocKey]) -> Array[String] {
  keys.map(k => k.path.to_string())
}

///|
fn note(links : Array[String]) -> String {
  "---\ntype: Note\n---\n" +
  links.map(l => "See [\{l}](\{l}).\n").iter().collect().join("")
}

///|
test "related documents in each direction at depth 1" {
  // b -> a -> c
  let k = related_bundle([
    ("a.md", note(["/c.md"])),
    ("b.md", note(["/a.md"])),
    ("c.md", note([])),
  ])
  let b0 = k.bundles()[0]
  let label = b0.label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  let one = @okf.RelatedDepth::one()
  assert_eq(names(g.related([a], one, Both)), ["/a.md", "/b.md", "/c.md"])
  assert_eq(names(g.related([a], one, Outgoing)), ["/a.md", "/c.md"])
  assert_eq(names(g.related([a], one, Incoming)), ["/a.md", "/b.md"])
}

///|
test "depth counts link steps, and a cycle adds each document once" {
  // a -> b -> c -> d, and d -> a
  let k = related_bundle([
    ("a.md", note(["/b.md"])),
    ("b.md", note(["/c.md"])),
    ("c.md", note(["/d.md"])),
    ("d.md", note(["/a.md"])),
  ])
  let label = k.bundles()[0].label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  assert_eq(names(g.related([a], @okf.RelatedDepth(2), Outgoing)), [
    "/a.md", "/b.md", "/c.md",
  ])
  assert_eq(names(g.related([a], @okf.RelatedDepth(9), Both)), [
    "/a.md", "/b.md", "/c.md", "/d.md",
  ])
}

///|
test "a depth must be 1 or more" {
  let refused = try @okf.RelatedDepth(0) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(refused, Some(InvalidDepth(0)))
  assert_eq(@okf.RelatedDepth(1).steps(), 1)
}

///|
test "index and log documents are added but not followed" {
  let k = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "index.md", "---\nokf_version: \"0.3\"\n---\n* [A](/a.md)\n* [X](/x.md)\n* [Y](/y.md)\n",
      ),
      (
        "log.md", "# Log\n\n## 2026-12-01\n\n- Added [A](/a.md) and [Z](/z.md).\n",
      ),
      ("a.md", note([])),
      ("x.md", note([])),
      ("y.md", note([])),
      ("z.md", note([])),
    ]),
  )
  let label = k.bundles()[0].label()
  let g = @okf.Graph::build(k)
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  assert_eq(names(g.related([a], @okf.RelatedDepth(3), Both)), [
    "/a.md", "/index.md", "/log.md",
  ])
  // A start document is followed even when it is an index.
  let index : @okf.DocKey = {
    bundle: label,
    path: @okf.BundlePath("/index.md"),
  }
  assert_eq(names(g.related([index], @okf.RelatedDepth::one(), Outgoing)), [
    "/a.md", "/index.md", "/x.md", "/y.md",
  ])
}

///|
test "related documents across bundles" {
  let k = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("design/d.md", note(["../specs/s.md", "https://example.com"])),
      ("specs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("specs/s.md", note([])),
    ]),
  )
  let g = @okf.Graph::build(k)
  let d : @okf.DocKey = {
    bundle: @okf.BundleLabel("design"),
    path: @okf.BundlePath("/d.md"),
  }
  assert_eq(
    g.related([d], @okf.RelatedDepth::one(), Outgoing).map(k => k.to_string()),
    ["design:/d.md", "specs:/s.md"],
  )
}

///|
test "broken links by target path find the documents that link to a deleted file" {
  let k = related_bundle([
    ("b.md", note(["/decisions/0009.md"])),
    ("c.md", note(["/decisions/0009.md", "/b.md"])),
  ])
  let g = @okf.Graph::build(k)
  let gone = @okf.StorePath("decisions/0009.md")
  assert_eq(names(g.broken_links_to(gone)), ["/b.md", "/c.md"])
  assert_eq(names(g.broken_links_to(@okf.StorePath("nothing.md"))), [])
  // The walk starts from the documents that link to the missing path.
  assert_eq(
    names(g.related([], @okf.RelatedDepth::one(), Incoming, missing=[gone])),
    ["/b.md", "/c.md"],
  )
  assert_eq(
    names(g.related([], @okf.RelatedDepth::one(), Outgoing, missing=[gone])),
    [],
  )
}

///|
test "a restricted report keeps the target documents and the non-document findings" {
  let k = related_bundle([
    ("a.md", "---\ntype: Note\n---\nSee [gone](/gone.md).\n"),
    ("b.md", "---\ntype: Note\ntitle: B\n---\n"),
  ])
  let label = k.bundles()[0].label()
  let unknown = @okf.RuleName("no-such-rule")
  let report = @okf.validate(
    k,
    [@okf.advisory()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=@okf.ValidationConfig(disabled=[unknown]),
  )
  let a : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/a.md"), }
  let b : @okf.DocKey = { bundle: label, path: @okf.BundlePath("/b.md"), }
  let has = (r : @okf.Report, rule : String, path : String?) => {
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
  let issue = @okf.Issue::pack("rules/decisions.yaml", "bad", line=3)
  assert_eq(issue.subject.path_text(), Some("rules/decisions.yaml"))
  let k = related_bundle([("a.md", "---\ntype: Note\n---\n")])
  let label = k.bundles()[0].label()
  let a_path = @okf.BundlePath("/a.md")
  let rule = @okf.Rule::Rule(@okf.RuleName("pack-check"), Error, _ => {
    [
      @okf.Issue::in_bundle({ bundle: label, path: a_path, }, "document"),
      @okf.Issue::pack("rules/decisions.yaml", "pack", line=3),
    ]
  })
  let report = @okf.validate(
    k,
    [@okf.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=@okf.ValidationConfig(
      overrides=[(@okf.RuleName("validation-config-unknown-rule"), Error)],
      disabled=[@okf.RuleName("no-such-rule")],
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
  let one = @okf.validate(k, [@okf.advisory()], clock)
  let two = @okf.validate(
    k,
    [@okf.okf_v03_conformance(), @okf.advisory()],
    clock,
  )
  let merged = @okf.Report::merge([one, two])
  assert_eq(merged.findings().length(), two.findings().length())
  assert_eq(merged.findings().iter().collect(), two.findings().iter().collect())
}

///|
/// The findings of `rule` for one note, from a rule that reports `issues` of
/// that note.
fn findings_of_issues(
  issues : (@okf.DocKey) -> Array[@okf.Issue],
) -> ReadOnlyArray[@okf.Finding] raise {
  let k = related_bundle([("a.md", "---\ntype: Note\n---\n")])
  let key : @okf.DocKey = {
    bundle: k.bundles()[0].label(),
    path: @okf.BundlePath("/a.md"),
  }
  let rule = @okf.Rule::Rule(@okf.RuleName("note-check"), Warning, _ => {
    issues(key)
  })
  let report = @okf.validate(
    k,
    [@okf.RuleSet("test", [rule])],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  ReadOnlyArray::from_array(report.of_rule(@okf.RuleName("note-check")))
}

///|
test "Findings: finding with points" {
  let two = @okf.Points("2")
  let found = findings_of_issues(key => {
    [
      @okf.Issue::in_bundle(key, "PAY-1042 is still open", points=two),
      @okf.Issue::in_bundle(key, "the fix names no ticket"),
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
        @okf.Issue::in_bundle(key, "the fix names no ticket", hint~)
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
  let two = @okf.Points("2")
  let three = @okf.Points("3")
  let in_order = (points : Array[@okf.Points?]) => {
    findings_of_issues(key => {
      points.map(points => {
        @okf.Issue::in_bundle(key, "the fix names no ticket", points?)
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
      @okf.Issue::in_bundle(key, "the fix names no ticket", hint="a"),
      @okf.Issue::in_bundle(key, "the fix names no ticket"),
    ]
  })
  @expect.expect(found.iter().map(f => f.hint).collect()).to_equal([
    None,
    Some("a"),
  ])
}
