# Rule packs

The `moonrockz/okf/packs` package reads OKF validation rules from YAML rule
packs, so that a team can add its own rules without MoonBit code. The package
has no I/O: the caller reads the pack text, and the package parses it and runs
it as an okf profile. It builds on `wasm`, `wasm-gc`, `js` and `native`.

## The format

```yaml
pack: team-decisions            # the pack name (required)
description: Rules for decision records
vocabulary:                      # frontmatter keys that validation then knows
  - key: owner
    description: The team that owns the decision
    values: [platform, data]     # optional allowed values
rules:
  - name: decision-needs-owner   # kebab case, unique in the pack
    description: Each decision names its owner.
    severity: error              # error, warn or info; the default is warn
    weight: 8                    # optional exact decimal points from 0 through 100 (up to 6 decimal places); default 0
    select: { type: Decision }   # type, status, tag, bundle, or any frontmatter key
    require: { fields: [owner] } # the check (exactly one, see below)
    overridable: false           # in a configuration pack: bundles and flags may lower, replace, or turn it off
    replaces: other-rule         # replaces an active earlier rule (bundles need `overridable: true` unless same layer)
tests:
  - fixture: fixtures/missing-owner   # relative to the pack file
    expect:
      - { rule: decision-needs-owner, path: /decisions/0001.md, line: 1 }
```

A rule without `select` applies to every concept. Each rule has exactly one
check:

| Check | Reports each selected concept that |
| --- | --- |
| `require: { fields: [a, b] }` | has no value, or an empty value, for a listed field (one finding for each field) |
| `field: status` and `one-of: [a, b]` | has a value of the field that is not in the list, without letter case |
| `links: { to: SELECTOR, min: 1, max: 2 }` | links to fewer than `min` or more than `max` documents that match `to` (`min` defaults to 1, `max` to no limit) |
| `unique: title` | shares a value of the field with another selected concept, without letter case |
| `section: Consequences` | has no heading with that text |
| `parts: { of: FACTS, min: 1, max: 9 }` | has fewer than `min` or more than `max` matching parts inside the target (`min` defaults to 1, `max` to no limit); works on document targets and `select: { part: FACTS }` targets |
| `rego: \| ...` or `rego: { module: ..., rule: deny, budget: 50000 }` | triggers a Rego v1 rule against `input.document` and the projected knowledge graph |

## Use a pack

```mbt check
///|
test "validate with a rule pack" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/decisions.yaml"),
    (
      #|pack: team-decisions
      #|rules:
      #|  - name: decision-needs-owner
      #|    severity: error
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("decisions/0001.md", "---\ntype: Decision\n---\n"),
    ]),
  )
  let report = @okf.validate(
    knowledge,
    [@okf.okf_v03_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let finding = report.findings()[0]
  assert_eq(finding.rule.to_string(), "decision-needs-owner")
  assert_eq(finding.subject.path_text(), Some("/decisions/0001.md"))
  assert_true(report.fails())
}
```

`RulePack::RulePack` raises `PackError(line~, problem~)` for the first rule of
the format that the text breaks; `problem.message()` says what is wrong.
`PackLoad::read` never raises: a pack that does not parse becomes a profile
whose only rule, `rule-pack-invalid`, reports the problem with the pack path
(`PackSubject`) and the line, so the other packs still run.

```mbt check
///|
test "an invalid pack becomes a rule-pack-invalid finding" {
  let load = @packs.PackLoad::read(
    @packs.PackOrigin("rules/bad.yaml"),
    "pack: bad\nrules:\n  - name: Bad_Name\n    section: A\n",
  )
  guard load is Invalid(_, PackError(line=3, problem~)) else { fail("parsed") }
  assert_eq(problem.message(), "`Bad_Name` is not a rule name in kebab case")
}
```

`PackTest::compare` compares the findings of a fixture run with what a test
case expects. Only the findings of the pack's own rules count.

## Embedded Rego check in a rule pack

```mbt check
///|
test "validate a decision with an embedded rego check" {
  let pack = @packs.RulePack(
    @packs.PackOrigin("rules/semver.yaml"),
    (
      #|pack: version-checks
      #|vocabulary:
      #|  - { key: version, description: Semantic version of the decision }
      #|rules:
      #|  - name: decision-valid-semver
      #|    severity: error
      #|    select: { type: Decision }
      #|    rego: |
      #|      package check
      #|      deny contains msg if {
      #|        v := input.document.fields.version
      #|        not semver.is_valid(v)
      #|        msg := $"version `{v}` is not valid semver"
      #|      }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("decisions/0001.md", "---\ntype: Decision\nversion: 1.02.3\n---\n"),
      ("decisions/0002.md", "---\ntype: Decision\nversion: 1.2.3\n---\n"),
    ]),
  )
  let report = @okf.validate(
    knowledge,
    [@okf.okf_v03_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let found = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "decision-valid-semver")
    .collect()
  assert_eq(found.length(), 1)
  assert_eq(found[0].subject.path_text(), Some("/decisions/0001.md"))
}
```

## Classifier rules, part selectors, and layer trust

A pack can declare classifier rules under `classify:` to attach facts to outline
parts (such as sections or code blocks) using templates with named captures,
without writing MoonBit code. Rules can then select parts with `select: { part: { ... } }`
and count matching descendant parts with `parts: { of: { ... }, min, max }`.

Each fact carries its `FactOrigin`: frontmatter (`OfResource`), built-in code
and profiles (`BuiltIn`), the configuration (`PolicyRoot`), a bundle layer
(`BundleLayer`), or the command line (`CommandLine`). A rule counts only facts
from origins that its defining layer trusts (`OfResource`, `BuiltIn`, its own
layer, and higher layers) unless the rule has `trust-lower-facts: true` or the
configuration lists it in `kb.trust_lower_facts`.

For example, if the configuration defines `requirement-needs-scenario` without
the permit and bundle `team-x` adds a classifier naming every list a `Scenario`,
the configuration rule still reports requirements without real scenarios and
notes how many extra parts were untrusted from `the bundle team-x`.

```mbt check
///|
test "classify parts and enforce layer trust" {
  let root_pack = @packs.PackLoad::read(
    @packs.PackOrigin("rules/specs.yaml"),
    (
      #|pack: root-specs
      #|classify:
      #|  - name: req
      #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
      #|    assert: { type: Requirement, name: "{name}" }
      #|rules:
      #|  - name: requirement-needs-scenario
      #|    severity: error
      #|    select: { part: { type: Requirement } }
      #|    parts: { of: { type: Scenario }, min: 1 }
      #|
    ),
  )
  let team_x_pack = @packs.PackLoad::read(
    @packs.PackOrigin("team-x/.rules/pack.yaml"),
    (
      #|pack: team-x
      #|classify:
      #|  - name: each-list-is-a-scenario
      #|    match: { kind: list, inside: { type: Requirement } }
      #|    assert: { type: Scenario }
      #|
    ),
  )
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "team-x/spec.md", "---\ntype: Spec\n---\n### Requirement: Score floor\nThe gate SHALL fail.\n\n- bullet\n",
      ),
    ]),
  )
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(root_pack)]),
    [
      @packs.Layer::bundle(@okf.BundleLabel("team-x"), sources=[
        PackSource(team_x_pack),
      ]),
    ],
  )
  let report = @okf.validate(
    knowledge,
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=plan.config(),
    profiles=plan.profiles(),
  )
  let findings = report.of_rule(@okf.RuleName("requirement-needs-scenario"))
  assert_eq(findings.length(), 1)
  assert_true(findings[0].message.contains("the bundle team-x"))
}
```
