///|
let tested_pack : String =
  #|pack: tested
  #|rules:
  #|  - name: decision-needs-owner
  #|    description: Each decision names its owner.
  #|    severity: error
  #|    select: { type: Decision }
  #|    require: { fields: [owner] }
  #|tests:
  #|  - fixture: fixtures/missing-owner
  #|    expect:
  #|      - { rule: decision-needs-owner, path: /a.md }
  #|  - fixture: fixtures/missing-owner
  #|    expect:
  #|      - { rule: decision-needs-owner, path: /b.md }
  #|

///|
let fixture_files : Array[(String, String)] = [
  (
    "w/rules/fixtures/missing-owner/index.md", "---\nokf_version: \"0.3\"\n---\n",
  ),
  ("w/rules/fixtures/missing-owner/a.md", "---\ntype: Decision\n---\n"),
]

///|
async fn run(
  args : Array[String],
  files~ : Array[(String, String)] = decisions,
) -> @command.Outcome {
  @command.execute(args, host(files~))
}

///|
async test "rules list: the built-in and pack rules with their sources" {
  let files = decisions + [("w/rules/house.yaml", owner_pack)]
  let outcome = run(
    [
      "kb", "rules", "list", "docs", "--use", "rules/house.yaml", "--format", "jsonl",
    ],
    files~,
  )
  assert_eq(outcome.exit.to_int(), 0)
  let rules = records(outcome).filter_map(r => {
    if r is Rule(rule) {
      Some(rule)
    } else {
      None
    }
  })
  guard rules
    .iter()
    .find_first(r => r.name.to_string() == "concept-missing-title")
    is Some(title) else {
    fail("no advisory rule")
  }
  inspect(title.source, content="okf-advisory")
  guard rules
    .iter()
    .find_first(r => r.name.to_string() == "decision-needs-owner")
    is Some(owner) else {
    fail("no pack rule")
  }
  inspect(owner.source, content="rules/house.yaml")
  assert_eq(owner.severity, Error)
  inspect(owner.layer, content="default")
}

///|
async test "rules list follows the command-line layer" {
  let outcome = run([
    "kb", "rules", "list", "docs", "--severity", "link-broken=error", "--skip", "concept-missing-title",
    "--format", "jsonl",
  ])
  let rules = records(outcome).filter_map(r => {
    if r is Rule(rule) {
      Some(rule)
    } else {
      None
    }
  })
  guard rules.iter().find_first(r => r.name.to_string() == "link-broken")
    is Some(broken) else {
    fail("no link-broken")
  }
  assert_eq(broken.severity, Error)
  inspect(broken.layer, content="command line")
  // The advisory rules are overridable, so the flag turns this one off.
  assert_false(
    rules.iter().any(r => r.name.to_string() == "concept-missing-title"),
  )
}

///|
async test "rules show: a replaced rule and an unknown rule" {
  let index = "---\nokf_version: \"0.3\"\ntitle: Design\ndescription: D\nx-mission-control:\n  use: [.rules/design.yaml]\n---\n"
  let design = "pack: design\nrules:\n  - name: design-decision-needs-owner\n    replaces: decision-needs-owner\n    select: { type: Decision }\n    require: { fields: [owner, reviewer] }\n"
  let files = [
    (
      "w/mission-control.yaml", "kb:\n  use: [./rules/house.yaml]\n  overridable: [decision-needs-owner]\n",
    ),
    ("w/rules/house.yaml", owner_pack),
    ("w/docs/index.md", index),
    ("w/docs/.rules/design.yaml", design),
    decisions[1],
  ]
  let shown = run(
    ["kb", "rules", "show", "design-decision-needs-owner", "docs"],
    files~,
  )
  assert_eq(shown.exit.to_int(), 0)
  let text = stdout(shown).join("\n")
  assert_true(text.contains("replaces: decision-needs-owner"))
  assert_true(text.contains("defined by the bundle docs"))
  let old = run(["kb", "rules", "show", "decision-needs-owner", "docs"], files~)
  assert_true(
    stdout(old).join("\n").contains("replaced by: design-decision-needs-owner"),
  )
  let unknown = run(["kb", "rules", "show", "no-such-rule", "docs"], files~)
  assert_eq(unknown.exit.to_int(), 1)
  assert_true(stderr(unknown)[0].contains("no-such-rule"))
}

///|
async test "rules check: valid and invalid packs" {
  let files = [
    ("w/rules/good.yaml", owner_pack),
    (
      "w/rules/bad.yaml", "pack: bad\nrules:\n  - name: Decision_Owner\n    section: A\n",
    ),
  ]
  let good = run(["kb", "rules", "check", "rules/good.yaml"], files~)
  assert_eq(good.exit.to_int(), 0)
  assert_eq(stdout(good), [])
  let bad = run(
    [
      "kb", "rules", "check", "rules/good.yaml", "rules/bad.yaml", "--format", "jsonl",
    ],
    files~,
  )
  assert_eq(bad.exit.to_int(), 1)
  guard records(bad) is [Finding(f)] else { fail("one finding") }
  inspect(f.rule, content="rule-pack-invalid")
  assert_eq(f.subject, Pack("rules/bad.yaml"))
  assert_eq(f.line, Some(3))
}

///|
async test "rules check: the packs of the configuration when no pack is given" {
  let files = [
    ("w/mission-control.yaml", "kb:\n  use: [openspec, ./rules/bad.yaml]\n"),
    ("w/rules/bad.yaml", "pack: bad\nrules: oops\n"),
  ]
  let outcome = run(["kb", "rules", "check"], files~)
  assert_eq(outcome.exit.to_int(), 1)
  assert_true(
    stdout(outcome)[0].has_prefix("rules/bad.yaml:2: error rule-pack-invalid"),
  )
}

///|
async test "rules test: a passing and a failing test case" {
  let files = fixture_files + [("w/rules/tested.yaml", tested_pack)]
  let outcome = run(
    ["kb", "rules", "test", "rules/tested.yaml", "--format", "jsonl"],
    files~,
  )
  assert_eq(outcome.exit.to_int(), 1)
  let tests = records(outcome).filter_map(r => {
    if r is Test(t) {
      Some(t)
    } else {
      None
    }
  })
  assert_eq(tests.length(), 2)
  assert_true(tests[0].passed())
  assert_false(tests[1].passed())
  assert_eq(tests[1].missing.map(e => e.path.to_string()), ["/b.md"])
  assert_eq(tests[1].unexpected.map(e => e.path.to_string()), ["/a.md"])
  let text = run(["kb", "rules", "test", "rules/tested.yaml"], files~)
  assert_true(
    stdout(text).join("\n").contains("  unexpected: decision-needs-owner /a.md"),
  )
  assert_eq(stderr(text), ["2 test cases, 1 failed"])
}

///|
async test "profiles list and show" {
  let list = run(["kb", "profiles", "list", "--format", "jsonl"])
  guard records(list) is [Profile(p1), Profile(p2), Profile(p3)] else {
    fail("three profiles")
  }
  inspect(p1.name, content="openspec")
  assert_true(p1.rules.length() > 0)
  inspect(p2.name, content="product")
  assert_true(p2.keys.contains("versioning_strategy"))
  assert_true(p2.keys.contains("archived"))
  assert_true(p2.keys.contains("source_paths"))
  assert_eq(p2.rules.length(), 12)
  inspect(p3.name, content="planning")
  assert_true(p3.keys.contains("milestones"))
  assert_true(p3.keys.contains("maps_to"))
  assert_eq(p3.rules.length(), 8)
  let show = run(["kb", "profiles", "show", "openspec"])
  assert_true(stdout(show)[0].has_prefix("openspec"))
  assert_true(stdout(show).join("\n").contains("rules: "))
  let show_prod = run(["kb", "profiles", "show", "product"])
  assert_true(stdout(show_prod)[0].has_prefix("product"))
  assert_true(stdout(show_prod).join("\n").contains("product-missing-charter"))
  let unknown = run(["kb", "profiles", "show", "nope"])
  assert_eq(unknown.exit.to_int(), 1)
  assert_true(stderr(unknown)[0].contains("nope"))
}

///|
async test "rules test: a fixture that cannot be read fails the test case" {
  let pack = "pack: p\nrules:\n  - name: r\n    section: A\ntests:\n  - fixture: fixtures/none\n"
  let outcome = run(
    ["kb", "rules", "test", "rules/p.yaml", "--format", "jsonl"],
    files=[("w/rules/p.yaml", pack)],
  )
  assert_eq(outcome.exit.to_int(), 1)
  guard records(outcome) is [Test(t)] else { fail("one test record") }
  assert_false(t.passed())
  assert_true(t.error is Some(_))
  let text = run(["kb", "rules", "test", "rules/p.yaml"], files=[
    ("w/rules/p.yaml", pack),
  ])
  assert_eq(stderr(text).last(), Some("1 test case, 1 failed"))
}

///|
async test "rules check without packs: bundle packs and a broken configuration" {
  let index = "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [.rules/bad.yaml]\n---\n"
  let files = [
    ("w/docs/index.md", index),
    ("w/docs/.rules/bad.yaml", "pack: bad\nrules: oops\n"),
  ]
  let outcome = run(["kb", "rules", "check", "--format", "jsonl"], files~)
  assert_eq(outcome.exit.to_int(), 1)
  guard records(outcome) is [Finding(f)] else { fail("one finding") }
  assert_eq(f.subject, Pack("docs/.rules/bad.yaml"))
  let broken = run(["kb", "rules", "check"], files=[
    ("w/mission-control.yaml", "kb: [x\n"),
  ])
  assert_eq(broken.exit.to_int(), 1)
  assert_true(stderr(broken)[0].contains("cannot read the configuration"))
}

///|
async test "rules list, show, check and test support standalone .rego policies" {
  let rego_test_file =
    #|package okf.decisions_test
    #|
    #|import data.okf.decisions
    #|
    #|test_missing_owner_detected if {
    #|  res := decisions.deny with input as {
    #|    "documents": [{"bundle": "docs", "path": "/a.md", "type": "Decision", "fields": {}}],
    #|  }
    #|  count(res) == 1
    #|}
    #|
    #|todo_test_future_check if {
    #|  false
    #|}
    #|
  let files = decisions +
    [
      ("w/rules/decisions.rego", sample_rego_policy),
      ("w/rules/decisions_test.rego", rego_test_file),
      ("w/rules/bad.rego", "package bad\ndeny if {\n"),
    ]

  // kb rules list includes exported Rego rule
  let listed = run(
    [
      "kb", "rules", "list", "docs", "--use", "rules/decisions.rego", "--format",
      "jsonl",
    ],
    files~,
  )
  assert_eq(listed.exit.to_int(), 0)
  assert_true(
    records(listed)
    .iter()
    .any(r => {
      match r {
        Rule(rule) =>
          rule.name.to_string() == "decision-needs-owner" &&
          rule.source == "rules/decisions.rego"
        _ => false
      }
    }),
  )

  // kb rules check passes on valid .rego and fails with rule-pack-invalid on bad.rego
  let ok_check = run(["kb", "rules", "check", "rules/decisions.rego"], files~)
  assert_eq(ok_check.exit.to_int(), 0)
  let bad_check = run(
    ["kb", "rules", "check", "rules/bad.rego", "--format", "jsonl"],
    files~,
  )
  assert_eq(bad_check.exit.to_int(), 1)
  guard records(bad_check) is [Finding(f)] else { fail("expected one finding") }
  assert_eq(f.rule.to_string(), "rule-pack-invalid")
  assert_eq(f.subject, Pack("rules/bad.rego"))

  // kb rules test runs adjacent decisions_test.rego via @rego.run_tests
  let tested = run(
    ["kb", "rules", "test", "rules/decisions.rego", "--format", "jsonl"],
    files~,
  )
  assert_eq(tested.exit.to_int(), 0)
  let test_recs = records(tested).filter_map(r => {
    if r is Test(t) {
      Some(t)
    } else {
      None
    }
  })
  assert_eq(test_recs.length(), 2)
  assert_true(test_recs.iter().all(t => t.passed()))
}

///|
async test "rules check: standalone classifier-only .rego passes and mixed rule+classifier fails" {
  let classifier_only =
    #|package okf.risk
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     classifier: decision-risk
    #|facts contains {"part": p.key, "key": "type", "value": "Risk"} if {
    #|  some p in input.parts
    #|  p.kind == "quote"
    #|}
    #|
  let mixed_rego =
    #|package okf.mixed
    #|
    #|# METADATA
    #|# custom:
    #|#   okf:
    #|#     rule: decision-needs-owner
    #|#     classifier: decision-risk
    #|deny contains "bad" if { true }
    #|
  let files = [
    ("w/rules/risk.rego", classifier_only),
    ("w/rules/mixed.rego", mixed_rego),
  ]
  let ok = run(["kb", "rules", "check", "rules/risk.rego"], files~)
  assert_eq(ok.exit.to_int(), 0)
  assert_eq(stdout(ok), [])

  let mixed = run(
    ["kb", "rules", "check", "rules/mixed.rego", "--format", "jsonl"],
    files~,
  )
  assert_eq(mixed.exit.to_int(), 1)
  guard records(mixed) is [Finding(f)] else { fail("expected one finding") }
  assert_eq(f.rule.to_string(), "rule-pack-invalid")
  assert_eq(f.subject, Pack("rules/mixed.rego"))
  assert_true(f.message.contains("custom.okf.classifier"))
}
