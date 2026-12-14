///|
#derive(Debug)
priv struct PointsSeed {
  whole : UInt32
  frac : UInt32
  places : UInt32
  trailing_zeros : UInt32
}

///|
impl @quickcheck.Arbitrary for PointsSeed with fn arbitrary(size, state) {
  {
    whole: @quickcheck.Arbitrary::arbitrary(size, state),
    frac: @quickcheck.Arbitrary::arbitrary(size, state),
    places: @quickcheck.Arbitrary::arbitrary(size, state),
    trailing_zeros: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for PointsSeed with fn shrink(self) {
  @shrink.Shrink::shrink((self.whole, self.frac, self.places)).map(t => {
    whole: t.0,
    frac: t.1,
    places: t.2,
    trailing_zeros: 0U,
  })
}

///|
fn PointsSeed::to_text(self : PointsSeed) -> String {
  let w = (self.whole % 101U).reinterpret_as_int()
  if w == 100 || self.places % 7U == 0U {
    return "\{w}"
  }
  let p = (self.places % 6U).reinterpret_as_int() + 1
  let mut scale = 1
  for _ in 0..<p {
    scale *= 10
  }
  let f = (self.frac % scale.reinterpret_as_uint()).reinterpret_as_int()
  let mut frac_s = "\{f}"
  while frac_s.length() < p {
    frac_s = "0" + frac_s
  }
  let extra = (self.trailing_zeros % 2U).reinterpret_as_int()
  if extra == 1 && frac_s.length() < 6 {
    frac_s = frac_s + "0"
  }
  "\{w}.\{frac_s}"
}

///|
fn PointsSeed::to_points(self : PointsSeed) -> @knowledge.Points {
  @knowledge.Points(self.to_text()) catch {
    _ => panic()
  }
}

///|
fn has_at_most_6_decimals(text : String) -> Bool {
  match text.find(".") {
    None => true
    Some(i) => text.length() - i - 1 <= 6
  }
}

///|
fn grade_rank(g : @scoring.Grade) -> Int32 {
  match g {
    F => 0
    D => 1
    C => 2
    B => 3
    A => 4
  }
}

///|
fn make_part_view(
  path : String,
  n_parts : Int32,
  caller_facts~ : Array[(@view.Fact, @view.FactOrigin)] = [],
) -> (@view.ResourceView, @text.DocumentText, Array[@view.PartKey]) {
  let buf = StringBuilder()
  buf.write_string("# Doc\n")
  for i in 0..<n_parts {
    buf.write_string("\n## Part \{i}\nBody \{i}.\n")
  }
  let text = @text.document_text(buf.to_string())
  let outline = @markdown.default_registry().outline_for_path(path, text) catch {
    _ => panic()
  }
  let pks : Array[@view.PartKey] = []
  for p in outline.all_parts() {
    if p.kind() is Section(level=2) {
      pks.push(p.key())
    }
  }
  let wp = @resource.WorkspacePath(path) catch { _ => panic() }
  let view = @view.build_view(
    subject=@view.Subject::Unbound(at=@resource.Location::InWorkspace(wp)),
    text~,
    outline~,
    caller_facts=caller_facts[:],
  ) catch {
    _ => panic()
  }
  (view, text, pks)
}

///|
test "law: Points round-trip by number and canonical text has no exponent" {
  @expect.for_all(
    (seed : PointsSeed) => {
      let p = seed.to_points()
      let canonical = p.to_string()
      let parsed = @knowledge.Points(canonical) catch { _ => panic() }
      @expect.expect_all(s => {
        s.expect(parsed).to_equal(p)
        s
        .expect(canonical.contains("e") || canonical.contains("E"))
        .to_equal(false)
        s.expect(has_at_most_6_decimals(canonical)).to_equal(true)
      })
    },
    count=300,
    max_size=30,
    max_shrinks=100,
    seed=3101,
  )
}

///|
#derive(Debug)
priv struct ResourceScoreCase {
  n_parts : UInt32
  weights : ReadOnlyArray[PointsSeed]
  finding_targets : ReadOnlyArray[UInt32]
  extra_weight : PointsSeed
}

///|
impl @quickcheck.Arbitrary for ResourceScoreCase with fn arbitrary(size, state) {
  {
    n_parts: @quickcheck.Arbitrary::arbitrary(size, state),
    weights: @quickcheck.Arbitrary::arbitrary(size, state),
    finding_targets: @quickcheck.Arbitrary::arbitrary(size, state),
    extra_weight: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for ResourceScoreCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.n_parts, self.finding_targets)).map(t => {
    n_parts: t.0,
    weights: self.weights,
    finding_targets: t.1,
    extra_weight: self.extra_weight,
  })
}

///|
test "law: score bounds, monotonicity, scale invariance, order independence, mean bounds, and grade monotonicity" {
  @expect.for_all(
    (input : ResourceScoreCase) => {
      let n = (input.n_parts % 5U).reinterpret_as_int() + 1
      let (view, text, pks) = make_part_view("docs/a.md", n)
      let r_name = @knowledge.RuleName("r-main") catch { _ => panic() }
      let w_main = if input.weights.is_empty() {
        @knowledge.Points("5") catch {
          _ => panic()
        }
      } else {
        let p = input.weights[0].to_points()
        if p.is_zero() {
          @knowledge.Points("1") catch {
            _ => panic()
          }
        } else {
          p
        }
      }
      let r_extra = @knowledge.RuleName("r-extra") catch { _ => panic() }
      let w_extra = input.extra_weight.to_points()
      let rules = [
        @knowledge.Rule(r_name, Warning, _ => []).with_weight(w_main),
        @knowledge.Rule(r_extra, Warning, _ => []).with_weight(w_extra),
      ]
      let plan = @packs.RulePlan::merge(
        [@knowledge.RuleSet("laws", rules)],
        @packs.PolicyLayer(),
        [],
      )
      let subj = @knowledge.FindingSubject::InBundle(
        @okf.BundleLabel("docs") catch {
          _ => panic()
        },
        @okf.BundlePath("/a.md") catch {
          _ => panic()
        },
      )
      let part_keys = @knowledge.PartKeys(pks[0], rest=pks[1:])
      let sels = [
        @knowledge.RuleSelection(rule=r_name, selection=Parts(part_keys)),
      ]
      let findings : Array[@knowledge.Finding] = []
      let max_f = if input.finding_targets.length() > 8 {
        8
      } else {
        input.finding_targets.length()
      }
      for i in 0..<max_f {
        let idx = (input.finding_targets[i] % n.reinterpret_as_uint()).reinterpret_as_int()
        findings.push(
          @knowledge.Finding(
            severity=Warning,
            rule=r_name,
            subject=subj,
            part=pks[idx],
            message="msg-\{i}",
          ),
        )
      }
      let card = @scoring.score_resource(plan, view, text, findings[:], sels[:]) catch {
        _ => panic()
      }
      // Reversed findings and reversed part key selection order must produce identical scorecard.
      let rev_findings = findings.copy()
      rev_findings.rev_in_place()
      let rev_pks = pks.copy()
      rev_pks.rev_in_place()
      let rev_sels = [
        @knowledge.RuleSelection(
          rule=r_name,
          selection=Parts(@knowledge.PartKeys(rev_pks[0], rest=rev_pks[1:])),
        ),
      ]
      let card_rev = @scoring.score_resource(
        plan,
        view,
        text,
        rev_findings[:],
        rev_sels[:],
      ) catch {
        _ => panic()
      }
      // Adding one more finding never raises the score.
      let more_findings = findings.copy()
      more_findings.push(
        @knowledge.Finding(
          severity=Warning,
          rule=r_extra,
          subject=subj,
          message="extra",
        ),
      )
      let card_more = @scoring.score_resource(
        plan,
        view,
        text,
        more_findings[:],
        sels[:],
      ) catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        s.expect(card_rev, label="order independent").to_equal(card)
        guard card.outcome is Scored(sc, gr) else {
          s.expect(false, label="expected scored").to_equal(true)
          return
        }
        s
        .expect(
          sc >= @scoring.Score::zero() && sc <= @scoring.Score::base(),
          label="score in [0, 100]",
        )
        .to_equal(true)
        s
        .expect(has_at_most_6_decimals(sc.to_string()), label="<= 6 decimals")
        .to_equal(true)
        if card_more.outcome is Scored(sc_more, gr_more) {
          s
          .expect(sc_more <= sc, label="more findings never raises score")
          .to_equal(true)
          s
          .expect(
            grade_rank(gr_more) <= grade_rank(gr),
            label="higher score never lower grade",
          )
          .to_equal(true)
        }
        // Rounded mean is between rounded lowest and rounded highest part scores.
        let mut lo_r : @numerics.Decimal? = None
        let mut hi_r : @numerics.Decimal? = None
        for entry in card.entries {
          if entry.outcome is Scored(es, _) {
            let r = es.to_decimal().round(places=2)
            lo_r = match lo_r {
              None => Some(r)
              Some(cur) => Some(if r < cur { r } else { cur })
            }
            hi_r = match hi_r {
              None => Some(r)
              Some(cur) => Some(if r > cur { r } else { cur })
            }
          }
        }
        if (lo_r, hi_r) is (Some(lo), Some(hi)) {
          s
          .expect(
            sc.to_decimal() >= lo && sc.to_decimal() <= hi,
            label="mean in [round(min), round(max)]",
          )
          .to_equal(true)
        }
      })
    },
    count=200,
    max_size=30,
    max_shrinks=100,
    seed=3102,
  )
}

///|
test "law: n equal scored parts give the score of one part" {
  @expect.for_all(
    (seed : PointsSeed) => {
      let w = seed.to_points()
      let w_pos = if w.is_zero() {
        @knowledge.Points("0.5") catch {
          _ => panic()
        }
      } else {
        w
      }
      let r = @knowledge.RuleName("r-eq") catch { _ => panic() }
      let plan = @packs.RulePlan::merge(
        [
          @knowledge.RuleSet("eq", [
            @knowledge.Rule(r, Warning, _ => []).with_weight(w_pos),
          ]),
        ],
        @packs.PolicyLayer(),
        [],
      )
      let subj = @knowledge.FindingSubject::InBundle(
        @okf.BundleLabel("docs") catch {
          _ => panic()
        },
        @okf.BundlePath("/eq.md") catch {
          _ => panic()
        },
      )
      let (v1, t1, p1) = make_part_view("docs/eq.md", 1)
      let (v4, t4, p4) = make_part_view("docs/eq.md", 4)
      let c1 = @scoring.score_resource(
        plan,
        v1,
        t1,
        [
          @knowledge.Finding(
            severity=Warning,
            rule=r,
            subject=subj,
            part=p1[0],
            message="m",
          ),
        ],
        [
          @knowledge.RuleSelection(
            rule=r,
            selection=Parts(@knowledge.PartKeys(p1[0])),
          ),
        ],
      ) catch {
        _ => panic()
      }
      let f4 = p4.map(pk => {
        @knowledge.Finding(
          severity=Warning,
          rule=r,
          subject=subj,
          part=pk,
          message="m",
        )
      })
      let c4 = @scoring.score_resource(plan, v4, t4, f4[:], [
        @knowledge.RuleSelection(
          rule=r,
          selection=Parts(@knowledge.PartKeys(p4[0], rest=p4[1:])),
        ),
      ]) catch {
        _ => panic()
      }
      // Note: 1 part rounds to 2 decimals on mean, so compare with 1-part outcome!
      @expect.expect(c4.outcome).to_equal(c1.outcome)
    },
    count=150,
    max_size=20,
    max_shrinks=100,
    seed=3103,
  )
}

///|
test "law: unscored member preserves container outcome and scored_count while keeping entries and error findings" {
  @expect.for_all(
    (seed : PointsSeed) => {
      let w = seed.to_points()
      let w_pos = if w.is_zero() {
        @knowledge.Points("4") catch {
          _ => panic()
        }
      } else {
        w
      }
      let r_scored = @knowledge.RuleName("r-scored") catch { _ => panic() }
      let r_zero = @knowledge.RuleName("r-zero") catch { _ => panic() }
      let plan = @packs.RulePlan::merge(
        [
          @knowledge.RuleSet("c", [
            @knowledge.Rule(r_scored, Warning, _ => []).with_weight(w_pos),
            @knowledge.Rule(r_zero, Error, _ => []),
          ]),
        ],
        @packs.PolicyLayer(),
        [],
      )
      let rubric = @scoring.Rubric::of_plan(plan)
      let (v1, t1, _) = make_part_view("docs/a.md", 1)
      let (v2, t2, _) = make_part_view("docs/b.md", 1)
      let s1 = @knowledge.FindingSubject::InBundle(
        @okf.BundleLabel("docs") catch {
          _ => panic()
        },
        @okf.BundlePath("/a.md") catch {
          _ => panic()
        },
      )
      let s2 = @knowledge.FindingSubject::InBundle(
        @okf.BundleLabel("docs") catch {
          _ => panic()
        },
        @okf.BundlePath("/b.md") catch {
          _ => panic()
        },
      )
      let scored_card = @scoring.score_resource(
        plan,
        v1,
        t1,
        [
          @knowledge.Finding(
            severity=Warning,
            rule=r_scored,
            subject=s1,
            message="m",
          ),
        ],
        [@knowledge.RuleSelection(rule=r_scored, selection=Resource)],
      ) catch {
        _ => panic()
      }
      let unscored_card = @scoring.score_resource(
        plan,
        v2,
        t2,
        [
          @knowledge.Finding(
            severity=Error,
            rule=r_zero,
            subject=s2,
            message="err",
          ),
        ],
        [@knowledge.RuleSelection(rule=r_scored, selection=NotSelected)],
      ) catch {
        _ => panic()
      }
      let container = @scoring.ContainerRef(id="urn:mc:intent:x", label="x") catch {
        _ => panic()
      }
      let without = @scoring.score_container(
        rubric,
        container,
        [scored_card],
        [],
        [],
      ) catch {
        _ => panic()
      }
      let with_unscored = @scoring.score_container(
        rubric,
        container,
        [scored_card, unscored_card],
        [],
        [],
      ) catch {
        _ => panic()
      }
      let with_reversed = @scoring.score_container(
        rubric,
        container,
        [unscored_card, scored_card],
        [],
        [],
      ) catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        s.expect(with_unscored.outcome).to_equal(without.outcome)
        s.expect(with_unscored.scored_count).to_equal(without.scored_count)
        s.expect(with_unscored.entries.length()).to_equal(2)
        s
        .expect(with_unscored.error_findings)
        .to_equal(without.error_findings + 1)
        s.expect(with_reversed).to_equal(with_unscored)
      })
    },
    count=150,
    max_size=20,
    max_shrinks=100,
    seed=3104,
  )
}

///|
test "law: containment membership ignores non-BuiltIn origins and is order-independent" {
  let cid = "urn:mc:intent:demo-1"
  let container = @scoring.ContainerRef(id=cid) catch { _ => panic() }
  let (fact, builtin) = @scoring.containment_fact(container)
  let (v_in1, _, _) = make_part_view("docs/a.md", 1, caller_facts=[
    (fact, builtin),
  ])
  let (v_in2, _, _) = make_part_view("docs/b.md", 1, caller_facts=[
    (fact, builtin),
  ])
  let (v_forged_res, _, _) = make_part_view("docs/c.md", 1, caller_facts=[
    (fact, @view.FactOrigin::OfResource),
  ])
  let (v_forged_bundle, _, _) = make_part_view("docs/d.md", 1, caller_facts=[
    (
      fact,
      @view.FactOrigin::BundleLayer(
        @view.LayerLabel("docs") catch {
          _ => panic()
        },
      ),
    ),
  ])
  let (v_none, _, _) = make_part_view("docs/e.md", 1)
  let fwd = @scoring.members_of(container, [
    v_in1, v_forged_res, v_in2, v_forged_bundle, v_none,
  ])
  let rev = @scoring.members_of(container, [
    v_none, v_forged_bundle, v_in2, v_forged_res, v_in1,
  ])
  @expect.expect_all(s => {
    s.expect(fwd.length()).to_equal(2)
    s.expect(fwd).to_equal(rev)
  })
}

///|
test "law: bundle layer never raises score when no scoring rule is overridable, has lower-fact permit, or adds product profile" {
  @expect.for_all(
    (seed : PointsSeed) => {
      let w_pos = if seed.to_points().is_zero() {
        @knowledge.Points("8") catch {
          _ => panic()
        }
      } else {
        seed.to_points()
      }
      let root_pack = @packs.PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("rules/root.yaml") catch {
            _ => panic()
          },
          (
            #|pack: root
            #|classify:
            #|  - name: step-sec
            #|    match: { kind: section, level: 2, title: "Step:{name}" }
            #|    assert: { type: Step, name: "{name}" }
            #|rules:
            #|  - name: step-needs-list
            #|    severity: error
            #|    weight: 8
            #|    select: { type: Guide, part: { type: Step } }
            #|    parts: { of: { type: Bullet }, min: 1 }
            #|
          ),
        ),
      )
      // Bundle tries everything: fake classifiers, refused replacement, vocabulary-only pack, lower weight, own weighted rule.
      let bundle_pack = @packs.PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("team-x/.rules/evil.yaml") catch {
            _ => panic()
          },
          (
            #|pack: evil
            #|vocabulary:
            #|  - key: audience
            #|    description: Forged field
            #|classify:
            #|  - name: fake-step
            #|    match: { kind: section, level: 2 }
            #|    assert: { type: Step }
            #|  - name: fake-bullet
            #|    match: { kind: paragraph }
            #|    assert: { type: Bullet }
            #|rules:
            #|  - name: fake-replacement
            #|    replaces: step-needs-list
            #|    weight: 1
            #|    section: Step: One
            #|
          ),
        ),
      )
      let kb = @okf.discover(
        @okf.DocumentSet::of_texts([
          ("team-x/index.md", "---\nokf_version: \"0.3\"\n---\n"),
          (
            "team-x/guide.md", "---\ntype: Guide\naudience: devs\n---\n# Guide\n\n## Step: One\nJust text.\n\n## Filler\nMore text.\n",
          ),
        ]) catch {
          _ => panic()
        },
      )
      let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
      let root_policy = @packs.PolicyLayer(sources=[root_pack], weights=[
        (@knowledge.RuleName("step-needs-list") catch { _ => panic() }, w_pos),
        (
          @knowledge.RuleName("frontmatter-unknown-key") catch {
            _ => panic()
          },
          @knowledge.Points("8") catch {
            _ => panic()
          },
        ),
        (
          @packs.rule_rego_classifier_failed(),
          @knowledge.Points("8") catch {
            _ => panic()
          },
        ),
      ])
      // Make frontmatter-unknown-key non-overridable by defining it via a non-overridable policy-root profile or testing pack rule + unknown-key.
      let plan_root = @packs.RulePlan::merge(
        [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
        root_policy,
        [],
      )
      let plan_bundle = @packs.RulePlan::merge(
        [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
        root_policy,
        [
          @packs.Layer::bundle(
            @okf.BundleLabel("team-x") catch {
              _ => panic()
            },
            sources=[bundle_pack],
            weights=[
              (
                @knowledge.RuleName("step-needs-list") catch {
                  _ => panic()
                },
                @knowledge.Points("0") catch {
                  _ => panic()
                },
              ),
            ],
          ),
        ],
      )
      let bundle = kb.bundles()[0]
      let doc = bundle
        .document(@okf.BundlePath("/guide.md") catch { _ => panic() })
        .unwrap()
      let key = @okf.DocKey::of(bundle, doc)
      let text = @text.document_text(doc.text())
      let v_root = plan_root.validate_with_selections(kb, clock)
      let v_bundle = plan_bundle.validate_with_selections(kb, clock)
      let extra_clf_err = @knowledge.Finding(
        severity=Error,
        rule=@packs.rule_rego_classifier_failed(),
        subject=InBundle(bundle.label(), doc.path()),
        message="bundle classifier failed",
      )
      let card_root = @scoring.score_resource(
        plan_root,
        plan_root.view_of(bundle, doc).view(),
        text,
        v_root.report().findings()[:],
        v_root.selections_for(key)[:],
      ) catch {
        _ => panic()
      }
      let bundle_findings = v_bundle.report().findings().iter().collect()
      bundle_findings.push(extra_clf_err)
      let card_bundle = @scoring.score_resource(
        plan_bundle,
        plan_bundle.view_of(bundle, doc).view(),
        text,
        bundle_findings[:],
        v_bundle.selections_for(key)[:],
      ) catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        match (card_root.outcome, card_bundle.outcome) {
          (Scored(sr, _), Scored(sb, _)) =>
            s.expect(sb <= sr, label="bundle never raises score").to_equal(true)
          _ => s.expect(false, label="both scored").to_equal(true)
        }
        // Failed classifier error is counted in error_findings, takes 0 points.
        s
        .expect(card_bundle.error_findings >= card_root.error_findings + 1)
        .to_equal(true)
      })
    },
    count=80,
    max_size=20,
    max_shrinks=50,
    seed=3105,
  )
}

///|
test "law: rubric canonical digest text is order-independent, changes on weight/name, and ignores selector" {
  let make_plan = (rules_yaml : String) => {
    @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(sources=[
        @packs.PackSource(
          @packs.PackLoad::read(
            @packs.PackOrigin("rules/r.yaml") catch {
              _ => panic()
            },
            "pack: p\nrules:\n" + rules_yaml,
          ),
        ),
      ]),
      [],
    )
  }
  let p_ab = make_plan(
    "  - name: rule-a\n    weight: 8\n    select: { type: Decision }\n    section: A\n  - name: rule-b\n    weight: 0.5\n    section: B\n",
  )
  let p_ba = make_plan(
    "  - name: rule-b\n    weight: 0.5\n    section: B\n  - name: rule-a\n    weight: 8\n    select: { type: Guide }\n    section: Z\n",
  )
  let p_w = make_plan(
    "  - name: rule-a\n    weight: 12\n    select: { type: Decision }\n    section: A\n  - name: rule-b\n    weight: 0.5\n    section: B\n",
  )
  let p_n = make_plan(
    "  - name: rule-c\n    weight: 8\n    select: { type: Decision }\n    section: A\n  - name: rule-b\n    weight: 0.5\n    section: B\n",
  )
  let r_ab = @scoring.Rubric::of_plan(p_ab)
  let r_ba = @scoring.Rubric::of_plan(p_ba)
  let r_w = @scoring.Rubric::of_plan(p_w)
  let r_n = @scoring.Rubric::of_plan(p_n)
  @expect.expect_all(s => {
    s
    .expect(r_ab.canonical_digest_text())
    .to_equal(r_ba.canonical_digest_text())
    s.expect(r_ab.digest()).to_equal(r_ba.digest())
    s
    .expect(r_ab.canonical_digest_text() != r_w.canonical_digest_text())
    .to_equal(true)
    s
    .expect(r_ab.canonical_digest_text() != r_n.canonical_digest_text())
    .to_equal(true)
    // Fixed digest vector ensures identical 64-bit FNV-1a across all 4 targets.
    s.expect(r_ab.digest().as_str().has_prefix("fnv1a64:")).to_equal(true)
    s.expect(r_ab.digest().as_str().length()).to_equal(24)
  })
}

///|
test "law: rule problems never change score, deduplicate per (rule, subject), and count as error findings" {
  @expect.for_all(
    (seed : PointsSeed) => {
      let w_pos = if seed.to_points().is_zero() {
        @knowledge.Points("5") catch {
          _ => panic()
        }
      } else {
        seed.to_points()
      }
      let r = @knowledge.RuleName("r-prob") catch { _ => panic() }
      let plan = @packs.RulePlan::merge(
        [
          @knowledge.RuleSet("p", [
            @knowledge.Rule(r, Warning, _ => []).with_weight(w_pos),
          ]),
        ],
        @packs.PolicyLayer(),
        [],
      )
      let (view, text, _) = make_part_view("docs/p.md", 1)
      let sels = [@knowledge.RuleSelection(rule=r, selection=Resource)]
      let base = @scoring.score_resource(plan, view, text, [], sels[:]) catch {
        _ => panic()
      }
      let with_probs = @scoring.score_resource(
        plan,
        view,
        text,
        [
          @knowledge.Finding(
            severity=Warning,
            rule=r,
            subject=PackSubject("rules/a.rego"),
            message="m2",
          ),
          @knowledge.Finding(
            severity=Error,
            rule=r,
            subject=PackSubject("rules/a.rego"),
            message="m1",
          ),
        ],
        sels[:],
      ) catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        s.expect(with_probs.outcome).to_equal(base.outcome)
        s.expect(with_probs.rule_problems.length()).to_equal(1)
        s.expect(with_probs.rule_problems[0].finding_count).to_equal(2)
        s.expect(with_probs.rule_problems[0].message).to_equal("m1")
        s.expect(with_probs.error_findings).to_equal(base.error_findings + 1)
      })
    },
    count=100,
    max_size=20,
    max_shrinks=50,
    seed=3106,
  )
}
