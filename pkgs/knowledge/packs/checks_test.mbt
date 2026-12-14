///|
fn knowledge(files : Array[(String, String)]) -> @okf.Knowledge raise {
  @okf.discover(
    @okf.DocumentSet::of_texts(
      [("index.md", "---\nokf_version: \"0.3\"\n---\n")] + files,
    ),
  )
}

///|
fn decision(fields : String, body~ : String = "") -> String {
  "---\ntype: Decision\n" + fields + "---\n" + body
}

///|
/// The findings of the pack rules, as `rule path` texts.
fn pack_findings(
  pack_text : String,
  files : Array[(String, String)],
) -> Array[String] raise {
  let pack = @packs.RulePack(origin(), pack_text)
  let report = @knowledge.validate(
    knowledge(files),
    [],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[pack.profile()],
  )
  let names = pack.rules().iter().map(r => r.name()).collect()
  report
  .findings()
  .iter()
  .filter(f => names.contains(f.rule))
  .map(f => "\{f.rule} \{f.subject.path_text().unwrap_or("")}")
  .collect()
}

///|
test "required fields: one finding for each missing field" {
  let found = pack_findings(
    one_rule(
      "    severity: error\n    select: { type: Decision }\n    require: { fields: [owner, status] }\n",
    ),
    [
      ("decisions/0001.md", decision("status: accepted\n")),
      ("decisions/0002.md", decision("status: accepted\nowner: platform\n")),
      ("decisions/0003.md", decision("owner: \"\"\n")),
      ("notes/n.md", "---\ntype: Note\n---\n"),
    ],
  )
  assert_eq(found, [
    "r /decisions/0001.md", "r /decisions/0003.md", "r /decisions/0003.md",
  ])
}

///|
test "allowed values ignore letter case" {
  let found = pack_findings(
    one_rule(
      "    select: { type: Decision }\n    field: status\n    one-of: [proposed, accepted]\n",
    ),
    [
      ("a.md", decision("status: Accepted\n")),
      ("b.md", decision("status: rejected\n")),
      ("c.md", decision("")),
    ],
  )
  assert_eq(found, ["r /b.md"])
}

///|
test "required links count the matching documents" {
  let rule = one_rule(
    "    select: { type: Decision }\n    links: { to: { type: Intent }, min: 1, max: 1 }\n",
  )
  let found = pack_findings(rule, [
    ("intents/i1.md", "---\ntype: Intent\n---\n"),
    ("intents/i2.md", "---\ntype: Intent\n---\n"),
    ("notes/n.md", "---\ntype: Note\n---\n"),
    ("none.md", decision("", body="See [note](/notes/n.md).\n")),
    (
      "one.md",
      decision(
        "",
        body="See [i1](/intents/i1.md) and [again](/intents/i1.md).\n",
      ),
    ),
    (
      "two.md",
      decision("", body="See [i1](/intents/i1.md) and [i2](/intents/i2.md).\n"),
    ),
  ])
  assert_eq(found, ["r /none.md", "r /two.md"])
}

///|
test "unique values report every document of a group" {
  let found = pack_findings(
    one_rule("    select: { type: Decision }\n    unique: title\n"),
    [
      ("a.md", decision("title: Use YAML\n")),
      ("b.md", decision("title: use yaml\n")),
      ("c.md", decision("title: Use TOML\n")),
    ],
  )
  assert_eq(found, ["r /a.md", "r /b.md"])
}

///|
test "required sections" {
  let found = pack_findings(
    one_rule("    select: { type: Decision }\n    section: Consequences\n"),
    [
      ("a.md", decision("", body="# A\n\n## Consequences\n\nNone.\n")),
      ("b.md", decision("", body="# B\n\n## Context\n")),
    ],
  )
  assert_eq(found, ["r /b.md"])
}

///|
test "a rule without a selector applies to every concept" {
  let found = pack_findings(one_rule("    section: Context\n"), [
    ("a.md", decision("")),
    ("n.md", "---\ntype: Note\n---\n"),
    ("readme.md", "No frontmatter.\n"),
  ])
  assert_eq(found, ["r /a.md", "r /n.md"])
}

///|
test "a pack vocabulary key is known" {
  let pack = @packs.RulePack(origin(), example)
  let files = [
    ("decisions/0001.md", decision("owner: platform\nstatus: accepted\n")),
  ]
  let unknown = (profiles : Array[&@knowledge.Profile]) => {
    @knowledge.validate(
      knowledge(files),
      [@knowledge.advisory()],
      @okf.FixedClock(@okf.Instant::of_millis(0L)),
      profiles~,
    )
    .findings()
    .iter()
    .any(f => {
      f.rule.to_string() == "frontmatter-unknown-key" &&
      f.message.contains("owner")
    })
  }
  assert_true(unknown([]))
  assert_false(unknown([pack.profile()]))
}

///|
test "a value repeated in one document is not a duplicate" {
  let found = pack_findings(
    one_rule("    select: { type: Decision }\n    unique: tags\n"),
    [
      ("a.md", decision("tags: [Auth, auth]\n")),
      ("b.md", decision("tags: [other]\n")),
    ],
  )
  assert_eq(found, [])
}

///|
test "a bundle layer rule selects only from its bundle" {
  let k = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("design/a.md", decision("title: X\n")),
      ("ops/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("ops/b.md", decision("title: X\n")),
    ]),
  )
  let pack = @packs.PackLoad::read(
    origin(),
    one_rule("    select: { type: Decision }\n    unique: title\n"),
  )
  let design = @okf.BundleLabel("design")
  let plan = @packs.RulePlan::merge([], @packs.PolicyLayer(), [
    @packs.Layer::bundle(design, sources=[PackSource(pack)]),
  ])
  let report = @knowledge.validate(
    k,
    plan.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=plan.profiles(),
  )
  assert_eq(report.of_rule(@knowledge.RuleName("r")).length(), 0)
  // The same pack in the configuration sees both bundles.
  let root = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[PackSource(pack)]),
    [],
  )
  let both = @knowledge.validate(
    k,
    root.rule_sets(),
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=root.profiles(),
  )
  let messages = both.of_rule(@knowledge.RuleName("r")).map(f => f.message)
  assert_eq(messages.length(), 2)
  assert_true(messages[0].contains("ops:/b.md"))
}
