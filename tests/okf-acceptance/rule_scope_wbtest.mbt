///|
test "a scoped custom check retains context but cannot charge excluded subjects" {
  let kb = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("kb/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("kb/a.md", "---\ntype: Decision\n---\n"),
      ("kb/generated/b.md", "---\ntype: Decision\n---\n"),
    ]),
  )
  let name = @knowledge.RuleName("check-each")
  let rule = @knowledge.Rule::Rule(name, Warning, ctx => {
    // An aggregate rule sees the full set, even the document it references.
    let all = ctx.knowledge.documents()
    if all.length() != 3 {
      return []
    }
    all.map(pair => @knowledge.Issue::at(pair.0, pair.1, "check"))
  })
  let (settings, problems) = @packs.KbSettings::of_json({
    "scope": { "check-each": { "targets": ["kind:concept"] } },
    "exclude": ["tree:kb/generated"],
  })
  @expect.expect(problems).to_equal([])
  let plan = @packs.RulePlan::merge(
    [@knowledge.RuleSet("checks", [rule])],
    @packs.PolicyLayer(scopes=settings.scopes, weights=[
      (name, @knowledge.Points("2")),
    ]),
    [],
  )
  let result = plan.validate_with_selections(
    kb,
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  let findings = result
    .report()
    .findings()
    .iter()
    .filter(f => f.rule == name)
    .collect()
  @expect.expect_all(s => {
    s.expect(findings.length()).to_equal(1)
    if findings.length() == 1 {
      s.expect(findings[0].subject.path_text()).to_equal(Some("/a.md"))
    }
    for pair in kb.documents() {
      if pair.1.path().to_string() == "/a.md" {
        continue
      }
      let selections = result.selections_for(@okf.DocKey::of(pair.0, pair.1))
      s
      .expect(
        selections
        .iter()
        .any(sel => sel.rule == name && sel.selection is NotSelected),
      )
      .to_equal(true)
    }
  })
}

///|
test "scope prunes unrelated subtrees without losing a nested glob target" {
  let (settings, _) = @packs.KbSettings::of_json({
    "scope": {
      "stray-markdown": {
        "targets": ["tree:docs/kb", "path:notes/**/draft*.md"],
        "exclude": ["tree:docs/kb/generated"],
      },
    },
  })
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(scopes=settings.scopes),
    [],
  )
  @expect.expect_all(s => {
    for dir in ["docs", "docs/kb", "docs/kb/more", "notes", "notes/team"] {
      s.expect(plan.may_contain_strays(dir)).to_equal(true)
    }
    for dir in ["docs/kb/generated", "docs/kb2", "apps", "notebooks"] {
      s.expect(plan.may_contain_strays(dir)).to_equal(false)
    }
  })
}

///|
test "bundle layer cannot override stray-markdown scope, shared refusal emits once, and unknown/merge scopes report problems" {
  let stray_name = @knowledge.RuleName("stray-markdown")
  let merge_name = @knowledge.RuleName("rule-override-refused")
  let unknown_name = @knowledge.RuleName("does-not-exist")
  let (root_settings, root_problems) = @packs.KbSettings::of_json({
    "scope": {
      "stray-markdown": { "targets": ["tree:kb"] },
      "rule-override-refused": { "exclude": ["tree:kb"] },
      "does-not-exist": { "targets": ["tree:kb"] },
    },
  })
  @expect.expect(root_problems).to_equal([])
  let bundle_scopes : Array[@packs.ScopeSetting] = [
    { field: Targets(stray_name), selectors: [], origin: Some("kb/index.md"), },
    {
      field: Shared,
      selectors: [@packs.TargetSelector("tree:kb")],
      origin: Some("kb/index.md"),
    },
  ]
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(scopes=root_settings.scopes),
    [@packs.Layer::bundle(@okf.BundleLabel("kb"), scopes=bundle_scopes)],
  )
  let refusal_issues = plan
    .issues()
    .iter()
    .filter(i => i.0 == merge_name)
    .collect()
  let stray_rule = plan.rule(stray_name).unwrap()
  @expect.expect_all(s => {
    // Bundle cannot suppress stray-markdown even though advisory rules default to overridable.
    s.expect(plan.includes_stray("kb/notes.md")).to_equal(true)
    s.expect(plan.includes_stray("README.md")).to_equal(false)
    s
    .expect(
      stray_rule.scope_history
      .iter()
      .any(d => d.layer is BundleLayer(_) && d.outcome is Refused),
    )
    .to_equal(true)
    // Exactly 3 refusals: root merge-rule scope, bundle stray-markdown scope, and ONE bundle Shared exclusion (not N per rule).
    s.expect(refusal_issues.length()).to_equal(3)
    // Unknown rule scope is reported as UnknownRule problem.
    s
    .expect(
      plan
      .problems()
      .iter()
      .any(p => {
        match p {
          UnknownRule(rule~, ..) => rule == unknown_name
          _ => false
        }
      }),
    )
    .to_equal(true)
  })
}

///|
test "non-root selection_root resolves stray paths in rule_sets and selections_for_stray" {
  let (settings, problems) = @packs.KbSettings::of_json({
    "scope": {
      "stray-markdown": {
        "targets": ["tree:kb"],
        "exclude": ["tree:kb/generated"],
      },
    },
  })
  @expect.expect(problems).to_equal([])
  let root = @okf.StoreDir("/workspace/project")
  let plan = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(scopes=settings.scopes),
    [],
    selection_root=root,
  )
  let governed = @okf.StorePath("/workspace/project/kb/notes.md")
  let excluded = @okf.StorePath("/workspace/project/kb/generated/notes.md")
  let outside = @okf.StorePath("/workspace/project/README.md")
  let kb = @okf.Knowledge([], strays=[governed, excluded, outside])
  let report = @knowledge.validate(
    kb,
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    config=plan.config(),
  )
  let stray_findings = report
    .findings()
    .iter()
    .filter(f => f.rule.to_string() == "stray-markdown")
    .collect()
  @expect.expect_all(s => {
    s.expect(stray_findings.length()).to_equal(1)
    if stray_findings.length() == 1 {
      s
      .expect(stray_findings[0].subject.path_text())
      .to_equal(Some("workspace/project/kb/notes.md"))
    }
  })
}
