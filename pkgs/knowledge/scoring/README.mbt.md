# OKF Scoring (`moonrockz/mission-control-knowledge/scoring`)

Pure, target-independent scoring core for Mission Control. Computes exact
decimal scores, grades, scorecards, rule problems, built-in containment
membership (`member-of`), and rubrics across `wasm`, `wasm-gc`, `js`, and
`native` with no I/O.

## Formula

- **Part:** 100 minus the points of its findings, not below 0.
- **Document (Resource):** mean of its scored parts (rounded once to 2 decimal
  places, ties away from zero) minus the points of its own findings, not below
  0. When no part is scored and a scoring rule selects the resource, 100 minus
  the points of its own findings, not below 0.
- **Container:** mean of its scored members (rounded once to 2 decimal places,
  ties away from zero) minus the points of its own findings, not below 0.
- **Unscored:** a target that no scoring rule selects and that has no scored
  part or scored member has `Outcome::Unscored` (never 100).

## Rubric digest

`Rubric::digest()` produces a 64-bit FNV-1a label (`fnv1a64:<16 hex digits>`)
over the base score, grade bands, formula lines, and each active scoring rule's
name and weight in sorted rule-name order.

> **Important:** The rubric digest is a label for people, **not** a cache key
> and **not** a security value. Two rules with different selectors or checks
> share the same digest when their names and weights match.

## Quick example

```mbt check
///|
test "score a single resource with one weighted rule" {
  let pack = @packs.PackSource(
    @packs.PackLoad::read(
      @packs.PackOrigin("rules/team.yaml"),
      (
        #|pack: team
        #|rules:
        #|  - name: doc-needs-summary
        #|    severity: warn
        #|    weight: 15
        #|    section: Summary
        #|
      ),
    ),
  )
  let plan = @packs.RulePlan::merge([], @packs.PolicyLayer(sources=[pack]), [])
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("docs/proposal.md", "---\ntype: Concept\n---\n# Proposal\n"),
    ]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  let validated = plan.validate_with_selections(kb, clock)
  let bundle = kb.bundles()[0]
  let doc = bundle.document(@okf.BundlePath("/proposal.md")).unwrap()
  let view = plan.view_of(bundle, doc).view()
  let text = @text.document_text(doc.text())
  let key = @okf.DocKey::of(bundle, doc)
  let card = @scoring.score_resource(
    plan,
    view,
    text,
    validated.report().findings()[:],
    validated.selections_for(key)[:],
  )
  assert_eq(
    card.outcome,
    Scored(@scoring.Score::from_points(@knowledge.Points("85")), B),
  )
}
```
