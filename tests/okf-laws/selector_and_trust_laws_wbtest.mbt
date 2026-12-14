///|
fn law_origin(path : String) -> @packs.PackOrigin {
  @packs.PackOrigin(path) catch {
    _ => abort("valid pack origin")
  }
}

///|
fn law_rule_name(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("valid rule name")
  }
}

///|
fn law_label(name : String) -> @okf.BundleLabel {
  @okf.BundleLabel(name) catch {
    _ => abort("valid bundle label")
  }
}

///|
test "law: without extra full-resource facts, pack selectors match the exact same documents as Filter::matches across layers and bundle defaults" {
  let selectors : ReadOnlyArray[(String, String)] = [
    ("sel-type", "type: Decision"),
    ("sel-status", "status: stable"),
    ("sel-bundle-bare", "bundle: api"),
    ("sel-bundle-qual", "bundle: design/api"),
    ("sel-tag", "tag: core"),
    ("sel-combo", "type: Decision, status: stable, bundle: api"),
  ]
  @expect.for_all(
    (seed : UInt32) => {
      let has_default = pick_md(seed, 2) == 0
      let opts = if has_default {
        @okf.Options::default()
      } else {
        @okf.Options::default().update(status_default=None)
      }
      let docs : Array[(String, String)] = [
        ("design/api/index.md", "---\nokf_version: \"0.3\"\n---\n"),
        ("ops/api/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ]
      let kinds = ["Decision", "Guide", "Runbook"]
      let statuses = [
        "", "status: stable\n", "status: draft\n", "status: deprecated\n",
      ]
      let tags = ["", "tags: [core]\n", "tags: [other]\n"]
      for i in 0..<4 {
        let s = seed ^ (i.reinterpret_as_uint() * 0x9e37_79b9U)
        let prefix = if i % 2 == 0 { "design/api" } else { "ops/api" }
        let kind = kinds[pick_md(s, kinds.length())]
        let st = statuses[pick_md(s >> 3, statuses.length())]
        let tg = tags[pick_md(s >> 6, tags.length())]
        docs.push(
          (
            "\{prefix}/d\{i}.md",
            "---\ntype: \{kind}\n\{st}\{tg}---\n# Doc \{i}\n\nBody.\n",
          ),
        )
      }
      let knowledge = @okf.discover(
        @okf.DocumentSet::of_texts(docs),
        options=opts,
      )
      let idx = pick_md(seed >> 9, selectors.length())
      let (rule_id, sel_text) = selectors[idx]
      let pack_yaml =
        $|pack: sel-law
        $|rules:
        $|  - name: \{rule_id}
        $|    select: { \{sel_text} }
        $|    require: { fields: [never-present-field] }
      let load = @packs.PackLoad::read(law_origin("sel-law.yaml"), pack_yaml)
      guard load is Loaded(pack) else { fail("pack must parse") }
      let rule = pack.rules()[0]
      let layer_choice = pick_md(seed >> 13, 3)
      let plan = match layer_choice {
        0 =>
          @packs.RulePlan::merge(
            [],
            @packs.PolicyLayer(sources=[PackSource(load)]),
            [],
          )
        1 =>
          @packs.RulePlan::merge([], @packs.PolicyLayer(), [
            @packs.Layer::bundle(law_label("design/api"), sources=[
              PackSource(load),
            ]),
          ])
        _ =>
          @packs.RulePlan::merge([], @packs.PolicyLayer(), [
            @packs.Layer::command_line(sources=[PackSource(load)]),
          ])
      }
      let report = @knowledge.validate(
        knowledge,
        plan.rule_sets(),
        @okf.FixedClock(@okf.Instant::of_millis(0L)),
        config=plan.config(),
        profiles=plan.profiles(),
      )
      let actual_paths = report
        .of_rule(law_rule_name(rule_id))
        .map(f => {
          "\{f.subject.bundle().unwrap()}:\{f.subject.path_text().unwrap()}"
        })
      actual_paths.sort_by((a, b) => a.compare(b))

      let effective_rule = if layer_choice == 1 {
        rule.in_bundle(law_label("design/api"))
      } else {
        rule
      }
      let expected_paths : Array[String] = []
      for pair in knowledge.concepts() {
        if effective_rule.selector().matches(pair.0, pair.1) {
          expected_paths.push("\{pair.0.label()}:\{pair.1.path()}")
        }
      }
      expected_paths.sort_by((a, b) => a.compare(b))
      @expect.expect(actual_paths).to_equal(expected_paths)
    },
    seed=0x5500_0001UL,
    count=48U,
    max_size=32U,
  )
}

///|
test "law: a rule without trust-lower-facts gives identical targets, pass/fail outcomes, and severities with and without lower-layer classifiers" {
  let root_pack_yaml =
    #|pack: root-trust
    #|classify:
    #|  - name: req
    #|    match: { kind: section, level: 3, title: "Requirement:{name}" }
    #|    assert: { type: Requirement, name: "{name}" }
    #|  - name: real-scen
    #|    match: { kind: section, level: 4, title: "Scenario:{name}", inside: { type: Requirement } }
    #|    assert: { type: Scenario, name: "{name}" }
    #|rules:
    #|  - name: requirement-needs-scenario
    #|    severity: error
    #|    select: { part: { type: Requirement } }
    #|    parts: { of: { type: Scenario }, min: 1 }
  let lower_pack_yaml =
    #|pack: lower-spoof
    #|classify:
    #|  - name: spoof-req
    #|    match: { kind: section, level: 2 }
    #|    assert: { type: Requirement, name: "Spoofed" }
    #|  - name: spoof-scen
    #|    match: { kind: list, inside: { type: Requirement } }
    #|    assert: { type: Scenario }
  let root_load = @packs.PackLoad::read(law_origin("root.yaml"), root_pack_yaml)
  let lower_load = @packs.PackLoad::read(
    law_origin("lower.yaml"),
    lower_pack_yaml,
  )
  @expect.for_all(
    (seed : UInt32) => {
      let buf = StringBuilder()
      buf.write_string("---\ntype: Spec\n---\n## Section\n\n")
      let req_count = pick_md(seed, 3) + 1
      for i in 0..<req_count {
        buf.write_string(
          "### Requirement: Req \{i}\nThe gate SHALL check \{i}.\n\n",
        )
        if pick_md(seed >> (i * 2 + 2), 2) == 0 {
          buf.write_string("#### Scenario: S \{i}\n- **WHEN** x\n\n")
        } else {
          buf.write_string("- just a list item \{i}\n\n")
        }
      }
      let knowledge = @okf.discover(
        @okf.DocumentSet::of_texts([
          ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
          ("team-x/spec.md", buf.to_string()),
        ]),
      )
      let plan_without = @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(sources=[PackSource(root_load)]),
        [],
      )
      let plan_with = @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(sources=[PackSource(root_load)]),
        [
          @packs.Layer::bundle(law_label("team-x"), sources=[
            PackSource(lower_load),
          ]),
          @packs.Layer::command_line(sources=[PackSource(lower_load)]),
        ],
      )
      let rep_without = @knowledge.validate(
        knowledge,
        plan_without.rule_sets(),
        @okf.FixedClock(@okf.Instant::of_millis(0L)),
        config=plan_without.config(),
        profiles=plan_without.profiles(),
      )
      let rep_with = @knowledge.validate(
        knowledge,
        plan_with.rule_sets(),
        @okf.FixedClock(@okf.Instant::of_millis(0L)),
        config=plan_with.config(),
        profiles=plan_with.profiles(),
      )
      let shape = (rep : @knowledge.Report) => {
        rep
        .of_rule(law_rule_name("requirement-needs-scenario"))
        .map(f => (f.severity, f.subject, f.line, f.part))
      }
      @expect.expect(shape(rep_with)).to_equal(shape(rep_without))
    },
    seed=0x5500_0002UL,
    count=48U,
    max_size=32U,
  )
}
