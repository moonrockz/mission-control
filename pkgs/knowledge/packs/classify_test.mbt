///|
fn test_clock() -> @okf.FixedClock {
  @okf.FixedClock(@okf.Instant::of_millis(1700000000000L))
}

///|
fn mk_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
fn mk_rule_name(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("valid rule name: \{name}")
  }
}

///|
fn mk_label(name : String) -> @okf.BundleLabel {
  @okf.BundleLabel(name) catch {
    _ => abort("valid bundle label: \{name}")
  }
}

///|
fn mk_fkey(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("valid fact key: \{name}")
  }
}

///|
fn discover_bundles(
  bundles : Array[(String, Array[(String, String)])],
  options~ : @okf.Options = @okf.Options::default(),
  profiles~ : Array[&@knowledge.Profile] = [],
) -> @okf.Knowledge raise {
  let files : Array[(String, String)] = []
  for b in bundles {
    let (prefix, docs) = b
    files.push(("\{prefix}/index.md", "---\nokf_version: \"0.3\"\n---\n"))
    for pair in docs {
      files.push(("\{prefix}/\{pair.0}", pair.1))
    }
  }
  @knowledge.discover(@okf.DocumentSet::of_texts(files), options~, profiles~)
}

///|
fn find_bundle(knowledge : @okf.Knowledge, label : String) -> @okf.Bundle {
  for b in knowledge.bundles() {
    if b.label().to_string() == label {
      return b
    }
  }
  abort("bundle not found: \{label}")
}

///|
struct DerivedFieldsProfile {
  target_path : String
  fields : @okf.Fields
}

///|
impl @knowledge.Profile for DerivedFieldsProfile with fn name(_self) {
  "derived-fields-profile"
}

///|
impl @knowledge.Profile for DerivedFieldsProfile with fn derive_metadata(
  self,
  doc,
) {
  if doc.path().name() == self.target_path {
    Some(self.fields)
  } else {
    None
  }
}

///|
struct StepProfile {
  name_str : String
}

///|
impl @knowledge.Profile for StepProfile with fn name(self) {
  self.name_str
}

///|
impl @knowledge.Profile for StepProfile with fn classifiers(_self) {
  [
    @view.FnClassifier(name="profile-step", run=input => {
      let out : Array[@view.Fact] = []
      for p in input.outline().all_parts() {
        if p.kind() is Section(level=2) {
          out.push(
            @view.Fact(
              target=@view.Target::Part(p.key()),
              key=@view.FactKey::type_key(),
              value="Step",
            ),
          )
        }
      }
      ReadOnlyArray::from_array(out[:])
    }),
  ]
}

///|
struct WholeTagProfile {
  key_str : String
  val_str : String
}

///|
impl @knowledge.Profile for WholeTagProfile with fn name(_self) {
  "whole-tag-profile"
}

///|
impl @knowledge.Profile for WholeTagProfile with fn classifiers(self) {
  let k = mk_fkey(self.key_str)
  let v = self.val_str
  [
    @view.FnClassifier(name="assert-whole", run=_ => {
      [@view.Fact(target=Whole, key=k, value=v)]
    }),
  ]
}

///|
struct OfficeSchemeProvider {}

///|
impl @view.StructureProvider for OfficeSchemeProvider with fn media_type(_self) {
  @view.MediaType("application/x-office-test") catch {
    _ => abort("valid media type")
  }
}

///|
impl @view.StructureProvider for OfficeSchemeProvider with fn extensions(_self) {
  ["md"]
}

///|
impl @view.StructureProvider for OfficeSchemeProvider with fn outline(
  _self,
  text,
) {
  let scheme = @view.SelectorScheme("office.selector/1") catch {
    _ => abort("valid scheme")
  }
  @view.Outline::from_drafts(text_length=text.length(), drafts=[
    @view.PartDraft(
      kind=Custom("clause"),
      selector=Scheme(scheme, "/docx/body/p[1]"),
    ),
  ]) catch {
    err => raise @view.StructureError::InvalidOutline(err)
  }
}

///|
test "5.1: parse classify rules, templates, errors, trust-lower-facts, and part check validation" {
  let team_runbooks =
    #|pack: team-runbooks
    #|classify:
    #|  - name: runbook-step
    #|    in: { type: Runbook }
    #|    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    #|    assert: { type: Step, number: "{number}", name: "{name}" }
    #|  - name: runbook-command
    #|    match: { kind: code-block, inside: { type: Step } }
    #|    assert: { type: Command }
    #|rules:
    #|  - name: runbook-needs-step
    #|    select: { type: Runbook }
    #|    parts: { of: { type: Step }, min: 1 }
    #|    trust-lower-facts: true
  let pack = @packs.RulePack(mk_origin("team-runbooks.yaml"), team_runbooks)
  @expect.expect_all(s => {
    s.expect(pack.name()).to_equal("team-runbooks")
    s.expect(pack.classifiers().length()).to_equal(2)
    s.expect(pack.rules().length()).to_equal(1)
    s.expect(pack.rules()[0].trust_lower_facts()).to_equal(true)
  })

  let bad_key =
    #|pack: bad
    #|classify:
    #|  - name: c1
    #|    match: { kind: section }
    #|    asserts: { type: Step }
  let res_key : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(mk_origin("bad.yaml"), bad_key),
  ) catch {
    e => Err(e)
  }
  @expect.expect(res_key).to_equal(
    Err(@packs.PackError(line=5, problem=UnknownKey("asserts"))),
  )

  let dup_name =
    #|pack: bad
    #|classify:
    #|  - name: runbook-step
    #|    match: { kind: section }
    #|    assert: { type: Step }
    #|rules:
    #|  - name: runbook-step
    #|    require: { fields: [title] }
  let res_dup : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(mk_origin("dup.yaml"), dup_name),
  ) catch {
    e => Err(e)
  }
  @expect.expect(res_dup).to_equal(
    Err(@packs.PackError(line=7, problem=DuplicateRule("runbook-step"))),
  )

  let bad_cap =
    #|pack: bad
    #|classify:
    #|  - name: c1
    #|    match: { kind: section, title: "Step {number}" }
    #|    assert: { name: "{title}" }
  let res_cap : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(mk_origin("cap.yaml"), bad_cap),
  ) catch {
    e => Err(e)
  }
  @expect.expect(res_cap).to_equal(
    Err(@packs.PackError(line=5, problem=UnknownCapture("c1", "title"))),
  )

  let bad_trust =
    #|pack: bad
    #|rules:
    #|  - name: my-rule
    #|    trust-lower-facts: sometimes
    #|    require: { fields: [title] }
  let res_trust : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(mk_origin("trust.yaml"), bad_trust),
  ) catch {
    e => Err(e)
  }
  match res_trust {
    Err(@packs.PackError(problem~, ..)) => {
      let msg = problem.message()
      @expect.expect_all(s => {
        s.expect(msg.contains("my-rule")).to_equal(true)
        s.expect(msg.contains("trust-lower-facts")).to_equal(true)
      })
    }
    Ok(_) => fail("expected PackError for invalid trust-lower-facts")
  }

  let bad_part_check =
    #|pack: bad
    #|rules:
    #|  - name: bad-unique
    #|    select: { part: { type: Requirement } }
    #|    unique: title
  let res_part : Result[@packs.RulePack, @packs.PackError] = Ok(
    @packs.RulePack(mk_origin("part.yaml"), bad_part_check),
  ) catch {
    e => Err(e)
  }
  @expect.expect(res_part).to_equal(
    Err(
      @packs.PackError(
        line=3,
        problem=UnsupportedPartCheck("bad-unique", "unique"),
      ),
    ),
  )
}

///|
test "5.2: classifier execution, empty captures, order, origins, bundle scope, in: status/bundle, and profile in bundle" {
  let team_runbooks =
    #|pack: team-runbooks
    #|classify:
    #|  - name: runbook-step
    #|    in: { type: Runbook }
    #|    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    #|    assert: { type: Step, number: "{number}", name: "{name}" }
    #|  - name: runbook-command
    #|    match: { kind: code-block, inside: { type: Step } }
    #|    assert: { type: Command }
  let pack = @packs.PackLoad::read(
    mk_origin("team-runbooks.yaml"),
    team_runbooks,
  )
  let runbook_text =
    #|---
    #|type: Runbook
    #|---
    #|# Restart
    #|
    #|## Step 2: Stop the service
    #|
    #|```sh
    #|systemctl stop app
    #|```
  let decision_text =
    #|---
    #|type: Decision
    #|---
    #|## Step 1: Not a runbook
  let k_ops = discover_bundles([
    ("ops", [("restart.md", runbook_text), ("adr.md", decision_text)]),
  ])
  let b_ops = find_bundle(k_ops, "ops")
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack)]),
    [],
  )
  let rb_doc = b_ops.document(@okf.BundlePath("restart.md")).unwrap()
  let adr_doc = b_ops.document(@okf.BundlePath("adr.md")).unwrap()
  let v_rb = plan.view_of(b_ops, rb_doc).view()
  let v_adr = plan.view_of(b_ops, adr_doc).view()
  let step_parts = v_rb.parts_with(type_="Step")
  let cmd_parts = v_rb.parts_with(type_="Command")
  @expect.expect_all(s => {
    s.expect(step_parts.length()).to_equal(1)
    s
    .expect(v_rb.value_of(Part(step_parts[0].key()), mk_fkey("number")))
    .to_equal(Some("2"))
    s
    .expect(v_rb.value_of(Part(step_parts[0].key()), mk_fkey("name")))
    .to_equal(Some("Stop the service"))
    s
    .expect(
      v_rb.origins_of(
        Part(step_parts[0].key()),
        @view.FactKey::type_key(),
        "Step",
      ),
    )
    .to_equal([PolicyRoot])
    s.expect(cmd_parts.length()).to_equal(1)
    s.expect(v_adr.parts_with(type_="Step").is_empty()).to_equal(true)
  })

  // Empty capture omits the fact using that capture.
  let empty_cap_pack =
    #|pack: caps
    #|classify:
    #|  - name: req
    #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
    #|    assert: { type: Requirement, name: "{name}" }
  let cap_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("caps.yaml"), empty_cap_pack)),
    ]),
    [],
  )
  let k_spec = discover_bundles([
    ("specs", [("a.md", "---\ntype: Spec\n---\n### Requirement:\n\nBody.\n")]),
  ])
  let b_spec = find_bundle(k_spec, "specs")
  let v_cap = cap_plan
    .view_of(b_spec, b_spec.document(@okf.BundlePath("a.md")).unwrap())
    .view()
  let reqs = v_cap.parts_with(type_="Requirement")
  @expect.expect_all(s => {
    s.expect(reqs.length()).to_equal(1)
    s
    .expect(v_cap.value_of(Part(reqs[0].key()), mk_fkey("name")))
    .to_equal(None)
  })

  // Reversed order: runbook-command before runbook-step sees no Step yet.
  let rev_pack =
    #|pack: rev
    #|classify:
    #|  - name: runbook-command
    #|    match: { kind: code-block, inside: { type: Step } }
    #|    assert: { type: Command }
    #|  - name: runbook-step
    #|    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    #|    assert: { type: Step }
  let rev_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("rev.yaml"), rev_pack)),
    ]),
    [],
  )
  let v_rev = rev_plan.view_of(b_ops, rb_doc).view()
  @expect.expect(v_rev.parts_with(type_="Command").is_empty()).to_equal(true)

  // `in: { status: stable }` with bundle status default `stable`.
  let k_stable = discover_bundles(
    [("stable-b", [("doc.md", "---\ntype: Guide\n---\n## Purpose\n\nHi.\n")])],
    options=@okf.Options::default(),
  )
  let b_stable = find_bundle(k_stable, "stable-b")
  let status_pack =
    #|pack: st
    #|classify:
    #|  - name: mark-stable
    #|    in: { status: stable }
    #|    match: { kind: section, level: 2, title: "Purpose" }
    #|    assert: { type: Purpose }
  let st_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("st.yaml"), status_pack)),
    ]),
    [],
  )
  let v_st = st_plan
    .view_of(b_stable, b_stable.document(@okf.BundlePath("doc.md")).unwrap())
    .view()
  @expect.expect(v_st.parts_with(type_="Purpose").length()).to_equal(1)

  // `in: { bundle: design }` on concept of `ops` with derived field `bundle: design`:
  // alone (no facts) vs after classifier asserting `bundle: design` (its facts).
  let der_profile : DerivedFieldsProfile = {
    target_path: "doc.md",
    fields: @okf.Fields([("type", Scalar("Note")), ("bundle", Scalar("design"))]),
  }
  let k_ops_der = discover_bundles(
    [("ops", [("doc.md", "## Target\n\nBody.\n")])],
    profiles=[der_profile],
  )
  let b_ops_der = find_bundle(k_ops_der, "ops")
  let bundle_in_pack =
    #|pack: bin
    #|classify:
    #|  - name: mark-design
    #|    in: { bundle: design }
    #|    match: { kind: section, level: 2 }
    #|    assert: { type: Matched }
  let bin_load = @packs.PackLoad::read(mk_origin("bin.yaml"), bundle_in_pack)
  let plan_alone = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(bin_load)]),
    [],
  )
  let plan_with_assert = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(
        ({ key_str: "bundle", val_str: "design", } : WholeTagProfile),
      ),
      PackSource(bin_load),
    ]),
    [],
  )
  let d_ops = b_ops_der.document(@okf.BundlePath("doc.md")).unwrap()
  let v_with_assert = plan_with_assert.view_of(b_ops_der, d_ops).view()
  @expect.expect_all(s => {
    s.expect(d_ops.is_concept()).to_equal(true)
    s
    .expect(v_with_assert.asserted_values(mk_fkey("bundle")))
    .to_equal(["design"])
    s
    .expect(
      plan_alone
      .view_of(b_ops_der, d_ops)
      .view()
      .parts_with(type_="Matched")
      .is_empty(),
    )
    .to_equal(true)
    s.expect(v_with_assert.parts_with(type_="Matched").length()).to_equal(1)
  })

  // Profile named only by a bundle layer emits BuiltIn facts, and PolicyRoot rule counts them.
  let root_needs_step =
    #|pack: root
    #|rules:
    #|  - name: needs-step
    #|    severity: error
    #|    select: { type: Guide }
    #|    parts: { of: { type: Step }, min: 1 }
  let k_design = discover_bundles([
    ("design", [("g.md", "---\ntype: Guide\n---\n## First step\n\nDo it.\n")]),
  ])
  let b_design = find_bundle(k_design, "design")
  let prof_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("root.yaml"), root_needs_step)),
    ]),
    [
      @packs.Layer::bundle(mk_label("design"), sources=[
        ProfileSource(({ name_str: "step-profile", } : StepProfile)),
      ]),
    ],
  )
  let v_prof = prof_plan
    .view_of(b_design, b_design.document(@okf.BundlePath("g.md")).unwrap())
    .view()
  let report_prof = @knowledge.validate(
    k_design,
    prof_plan.rule_sets(),
    test_clock(),
    config=prof_plan.config(),
    profiles=prof_plan.profiles(),
  )
  @expect.expect_all(s => {
    let steps = v_prof.parts_with(type_="Step")
    s.expect(steps.length()).to_equal(1)
    s
    .expect(
      v_prof.origins_of(Part(steps[0].key()), @view.FactKey::type_key(), "Step"),
    )
    .to_equal([BuiltIn])
    s
    .expect(report_prof.of_rule(mk_rule_name("needs-step")).is_empty())
    .to_equal(true)
  })
}

///|
test "5.3: selector status default, bundle qualifier, frontmatter vs asserted, same-line parts, Scheme selector, and links" {
  // Bundle with status default vs without status default.
  let k_with_default = discover_bundles(
    [("design/api", [("a.md", "---\ntype: Guide\n---\nBody.\n")])],
    options=@okf.Options::default(),
  )
  let k_no_default = discover_bundles(
    [("design/api", [("a.md", "---\ntype: Guide\n---\nBody.\n")])],
    options=@okf.Options::default().update(status_default=None),
  )
  let status_rule_pack =
    #|pack: st-rule
    #|rules:
    #|  - name: need-owner-stable
    #|    select: { status: stable }
    #|    require: { fields: [owner] }
  let st_load = @packs.PackLoad::read(
    mk_origin("st-rule.yaml"),
    status_rule_pack,
  )
  let p_st1 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(st_load)]),
    [],
  )
  let p_st2 = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(st_load)]),
    [],
  )
  let rep_st1 = @knowledge.validate(
    k_with_default,
    p_st1.rule_sets(),
    test_clock(),
    config=p_st1.config(),
    profiles=p_st1.profiles(),
  )
  let rep_st2 = @knowledge.validate(
    k_no_default,
    p_st2.rule_sets(),
    test_clock(),
    config=p_st2.config(),
    profiles=p_st2.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(rep_st1.of_rule(mk_rule_name("need-owner-stable")).length())
    .to_equal(1)
    s
    .expect(rep_st2.of_rule(mk_rule_name("need-owner-stable")).length())
    .to_equal(0)
  })

  // Bundle qualifiers `design/api` and `ops/api`, and frontmatter `bundle: design` in ops/api.
  let knowledge = discover_bundles([
    ("design/api", [("a.md", "---\ntype: Guide\n---\nBody.\n")]),
    ("ops/api", [("b.md", "---\ntype: Guide\nbundle: design\n---\nBody.\n")]),
  ])
  let sel_pack =
    #|pack: sel
    #|rules:
    #|  - name: need-owner-api
    #|    select: { bundle: api }
    #|    require: { fields: [owner] }
    #|  - name: need-owner-design-api
    #|    select: { bundle: design/api }
    #|    require: { fields: [owner] }
    #|  - name: need-owner-design
    #|    select: { bundle: design }
    #|    require: { fields: [owner] }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("sel.yaml"), sel_pack)),
    ]),
    [],
  )
  let rep = @knowledge.validate(
    knowledge,
    plan.rule_sets(),
    test_clock(),
    config=plan.config(),
    profiles=plan.profiles(),
  )
  @expect.expect_all(s => {
    s.expect(rep.of_rule(mk_rule_name("need-owner-api")).length()).to_equal(2)
    s
    .expect(rep.of_rule(mk_rule_name("need-owner-design-api")).length())
    .to_equal(1)
    s
    .expect(rep.of_rule(mk_rule_name("need-owner-design")).length())
    .to_equal(0)
  })

  // Derived `bundle: design` alone vs with equal caller fact `bundle: design`.
  let der_profile : DerivedFieldsProfile = {
    target_path: "d.md",
    fields: @okf.Fields([("type", Scalar("Note")), ("bundle", Scalar("design"))]),
  }
  let k_der = discover_bundles([("ops", [("d.md", "Body.\n")])], profiles=[
    der_profile,
  ])
  let p_der_alone = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("sel.yaml"), sel_pack)),
    ]),
    [],
  )
  let p_der_caller = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("sel.yaml"), sel_pack)),
    ]),
    [],
    caller_facts=(_, _) => {
      [
        (
          @view.Fact(target=Whole, key=mk_fkey("bundle"), value="design"),
          BuiltIn,
        ),
      ]
    },
  )
  let r_der_alone = @knowledge.validate(
    k_der,
    p_der_alone.rule_sets(),
    test_clock(),
    config=p_der_alone.config(),
    profiles=p_der_alone.profiles(),
  )
  let r_der_caller = @knowledge.validate(
    k_der,
    p_der_caller.rule_sets(),
    test_clock(),
    config=p_der_caller.config(),
    profiles=p_der_caller.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(r_der_alone.of_rule(mk_rule_name("need-owner-design")).length())
    .to_equal(0)
    s
    .expect(r_der_caller.of_rule(mk_rule_name("need-owner-design")).length())
    .to_equal(1)
  })

  // Classifier asserting `tag: reviewed` on Whole matches `select: { tag: reviewed }`.
  let tag_pack =
    #|pack: tag
    #|rules:
    #|  - name: reviewed-needs-owner
    #|    select: { tag: reviewed }
    #|    require: { fields: [owner] }
  let tag_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      ProfileSource(
        ({ key_str: "tag", val_str: "reviewed", } : WholeTagProfile),
      ),
      PackSource(@packs.PackLoad::read(mk_origin("tag.yaml"), tag_pack)),
    ]),
    [],
  )
  let rep_tag = @knowledge.validate(
    knowledge,
    tag_plan.rule_sets(),
    test_clock(),
    config=tag_plan.config(),
    profiles=tag_plan.profiles(),
  )
  @expect.expect(rep_tag.of_rule(mk_rule_name("reviewed-needs-owner")).length()).to_equal(
    2,
  )

  // Two parts on one line (list and its first list item) -> same line, different part keys.
  let k_list = discover_bundles([
    ("lists", [("doc.md", "---\ntype: Guide\n---\n- first item\n")]),
  ])
  let list_pack =
    #|pack: lists
    #|classify:
    #|  - name: tag-list
    #|    match: { kind: list }
    #|    assert: { type: CheckMe }
    #|  - name: tag-item
    #|    match: { kind: list-item }
    #|    assert: { type: CheckMe }
    #|rules:
    #|  - name: check-me-needs-child
    #|    select: { part: { type: CheckMe } }
    #|    parts: { of: { type: Missing }, min: 1 }
  let list_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("lists.yaml"), list_pack)),
    ]),
    [],
  )
  let rep_list = @knowledge.validate(
    k_list,
    list_plan.rule_sets(),
    test_clock(),
    config=list_plan.config(),
    profiles=list_plan.profiles(),
  )
  let list_findings = rep_list.of_rule(mk_rule_name("check-me-needs-child"))
  @expect.expect_all(s => {
    s.expect(list_findings.length()).to_equal(2)
    s.expect(list_findings[0].line).to_equal(Some(4))
    s.expect(list_findings[1].line).to_equal(Some(4))
    s.expect(list_findings[0].part != list_findings[1].part).to_equal(true)
    s.expect(list_findings[0].part is Some(_)).to_equal(true)
    s.expect(list_findings[1].part is Some(_)).to_equal(true)
  })

  // Part with Scheme selector -> finding has part key and NO line.
  let office_reg = @view.ProviderRegistry::empty().with_provider(OfficeSchemeProvider::{
  })
  let scheme_pack =
    #|pack: office
    #|classify:
    #|  - name: tag-clause
    #|    match: { kind: clause }
    #|    assert: { type: Clause }
    #|rules:
    #|  - name: clause-needs-sub
    #|    select: { part: { type: Clause } }
    #|    parts: { of: { type: Sub }, min: 1 }
  let scheme_plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("office.yaml"), scheme_pack)),
    ]),
    [],
    registry=office_reg,
  )
  let rep_scheme = @knowledge.validate(
    k_list,
    scheme_plan.rule_sets(),
    test_clock(),
    config=scheme_plan.config(),
    profiles=scheme_plan.profiles(),
  )
  let sf = rep_scheme.of_rule(mk_rule_name("clause-needs-sub"))
  @expect.expect_all(s => {
    s.expect(sf.length()).to_equal(1)
    s.expect(sf[0].line).to_equal(None)
    s.expect(sf[0].part).to_equal(Some(@view.PartKey("0")))
  })

  // Unchanged `links: { to: { type: Intent } }` reacts when destination type changes.
  let links_pack =
    #|pack: links
    #|rules:
    #|  - name: needs-intent
    #|    select: { type: Guide }
    #|    links: { to: { type: Intent }, min: 1 }
  let links_load = @packs.PackLoad::read(mk_origin("links.yaml"), links_pack)
  let src_md = "---\ntype: Guide\n---\nSee [target](target.md).\n"
  let k_before = discover_bundles([
    (
      "k",
      [("src.md", src_md), ("target.md", "---\ntype: Intent\n---\nGoal.\n")],
    ),
  ])
  let k_after = discover_bundles([
    ("k", [("src.md", src_md), ("target.md", "---\ntype: Note\n---\nGoal.\n")]),
  ])
  let p_before = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(links_load)]),
    [],
  )
  let p_after = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(links_load)]),
    [],
  )
  let r_before = @knowledge.validate(
    k_before,
    p_before.rule_sets(),
    test_clock(),
    config=p_before.config(),
    profiles=p_before.profiles(),
  )
  let r_after = @knowledge.validate(
    k_after,
    p_after.rule_sets(),
    test_clock(),
    config=p_after.config(),
    profiles=p_after.profiles(),
  )
  @expect.expect_all(s => {
    s
    .expect(r_before.of_rule(mk_rule_name("needs-intent")).length())
    .to_equal(0)
    s.expect(r_after.of_rule(mk_rule_name("needs-intent")).length()).to_equal(1)
  })
}

///|
test "5.4: TRUST-1 team-x bundle isolation, permits in pack and config, two-origin facts, and untrusted-parts note" {
  let root_pack_no_permit =
    #|pack: root-spec
    #|classify:
    #|  - name: req
    #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
    #|    assert: { type: Requirement, name: "{name}" }
    #|rules:
    #|  - name: requirement-needs-scenario
    #|    severity: error
    #|    select: { part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
  let root_pack_with_permit =
    #|pack: root-spec
    #|classify:
    #|  - name: req
    #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
    #|    assert: { type: Requirement, name: "{name}" }
    #|rules:
    #|  - name: requirement-needs-scenario
    #|    severity: error
    #|    trust-lower-facts: true
    #|    select: { part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
  let team_x_pack =
    #|pack: team-x-pack
    #|classify:
    #|  - name: each-list-is-a-scenario
    #|    match: { kind: list, inside: { type: Requirement } }
    #|    assert: { type: Scenario }
    #|rules:
    #|  - name: team-x-own-check
    #|    select: { part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
  let spec_doc =
    #|---
    #|type: Spec
    #|---
    #|### Requirement: Score floor
    #|The gate SHALL fail.
    #|
    #|- a bullet list
  let knowledge = discover_bundles([("team-x", [("spec.md", spec_doc)])])
  let tx_load = @packs.PackLoad::read(mk_origin("team-x.yaml"), team_x_pack)

  // 1. No permit: PolicyRoot rule reports Score floor with untrusted note; team-x own rule passes.
  let plan_no_permit = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(
        @packs.PackLoad::read(mk_origin("root.yaml"), root_pack_no_permit),
      ),
    ]),
    [@packs.Layer::bundle(mk_label("team-x"), sources=[PackSource(tx_load)])],
  )
  let rep_no_permit = @knowledge.validate(
    knowledge,
    plan_no_permit.rule_sets(),
    test_clock(),
    config=plan_no_permit.config(),
    profiles=plan_no_permit.profiles(),
  )
  let f_root = rep_no_permit.of_rule(mk_rule_name("requirement-needs-scenario"))
  let f_tx = rep_no_permit.of_rule(mk_rule_name("team-x-own-check"))

  // 2. Without team-x classifier: same target, severity, and NO note.
  let plan_without_tx = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(
        @packs.PackLoad::read(mk_origin("root.yaml"), root_pack_no_permit),
      ),
    ]),
    [],
  )
  let rep_without_tx = @knowledge.validate(
    knowledge,
    plan_without_tx.rule_sets(),
    test_clock(),
    config=plan_without_tx.config(),
    profiles=plan_without_tx.profiles(),
  )
  let f_plain = rep_without_tx.of_rule(
    mk_rule_name("requirement-needs-scenario"),
  )

  // 3. Permit in pack -> 0 findings.
  let plan_pack_permit = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(
        @packs.PackLoad::read(mk_origin("root-p.yaml"), root_pack_with_permit),
      ),
    ]),
    [@packs.Layer::bundle(mk_label("team-x"), sources=[PackSource(tx_load)])],
  )
  let rep_pack_permit = @knowledge.validate(
    knowledge,
    plan_pack_permit.rule_sets(),
    test_clock(),
    config=plan_pack_permit.config(),
    profiles=plan_pack_permit.profiles(),
  )

  // 4. Permit in PolicyLayer.trust_lower_facts -> 0 findings & PlannedRule.trusts_lower_facts == true.
  let plan_cfg_permit = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(
      sources=[
        PackSource(
          @packs.PackLoad::read(mk_origin("root.yaml"), root_pack_no_permit),
        ),
      ],
      trust_lower_facts=[mk_rule_name("requirement-needs-scenario")],
    ),
    [@packs.Layer::bundle(mk_label("team-x"), sources=[PackSource(tx_load)])],
  )
  let rep_cfg_permit = @knowledge.validate(
    knowledge,
    plan_cfg_permit.rule_sets(),
    test_clock(),
    config=plan_cfg_permit.config(),
    profiles=plan_cfg_permit.profiles(),
  )

  // 5. Two origins (PolicyRoot + BundleLayer) -> PolicyRoot rule counts it.
  let root_also_list =
    #|pack: root-list
    #|classify:
    #|  - name: root-list-scen
    #|    match: { kind: list, inside: { type: Requirement } }
    #|    assert: { type: Scenario }
  let plan_two_origins = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(
        @packs.PackLoad::read(mk_origin("root.yaml"), root_pack_no_permit),
      ),
      PackSource(
        @packs.PackLoad::read(mk_origin("root-list.yaml"), root_also_list),
      ),
    ]),
    [@packs.Layer::bundle(mk_label("team-x"), sources=[PackSource(tx_load)])],
  )
  let rep_two_origins = @knowledge.validate(
    knowledge,
    plan_two_origins.rule_sets(),
    test_clock(),
    config=plan_two_origins.config(),
    profiles=plan_two_origins.profiles(),
  )

  @expect.expect_all(s => {
    s.expect(f_root.length()).to_equal(1)
    s.expect(f_root[0].message.contains("Score floor")).to_equal(true)
    s.expect(f_root[0].message.contains("1 more part")).to_equal(true)
    s.expect(f_root[0].message.contains("the bundle team-x")).to_equal(true)
    s.expect(f_root[0].message.contains("does not trust")).to_equal(true)
    s.expect(f_tx.length()).to_equal(0)

    s.expect(f_plain.length()).to_equal(1)
    s.expect(f_plain[0].part).to_equal(f_root[0].part)
    s.expect(f_plain[0].severity).to_equal(f_root[0].severity)
    s.expect(f_plain[0].message.contains("does not trust")).to_equal(false)

    s
    .expect(
      rep_pack_permit
      .of_rule(mk_rule_name("requirement-needs-scenario"))
      .length(),
    )
    .to_equal(0)
    s
    .expect(
      rep_cfg_permit
      .of_rule(mk_rule_name("requirement-needs-scenario"))
      .length(),
    )
    .to_equal(0)
    s
    .expect(
      plan_cfg_permit
      .rule(mk_rule_name("requirement-needs-scenario"))
      .map(r => r.trusts_lower_facts),
    )
    .to_equal(Some(true))
    s
    .expect(
      rep_two_origins
      .of_rule(mk_rule_name("requirement-needs-scenario"))
      .length(),
    )
    .to_equal(0)
  })
}

///|
test "selector with a baseline selects the requirements of the specifications with that baseline" {
  // The selectors of this pack are the selector examples of
  // `docs/guides/okf-and-openspec.md`.
  let pack =
    #|pack: team-requirements
    #|classify:
    #|  - name: requirement
    #|    in: { type: Requirements Specification }
    #|    match: { kind: section, level: 3, title: "Requirement: {name}" }
    #|    assert: { type: Requirement, name: "{name}" }
    #|  - name: proposed-title
    #|    in: { type: Requirements Specification, baseline: proposed }
    #|    match: { kind: section, level: 1, title: "{name}" }
    #|    assert: { type: Proposed Title }
    #|rules:
    #|  - name: proposed-requirement-needs-scenario
    #|    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
    #|  - name: current-requirement-needs-scenario
    #|    select: { type: Requirements Specification, baseline: current, part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
    #|  - name: requirement-needs-scenario
    #|    select: { type: Requirements Specification, part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
  let body = "# Gates\n\n### Requirement: Score floor\nThe gate SHALL fail.\n\n### Requirement: Grade bands\nThe gate SHALL grade.\n"
  let knowledge = discover_bundles([
    (
      "specs",
      [
        (
          "proposed.md",
          "---\ntype: Requirements Specification\nbaseline: proposed\n---\n" +
          body,
        ),
        (
          "current.md",
          "---\ntype: Requirements Specification\nbaseline: current\n---\n" +
          body,
        ),
      ],
    ),
  ])
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[
      PackSource(@packs.PackLoad::read(mk_origin("team.yaml"), pack)),
    ]),
    [],
  )
  let report = @knowledge.validate(
    knowledge,
    plan.rule_sets(),
    test_clock(),
    config=plan.config(),
    profiles=plan.profiles(),
  )
  // No requirement has a scenario, thus each rule reports each of its targets.
  let targets = (rule : String) => {
    let paths = report
      .of_rule(mk_rule_name(rule))
      .map(f => f.subject.path_text().unwrap_or(""))
    paths.sort()
    paths
  }
  let specs = find_bundle(knowledge, "specs")
  let proposed_titles = (file : String) => {
    plan
    .view_of(specs, specs.document(@okf.BundlePath(file)).unwrap())
    .view()
    .parts_with(type_="Proposed Title")
    .length()
  }
  @expect.expect_all(s => {
    s.expect(report.of_rule(@packs.rule_pack_invalid())).to_equal([])
    // A classifier with a baseline in its `in` selector reads only the
    // documents with that baseline.
    s.expect(proposed_titles("proposed.md")).to_equal(1)
    s.expect(proposed_titles("current.md")).to_equal(0)
    // The baseline `proposed`: two targets, one for each requirement, and
    // no target in the current requirements specification.
    s
    .expect(targets("proposed-requirement-needs-scenario"))
    .to_equal(["/proposed.md", "/proposed.md"])
    s
    .expect(targets("current-requirement-needs-scenario"))
    .to_equal(["/current.md", "/current.md"])
    // A selector with no baseline selects the two baselines.
    s
    .expect(targets("requirement-needs-scenario"))
    .to_equal(["/current.md", "/current.md", "/proposed.md", "/proposed.md"])
    s
    .expect(
      plan
      .rule(mk_rule_name("proposed-requirement-needs-scenario"))
      .unwrap()
      .selector_text(),
    )
    .to_equal(
      Some(
        "{ type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
      ),
    )
  })
}
