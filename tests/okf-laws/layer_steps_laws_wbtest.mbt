// Property-based laws for merge layer steps, merge rules, and replacement
// step symmetry (TEST-1, LIB-1).

///|
#derive(Debug)
priv struct StepMergeCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for StepMergeCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for StepMergeCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn StepMergeCase::pick(self : StepMergeCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
let step_target_pool : Array[String] = [
  "rule-0", "rule-1", "rule-2", "rule-3", "layer-0-0", "layer-0-1", "layer-1-0",
  "layer-1-1", "layer-2-0", "layer-2-1", "link-broken", "no-such-rule", "rule-override-refused",
  "rule-disabled", "rule-pack-invalid", "rego-classifier-failed", "extension-unavailable",
  "extension-stopped",
]

///|
fn step_rule_name(text : String) -> @knowledge.RuleName {
  @knowledge.RuleName(text) catch {
    _ => panic()
  }
}

///|
fn StepMergeCase::pick_rule(
  self : StepMergeCase,
  i : Int32,
) -> @knowledge.RuleName {
  step_rule_name(step_target_pool[self.pick(i, step_target_pool.length())])
}

///|
fn StepMergeCase::build_inputs(
  self : StepMergeCase,
) -> (Array[@knowledge.RuleSet], @packs.PolicyLayer, Array[@packs.Layer]) {
  let builtin : Array[@knowledge.RuleSet] = if self.pick(0, 2) == 0 {
    [@knowledge.advisory()]
  } else {
    []
  }
  // Root pack with 4 rules exercising severities, weights, overridable,
  // trust-lower-facts, and replaces (including self, earlier, later, absent, merge rule).
  let root_rules = Array::makei(4, i => {
    let base = 2 + i * 7
    let sev = severity_texts[self.pick(base, 3)]
    let w = weight_texts[self.pick(base + 1, weight_texts.length())]
    let ovr = if self.pick(base + 2, 2) == 0 {
      "    overridable: true\n"
    } else {
      ""
    }
    let tlf = if self.pick(base + 3, 3) == 0 {
      "    trust-lower-facts: true\n"
    } else {
      ""
    }
    let repl = if self.pick(base + 4, 3) == 0 {
      let target = step_target_pool[self.pick(
          base + 5,
          step_target_pool.length(),
        )]
      "    replaces: \{target}\n"
    } else {
      ""
    }
    "  - name: rule-\{i}\n    severity: \{sev}\n    weight: \{w}\n\{ovr}\{tlf}\{repl}    section: S\{i}\n"
  })
  let root_yaml = "pack: root\nrules:\n" + root_rules.join("")
  let root_origin = @packs.PackOrigin("rules/root.yaml") catch { _ => panic() }
  let root_source = @packs.RuleSource::PackSource(
    @packs.PackLoad::read(root_origin, root_yaml),
  )
  let root_sevs = Array::makei(self.pick(30, 4), k => {
    (self.pick_rule(31 + k * 2), severity_of_index(self.pick(32 + k * 2, 3)))
  })
  let root_weights = Array::makei(self.pick(40, 4), k => {
    (
      self.pick_rule(41 + k * 2),
      weight_of_index(self.pick(42 + k * 2, weight_texts.length())),
    )
  })
  let root_disabled = Array::makei(self.pick(50, 3), k => self.pick_rule(51 + k))
  let root_overridable = Array::makei(self.pick(55, 3), k => {
    self.pick_rule(56 + k)
  })
  let root_tlf = Array::makei(self.pick(60, 3), k => self.pick_rule(61 + k))
  let root = @packs.PolicyLayer(
    sources=[root_source],
    severities=root_sevs[:],
    weights=root_weights[:],
    disabled=root_disabled[:],
    overridable=root_overridable[:],
    trust_lower_facts=root_tlf[:],
  )

  let design_lbl = @okf.BundleLabel("design") catch { _ => panic() }
  let ops_lbl = @okf.BundleLabel("ops") catch { _ => panic() }
  let n_layers = self.pick(65, 4)
  let layers = Array::makei(n_layers, j => {
    let base = 70 + j * 25
    let n_packs = self.pick(base, 3)
    let sources : Array[@packs.RuleSource] = Array::makei(n_packs, p => {
      let pb = base + 1 + p * 5
      let rname = if self.pick(pb, 5) == 0 {
        // Occasionally attempt a duplicate definition to exercise MergeProblem.
        "rule-0"
      } else {
        "layer-\{j}-\{p}"
      }
      let w = weight_texts[self.pick(pb + 1, weight_texts.length())]
      let repl = if self.pick(pb + 2, 2) == 0 {
        let target = step_target_pool[self.pick(
            pb + 3,
            step_target_pool.length(),
          )]
        "    replaces: \{target}\n"
      } else {
        ""
      }
      let tlf = if self.pick(pb + 4, 4) == 0 {
        "    trust-lower-facts: true\n"
      } else {
        ""
      }
      let yaml = "pack: l-\{j}-\{p}\nrules:\n  - name: \{rname}\n    weight: \{w}\n\{tlf}\{repl}    section: L\{j}\n"
      let origin = @packs.PackOrigin("layers/l-\{j}-\{p}.yaml") catch {
        _ => panic()
      }
      PackSource(@packs.PackLoad::read(origin, yaml))
    })
    let sevs = Array::makei(self.pick(base + 12, 3), k => {
      (
        self.pick_rule(base + 13 + k * 2),
        severity_of_index(self.pick(base + 14 + k * 2, 3)),
      )
    })
    let weights = Array::makei(self.pick(base + 19, 3), k => {
      (
        self.pick_rule(base + 20 + k * 2),
        weight_of_index(self.pick(base + 21 + k * 2, weight_texts.length())),
      )
    })
    let disabled = Array::makei(self.pick(base + 23, 2), k => {
      self.pick_rule(base + 24 + k)
    })
    match self.pick(base + 11, 3) {
      0 =>
        @packs.Layer::bundle(
          design_lbl,
          sources=sources[:],
          severities=sevs[:],
          weights=weights[:],
          disabled=disabled[:],
        )
      1 =>
        @packs.Layer::bundle(
          ops_lbl,
          sources=sources[:],
          severities=sevs[:],
          weights=weights[:],
          disabled=disabled[:],
        )
      _ =>
        @packs.Layer::command_line(
          sources=sources[:],
          severities=sevs[:],
          weights=weights[:],
          disabled=disabled[:],
        )
    }
  })
  (builtin, root, layers)
}

///|
fn all_plan_rules(plan : @packs.RulePlan) -> Array[@packs.PlannedRule] {
  let out : Array[@packs.PlannedRule] = []
  for r in plan.rules() {
    out.push(r)
  }
  for r in plan.merge_rules() {
    out.push(r)
  }
  out
}

///|
test "law: steps agree with effective severity, weight, turn-off, flags, and refused or not-applied changes change no value" {
  @expect.for_all(
    (input : StepMergeCase) => {
      let (builtin, root, layers) = input.build_inputs()
      let plan = @packs.RulePlan::merge(builtin[:], root, layers[:])
      @expect.expect_all(s => {
        for r in all_plan_rules(plan) {
          let mut last_sev : (@knowledge.Severity, @packs.LayerOrigin)? = None
          let mut last_weight : (@knowledge.Points, @packs.LayerOrigin)? = None
          let applied_turn_off : Array[@packs.LayerOrigin] = []
          let mut applied_ovr = false
          let mut applied_tlf = false
          let mut applied_replaces : @knowledge.RuleName? = None
          let mut applied_replaced_by : @knowledge.RuleName? = None
          for step in r.steps() {
            for sc in step.changes {
              if sc.result is Applied {
                match sc.change {
                  SetSeverity(sev) => last_sev = Some((sev, step.layer))
                  SetWeight(w) => last_weight = Some((w, step.layer))
                  TurnOff => applied_turn_off.push(step.layer)
                  MarkOverridable => applied_ovr = true
                  PermitLowerFacts => applied_tlf = true
                  Replaces(target) => applied_replaces = Some(target)
                  ReplacedBy(asker) => applied_replaced_by = Some(asker)
                }
              }
            }
          }
          // Law 1: effective severity is last applied SetSeverity or default.
          match last_sev {
            Some((sev, layer)) => {
              s
              .expect(r.severity, label="\{r.name} effective severity")
              .to_equal(sev)
              s
              .expect(r.severity_layer, label="\{r.name} severity_layer")
              .to_equal(Some(layer))
            }
            None => {
              s
              .expect(r.severity, label="\{r.name} default severity")
              .to_equal(r.default_severity)
              s
              .expect(r.severity_layer, label="\{r.name} no severity_layer")
              .to_equal(None)
            }
          }
          // Effective weight agrees with last applied SetWeight (or default for PolicyRoot non-merge, else 0).
          match last_weight {
            Some((w, layer)) => {
              s.expect(r.weight, label="\{r.name} effective weight").to_equal(w)
              s
              .expect(r.weight_layer, label="\{r.name} weight_layer")
              .to_equal(Some(layer))
            }
            None => {
              let expected_w = if !@packs.is_merge_rule(r.name) &&
                r.defined_in is PolicyRoot {
                r.default_weight
              } else {
                @knowledge.Points::zero()
              }
              s
              .expect(r.weight, label="\{r.name} unoverridden weight")
              .to_equal(expected_w)
              s
              .expect(r.weight_layer, label="\{r.name} no weight_layer")
              .to_equal(None)
            }
          }
          // Law 2: turned off iff there is an applied TurnOff (at most one).
          s
          .expect(
            applied_turn_off.length() <= 1,
            label="\{r.name} at most one applied TurnOff",
          )
          .to_equal(true)
          let expected_disabled : @packs.LayerOrigin? = match applied_turn_off {
            [layer] => Some(layer)
            _ => None
          }
          s
          .expect(r.disabled_by, label="\{r.name} disabled_by")
          .to_equal(expected_disabled)
          // Law 3: flags and replacement pointers agree only with Applied changes.
          s
          .expect(r.overridable, label="\{r.name} overridable")
          .to_equal(applied_ovr)
          s
          .expect(r.trusts_lower_facts, label="\{r.name} trusts_lower_facts")
          .to_equal(applied_tlf)
          s
          .expect(r.replaces, label="\{r.name} replaces")
          .to_equal(applied_replaces)
          s
          .expect(r.replaced_by, label="\{r.name} replaced_by")
          .to_equal(applied_replaced_by)
        }
      })
    },
    count=300,
    max_size=50,
    max_shrinks=200,
    seed=2301,
  )
}

///|
test "law: same layers give identical steps, problems, and counted facts" {
  @expect.for_all(
    (input : StepMergeCase) => {
      let (b1, r1, l1) = input.build_inputs()
      let (b2, r2, l2) = input.build_inputs()
      let a = @packs.RulePlan::merge(b1[:], r1, l1[:])
      let b = @packs.RulePlan::merge(b2[:], r2, l2[:])
      @expect.expect_all(s => {
        let a_all = all_plan_rules(a)
        let b_all = all_plan_rules(b)
        s.expect(a_all.length(), label="rule count").to_equal(b_all.length())
        for i in 0..<a_all.length() {
          s
          .expect(a_all[i].steps(), label="steps for \{a_all[i].name}")
          .to_equal(b_all[i].steps())
          s
          .expect(a_all[i].counted(), label="counted for \{a_all[i].name}")
          .to_equal(b_all[i].counted())
          s
          .expect(
            a_all[i].selector_text(),
            label="selector_text for \{a_all[i].name}",
          )
          .to_equal(b_all[i].selector_text())
          s
          .expect(
            a_all[i].check_text(),
            label="check_text for \{a_all[i].name}",
          )
          .to_equal(b_all[i].check_text())
        }
        s.expect(a.problems(), label="problems").to_equal(b.problems())
      })
    },
    count=200,
    max_size=50,
    max_shrinks=200,
    seed=2302,
  )
}

///|
test "law: each rule has one step for PolicyRoot and one for each lower layer in order" {
  @expect.for_all(
    (input : StepMergeCase) => {
      let (builtin, root, layers) = input.build_inputs()
      let plan = @packs.RulePlan::merge(builtin[:], root, layers[:])
      let expected_layers : Array[@packs.LayerOrigin] = [PolicyRoot]
      for l in layers {
        expected_layers.push(l.origin())
      }
      @expect.expect_all(s => {
        for r in all_plan_rules(plan) {
          let actual_layers = r.steps().iter().map(st => st.layer).collect()
          s
          .expect(actual_layers, label="layer order for \{r.name}")
          .to_equal(expected_layers)
        }
      })
    },
    count=250,
    max_size=50,
    max_shrinks=200,
    seed=2303,
  )
}

///|
test "law: target-side replacement steps exist only when the plan has a distinct target rule" {
  @expect.for_all(
    (input : StepMergeCase) => {
      let (builtin, root, layers) = input.build_inputs()
      let plan = @packs.RulePlan::merge(builtin[:], root, layers[:])
      let all = all_plan_rules(plan)
      let find_in_all = (n : @knowledge.RuleName) => {
        all.iter().find_first(r => r.name == n)
      }
      @expect.expect_all(s => {
        for r in all {
          for step_idx, step in r.steps() {
            for sc in step.changes {
              match sc.change {
                ReplacedBy(asker_name) => {
                  s
                  .expect(
                    asker_name != r.name,
                    label="no self ReplacedBy on \{r.name}",
                  )
                  .to_equal(true)
                  match find_in_all(asker_name) {
                    Some(asker) => {
                      let expected_peer = @packs.StepChange(
                        change=Replaces(r.name),
                        source=sc.source,
                        result=sc.result,
                      )
                      s
                      .expect(
                        asker.steps()[step_idx].changes.contains(expected_peer),
                        label="ReplacedBy on \{r.name} matches Replaces on \{asker_name}",
                      )
                      .to_equal(true)
                    }
                    None =>
                      s
                      .expect(
                        false,
                        label="asker \{asker_name} must be in plan",
                      )
                      .to_equal(true)
                  }
                }
                Replaces(target_name) =>
                  if target_name == r.name {
                    s
                    .expect(sc.result, label="self replacement on \{r.name}")
                    .to_equal(NotApplied(TargetIsSelf))
                    let has_self_target = step.changes
                      .iter()
                      .any(c => c.change == ReplacedBy(r.name))
                    s
                    .expect(
                      has_self_target,
                      label="no target-side step for self \{r.name}",
                    )
                    .to_equal(false)
                  } else {
                    match find_in_all(target_name) {
                      Some(target) => {
                        let expected_peer = @packs.StepChange(
                          change=ReplacedBy(r.name),
                          source=sc.source,
                          result=sc.result,
                        )
                        s
                        .expect(
                          target.steps()[step_idx].changes.contains(
                            expected_peer,
                          ),
                          label="Replaces on \{r.name} matches ReplacedBy on \{target_name}",
                        )
                        .to_equal(true)
                      }
                      None =>
                        s
                        .expect(
                          sc.result,
                          label="absent target \{target_name} for \{r.name}",
                        )
                        .to_equal(NotApplied(TargetAbsent))
                    }
                  }
                _ => ()
              }
            }
          }
        }
      })
    },
    count=300,
    max_size=50,
    max_shrinks=200,
    seed=2304,
  )
}

///|
test "law: a rule of the merge itself always has effective weight zero" {
  @expect.for_all(
    (input : StepMergeCase) => {
      let (builtin, root, layers) = input.build_inputs()
      let plan = @packs.RulePlan::merge(builtin[:], root, layers[:])
      @expect.expect_all(s => {
        s
        .expect(plan.merge_rules().length(), label="six merge rules")
        .to_equal(6)
        for mr in plan.merge_rules() {
          s
          .expect(mr.weight, label="\{mr.name} effective weight is zero")
          .to_equal(@knowledge.Points::zero())
          s
          .expect(mr.weight_layer, label="\{mr.name} weight_layer is None")
          .to_equal(None)
          for step in mr.steps() {
            for sc in step.changes {
              if sc.change is SetWeight(_) {
                s
                .expect(
                  sc.result,
                  label="\{mr.name} SetWeight refused with MergeRuleTakesNoPoints",
                )
                .to_equal(Refused(MergeRuleTakesNoPoints))
              }
            }
          }
        }
      })
    },
    count=300,
    max_size=50,
    max_shrinks=200,
    seed=2305,
  )
}

///|
test "law: a tree matches descendants only at a segment boundary and globstar includes the root" {
  let tree = @packs.TargetSelector::parse("tree:kb").unwrap()
  let glob = @packs.TargetSelector::parse("path:kb/**/note-*.md").unwrap()
  let exact = @packs.TargetSelector::parse("path:kb/note-*.md").unwrap()
  let bundle = @packs.TargetSelector::parse("bundle:kb").unwrap()
  @expect.for_all(
    (input : StepMergeCase) => {
      let folders = "x/".repeat(input.choices.length())
      let suffix = folders + "note-a.md"
      @expect.expect_all(s => {
        s.expect(tree.matches("kb/" + suffix, None, Stray)).to_equal(true)
        s.expect(tree.matches("kb2/" + suffix, None, Stray)).to_equal(false)
        s.expect(glob.matches("kb/" + suffix, None, Stray)).to_equal(true)
        s
        .expect(exact.matches("kb/" + suffix, None, Stray))
        .to_equal(folders.is_empty())
        s.expect(bundle.matches("kb/" + suffix, None, Stray)).to_equal(false)
      })
    },
    count=100,
    max_size=32,
    max_shrinks=50,
    seed=2306,
  )
}
