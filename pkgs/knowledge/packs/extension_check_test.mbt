// The extension check of a rule pack: the scenarios of the capability
// `okf/extension-checks` with a test double for the call port.

///|
/// A pattern classifier that gives each paragraph of a release note the type
/// `Fix`.
let tc_classify : String =
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|

///|
/// The rule of the example.
let tc_rule : String =
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// The rule pack of the example: `rules/notes.yaml` of the policy root.
let tc_notes_pack : String = "pack: team-notes\n" +
  tc_classify +
  "rules:\n" +
  tc_rule

///|
/// The release note of the example. The part `0.0` starts on line 6 and the
/// part `0.1` starts on line 8.
let tc_release_note : String =
  #|---
  #|type: Release Note
  #|---
  #|## Fixes
  #|
  #|PAY-1042 No crash on start.
  #|
  #|Faster start of the app.
  #|

///|
/// A release note in which the part `0.0` has the lines 6 to 9.
let tc_long_note : String =
  #|---
  #|type: Release Note
  #|---
  #|## Fixes
  #|
  #|PAY-1042 No crash on start
  #|of the app, also when
  #|the disk is full or
  #|the network is slow.
  #|
  #|Faster start of the app.
  #|

///|
/// The reply of the example.
let tc_example_reply : String =
  #|{"findings":[{"part":"0.0","message":"PAY-1042 is still open","hint":"Close the ticket or move the fix.","points":"2"},{"part":"0.1","message":"the fix names no ticket"}]}

///|
/// The name of the rule of the example.
fn tc_rule_name() -> @knowledge.RuleName {
  rp_rule("release-note-fix-has-ticket")
}

///|
/// The guest of the example, as a function of its request: a target that
/// starts with the open ticket `PAY-1042` gets a finding with 2 points, and a
/// target that starts with no ticket gets a finding without points.
fn tc_guest(request : String) -> String {
  let json = tf_json(request)
  let view = tf_field(json, "view")
  let lines = tf_items(tf_field(view, "lines"))
  let parts = tf_items(tf_field(view, "parts"))
  let findings : Array[String] = []
  for target in tf_items(tf_field(json, "targets")) {
    let key = tf_text(target)
    guard parts.iter().find_first(part => tf_text(tf_field(part, "key")) == key)
      is Some(part) else {
      continue
    }
    let start = tf_int(tf_field(part, "start"))
    guard lines
      .iter()
      .find_first(line => tf_int(tf_field(line, "start")) == start)
      is Some(line) else {
      continue
    }
    let text = tf_text(tf_field(line, "text"))
    if !tf_starts_with_ticket(text) {
      findings.push(
        "{\"part\":\"\{key}\",\"message\":\"the fix names no ticket\"}",
      )
    } else if text.has_prefix("PAY-1042") {
      findings.push(
        "{\"part\":\"\{key}\",\"message\":\"PAY-1042 is still open\",\"hint\":\"Close the ticket or move the fix.\",\"points\":\"2\"}",
      )
    }
  }
  "{\"findings\":[" + findings.join(",") + "]}"
}

///|
/// A source that declares `team-checks`, with the guest of the example.
fn tc_source(
  answer~ : (Int32, String) -> String raise @extension.ExtensionCallError = (
    _,
    request,
  ) => tc_guest(request),
  unavailable? : @extension.UnavailableReason,
) -> FactsSource {
  FactsSource::new(names=["team-checks"], answer~, unavailable?)
}

///|
/// A source whose guest gives one fixed reply.
fn tc_fixed(reply : String) -> FactsSource {
  tc_source(answer=(_, _) => reply)
}

///|
/// A rule plan with the policy layer and the layers that the caller gives.
fn tc_plan(
  source : FactsSource,
  policy~ : @packs.PolicyLayer = @packs.PolicyLayer(sources=[
    tf_pack("rules/notes.yaml", tc_notes_pack),
  ]),
  layers~ : Array[@packs.Layer] = [],
  scope? : Array[@okf.BundleLabel],
) -> @packs.RulePlan {
  @packs.RulePlan::merge(
    [],
    policy,
    layers,
    extensions=source.source(),
    scope?=scope.map(labels => labels[:]),
  )
}

///|
/// A knowledge with the bundle `notes` and the release notes that the caller
/// gives.
fn tc_kb(docs : Array[(String, String)]) -> @okf.Knowledge raise {
  rp_knowledge([("notes", docs)])
}

///|
fn tc_subject(subject : @knowledge.FindingSubject) -> String {
  match subject {
    InBundle(label, path) => "\{label}:\{path}"
    PackSubject(path) => "pack \{path}"
    Stray(_) => "stray"
    ProfileSubject(name) => "profile \{name}"
    ConfigSubject => "config"
  }
}

///|
/// One finding as a line of text: the severity, the subject, the line, the
/// part, the message, the hint and the points.
fn tc_row(finding : @knowledge.Finding) -> String {
  let severity = match finding.severity {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
  let line = match finding.line {
    Some(line) => line.to_string()
    None => "-"
  }
  let part = match finding.part {
    Some(part) => part.as_str()
    None => "-"
  }
  let hint = finding.hint.unwrap_or("-")
  let points = match finding.points {
    Some(points) => points.to_string()
    None => "-"
  }
  "\{severity} \{tc_subject(finding.subject)} line \{line} part \{part}: \{finding.message} | \{hint} | \{points}"
}

///|
/// The findings of the rule of the example in a report, as lines of text.
fn tc_rows(report : @knowledge.Report) -> Array[String] {
  report.of_rule(tc_rule_name()).map(tc_row)
}

///|
/// The two findings of the example for the release note at `path`.
fn tc_example_rows(path : String) -> Array[String] {
  [
    "warning notes:\{path} line 6 part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2",
    "warning notes:\{path} line 8 part 0.1: the fix names no ticket | - | -",
  ]
}

///|
/// The path of the release note that a request is for, from the ticket of
/// its first fix.
fn tc_request_keys(log : Array[String], keys : Array[String]) -> Array[String] {
  log.map(request => {
    keys.iter().find_first(key => request.contains(key)).unwrap_or("")
  })
}

///|
/// The outline and the text of one document, with the classifiers of the
/// example and no extension.
fn tc_outline(text : String) -> (@view.Outline, @text.DocumentText) raise {
  let kb = tc_kb([("releases/1.5.md", text)])
  let plan = tf_plan(FactsSource::new(), root=[])
  let bundle = rp_bundle(kb, "notes")
  let doc = rp_doc(bundle, "/releases/1.5.md")
  (plan.view_of(bundle, doc).view().outline(), @text.document_text(doc.text()))
}

///|
fn tc_keys(keys : Array[String]) -> Array[@view.PartKey] {
  keys.map(key => @view.PartKey(key) catch { _ => abort("valid part key") })
}

///|
/// One finding object of a valid reply, as a line of text.
fn tc_finding_row(finding : @packs.CheckFinding) -> String {
  let line = match finding.line {
    Some(line) => line.to_string()
    None => "-"
  }
  let part = match finding.part {
    Some(part) => part.as_str()
    None => "-"
  }
  let hint = finding.hint.unwrap_or("-")
  let points = match finding.points {
    Some(points) => points.to_string()
    None => "-"
  }
  "line \{line} part \{part}: \{finding.message} | \{hint} | \{points}"
}

///|
/// Reads a reply for the release note of the example: the findings as lines
/// of text, or the cause of the refusal. `targets` is `None` for a rule
/// without a part selector.
fn tc_read(
  reply : BytesView,
  note~ : String = tc_release_note,
  targets~ : Array[String]? = Some(["0.0", "0.1"]),
) -> Result[Array[String], String] raise {
  let (outline, text) = tc_outline(note)
  let keys = targets.map(tc_keys)
  try
    @packs.read_check_reply(
      reply,
      outline,
      text,
      targets?=keys.map(keys => keys[:]),
    )
  catch {
    error => Err(error.message())
  } noraise {
    findings => Ok(findings.iter().map(tc_finding_row).collect())
  }
}

///|
fn tc_read_text(
  reply : String,
  note~ : String = tc_release_note,
  targets~ : Array[String]? = Some(["0.0", "0.1"]),
) -> Result[Array[String], String] raise {
  tc_read(@utf8.encode(reply), note~, targets~)
}

///|
test "Extension check export: the name of the export is check_v1" {
  @expect.expect_all(s => {
    s.expect(@packs.check_export().as_str()).to_equal("check_v1")
    s.expect(@packs.admission_max_extension_checks).to_equal(64)
    s.expect(@packs.check_reply_max_findings).to_equal(10000)
    s.expect(@packs.check_text_max_code_points).to_equal(2000)
  })
}

///|
test "Extension check of a pack rule: rule of the example" {
  let pack = @packs.RulePack(rp_origin("rules/notes.yaml"), tc_notes_pack)
  @expect.expect_all(s => {
    s
    .expect(pack.rules().map(rule => rule.name().to_string()))
    .to_equal(["release-note-fix-has-ticket"])
    s
    .expect(
      pack.rules().map(rule => rule.extension_name().map(n => n.as_str())),
    )
    .to_equal([Some("team-checks")])
    s.expect(pack.extension_check_count()).to_equal(1)
    s
    .expect(pack.extension_names().map(name => name.as_str()))
    .to_equal(["team-checks"])
  })
}

///|
test "Extension check of a pack rule: extension check and a Rego check" {
  let yaml =
    #|pack: team-notes
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    select: { type: Release Note }
    #|    extension: team-checks
    #|    rego: |
    #|      package notes
    #|      deny contains "no"
    #|
  let problem = tf_parse_problem(yaml)
  guard problem is Some((_, problem)) else { fail("the pack parsed") }
  @expect.expect_all(s => {
    s
    .expect(problem.message().contains("`release-note-fix-has-ticket`"))
    .to_equal(true)
    s.expect(problem.message().contains("more than one check")).to_equal(true)
    s.expect(problem.message().contains("extension")).to_equal(true)
  })
}

///|
test "Extension check of a pack rule: value that is not an extension name" {
  let yaml =
    #|pack: team-notes
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    select: { type: Release Note }
    #|    extension: Team Checks
    #|
  let problem = tf_parse_problem(yaml)
  guard problem is Some((line, problem)) else { fail("the pack parsed") }
  @expect.expect_all(s => {
    s.expect(line).to_equal(5)
    s
    .expect(problem.message().contains("`release-note-fix-has-ticket`"))
    .to_equal(true)
    s.expect(problem.message().contains("`extension`")).to_equal(true)
  })
}

///|
test "Extension check of a pack rule: value that is not a text" {
  let yaml =
    #|pack: team-notes
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    extension: { name: team-checks }
    #|
  let problem = tf_parse_problem(yaml)
  guard problem is Some((_, problem)) else { fail("the pack parsed") }
  @expect.expect(problem.message().contains("`extension`")).to_equal(true)
}

///|
test "Checks of a rule with a part selector: extension check on parts" {
  let source = tc_source()
  let plan = tc_plan(source)
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  @expect.expect_all(s => {
    s.expect(report.of_rule(@packs.rule_pack_invalid())).to_equal([])
    // Each part of the type `Fix` in the release note is a target.
    s
    .expect(tf_items(tf_field(tf_json(request), "targets")).map(tf_text))
    .to_equal(["0.0", "0.1"])
  })
}

///|
test "Checks of a rule with a part selector: unique check on parts" {
  let yaml =
    #|pack: team-notes
    #|rules:
    #|  - name: requirement-title
    #|    select: { part: { type: Requirement } }
    #|    unique: title
    #|
  let problem = tf_parse_problem(yaml)
  guard problem is Some((_, problem)) else { fail("the pack parsed") }
  @expect.expect_all(s => {
    s.expect(problem.message().contains("`requirement-title`")).to_equal(true)
    s.expect(problem.message().contains("unique")).to_equal(true)
  })
}

///|
test "Use of an extension by a rule: program without a host" {
  let source = tc_source(unavailable=NoHost)
  let plan = tc_plan(source)
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect_all(s => {
    s
    .expect(
      report
      .of_rule(@packs.rule_extension_unavailable())
      .map(finding => finding.message),
    )
    .to_equal([
      "the extension `team-checks` is unavailable: \{@extension.UnavailableReason::NoHost.describe()}",
    ])
    s.expect(tc_rows(report)).to_equal([])
    s.expect(source.log).to_equal([])
  })
}

///|
test "Use of an extension by a rule: extension that no declaration names" {
  // The source declares `team-facts`, and the rule names `team-checks`.
  let source = FactsSource::new()
  let plan = tc_plan(source)
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect_all(s => {
    s
    .expect(report.of_rule(@packs.rule_extension_unavailable()).length())
    .to_equal(1)
    s.expect(tc_rows(report)).to_equal([])
    s.expect(source.log).to_equal([])
  })
}

///|
test "Use of an extension by a rule: rule that the configuration turns off" {
  let source = tc_source()
  let off = tc_plan(
    source,
    policy=@packs.PolicyLayer(
      sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
      disabled=[tc_rule_name()],
    ),
  )
  let on = tc_plan(tc_source())
  let report = tf_report(off, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect_all(s => {
    s
    .expect(off.extensions().map(planned => planned.name.as_str()))
    .to_equal([])
    s
    .expect(on.extensions().map(planned => planned.name.as_str()))
    .to_equal(["team-checks"])
    s.expect(report.of_rule(@packs.rule_extension_unavailable())).to_equal([])
    s.expect(source.log).to_equal([])
    s.expect(source.ports.length()).to_equal(0)
  })
}

///|
test "Use of an extension by a rule: rule that the caller named and the configuration turns off" {
  // The command gives the uses of each rule pack before the merge. The use of
  // a rule that is off is not a use of the plan.
  let source = tc_source(unavailable=NoHost)
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", tc_notes_pack)], disabled=[
      tc_rule_name(),
    ]),
    [],
    extensions=source.source(),
    extension_uses=[ex_use("team-checks", PolicyRoot)],
  )
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect_all(s => {
    s.expect(plan.extensions().length()).to_equal(0)
    s.expect(report.of_rule(@packs.rule_extension_unavailable())).to_equal([])
  })
}

///|
test "Use of an extension by a rule: rule that a bundle layer cannot turn off" {
  // The configuration does not mark the rule as overridable, so the merge refuses the
  // change of the bundle layer. The rule stays active, and the plan uses the extension.
  let source = tc_source()
  let plan = tc_plan(source, layers=[
    @packs.Layer::bundle(rp_label("notes"), disabled=[tc_rule_name()]),
  ])
  @expect.expect(plan.extensions().map(planned => planned.name.as_str())).to_equal([
      "team-checks",
    ],
  )
}

///|
test "Use of an extension by a rule: overridable rule that a bundle layer turns off" {
  let source = tc_source()
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(
      sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
      overridable=[tc_rule_name()],
    ),
    layers=[@packs.Layer::bundle(rp_label("notes"), disabled=[tc_rule_name()])],
  )
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect_all(s => {
    s
    .expect(plan.extensions().map(planned => planned.name.as_str()))
    .to_equal([])
    s.expect(tc_rows(report)).to_equal([])
    s.expect(source.log).to_equal([])
    s.expect(source.ports.length()).to_equal(0)
  })
}

///|
test "Use of an extension by a rule: the uses of a merge without a source are the uses of the merge with it" {
  // A caller reads the file of an extension before the merge, so it makes a first merge
  // without a source and reads the files of these uses only.
  let policy_on = @packs.PolicyLayer(sources=[
    tf_pack("rules/notes.yaml", tc_notes_pack),
  ])
  let policy_off = @packs.PolicyLayer(
    sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
    disabled=[tc_rule_name()],
  )
  let given = [ex_use("team-checks", PolicyRoot)]
  let first = (policy : @packs.PolicyLayer) => {
    @packs.RulePlan::merge([], policy, [], extension_uses=given).extension_uses()
  }
  let second = (policy : @packs.PolicyLayer) => {
    @packs.RulePlan::merge(
      [],
      policy,
      [],
      extensions=tc_source().source(),
      extension_uses=given,
    ).extension_uses()
  }
  @expect.expect_all(s => {
    s.expect(first(policy_on)).to_equal(given)
    s.expect(second(policy_on)).to_equal(given)
    s.expect(first(policy_off)).to_equal([])
    s.expect(second(policy_off)).to_equal([])
  })
}

///|
test "Extension check limits: sixty-fifth rule" {
  let many = StringBuilder()
  many.write_string("pack: team-many\n")
  many.write_string(tc_classify)
  many.write_string("rules:\n")
  for index in 0..<64 {
    many.write_string(
      "  - name: note-\{index}\n    select: { type: Release Note }\n    extension: team-checks\n",
    )
  }
  let one_more = "pack: ops-more\nrules:\n  - name: one-more\n    select: { type: Release Note }\n    extension: team-other\n"
  let source = tc_fixed("{\"findings\":[{\"message\":\"seen\"}]}")
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[
      tf_pack("rules/many.yaml", many.to_string()),
    ]),
    layers=[
      @packs.Layer::bundle(rp_label("ops"), sources=[
        tf_pack("ops/rules/more.yaml", one_more),
      ]),
    ],
  )
  let kb = rp_knowledge([("ops", [("releases/1.5.md", tc_release_note)])])
  let report = tf_report(plan, kb)
  let refused = report.of_rule(@packs.rule_pack_invalid())
  @expect.expect_all(s => {
    s.expect(refused.length()).to_equal(1)
    s
    .expect(refused.map(finding => tc_subject(finding.subject)))
    .to_equal(["pack ops/rules/more.yaml"])
    s
    .expect(
      refused.map(finding => {
        finding.message.contains("the limit of 64 extension checks")
      }),
    )
    .to_equal([true])
    // The 64 rules of the policy root run, and the refused pack is no use.
    s.expect(source.log.length()).to_equal(64)
    s.expect(report.of_rule(rp_rule("note-63")).length()).to_equal(1)
    s.expect(report.of_rule(rp_rule("one-more")).length()).to_equal(0)
    s
    .expect(plan.extensions().map(planned => planned.name.as_str()))
    .to_equal(["team-checks"])
    s.expect(report.of_rule(@packs.rule_extension_unavailable())).to_equal([])
  })
}

///|
test "Check text of a rule: extension check" {
  let plan = tc_plan(tc_source())
  guard plan.rule(tc_rule_name()) is Some(rule) else {
    fail("the plan does not have the rule")
  }
  @expect.expect_all(s => {
    s.expect(rule.check_text()).to_equal("extension: team-checks")
    s
    .expect(rule.selector_text())
    .to_equal(Some("{ type: Release Note, part: { type: Fix } }"))
  })
}

///|
test "Calls of an extension check: document with two selected parts" {
  let source = tc_source()
  let plan = tc_plan(source)
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  guard source.ports is [port] else {
    fail("the source has \{source.ports.length()} ports, not one")
  }
  @expect.expect_all(s => {
    s.expect(port.exports).to_equal(["check_v1"])
    s.expect(tc_rows(report)).to_equal(tc_example_rows("/releases/1.5.md"))
  })
}

///|
test "Calls of an extension check: document without a selected part" {
  let source = tc_fixed(
    "{\"findings\":[{\"part\":\"0\",\"message\":\"seen\"}]}",
  )
  let plan = tc_plan(source)
  let empty = "---\ntype: Release Note\n---\n## Fixes\n"
  let report = tf_report(plan, tc_kb([("releases/1.5.md", empty)]))
  @expect.expect_all(s => {
    s.expect(source.log).to_equal([])
    s.expect(tc_rows(report)).to_equal([])
  })
}

///|
test "Calls of an extension check: document that the selector does not match" {
  let source = tc_source()
  let plan = tc_plan(source)
  let decision = "---\ntype: Decision\n---\n## Fixes\n\nPAY-1042 No crash on start.\n"
  let report = tf_report(plan, tc_kb([("decisions/1.md", decision)]))
  @expect.expect_all(s => {
    s.expect(source.log).to_equal([])
    s.expect(tc_rows(report)).to_equal([])
  })
}

///|
test "Calls of an extension check: plan of one bundle and a knowledge of five bundles" {
  let labels = ["api", "design", "notes", "ops", "web"]
  let kb = rp_knowledge(
    labels.map(label => (label, [("releases/1.5.md", tc_release_note)])),
  )
  let source = tc_source()
  let plan = tc_plan(source, scope=[rp_label("ops")])
  let report = tf_report(plan, kb)
  @expect.expect_all(s => {
    s.expect(source.log.length()).to_equal(1)
    s
    .expect(
      report.of_rule(tc_rule_name()).map(finding => tc_subject(finding.subject)),
    )
    .to_equal(["ops:/releases/1.5.md", "ops:/releases/1.5.md"])
  })
}

///|
test "Order of the calls of extension checks: two validations" {
  // The knowledge has the release notes in an order that is not the order
  // of the paths.
  let kb = tc_kb([
    ("releases/1.6.md", tf_note("PAY-3003")),
    ("releases/1.4.md", tf_note("PAY-1001")),
    ("releases/1.5.md", tf_note("PAY-2002")),
  ])
  let tickets = ["PAY-1001", "PAY-2002", "PAY-3003"]
  let first = tc_source()
  let second = tc_source()
  tf_report(tc_plan(first), kb) |> ignore
  tf_report(tc_plan(second), kb) |> ignore
  @expect.expect_all(s => {
    s.expect(first.log).to_equal(second.log)
    s.expect(tc_request_keys(first.log, tickets)).to_equal(tickets)
  })
}

///|
test "Order of the calls of extension checks: the order of the bundles and then of the paths" {
  let kb = rp_knowledge([
    ("ops", [("releases/1.4.md", tf_note("PAY-3003"))]),
    (
      "design",
      [
        ("releases/1.5.md", tf_note("PAY-2002")),
        ("releases/1.4.md", tf_note("PAY-1001")),
      ],
    ),
  ])
  let source = tc_source()
  tf_report(tc_plan(source), kb) |> ignore
  let tickets = ["PAY-1001", "PAY-2002", "PAY-3003"]
  @expect.expect(tc_request_keys(source.log, tickets)).to_equal(tickets)
}

///|
test "Order of the calls of extension checks: the order of the rules of the plan" {
  let pack = "pack: team-notes\n" +
    tc_classify +
    "rules:\n" +
    "  - name: b-rule\n    select: { type: Release Note }\n    extension: team-checks\n" +
    "  - name: a-rule\n    select: { type: Release Note }\n    extension: team-checks\n"
  let source = tc_fixed("{\"findings\":[]}")
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  let kb = tc_kb([
    ("releases/1.4.md", tf_note("PAY-1001")),
    ("releases/1.5.md", tf_note("PAY-2002")),
  ])
  tf_report(plan, kb) |> ignore
  let order = plan
    .rule_sets()
    .iter()
    .flat_map(set => set.rules().iter())
    .map(rule => rule.name().to_string())
    .filter(name => name == "a-rule" || name == "b-rule")
    .collect()
  @expect.expect_all(s => {
    s
    .expect(
      source.log.map(request => tf_text(tf_field(tf_json(request), "rule"))),
    )
    .to_equal([order[0], order[0], order[1], order[1]])
    s.expect(source.log.length()).to_equal(4)
  })
}

///|
test "Call port of an extension check: guest that keeps the facts of a bundle" {
  // Each rule has one finding whose message is the number of the earlier
  // requests of its call port.
  let counting = tc_source(answer=(earlier, _) => {
    "{\"findings\":[{\"message\":\"\{earlier}\"}]}"
  })
  let root_pack = "pack: team-notes\nrules:\n  - name: root-rule\n    select: { type: Release Note }\n    extension: team-checks\n"
  let ops_pack = "pack: ops-notes\nrules:\n  - name: ops-rule\n    select: { type: Release Note }\n    extension: team-checks\n"
  let plan = tc_plan(
    counting,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", root_pack)]),
    layers=[
      @packs.Layer::bundle(rp_label("ops"), sources=[
        tf_pack("ops/rules/notes.yaml", ops_pack),
      ]),
    ],
  )
  let kb = rp_knowledge([
    (
      "ops",
      [
        ("releases/1.4.md", tc_release_note),
        ("releases/1.5.md", tc_release_note),
      ],
    ),
  ])
  let report = tf_report(plan, kb)
  @expect.expect_all(s => {
    s.expect(counting.ports.length()).to_equal(2)
    s
    .expect(
      report.of_rule(rp_rule("root-rule")).map(finding => finding.message),
    )
    .to_equal(["0", "1"])
    s
    .expect(report.of_rule(rp_rule("ops-rule")).map(finding => finding.message))
    .to_equal(["0", "1"])
    s.expect(counting.log.length()).to_equal(4)
  })
}

///|
test "Extension check request: request of the example" {
  let source = tc_source()
  let plan = tc_plan(source)
  let kb = tc_kb([("releases/1.5.md", tc_release_note)])
  tf_report(plan, kb) |> ignore
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  let json = tf_json(request)
  let view = tf_field(json, "view")
  let fix_parts = tf_items(tf_field(view, "parts"))
    .filter(part => {
      tf_items(tf_field(tf_field(part, "facts"), "type")).map(tf_text) ==
      ["Fix"]
    })
    .map(part => tf_text(tf_field(part, "key")))
  @expect.expect_all(s => {
    // The keys are in the order `rule`, `view`, `targets`.
    s
    .expect(
      request.has_prefix("{\"rule\":\"release-note-fix-has-ticket\",\"view\":{"),
    )
    .to_equal(true)
    s
    .expect(request.has_suffix(",\"targets\":[\"0.0\",\"0.1\"]}"))
    .to_equal(true)
    s.expect(tf_keys(json)).to_equal(["rule", "targets", "view"])
    s.expect(tf_keys(view)).to_equal(["lines", "parts", "ranges", "resource"])
    s.expect(fix_parts).to_equal(["0.0", "0.1"])
    s
    .expect(
      tf_items(tf_field(tf_field(tf_field(view, "resource"), "facts"), "type")).map(
        tf_text,
      ),
    )
    .to_equal(["Release Note"])
    s
    .expect(
      tf_items(tf_field(view, "lines")).map(line => {
        tf_text(tf_field(line, "text"))
      })[5],
    )
    .to_equal("PAY-1042 No crash on start.")
  })
}

///|
test "Extension check request: view that is equal to the request of an extension classifier" {
  // The `view` of the two requests has one builder.
  let pack = "pack: team-notes\n" +
    tc_classify +
    "  - name: note-facts\n    in: { type: Release Note }\n    extension: team-checks\n" +
    "rules:\n" +
    "  - name: note-check\n    select: { type: Release Note }\n    extension: team-checks\n"
  let source = tc_source(answer=(_, request) => {
    if request.has_prefix("{\"classifier\"") {
      "{\"facts\":[]}"
    } else {
      "{\"findings\":[]}"
    }
  })
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)])) |> ignore
  guard source.log is [classify, check] else {
    fail("the extension has \{source.log.length()} requests, not two")
  }
  @expect.expect(tf_field(tf_json(check), "view")).to_equal(
    tf_field(tf_json(classify), "view"),
  )
}

///|
test "Extension check request: rule without a part selector" {
  let pack = "pack: team-notes\nrules:\n  - name: note-check\n    select: { type: Release Note }\n    extension: team-checks\n"
  let source = tc_fixed("{\"findings\":[]}")
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)])) |> ignore
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  @expect.expect_all(s => {
    s.expect(tf_keys(tf_json(request))).to_equal(["rule", "view"])
    s.expect(request.contains("targets")).to_equal(false)
  })
}

///|
/// A plan in which a classifier of the bundle `ops` gives each section the
/// type `Fix`, and the rule of the example is in the policy root.
fn tc_lower_fact_plan(
  source : FactsSource,
  trust_lower~ : Bool = false,
) -> @packs.RulePlan {
  let ops_pack = "pack: ops-notes\nclassify:\n  - name: ops-sections\n    match: { kind: section }\n    assert: { type: Fix }\n"
  let trusted : Array[@knowledge.RuleName] = if trust_lower {
    [tc_rule_name()]
  } else {
    []
  }
  tc_plan(
    source,
    policy=@packs.PolicyLayer(
      sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
      trust_lower_facts=trusted,
    ),
    layers=[
      @packs.Layer::bundle(rp_label("ops"), sources=[
        tf_pack("ops/rules/notes.yaml", ops_pack),
      ]),
    ],
  )
}

///|
/// The keys of the parts of the view of a request that have the fact
/// `type: Fix`.
fn tc_fix_parts(request : String) -> Array[String] {
  tf_items(tf_field(tf_field(tf_json(request), "view"), "parts"))
  .filter(part => {
    tf_items(tf_field(tf_field(part, "facts"), "type")).map(tf_text) == ["Fix"]
  })
  .map(part => tf_text(tf_field(part, "key")))
}

///|
test "Extension check request: fact that the rule does not count" {
  let kb = rp_knowledge([("ops", [("releases/1.5.md", tc_release_note)])])
  let source = tc_fixed("{\"findings\":[]}")
  let plan = tc_lower_fact_plan(source)
  tf_report(plan, kb) |> ignore
  let trusting_source = tc_fixed("{\"findings\":[]}")
  tf_report(tc_lower_fact_plan(trusting_source, trust_lower=true), kb) |> ignore
  let full = tf_facts(tf_view(plan, kb, "/releases/1.5.md", bundle="ops"))
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  guard trusting_source.log is [trusting] else {
    fail("the extension has \{trusting_source.log.length()} requests, not one")
  }
  @expect.expect_all(s => {
    // The full view has the fact of the bundle on the section `0`.
    s.expect(full.contains("0 type=Fix")).to_equal(true)
    // The section is not a target, and no part of the view has its fact.
    s
    .expect(tf_items(tf_field(tf_json(request), "targets")).map(tf_text))
    .to_equal(["0.0", "0.1"])
    s.expect(tc_fix_parts(request)).to_equal(["0.0", "0.1"])
    // With the permit, the rule counts the fact of the bundle.
    s
    .expect(tf_items(tf_field(tf_json(trusting), "targets")).map(tf_text))
    .to_equal(["0", "0.0", "0.1"])
    s.expect(tc_fix_parts(trusting)).to_equal(["0", "0.0", "0.1"])
  })
}

///|
test "Extension check request: problem fact of a classifier" {
  // The extension classifier fails, so the full view has the fact
  // `classifier-problem`.
  let pack = "pack: team-notes\n" +
    tc_classify +
    "  - name: note-facts\n    extension: team-checks\n" +
    "rules:\n" +
    tc_rule
  let source = tc_source(answer=(_, request) => {
    if request.has_prefix("{\"classifier\"") {
      raise Guest(@extension.GuestMessage("ticket table is absent"))
    }
    "{\"findings\":[]}"
  })
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  let kb = tc_kb([("releases/1.5.md", tc_release_note)])
  tf_report(plan, kb) |> ignore
  let view = tf_view(plan, kb, "/releases/1.5.md")
  let checks = source.log.filter(request => request.has_prefix("{\"rule\""))
  guard checks is [request] else {
    fail("the extension has \{checks.length()} check requests, not one")
  }
  @expect.expect_all(s => {
    s.expect(tf_problems(view).length()).to_equal(1)
    s.expect(request.contains("classifier-problem")).to_equal(false)
    s
    .expect(
      tf_keys(
        tf_field(
          tf_field(tf_field(tf_json(request), "view"), "resource"),
          "facts",
        ),
      ),
    )
    .to_equal(["type"])
  })
}

///|
test "Extension check request: line with a surrogate that is not in a pair" {
  let note = "---\ntype: Release Note\n---\n## Fixes\n\nPAY-1042 a\{tf_lone_surrogate()}b.\n"
  let source = tc_fixed("{\"findings\":[]}")
  let plan = tc_plan(source)
  tf_report(plan, tc_kb([("releases/1.5.md", note)])) |> ignore
  guard source.ports is [port] else {
    fail("the source has \{source.ports.length()} ports, not one")
  }
  guard port.requests is [request] else {
    fail("the extension has \{port.requests.length()} requests, not one")
  }
  @expect.expect_all(s => {
    s.expect(port.valid_utf8).to_equal([true])
    s.expect(tf_count(request, '\u{FFFD}')).to_equal(1)
    s.expect(request.contains("PAY-1042 a\u{FFFD}b.")).to_equal(true)
  })
}

///|
test "Extension check request: name of a rule with a quotation mark" {
  // The writer of a request text writes the name of the rule.
  let (outline, text) = tc_outline(tc_release_note)
  let kb = tc_kb([("releases/1.5.md", tc_release_note)])
  let plan = tf_plan(FactsSource::new(), root=[])
  let view = tf_view(plan, kb, "/releases/1.5.md")
  let input = @view.ClassifierInput(
    subject=view.subject(),
    text~,
    outline~,
    classification=view.classification(),
  )
  let request = @utf8.decode(
    @packs.check_request(
      rp_rule("release-note-fix-has-ticket"),
      input,
      targets=tc_keys(["0.1", "0.0"]),
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(tf_text(tf_field(tf_json(request), "rule")))
    .to_equal("release-note-fix-has-ticket")
    // The writer keeps the order of the targets that the caller gives.
    s
    .expect(request.has_suffix(",\"targets\":[\"0.1\",\"0.0\"]}"))
    .to_equal(true)
  })
}

///|
test "Data that an extension check request does not have: equal documents at two paths" {
  let kb = tc_kb([
    ("releases/1.4.md", tc_release_note),
    ("archive/1.4.md", tc_release_note),
  ])
  let source = tc_source()
  tf_report(tc_plan(source), kb) |> ignore
  guard source.log is [first, second] else {
    fail("the extension has \{source.log.length()} requests, not two")
  }
  @expect.expect_all(s => {
    s.expect(first).to_equal(second)
    s.expect(first.contains("1.4.md")).to_equal(false)
    s.expect(first.contains("archive")).to_equal(false)
    s.expect(first.contains("notes")).to_equal(false)
    s.expect(first.contains("weight")).to_equal(false)
    s.expect(first.contains("origin")).to_equal(false)
  })
}

///|
test "Data that an extension check request does not have: weight that a bundle layer sets" {
  let kb = rp_knowledge([
    ("design", [("releases/1.4.md", tc_release_note)]),
    ("ops", [("releases/1.4.md", tc_release_note)]),
  ])
  let source = tc_source()
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(
      sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
      overridable=[tc_rule_name()],
    ),
    layers=[
      @packs.Layer::bundle(rp_label("design"), weights=[
        (tc_rule_name(), @knowledge.Points("4")),
      ]),
    ],
  )
  tf_report(plan, kb) |> ignore
  guard source.log is [design, ops] else {
    fail("the extension has \{source.log.length()} requests, not two")
  }
  @expect.expect_all(s => {
    // The layer of `design` set the weight of the plan.
    s
    .expect(plan.rule(tc_rule_name()).map(rule => rule.weight.to_string()))
    .to_equal(Some("4"))
    s.expect(plan.problems().length()).to_equal(0)
    s.expect(design).to_equal(ops)
  })
}

///|
test "Extension check reply: reply of the example" {
  let source = tc_fixed(tc_example_reply)
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_release_note)]),
  )
  @expect.expect_all(s => {
    s.expect(tc_rows(report)).to_equal(tc_example_rows("/releases/1.5.md"))
    s
    .expect(tc_read_text(tc_example_reply))
    .to_equal(
      Ok([
        "line - part 0.0: PAY-1042 is still open | Close the ticket or move the fix. | 2",
        "line - part 0.1: the fix names no ticket | - | -",
      ]),
    )
  })
}

///|
test "Extension check reply: reply without a finding" {
  let source = tc_fixed("{ \"findings\": [] }")
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_release_note)]),
  )
  @expect.expect_all(s => {
    s.expect(source.log.length()).to_equal(1)
    s.expect(tc_rows(report)).to_equal([])
    s.expect(tc_read_text("{ \"findings\": [] }")).to_equal(Ok([]))
  })
}

///|
test "Findings of an extension check: severity of the rule" {
  let source = tc_fixed(tc_example_reply)
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(
      sources=[tf_pack("rules/notes.yaml", tc_notes_pack)],
      severities=[(tc_rule_name(), Error)],
    ),
  )
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect(
    report.of_rule(tc_rule_name()).map(finding => finding.severity),
  ).to_equal([Error, Error])
}

///|
test "Findings of an extension check: line inside a part" {
  let source = tc_fixed(
    "{\"findings\":[{\"part\":\"0.0\",\"line\":8,\"message\":\"the disk is not a cause\"}]}",
  )
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_long_note)]),
  )
  @expect.expect(tc_rows(report)).to_equal([
    "warning notes:/releases/1.5.md line 8 part 0.0: the disk is not a cause | - | -",
  ])
}

///|
test "Findings of an extension check: finding on a document" {
  let pack = "pack: team-notes\nrules:\n  - name: release-note-fix-has-ticket\n    select: { type: Release Note }\n    extension: team-checks\n"
  let source = tc_fixed(
    "{\"findings\":[{\"message\":\"the note has no date\"}]}",
  )
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect(tc_rows(report)).to_equal([
    "warning notes:/releases/1.5.md line - part -: the note has no date | - | -",
  ])
}

///|
test "Extension check request: fact of the program about the full resource" {
  // The program gives a document of a live OpenSpec change the fact
  // `member-of` about the full resource, with the origin of the program. Each
  // rule counts a fact of the program, so the view of the request has it. The
  // same fact with the origin of a bundle layer is not in the request of a
  // rule of the policy root.
  let request_of = (origin : @view.FactOrigin) => {
    let source = tc_source()
    let plan = @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", tc_notes_pack)]),
      [],
      extensions=source.source(),
      caller_facts=(_, _) => {
        [
          (
            @view.Fact(
              target=@view.Target::Whole,
              key=rp_fkey("member-of"),
              value="change-add-notes",
            ),
            origin,
          ),
        ]
      },
    )
    ignore(tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)])))
    source.log
  }
  guard request_of(BuiltIn) is [of_program] else {
    fail("the extension has no single request for the fact of the program")
  }
  guard request_of(BundleLayer(@view.LayerLabel("notes"))) is [of_bundle] else {
    fail("the extension has no single request for the fact of the bundle")
  }
  @expect.expect_all(s => {
    s
    .expect(of_program.contains("\"member-of\":[\"change-add-notes\"]"))
    .to_equal(true)
    s.expect(of_bundle.contains("change-add-notes")).to_equal(false)
  })
}

///|
test "Findings of an extension check: two equal finding objects" {
  // The second object states the line where its part starts, so the two give
  // equal findings. The third and the fourth are different in the points and
  // in the hint, so each is its own finding.
  let source = tc_fixed(
    "{\"findings\":[{\"part\":\"0.0\",\"message\":\"PAY-1042 is still open\",\"points\":\"2\"},{\"part\":\"0.0\",\"line\":6,\"message\":\"PAY-1042 is still open\",\"points\":\"2\"},{\"part\":\"0.0\",\"message\":\"PAY-1042 is still open\",\"points\":\"3\"},{\"part\":\"0.0\",\"message\":\"PAY-1042 is still open\",\"hint\":\"h\",\"points\":\"2\"}]}",
  )
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_release_note)]),
  )
  @expect.expect(tc_rows(report)).to_equal([
    "warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | - | 2",
    "warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | - | 3",
    "warning notes:/releases/1.5.md line 6 part 0.0: PAY-1042 is still open | h | 2",
  ])
}

///|
test "Findings of an extension check: finding on a part and on a line of a rule without a part selector" {
  let pack = "pack: team-notes\nrules:\n  - name: release-note-fix-has-ticket\n    select: { type: Release Note }\n    extension: team-checks\n"
  let source = tc_fixed(
    "{\"findings\":[{\"part\":\"0\",\"message\":\"on a part\"},{\"line\":2,\"message\":\"on a line\"}]}",
  )
  let plan = tc_plan(
    source,
    policy=@packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", pack)]),
  )
  let report = tf_report(plan, tc_kb([("releases/1.5.md", tc_release_note)]))
  @expect.expect(tc_rows(report)).to_equal([
    "warning notes:/releases/1.5.md line 2 part -: on a line | - | -", "warning notes:/releases/1.5.md line 4 part 0: on a part | - | -",
  ])
}

///|
test "Line of a finding on a part: line that an extension check gives" {
  @expect.expect(
    tc_read_text(
      "{\"findings\":[{\"part\":\"0.0\",\"line\":8,\"message\":\"m\"},{\"part\":\"0.0\",\"line\":6,\"message\":\"first\"},{\"part\":\"0.0\",\"line\":9,\"message\":\"last\"}]}",
      note=tc_long_note,
    ),
  ).to_equal(
    Ok([
      "line 8 part 0.0: m | - | -", "line 6 part 0.0: first | - | -", "line 9 part 0.0: last | - | -",
    ]),
  )
}

///|
test "Line of a finding on a part: line outside the part" {
  let reply = "{\"findings\":[{\"part\":\"0.0\",\"line\":12,\"message\":\"m\"}]}"
  let source = tc_fixed(reply)
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_long_note)]),
  )
  @expect.expect_all(s => {
    s
    .expect(tc_read_text(reply, note=tc_long_note))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `line` is 12, and the part `0.0` has the lines 6 to 9",
      ),
    )
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"line\":5,\"message\":\"m\"}]}",
        note=tc_long_note,
      )
      is Err(_),
    )
    .to_equal(true)
    // The rule reports no finding of that reply, and one failure.
    s
    .expect(tc_rows(report))
    .to_equal([
      "error pack rules/notes.yaml line - part -: /releases/1.5.md in the bundle notes: extension team-checks: the finding object at index 0 is not valid: the value of `line` is 12, and the part `0.0` has the lines 6 to 9 | - | -",
    ])
  })
}

///|
test "Report that does not depend on the order of a reply: two findings that differ only in the hint" {
  let a = "{\"part\":\"0.0\",\"line\":6,\"message\":\"m\",\"hint\":\"a\"}"
  let b = "{\"part\":\"0.0\",\"line\":6,\"message\":\"m\",\"hint\":\"b\"}"
  let kb = tc_kb([("releases/1.5.md", tc_release_note)])
  let first = tf_report(tc_plan(tc_fixed("{\"findings\":[\{a},\{b}]}")), kb)
  let second = tf_report(tc_plan(tc_fixed("{\"findings\":[\{b},\{a}]}")), kb)
  @expect.expect_all(s => {
    s.expect(first.findings()).to_equal(second.findings())
    s
    .expect(tc_rows(first))
    .to_equal([
      "warning notes:/releases/1.5.md line 6 part 0.0: m | a | -", "warning notes:/releases/1.5.md line 6 part 0.0: m | b | -",
    ])
  })
}

///|
test "Extension check reply that is not valid: one finding object that is not valid" {
  let reply = "{\"findings\":[{\"part\":\"0.0\",\"message\":\"ok\"},{\"part\":\"0.1\",\"message\":\"\"}]}"
  let report = tf_report(
    tc_plan(tc_fixed(reply)),
    tc_kb([("releases/1.5.md", tc_release_note)]),
  )
  @expect.expect_all(s => {
    s
    .expect(tc_read_text(reply))
    .to_equal(
      Err(
        "the finding object at index 1 is not valid: the value of `message` is empty",
      ),
    )
    // Also not the finding of the first object.
    s
    .expect(tc_rows(report).map(row => row.has_prefix("error pack ")))
    .to_equal([true])
  })
}

///|
test "Extension check reply that is not valid: second key in the reply" {
  @expect.expect(tc_read_text("{ \"findings\": [], \"score\": 90 }")).to_equal(
    Err("the reply has the key `score`, which the contract does not have"),
  )
}

///|
test "Extension check reply that is not valid: reply that is nested too deep" {
  let depth = 2000000
  let buf = StringBuilder()
  buf.write_string("{\"findings\":")
  for _ in 0..<depth {
    buf.write_char('[')
  }
  for _ in 0..<depth {
    buf.write_char(']')
  }
  buf.write_char('}')
  let result = tc_read_text(buf.to_string())
  guard result is Err(cause) else { fail("the reader took the reply") }
  @expect.expect(cause.contains("128")).to_equal(true)
}

///|
test "Extension check reply that is not valid: a reply that is not the object of the contract" {
  @expect.expect_all(s => {
    s.expect(tc_read_text("[]")).to_equal(Err("the reply is not an object"))
    s
    .expect(tc_read_text("{}"))
    .to_equal(Err("the reply does not have the key `findings`"))
    s
    .expect(tc_read_text("{\"findings\":{}}"))
    .to_equal(Err("the value of `findings` is not a list"))
    s
    .expect(tc_read_text("{\"findings\":[7]}"))
    .to_equal(
      Err("the finding object at index 0 is not valid: it is not an object"),
    )
    s.expect(tc_read_text("{\"findings\":[") is Err(_)).to_equal(true)
    s.expect(tc_read(b"\xff\xfe") is Err(_)).to_equal(true)
    s
    .expect(tc_read_text("{\"findings\":[{\"part\":\"0.0\"}]}"))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: it does not have the key `message`",
      ),
    )
    s
    .expect(tc_read_text("{\"findings\":[{\"part\":\"0.0\",\"message\":7}]}"))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `message` is not a text",
      ),
    )
  })
}

///|
test "Finding object that is not valid: part that is not a target" {
  let reply = "{\"findings\":[{\"part\":\"0.2\",\"message\":\"m\"}]}"
  let three = "---\ntype: Release Note\n---\n## Fixes\n\nPAY-1042 a.\n\nB.\n\nC.\n"
  @expect.expect_all(s => {
    // The outline has the part `0.2`, and the request has two targets.
    s
    .expect(tc_read_text(reply, note=three))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `part` is `0.2`, which is not a target of the request",
      ),
    )
    // The outline does not have the part.
    s
    .expect(tc_read_text(reply))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `part` is `0.2`, and the outline has no such part",
      ),
    )
    s
    .expect(tc_read_text("{\"findings\":[{\"message\":\"m\"}]}"))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: it does not have the key `part`, and the rule has a part selector",
      ),
    )
    s
    .expect(
      tc_read_text("{\"findings\":[{\"part\":\"x y\",\"message\":\"m\"}]}"),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `part` is not a part key: `x y`",
      ),
    )
    s
    .expect(tc_read_text("{\"findings\":[{\"part\":0,\"message\":\"m\"}]}"))
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `part` is not a text",
      ),
    )
    // A rule without a part selector can name each part of the outline.
    s
    .expect(tc_read_text(reply, note=three, targets=None))
    .to_equal(Ok(["line - part 0.2: m | - | -"]))
  })
}

///|
test "Finding object that is not valid: points as a number" {
  @expect.expect(
    tc_read_text(
      "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":2}]}",
    ),
  ).to_equal(
    Err(
      "the finding object at index 0 is not valid: the value of `points` is not a text",
    ),
  )
}

///|
test "Finding object that is not valid: points above the limit of a points value" {
  @expect.expect_all(s => {
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"250\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `points` is not a points value: `250`",
      ),
    )
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"-1\"}]}",
      )
      is Err(_),
    )
    .to_equal(true)
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"0.5\"},{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"100\"}]}",
      ),
    )
    .to_equal(
      Ok(["line - part 0.0: m | - | 0.5", "line - part 0.0: m | - | 100"]),
    )
  })
}

///|
test "Finding object that is not valid: severity in a reply" {
  @expect.expect(
    tc_read_text(
      "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"severity\":\"info\"}]}",
    ),
  ).to_equal(
    Err(
      "the finding object at index 0 is not valid: it has the key `severity`, which the contract does not have",
    ),
  )
}

///|
test "Finding object that is not valid: rule and document in a reply" {
  @expect.expect_all(s => {
    for key in ["rule", "path", "document", "subject"] {
      let reply = "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"\{key}\":\"x\"}]}"
      s
      .expect(tc_read_text(reply))
      .to_equal(
        Err(
          "the finding object at index 0 is not valid: it has the key `\{key}`, which the contract does not have",
        ),
      )
    }
  })
}

///|
test "Finding object that is not valid: line for a part in a named scheme" {
  let scheme = @view.SelectorScheme("office.selector/1")
  let text = @text.document_text("a\nb\nc\n")
  let outline = @view.Outline(text_length=text.length(), parts=[
    @view.Part(
      key=@view.PartKey("0"),
      kind=Custom("sheet"),
      selector=Scheme(scheme, "Sheet1!A1"),
    ),
  ])
  let read = (reply : String) => {
    try
      @packs.read_check_reply(
        @utf8.encode(reply),
        outline,
        text,
        targets=tc_keys(["0"]),
      )
    catch {
      error => Err(error.message())
    } noraise {
      findings => Ok(findings.iter().map(tc_finding_row).collect())
    }
  }
  @expect.expect_all(s => {
    s
    .expect(
      read("{\"findings\":[{\"part\":\"0\",\"line\":2,\"message\":\"m\"}]}"),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: it has the key `line`, and the part `0` has a selector in a named scheme, so it has no lines",
      ),
    )
    // Without a line, the finding is valid, and it has no line.
    s
    .expect(read("{\"findings\":[{\"part\":\"0\",\"message\":\"m\"}]}"))
    .to_equal(Ok(["line - part 0: m | - | -"]))
  })
}

///|
test "Finding object that is not valid: line that the document does not have" {
  @expect.expect_all(s => {
    // The release note of the example has 8 lines.
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"line\":8,\"message\":\"m\"}]}",
        targets=None,
      ),
    )
    .to_equal(Ok(["line 8 part -: m | - | -"]))
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"line\":9,\"message\":\"m\"}]}",
        targets=None,
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `line` is 9, and the document has 8 lines",
      ),
    )
    for line in ["0", "-1", "1.5", "1e12"] {
      s
      .expect(
        tc_read_text(
          "{\"findings\":[{\"line\":\{line},\"message\":\"m\"}]}",
          targets=None,
        ),
      )
      .to_equal(
        Err(
          "the finding object at index 0 is not valid: the value of `line` is not a whole number of 1 or more",
        ),
      )
    }
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"line\":\"2\",\"message\":\"m\"}]}",
        targets=None,
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `line` is not a number",
      ),
    )
  })
}

///|
test "Text of a finding object: message with a line break" {
  @expect.expect_all(s => {
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"ok\\nerror: the build failed\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `message` has a control character",
      ),
    )
    for escape in ["\\u0000", "\\r", "\\t", "\\u007f", "\\u0085", "\\u009f"] {
      s
      .expect(
        tc_read_text(
          "{\"findings\":[{\"part\":\"0.0\",\"message\":\"a\{escape}b\"}]}",
        ),
      )
      .to_equal(
        Err(
          "the finding object at index 0 is not valid: the value of `message` has a control character",
        ),
      )
    }
    // U+00A0 is the first code point after the control characters.
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"a\\u00a0b\"}]}",
      )
      is Ok(_),
    )
    .to_equal(true)
  })
}

///|
test "Text of a finding object: hint with an escape character" {
  @expect.expect_all(s => {
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"hint\":\"a\\u001b[2Jb\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `hint` has a control character",
      ),
    )
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"hint\":\"\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `hint` is empty",
      ),
    )
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"hint\":null}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `hint` is not a text",
      ),
    )
  })
}

///|
test "Text of a finding object: message of 2000 code points outside the basic plane" {
  let long = StringBuilder()
  for _ in 0..<2000 {
    long.write_char('\u{1F600}')
  }
  let exact = long.to_string()
  let over = exact + "a"
  @expect.expect_all(s => {
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"\{exact}\",\"hint\":\"\{exact}\"}]}",
      )
      is Ok([_]),
    )
    .to_equal(true)
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"\{over}\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `message` has more than 2000 code points",
      ),
    )
    s
    .expect(
      tc_read_text(
        "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"hint\":\"\{over}\"}]}",
      ),
    )
    .to_equal(
      Err(
        "the finding object at index 0 is not valid: the value of `hint` has more than 2000 code points",
      ),
    )
  })
}

///|
test "Extension check limits: too many finding objects" {
  let reply = (count : Int32) => {
    let buf = StringBuilder()
    buf.write_string("{\"findings\":[")
    for index in 0..<count {
      if index > 0 {
        buf.write_char(',')
      }
      buf.write_string("{\"part\":\"0.0\",\"message\":\"m\"}")
    }
    buf.write_string("]}")
    buf.to_string()
  }
  @expect.expect_all(s => {
    s
    .expect(tc_read_text(reply(10001)))
    .to_equal(
      Err(
        "the reply has 10001 findings, which exceeds the limit of 10000 findings",
      ),
    )
    s
    .expect(tc_read_text(reply(10000)).map(findings => findings.length()))
    .to_equal(Ok(10000))
  })
}

///|
test "Extension check limits: reply of more than 4194304 bytes" {
  let buf = StringBuilder()
  buf.write_string("{\"findings\":[]")
  for _ in 0..<4194304 {
    buf.write_char(' ')
  }
  buf.write_char('}')
  let result = tc_read_text(buf.to_string())
  guard result is Err(cause) else { fail("the reader took the reply") }
  @expect.expect(cause.contains("4194304")).to_equal(true)
}

///|
test "Extension check failure: instruction limit for one document" {
  let source = tc_source(answer=(_, request) => {
    if request.contains("PAY-9999") {
      raise InstructionLimit
    }
    tc_example_reply
  })
  let failing = "---\ntype: Release Note\n---\n## Fixes\n\nPAY-9999 No crash on start.\n\nFaster start of the app.\n"
  let kb = tc_kb([
    ("releases/1.4.md", failing),
    ("releases/1.5.md", tc_release_note),
  ])
  let report = tf_report(tc_plan(source), kb)
  let rows = tc_rows(report)
  @expect.expect_all(s => {
    s
    .expect(rows)
    .to_equal(
      [
        "error pack rules/notes.yaml line - part -: /releases/1.4.md in the bundle notes: extension team-checks: the call reached the instruction limit | - | -",
      ] +
      tc_example_rows("/releases/1.5.md"),
    )
    s.expect(report.of_rule(@packs.rule_extension_stopped())).to_equal([])
  })
}

///|
test "Extension check failure: error of the guest" {
  let source = tc_source(answer=(_, _) => {
    raise Guest(@extension.GuestMessage("ticket table is absent"))
  })
  let report = tf_report(
    tc_plan(source),
    tc_kb([("releases/1.5.md", tc_release_note)]),
  )
  @expect.expect(tc_rows(report)).to_equal([
    "error pack rules/notes.yaml line - part -: /releases/1.5.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent | - | -",
  ])
}

///|
test "Extension check failure: extension without the export" {
  let source = tc_source(answer=(_, _) => raise NoExport(@packs.check_export()))
  let kb = tc_kb([
    ("releases/1.4.md", tc_release_note),
    ("releases/1.5.md", tc_release_note),
  ])
  let report = tf_report(tc_plan(source), kb)
  @expect.expect_all(s => {
    s
    .expect(tc_rows(report))
    .to_equal([
      "error pack rules/notes.yaml line - part -: /releases/1.4.md in the bundle notes: extension team-checks: it has no export `check_v1` | - | -",
      "error pack rules/notes.yaml line - part -: /releases/1.5.md in the bundle notes: extension team-checks: it has no export `check_v1` | - | -",
    ])
    s.expect(report.of_rule(@packs.rule_extension_stopped())).to_equal([])
  })
}

///|
test "Extension check failure: a reply that is not valid for each document does not stop the call port" {
  let docs : Array[(String, String)] = []
  for index in 0..<10 {
    docs.push(("releases/\{index}.md", tc_release_note))
  }
  let invalid = tc_fixed("{\"findings\":[{\"message\":\"\"}]}")
  let report = tf_report(tc_plan(invalid), tc_kb(docs))
  @expect.expect_all(s => {
    s.expect(tc_rows(report).length()).to_equal(10)
    s.expect(invalid.log.length()).to_equal(10)
    s.expect(report.of_rule(@packs.rule_extension_stopped())).to_equal([])
  })
}

///|
test "Extension check and a stopped call port: stop after four failed calls" {
  let source = tc_source(answer=(_, _) => raise InstructionLimit)
  let docs : Array[(String, String)] = []
  for index in 0..<500 {
    docs.push(("releases/\{1000 + index}.md", tc_release_note))
  }
  let plan = tc_plan(source)
  let report = tf_report(plan, tc_kb(docs))
  let rows = tc_rows(report)
  @expect.expect_all(s => {
    s.expect(rows.length()).to_equal(4)
    s
    .expect(
      rows.map(row => {
        row.has_prefix("error pack rules/notes.yaml ") &&
        row.contains("the call reached the instruction limit")
      }),
    )
    .to_equal([true, true, true, true])
    // The four failures are for the first four paths.
    s
    .expect(
      [
        "/releases/1000.md", "/releases/1001.md", "/releases/1002.md", "/releases/1003.md",
      ].map(path => rows.iter().any(row => row.contains(path))),
    )
    .to_equal([true, true, true, true])
    s
    .expect(
      report
      .of_rule(@packs.rule_extension_stopped())
      .map(finding => finding.message.contains("`team-checks`")),
    )
    .to_equal([true])
    s.expect(source.log.length()).to_equal(4)
  })
}

///|
test "Extension check: a rule pack as a profile makes no call" {
  // A rule pack that no rule plan made has no call port.
  let pack = @packs.RulePack(rp_origin("rules/notes.yaml"), tc_notes_pack)
  let kb = tc_kb([("releases/1.5.md", tc_release_note)])
  let report = @knowledge.validate(kb, pack.profile().rule_sets(), rp_clock())
  @expect.expect(tc_rows(report)).to_equal([])
}
