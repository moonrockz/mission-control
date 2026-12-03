///|
/// Generation choices for a merge: a policy root pack with four rules and up
/// to three layers that change severities and turn rules off. Every case is
/// valid by construction, and shrinking keeps it valid.
#derive(Debug)
priv struct MergeCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for MergeCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for MergeCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn MergeCase::pick(self : MergeCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
let severity_texts : Array[String] = ["error", "warn", "info"]

///|
fn severity_of_index(i : Int32) -> @okf.Severity {
  match i {
    0 => Error
    1 => Warning
    _ => Info
  }
}

///|
fn severity_rank(s : @okf.Severity) -> Int32 {
  match s {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
fn rule_name_of(i : Int32) -> @okf.RuleName {
  @okf.RuleName("rule-\{i}") catch {
    _ => panic()
  }
}

///|
/// The root severity of rule `i`.
fn MergeCase::root_severity(self : MergeCase, i : Int32) -> @okf.Severity {
  severity_of_index(self.pick(i, 3))
}

///|
fn MergeCase::root(self : MergeCase, overridable : Bool) -> @packs.PolicyLayer {
  let rules = Array::makei(4, i => {
    let flag = if overridable && self.pick(i + 40, 2) == 0 {
      "    overridable: true\n"
    } else {
      ""
    }
    "  - name: rule-\{i}\n    severity: \{severity_texts[self.pick(i, 3)]}\n\{flag}    section: S\{i}\n"
  })
  let text = "pack: root\nrules:\n" + rules.join("")
  let origin = @packs.PackOrigin("rules/root.yaml") catch { _ => panic() }
  @packs.PolicyLayer(sources=[PackSource(@packs.PackLoad::read(origin, text))])
}

///|
fn MergeCase::rego_root(
  self : MergeCase,
  overridable : Bool,
) -> @packs.PolicyLayer {
  let rules = Array::makei(4, i => {
    let flag = if overridable && self.pick(i + 40, 2) == 0 {
      "#     overridable: true\n"
    } else {
      ""
    }
    "# METADATA\n# custom:\n#   okf:\n#     rule: rule-\{i}\n#     severity: \{severity_texts[self.pick(i, 3)]}\n\{flag}deny_\{i} contains \"rule \{i}\" if { false }\n\n"
  })
  let text = "package okf.law_root\n\n" + rules.join("")
  let origin = @packs.PackOrigin("rules/root.rego") catch { _ => panic() }
  @packs.PolicyLayer(sources=[
    RegoSource(@packs.RegoPolicyLoad::read(origin, text)),
  ])
}

///|
fn MergeCase::layers(self : MergeCase) -> Array[@packs.Layer] {
  let label = @okf.BundleLabel("design") catch { _ => panic() }
  Array::makei(self.pick(10, 4), j => {
    let base = 11 + j * 9
    let severities = Array::makei(self.pick(base, 3), k => {
      (
        rule_name_of(self.pick(base + 1 + k, 5)),
        severity_of_index(self.pick(base + 4 + k, 3)),
      )
    })
    let disabled = Array::makei(self.pick(base + 7, 2), k => {
      rule_name_of(self.pick(base + 8 + k, 5))
    })
    if self.pick(base + 2, 2) == 0 {
      @packs.Layer::bundle(label, severities~, disabled~)
    } else {
      @packs.Layer::command_line(severities~, disabled~)
    }
  })
}

///|
/// What a plan says about each rule, as comparable values.
fn summary(plan : @packs.RulePlan) -> Array[(String, String, Bool, String)] {
  plan
  .rules()
  .iter()
  .map(r => (r.name.to_string(), r.severity.to_string(), r.active(), r.source))
  .collect()
}

///|
test "law: without overridable rules no layer lowers a root severity or removes a rule" {
  @expect.for_all(
    (input : MergeCase) => {
      let plan = @packs.RulePlan::merge([], input.root(false), input.layers())
      @expect.expect_all(s => {
        for i in 0..<4 {
          guard plan.rule(rule_name_of(i)) is Some(rule) else {
            s.expect(i, label="rule-\{i} is missing").to_equal(-1)
            continue
          }
          s
          .expect(
            severity_rank(rule.severity) <=
            severity_rank(input.root_severity(i)),
            label="rule-\{i} severity",
          )
          .to_equal(true)
          s.expect(rule.active(), label="rule-\{i} active").to_equal(true)
        }
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=2201,
  )
}

///|
test "law: a merge is deterministic" {
  @expect.for_all(
    (input : MergeCase) => {
      let a = @packs.RulePlan::merge(
        [@okf.advisory()],
        input.root(true),
        input.layers(),
      )
      let b = @packs.RulePlan::merge(
        [@okf.advisory()],
        input.root(true),
        input.layers(),
      )
      @expect.expect_all(s => {
        s.expect(summary(a), label="rules").to_equal(summary(b))
        s
        .expect(
          a.issues().iter().map(p => p.1.message).collect(),
          label="findings",
        )
        .to_equal(b.issues().iter().map(p => p.1.message).collect())
      })
    },
    count=200,
    max_size=40,
    max_shrinks=200,
    seed=2202,
  )
}

///|
test "law: an empty layer changes nothing" {
  @expect.for_all(
    (input : MergeCase) => {
      let label = @okf.BundleLabel("design") catch { _ => panic() }
      let layers = input.layers()
      let with_empty = layers +
        [@packs.Layer::bundle(label), @packs.Layer::command_line()]
      let a = @packs.RulePlan::merge([], input.root(true), layers)
      let b = @packs.RulePlan::merge([], input.root(true), with_empty)
      @expect.expect_all(s => {
        s.expect(summary(b), label="rules").to_equal(summary(a))
        s
        .expect(b.issues().length(), label="findings")
        .to_equal(a.issues().length())
      })
    },
    count=200,
    max_size=40,
    max_shrinks=200,
    seed=2203,
  )
}

///|
test "law: without overridable Rego rules no layer lowers a root severity or removes a rule" {
  @expect.for_all(
    (input : MergeCase) => {
      let plan = @packs.RulePlan::merge(
        [],
        input.rego_root(false),
        input.layers(),
      )
      @expect.expect_all(s => {
        for i in 0..<4 {
          guard plan.rule(rule_name_of(i)) is Some(rule) else {
            s.expect(i, label="rule-\{i} is missing").to_equal(-1)
            continue
          }
          s
          .expect(
            severity_rank(rule.severity) <=
            severity_rank(input.root_severity(i)),
            label="rule-\{i} severity",
          )
          .to_equal(true)
          s.expect(rule.active(), label="rule-\{i} active").to_equal(true)
        }
      })
    },
    count=150,
    max_size=40,
    max_shrinks=200,
    seed=2204,
  )
}

///|
test "law: a merge with Rego sources is deterministic" {
  @expect.for_all(
    (input : MergeCase) => {
      let a = @packs.RulePlan::merge(
        [@okf.advisory()],
        input.rego_root(true),
        input.layers(),
      )
      let b = @packs.RulePlan::merge(
        [@okf.advisory()],
        input.rego_root(true),
        input.layers(),
      )
      @expect.expect_all(s => {
        s.expect(summary(a), label="rules").to_equal(summary(b))
        s
        .expect(
          a.issues().iter().map(p => p.1.message).collect(),
          label="findings",
        )
        .to_equal(b.issues().iter().map(p => p.1.message).collect())
      })
    },
    count=100,
    max_size=40,
    max_shrinks=200,
    seed=2205,
  )
}

///|
test "law: an empty layer changes nothing for Rego sources" {
  @expect.for_all(
    (input : MergeCase) => {
      let label = @okf.BundleLabel("design") catch { _ => panic() }
      let layers = input.layers()
      let with_empty = layers +
        [@packs.Layer::bundle(label), @packs.Layer::command_line()]
      let a = @packs.RulePlan::merge([], input.rego_root(true), layers)
      let b = @packs.RulePlan::merge([], input.rego_root(true), with_empty)
      @expect.expect_all(s => {
        s.expect(summary(b), label="rules").to_equal(summary(a))
        s
        .expect(b.issues().length(), label="findings")
        .to_equal(a.issues().length())
      })
    },
    count=100,
    max_size=40,
    max_shrinks=200,
    seed=2206,
  )
}
