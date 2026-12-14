///|
test "a pack that does not parse reports rule-pack-invalid and runs no rule" {
  let bad = @packs.PackLoad::read(
    @packs.PackOrigin("rules/bad.yaml"),
    "pack: bad\nrules:\n  - name: Bad_Name\n    section: A\n",
  )
  guard bad is Invalid(_, PackError(line=3, ..)) else { fail("not invalid") }
  let good = @packs.PackLoad::read(
    @packs.PackOrigin("rules/good.yaml"),
    one_rule("    select: { type: Decision }\n    section: Context\n"),
  )
  guard good is Loaded(_) else { fail("not loaded") }
  let report = @knowledge.validate(
    knowledge([("a.md", decision(""))]),
    [],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[bad.profile(), good.profile()],
  )
  let rows = report
    .findings()
    .map(f => (f.severity, f.rule.to_string(), f.subject, f.line))
  assert_eq(rows, [
    (Error, "rule-pack-invalid", PackSubject("rules/bad.yaml"), Some(3)),
    (
      Warning,
      "r",
      InBundle(@okf.BundleLabel("."), @okf.BundlePath("/a.md")),
      None,
    ),
  ])
  inspect(@packs.rule_pack_invalid(), content="rule-pack-invalid")
}

///|
test "test cases: missing and unexpected findings" {
  let pack = @packs.RulePack(
    origin(),
    (
      #|pack: p
      #|rules:
      #|  - name: needs-owner
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|tests:
      #|  - fixture: fixtures/a
      #|    expect:
      #|      - { rule: needs-owner, path: /a.md }
      #|      - { rule: needs-owner, path: /c.md, line: 9 }
      #|
    ),
  )
  let report = @knowledge.validate(
    knowledge([
      ("a.md", decision("")),
      ("b.md", decision("")),
      ("ok.md", decision("owner: me\n")),
    ]),
    [@knowledge.advisory()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let outcome = pack.tests()[0].compare(
    pack,
    report.findings().iter().collect(),
  )
  assert_false(outcome.passed())
  assert_eq(outcome.missing.map(e => e.path.to_string()), ["/c.md"])
  // Advisory findings do not count: only the rules of the pack.
  assert_eq(outcome.unexpected.map(e => e.path.to_string()), ["/b.md"])
  let exact = @packs.TestOutcome::{ missing: [], unexpected: [], }
  assert_true(exact.passed())
}
