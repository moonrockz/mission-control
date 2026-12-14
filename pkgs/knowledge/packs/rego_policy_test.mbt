///|
test "standalone RegoPolicy exports rules and vocabulary from METADATA" {
  let src =
    #|# METADATA
    #|# scope: package
    #|# custom:
    #|#   okf:
    #|#     vocabulary:
    #|#       - key: owner
    #|#         description: Team that owns the decision
    #|package okf.decisions
    #|
    #|# METADATA
    #|# title: Accepted decision needs owner
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|#     severity: error
    #|#     overridable: true
    #|deny contains finding if {
    #|  some doc in input.documents
    #|  doc.type == "Decision"
    #|  doc.status == "accepted"
    #|  not doc.fields.owner
    #|  finding := {
    #|    "bundle": doc.bundle,
    #|    "path": doc.path,
    #|    "message": "accepted decision has no owner",
    #|    "hint": "Add `owner` to frontmatter.",
    #|  }
    #|}
    #|
  let policy = @packs.RegoPolicy(@packs.PackOrigin("rules/decisions.rego"), src)
  assert_eq(policy.package_name(), "okf.decisions")
  assert_eq(policy.vocabulary().length(), 1)
  assert_eq(policy.vocabulary()[0].key.to_string(), "owner")
  assert_eq(policy.rules().length(), 1)
  assert_eq(policy.rules()[0].name().to_string(), "decision-needs-owner")
  assert_eq(policy.rules()[0].severity(), @knowledge.Error)
  assert_true(policy.rules()[0].overridable())
  assert_eq(
    policy.rules()[0].description(),
    Some("Accepted decision needs owner"),
  )

  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "decisions/0001.md", "---\ntype: Decision\nstatus: accepted\n---\n# Missing owner\n",
      ),
      (
        "decisions/0002.md", "---\ntype: Decision\nstatus: accepted\nowner: platform\n---\n# Has owner\n",
      ),
    ]),
  )
  let report = @knowledge.validate(
    kb,
    [@knowledge.okf_v03_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[policy.profile()],
  )
  let hits = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "decision-needs-owner")
    .collect()
  assert_eq(hits.length(), 1)
  assert_eq(hits[0].subject.path_text(), Some("/decisions/0001.md"))
  assert_eq(hits[0].message, "accepted decision has no owner")
  // Vocabulary key `owner` must not trigger `frontmatter-unknown-key`.
  assert_false(
    report
    .findings()
    .iter()
    .any(f => f.rule.to_string() == "frontmatter-unknown-key"),
  )
}

///|
test "RegoPolicy rejects zero exported rules, duplicates, bad names and bad severity" {
  let no_rules = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/empty.rego"),
    "package empty\ndeny if { false }\n",
  )
  assert_true(no_rules is Invalid(_, PackError(problem=InvalidRego(_, _), ..)))

  let dup = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/dup.rego"),
    (
      #|package dup
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: same-name
      #|a if { false }
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: same-name
      #|b if { false }
      #|
    ),
  )
  assert_true(
    dup is Invalid(_, PackError(problem=DuplicateRule("same-name"), ..)),
  )

  let bad_sev = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/sev.rego"),
    (
      #|package sev
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: good-name
      #|#     severity: critical
      #|a if { false }
      #|
    ),
  )
  assert_true(
    bad_sev is Invalid(_, PackError(problem=InvalidSeverity("critical"), ..)),
  )
}

///|
test "RulePlan::merge enforces stricter-only layers, replaces and invalid isolation for RegoSource" {
  let base_pack = @packs.PackLoad::read(
    @packs.PackOrigin("rules/base.yaml"),
    (
      #|pack: base
      #|rules:
      #|  - name: decision-needs-owner
      #|    severity: error
      #|    select: { type: Decision }
      #|    require: { fields: [owner] }
      #|
    ),
  )
  let root_rego = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/strict.rego"),
    (
      #|package okf.strict
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: strict-rego-rule
      #|#     severity: error
      #|deny if { false }
      #|
    ),
  )
  let replace_rego = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/replace.rego"),
    (
      #|package okf.replace
      #|# METADATA
      #|# custom:
      #|#   okf:
      #|#     rule: rego-owner-check
      #|#     severity: error
      #|#     replaces: decision-needs-owner
      #|deny contains finding if {
      #|  some doc in input.documents
      #|  doc.type == "Decision"
      #|  not doc.fields.owner
      #|  finding := {"bundle": doc.bundle, "path": doc.path, "message": "rego owner required"}
      #|}
      #|
    ),
  )
  let invalid_rego = @packs.RegoPolicyLoad::read(
    @packs.PackOrigin("rules/broken.rego"),
    "package broken\ndeny if {\n",
  )

  let policy_layer = @packs.PolicyLayer(
    sources=[@packs.PackSource(base_pack), @packs.RegoSource(root_rego)],
    overridable=[@knowledge.RuleName("decision-needs-owner")],
  )
  let bundle_label = @okf.BundleLabel("docs")
  let bundle_layer = @packs.Layer::bundle(
    bundle_label,
    sources=[@packs.RegoSource(replace_rego), @packs.RegoSource(invalid_rego)],
    disabled=[@knowledge.RuleName("strict-rego-rule")],
  )
  let plan = @packs.RulePlan::merge([], policy_layer, [bundle_layer])

  // Non-overridable strict-rego-rule stays active and records rule-override-refused.
  guard plan.rule(@knowledge.RuleName("strict-rego-rule"))
    is Some(strict_planned) else {
    fail("missing strict-rego-rule")
  }
  assert_true(strict_planned.active())
  assert_true(
    plan.issues().iter().any(pair => pair.0 == @packs.rule_override_refused()),
  )

  // decision-needs-owner is replaced by rego-owner-check.
  guard plan.rule(@knowledge.RuleName("decision-needs-owner"))
    is Some(old_planned) else {
    fail("missing old rule")
  }
  assert_false(old_planned.active())
  assert_eq(
    old_planned.replaced_by,
    Some(@knowledge.RuleName("rego-owner-check")),
  )
  guard plan.rule(@knowledge.RuleName("rego-owner-check")) is Some(new_planned) else {
    fail("missing replacement rule")
  }
  assert_true(new_planned.active())

  // Invalid rego policy emits rule-pack-invalid while replacement rule still runs.
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("docs/decisions/0001.md", "---\ntype: Decision\n---\n"),
    ]),
  )
  let report = @knowledge.validate(
    kb,
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=plan.profiles(),
    config=plan.config(),
  )
  assert_true(
    report
    .findings()
    .iter()
    .any(f => {
      f.rule == @packs.rule_pack_invalid() &&
      f.subject == @knowledge.PackSubject("rules/broken.rego")
    }),
  )
  assert_true(
    report
    .findings()
    .iter()
    .any(f => {
      f.rule.to_string() == "rego-owner-check" &&
      f.message == "rego owner required"
    }),
  )
  assert_false(
    report
    .findings()
    .iter()
    .any(f => f.rule.to_string() == "decision-needs-owner"),
  )
}
