///|
test "embedded YAML rego check: string shorthand, mapping form, object and boolean findings" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/rego-pack.yaml"),
    (
      #|pack: rego-checks
      #|vocabulary:
      #|  - { key: version, description: SemVer tag }
      #|rules:
      #|  - name: decision-semver
      #|    severity: error
      #|    select: { type: Decision }
      #|    rego: |
      #|      package check
      #|      deny contains {"message": msg, "line": 2, "hint": "Use X.Y.Z."} if {
      #|        v := input.document.fields.version
      #|        not semver.is_valid(v)
      #|        msg := $"invalid semver {v}"
      #|      }
      #|  - name: decision-needs-context
      #|    description: Decision must include a Context heading.
      #|    severity: warn
      #|    select: { type: Decision }
      #|    rego:
      #|      module: |
      #|        package ctx_check
      #|        missing if {
      #|          not "Context" in input.document.headings
      #|        }
      #|      rule: missing
      #|      budget: 50000
      #|
    ),
  )
  assert_eq(pack.rules().length(), 2)
  guard pack.rules()[1].check() is @packs.Rego(rc) else {
    fail("expected RegoCheck")
  }
  assert_eq(rc.rule_name(), "missing")
  assert_eq(rc.budget().limit(), 50_000)

  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("decisions/0001.md", "---\ntype: Decision\nversion: bad\n---\n# Bad\n"),
      (
        "decisions/0002.md", "---\ntype: Decision\nversion: 1.2.3\n---\n# Good\n\n## Context\n",
      ),
    ]),
  )
  let report = @knowledge.validate(
    kb,
    [],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let semver_hits = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "decision-semver")
    .collect()
  assert_eq(semver_hits.length(), 1)
  assert_eq(semver_hits[0].subject.path_text(), Some("/decisions/0001.md"))
  assert_eq(semver_hits[0].message, "invalid semver bad")
  assert_eq(semver_hits[0].line, Some(2))
  assert_eq(semver_hits[0].hint, Some("Use X.Y.Z."))

  let ctx_hits = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "decision-needs-context")
    .collect()
  assert_eq(ctx_hits.length(), 1)
  assert_eq(ctx_hits[0].subject.path_text(), Some("/decisions/0001.md"))
  assert_eq(ctx_hits[0].message, "Decision must include a Context heading.")
}

///|
test "embedded YAML rego check rejects syntax errors, missing rules, bad budget and SeveralChecks" {
  // Syntax error
  let bad_syntax = @packs.PackLoad::read(
    @packs.PackOrigin("rules/bad.yaml"),
    (
      #|pack: bad
      #|rules:
      #|  - name: broken-rego
      #|    rego: "package p\ndeny if {\n"
      #|
    ),
  )
  assert_true(
    bad_syntax
    is Invalid(_, PackError(problem=InvalidRego("broken-rego", _), ..)),
  )

  // Missing target rule
  let missing_rule = @packs.PackLoad::read(
    @packs.PackOrigin("rules/missing.yaml"),
    (
      #|pack: bad
      #|rules:
      #|  - name: missing-target
      #|    rego:
      #|      module: |
      #|        package p
      #|        helper := 1
      #|      rule: deny
      #|
    ),
  )
  assert_true(
    missing_rule
    is Invalid(_, PackError(problem=InvalidRego("missing-target", _), ..)),
  )

  // Zero budget rejected
  let bad_budget = @packs.PackLoad::read(
    @packs.PackOrigin("rules/budget.yaml"),
    (
      #|pack: bad
      #|rules:
      #|  - name: zero-budget
      #|    rego:
      #|      module: |
      #|        package p
      #|        deny := false
      #|      budget: 0
      #|
    ),
  )
  assert_true(
    bad_budget
    is Invalid(_, PackError(problem=InvalidRego("zero-budget", _), ..)),
  )

  // SeveralChecks rejection (rego + require)
  let several = @packs.PackLoad::read(
    @packs.PackOrigin("rules/two.yaml"),
    (
      #|pack: bad
      #|rules:
      #|  - name: two-checks
      #|    require: { fields: [owner] }
      #|    rego: |
      #|      package p
      #|      deny := false
      #|
    ),
  )
  assert_true(
    several is Invalid(_, PackError(problem=SeveralChecks("two-checks", _), ..)),
  )
}
