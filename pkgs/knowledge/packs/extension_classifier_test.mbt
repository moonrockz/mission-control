// The extension classifier of a rule pack: the scenarios of the capability
// `okf/extension-classifiers` with a test double for the call port.

///|
/// The rule pack of the example: `rules/notes.yaml` of the policy root.
let tf_notes_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|

///|
/// The document of the example: a release note with one fix.
let tf_release_note : String =
  #|---
  #|type: Release Note
  #|---
  #|## Fixes
  #|
  #|PAY-1042 No crash on start.
  #|

///|
fn tf_json(text : String) -> Json {
  @json.parse(text) catch {
    _ => abort("the text is JSON: \{text}")
  }
}

///|
fn tf_field(json : Json, key : String) -> Json {
  match json {
    Object(fields) => fields.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
fn tf_keys(json : Json) -> Array[String] {
  match json {
    Object(fields) => {
      let keys = fields.keys().collect()
      keys.sort_by((a, b) => @okf.lexical_compare(a, b))
      keys
    }
    _ => []
  }
}

///|
fn tf_items(json : Json) -> Array[Json] {
  match json {
    Array(items) => items
    _ => []
  }
}

///|
fn tf_text(json : Json) -> String {
  match json {
    String(text) => text
    _ => ""
  }
}

///|
fn tf_int(json : Json) -> Int32 {
  match json {
    Number(number, ..) => number.to_int()
    _ => -1
  }
}

///|
/// True when the text starts with a ticket, such as `PAY-1042`.
fn tf_starts_with_ticket(text : String) -> Bool {
  guard text.length() >= 8 else { return false }
  for index in 0..<8 {
    let unit = text.code_unit_at(index).to_int()
    let ok = if index < 3 {
      unit >= 'A'.to_int() && unit <= 'Z'.to_int()
    } else if index == 3 {
      unit == '-'.to_int()
    } else {
      unit >= '0'.to_int() && unit <= '9'.to_int()
    }
    guard ok else { return false }
  }
  true
}

///|
/// The guest of the example, as a function of its request: each paragraph
/// that starts with a ticket gets the fact `type: Fix`, and the range of the
/// ticket gets the fact `ticket`.
fn tf_guest(request : String) -> String {
  let view = tf_field(tf_json(request), "view")
  let lines = tf_items(tf_field(view, "lines"))
  let facts : Array[String] = []
  for part in tf_items(tf_field(view, "parts")) {
    guard tf_text(tf_field(part, "kind")) == "paragraph" else { continue }
    let start = tf_int(tf_field(part, "start"))
    guard lines
      .iter()
      .find_first(line => tf_int(tf_field(line, "start")) == start)
      is Some(line) else {
      continue
    }
    let text = tf_text(tf_field(line, "text"))
    guard tf_starts_with_ticket(text) else { continue }
    let key = tf_text(tf_field(part, "key"))
    let ticket = text[:8].to_owned()
    facts.push("{\"part\":\"\{key}\",\"key\":\"type\",\"value\":\"Fix\"}")
    facts.push(
      "{\"part\":\"\{key}\",\"start\":\{start},\"end\":\{start + 8},\"key\":\"ticket\",\"value\":\"\{ticket}\"}",
    )
  }
  "{\"facts\":[" + facts.join(",") + "]}"
}

///|
/// A call port for the extension `team-facts`. It records each request, and
/// its reply is a function of the number of its earlier requests and of the
/// request. As the host does, it stops after four failed calls.
priv struct FactsPort {
  requests : Array[String]
  exports : Array[String]
  /// False for a request whose bytes are not valid UTF-8.
  valid_utf8 : Array[Bool]
  answer : (Int32, String) -> String raise @extension.ExtensionCallError
  mut failures : Int32
  mut stop : @extension.StopReason?
  /// Each request of each port of the source, in the order of the calls.
  log : Array[String]
}

///|
impl @extension.ExtensionPort for FactsPort with fn call(
  self,
  export_name,
  request,
) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  let (text, valid) = try @utf8.decode(request) catch {
    _ => (@utf8.decode_lossy(request), false)
  } noraise {
    text => (text, true)
  }
  let earlier = self.requests.length()
  self.requests.push(text)
  self.exports.push(export_name.as_str())
  self.valid_utf8.push(valid)
  self.log.push(text)
  let reply = (self.answer)(earlier, text) catch {
    NoExport(_) as error => raise error
    error => {
      // A limit or a failure of the engine: the host counts it.
      self.failures += 1
      if self.failures >= 4 {
        self.stop = Some(FailedCalls)
      }
      raise error
    }
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for FactsPort with fn stop_reason(self) {
  self.stop
}

///|
/// The source of a caller that declares `team-facts`, or the names that a
/// test gives. Each question for a name gives a new port, so each rule layer
/// of each rule plan has its own port, in the order of `ports`.
priv struct FactsSource {
  ports : Array[FactsPort]
  log : Array[String]
  answer : (Int32, String) -> String raise @extension.ExtensionCallError
  unavailable : @extension.UnavailableReason?
  names : Array[String]
}

///|
fn FactsSource::new(
  answer~ : (Int32, String) -> String raise @extension.ExtensionCallError = (
    _,
    request,
  ) => tf_guest(request),
  unavailable? : @extension.UnavailableReason,
  names~ : Array[String] = ["team-facts"],
) -> FactsSource {
  { ports: [], log: [], answer, unavailable, names, }
}

///|
fn FactsSource::source(self : FactsSource) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      guard self.names.contains(name.as_str()) else { return None }
      match self.unavailable {
        Some(reason) => Some(Unavailable(reason))
        None => {
          let port : FactsPort = {
            requests: [],
            exports: [],
            valid_utf8: [],
            answer: self.answer,
            failures: 0,
            stop: None,
            log: self.log,
          }
          self.ports.push(port)
          Some(Loaded(port))
        }
      }
    })
  })
}

///|
fn tf_pack(path : String, yaml : String) -> @packs.RuleSource {
  PackSource(@packs.PackLoad::read(rp_origin(path), yaml))
}

///|
/// A rule plan with the rule pack of the example at the policy root.
fn tf_plan(
  source : FactsSource,
  root~ : Array[@packs.RuleSource] = [
    tf_pack("rules/notes.yaml", tf_notes_pack),
  ],
  layers~ : Array[@packs.Layer] = [],
  scope? : Array[@okf.BundleLabel],
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  uses~ : Array[@packs.ExtensionUse] = [],
  base~ : Array[@knowledge.RuleSet] = [],
) -> @packs.RulePlan {
  match scope {
    Some(scope) =>
      @packs.RulePlan::merge(
        base,
        @packs.PolicyLayer(sources=root),
        layers,
        extensions=source.source(),
        extension_uses=uses,
        limits~,
        scope~,
      )
    None =>
      @packs.RulePlan::merge(
        base,
        @packs.PolicyLayer(sources=root),
        layers,
        extensions=source.source(),
        extension_uses=uses,
        limits~,
      )
  }
}

///|
/// The view of one document of the bundle `notes` with the plan.
fn tf_view(
  plan : @packs.RulePlan,
  kb : @okf.Knowledge,
  path : String,
  bundle~ : String = "notes",
) -> @view.ResourceView {
  let bundle = rp_bundle(kb, bundle)
  plan.view_of(bundle, rp_doc(bundle, path)).view()
}

///|
/// The facts of a view that are not the facts of the frontmatter, as text.
fn tf_facts(view : @view.ResourceView) -> Array[String] {
  let out : Array[String] = []
  for fact in view.facts() {
    let target = match fact.target() {
      Whole => "whole"
      Part(key) => key.as_str()
      Within(key, range) => "\{key.as_str()}[\{range.start()}..\{range.end()}]"
    }
    out.push("\{target} \{fact.key().as_str()}=\{fact.value()}")
  }
  out.sort()
  out
}

///|
/// The report of a validation with the rule sets of the plan.
fn tf_report(plan : @packs.RulePlan, kb : @okf.Knowledge) -> @knowledge.Report {
  @knowledge.validate(
    kb,
    plan.rule_sets(),
    rp_clock(),
    config=plan.config(),
    profiles=plan.profiles(),
  )
}

///|
/// The report of `validate_with_selections`, and each view that the
/// validation asked for, in the order of the questions.
fn tf_validation(
  plan : @packs.RulePlan,
  kb : @okf.Knowledge,
) -> (@knowledge.Report, Array[(@okf.DocKey, @view.ResourceView)]) {
  let views : Array[(@okf.DocKey, @view.ResourceView)] = []
  let lookup = (bundle : @okf.Bundle, doc : @okf.Document) => {
    let view = plan.view_of(bundle, doc).view()
    views.push((@okf.DocKey::of(bundle, doc), view))
    view
  }
  let validation = plan.validate_with_selections(kb, rp_clock(), views=lookup)
  (validation.report(), views)
}

///|
fn tf_subject(
  bundle : String,
  path : String,
) -> @knowledge.FindingSubject raise {
  InBundle(rp_label(bundle), @okf.BundlePath(path))
}

///|
/// A release note whose only fix has the ticket that the caller gives.
fn tf_note(ticket : String) -> String {
  "---\ntype: Release Note\n---\n## Fixes\n\n\{ticket} No crash on start.\n"
}

///|
/// The ticket of each request of a record, in the order of the record.
fn tf_tickets(log : Array[String], tickets : Array[String]) -> Array[String] {
  log.map(request => {
    tickets.iter().find_first(ticket => request.contains(ticket)).unwrap_or("")
  })
}

///|
/// A guest that gives one fact about the part `0`, whose value is the number
/// of its earlier requests.
fn tf_counting() -> FactsSource {
  FactsSource::new(answer=(earlier, _) => {
    "{\"facts\":[{\"part\":\"0\",\"key\":\"count\",\"value\":\"\{earlier}\"}]}"
  })
}

///|
/// A guest whose each call ends with the error that the caller gives.
fn tf_failing(error : @extension.ExtensionCallError) -> FactsSource {
  FactsSource::new(answer=(_, _) => raise error)
}

///|
/// The rule pack of the example with a pattern classifier after the
/// extension classifier, and with the rules that the caller gives.
fn tf_notes_pack_with(rules : String) -> String {
  let buf = StringBuilder()
  buf.write_string(tf_notes_pack)
  buf.write_string(
    (
      #|  - name: section-topic
      #|    match: { kind: section, title: "{topic}" }
      #|    assert: { topic: "{topic}" }
      #|
    ),
  )
  buf.write_string(rules)
  buf.to_string()
}

///|
/// A rule that needs one part with the type `Fix` in each release note.
fn tf_fix_rule(name : String, trust_lower~ : Bool = false) -> String {
  let trust = if trust_lower { "    trust-lower-facts: true\n" } else { "" }
  "  - name: \{name}\n    severity: error\n\{trust}    select: { type: Release Note }\n    parts: { of: { type: Fix }, min: 1 }\n"
}

///|
test "Extension classifier export: the name of the export is classify_v1" {
  @expect.expect_all(s => {
    s.expect(@packs.classify_export().as_str()).to_equal("classify_v1")
    s.expect(@packs.admission_max_extension_classifiers).to_equal(32)
  })
}

///|
test "Use of an extension by a classifier rule: program without a host" {
  let source = FactsSource::new(unavailable=NoHost)
  let plan = tf_plan(source, root=[
    tf_pack("rules/notes.yaml", tf_notes_pack_with("")),
  ])
  let kb = tf_kb()
  let report = tf_report(plan, kb)
  let view = tf_view(plan, kb, "/releases/1.4.md")
  let unavailable = report.of_rule(@packs.rule_extension_unavailable())
  @expect.expect_all(s => {
    s
    .expect(unavailable.map(finding => (finding.severity, finding.message)))
    .to_equal([
      (
        @knowledge.Error,
        "the extension `team-facts` is unavailable: \{@extension.UnavailableReason::NoHost.describe()}",
      ),
    ])
    s
    .expect(plan.extensions().map(planned => planned.name.as_str()))
    .to_equal(["team-facts"])
    // The classifier after it ran, and the extension classifier gave nothing.
    s
    .expect(tf_facts(view))
    .to_equal(["0 topic=Fixes", "whole type=Release Note"])
    s.expect(report.of_rule(@packs.rule_rego_classifier_failed())).to_equal([])
    s.expect(source.log).to_equal([])
  })
}

///|
test "Use of an extension by a classifier rule: pack of a bundle that names an extension of the configuration" {
  let kb = rp_knowledge([
    ("design", [("releases/1.4.md", tf_release_note)]),
    ("notes", [("releases/1.4.md", tf_release_note)]),
  ])
  let source = FactsSource::new()
  let plan = tf_plan(source, root=[], layers=[
    @packs.Layer::bundle(rp_label("design"), sources=[
      tf_pack("design/rules/notes.yaml", tf_notes_pack),
    ]),
  ])
  let design = tf_view(plan, kb, "/releases/1.4.md", bundle="design")
  let notes = tf_view(plan, kb, "/releases/1.4.md", bundle="notes")
  let design_layer = @packs.LayerOrigin::BundleLayer(rp_label("design"))
  @expect.expect_all(s => {
    // The caller gave no use: the plan has the use of the admitted pack.
    s
    .expect(
      plan
      .extensions()
      .map(planned => (planned.name.as_str(), planned.layer == design_layer)),
    )
    .to_equal([("team-facts", true)])
    s.expect(plan.unusable_extensions().length()).to_equal(0)
    s.expect(tf_facts(design).contains("0.0 type=Fix")).to_equal(true)
    s.expect(tf_facts(notes)).to_equal(["whole type=Release Note"])
    s.expect(source.log.length()).to_equal(1)
  })
}

///|
test "Extension classifier limits: thirty-third extension classifier" {
  let many = StringBuilder()
  many.write_string("pack: team-many\nclassify:\n")
  for index in 0..<32 {
    many.write_string("  - name: note-\{index}\n    extension: team-facts\n")
  }
  let one_more = "pack: ops-more\nclassify:\n  - name: one-more\n    extension: team-other\n"
  let ops = @packs.LayerOrigin::BundleLayer(rp_label("ops"))
  let source = FactsSource::new()
  // The caller read the uses of each pack before the merge, as the command
  // does, so it gives the use of the pack that the merge refuses.
  let plan = tf_plan(
    source,
    root=[tf_pack("rules/many.yaml", many.to_string())],
    layers=[
      @packs.Layer::bundle(rp_label("ops"), sources=[
        tf_pack("ops/rules/more.yaml", one_more),
      ]),
    ],
    uses=[ex_use("team-facts", PolicyRoot), ex_use("team-other", ops)],
  )
  let kb = rp_knowledge([("ops", [("releases/1.4.md", tf_release_note)])])
  tf_view(plan, kb, "/releases/1.4.md", bundle="ops") |> ignore
  let requests = source.log.length()
  let report = tf_report(plan, kb)
  let refused = report.of_rule(@packs.rule_pack_invalid())
  @expect.expect_all(s => {
    s.expect(refused.length()).to_equal(1)
    s
    .expect(
      refused.map(finding => {
        (
          finding.message.contains("ops/rules/more.yaml"),
          finding.message.contains(
            "rule plan would have 33 extension classifiers, which exceeds the limit of 32 extension classifiers",
          ),
        )
      }),
    )
    .to_equal([(true, true)])
    // The 32 classifiers of the policy root ran for the one document.
    s.expect(requests).to_equal(32)
    // The plan does not use the extension of the pack that it refused.
    s
    .expect(plan.extensions().map(planned => planned.name.as_str()))
    .to_equal(["team-facts"])
    s.expect(report.of_rule(@packs.rule_extension_unavailable())).to_equal([])
  })
}

///|
test "Extension classifier failure: instruction limit" {
  let source = tf_failing(InstructionLimit)
  let plan = tf_plan(source, root=[
    tf_pack("rules/notes.yaml", tf_notes_pack_with("")),
  ])
  let view = tf_view(plan, tf_kb(), "/releases/1.4.md")
  @expect.expect_all(s => {
    s
    .expect(@packs.classifier_problems_of_view(view))
    .to_equal([
      (
        "release-note-fixes in rules/notes.yaml: extension team-facts: the call reached the instruction limit",
        @view.FactOrigin::PolicyRoot,
      ),
    ])
    // The fact of the classifier before it stays, and the classifier after
    // it ran.
    s
    .expect(tf_facts(view).filter(fact => !fact.contains("classifier-problem")))
    .to_equal(["0 topic=Fixes", "whole type=Release Note"])
  })
}

///|
test "Extension classifier failure: finding for the failure" {
  let rules =
    #|rules:
    #|  - name: note-needs-owner
    #|    severity: warn
    #|    select: { type: Release Note }
    #|    require: { fields: [owner] }
    #|
  let source = tf_failing(Guest(@extension.GuestMessage("bad ticket table")))
  let plan = tf_plan(source, root=[
    tf_pack("rules/notes.yaml", tf_notes_pack_with(rules)),
  ])
  let report = tf_report(plan, tf_kb())
  let failed = report.of_rule(@packs.rule_rego_classifier_failed())
  @expect.expect_all(s => {
    s
    .expect(
      failed.map(finding => (finding.severity, finding.subject, finding.message)),
    )
    .to_equal([
      (
        @knowledge.Error,
        tf_subject("notes", "/releases/1.4.md"),
        "release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table",
      ),
    ])
    // The finding of a different rule stays.
    s
    .expect(
      report
      .of_rule(rp_rule("note-needs-owner"))
      .map(finding => finding.subject),
    )
    .to_equal([tf_subject("notes", "/releases/1.4.md")])
  })
}

///|
test "Extension classifier failure: extension without the export" {
  let docs : Array[(String, String)] = []
  for index in 0..<5 {
    docs.push(("releases/1.\{index}.md", tf_release_note))
  }
  let kb = rp_knowledge([("notes", docs)])
  let source = tf_failing(NoExport(@packs.classify_export()))
  let plan = tf_plan(source)
  let (report, views) = tf_validation(plan, kb)
  let problems : Array[String] = []
  for pair in views {
    for problem in tf_problems(pair.1) {
      problems.push(problem)
    }
  }
  @expect.expect_all(s => {
    s.expect(problems.length()).to_equal(5)
    for problem in problems {
      s
      .expect(problem)
      .to_equal(
        "release-note-fixes in rules/notes.yaml: extension team-facts: it has no export `classify_v1`",
      )
    }
    s
    .expect(report.of_rule(@packs.rule_rego_classifier_failed()).length())
    .to_equal(5)
    // The host does not count this error, so the call port did not stop.
    s.expect(source.log.length()).to_equal(5)
    s.expect(plan.stopped_extensions().length()).to_equal(0)
    s.expect(report.of_rule(@packs.rule_extension_stopped())).to_equal([])
  })
}

///|
test "Extension classifier and a stopped call port: stop after four failed calls" {
  let docs : Array[(String, String)] = []
  for index in 0..<500 {
    docs.push(("releases/n\{1000 + index}.md", tf_release_note))
  }
  let kb = rp_knowledge([("notes", docs)])
  let source = tf_failing(InstructionLimit)
  let plan = tf_plan(source, root=[
    tf_pack("rules/notes.yaml", tf_notes_pack_with("")),
  ])
  let (report, views) = tf_validation(plan, kb)
  let notes = views.filter(pair => {
    pair.1.has_fact(Whole, @view.FactKey::type_key(), "Release Note")
  })
  let with_problem = notes.filter(pair => tf_problems(pair.1).length() == 1)
  let bundle = rp_bundle(kb, "notes")
  let first_four = ["n1000", "n1001", "n1002", "n1003"].map(name => {
    @okf.DocKey::of(bundle, rp_doc(bundle, "/releases/\{name}.md"))
  })
  let failed = report.of_rule(@packs.rule_rego_classifier_failed())
  let stopped = report.of_rule(@packs.rule_extension_stopped())
  @expect.expect_all(s => {
    s.expect(notes.length()).to_equal(500)
    // The first four documents in the order of the paths have the problem.
    s.expect(with_problem.map(pair => pair.0)).to_equal(first_four)
    // Each other document has the facts of the other classifiers only.
    s
    .expect(
      notes
      .filter(pair => {
        tf_facts(pair.1) == ["0 topic=Fixes", "whole type=Release Note"]
      })
      .length(),
    )
    .to_equal(496)
    s.expect(failed.length()).to_equal(4)
    s
    .expect(stopped.map(finding => (finding.severity, finding.message)))
    .to_equal([
      (
        @knowledge.Error,
        "the extension `team-facts`: the host stopped it in the configuration: four of its calls failed",
      ),
    ])
    // The plan asks the port before it writes a request.
    s.expect(source.log.length()).to_equal(4)
  })
}

///|
test "Call port of an extension classifier: guest that keeps the facts of a bundle" {
  let ops_pack = "pack: ops-notes\nclassify:\n  - name: ops-note-count\n    extension: team-facts\n"
  let kb = rp_knowledge([
    (
      "ops",
      [
        ("guide.md", "---\ntype: Guide\n---\n## Steps\n\nDo it.\n"),
        ("releases/1.4.md", tf_release_note),
      ],
    ),
  ])
  let source = tf_counting()
  let plan = tf_plan(source, layers=[
    @packs.Layer::bundle(rp_label("ops"), sources=[
      tf_pack("ops/rules/notes.yaml", ops_pack),
    ]),
  ])
  // The guide is not a release note: only the classifier of the bundle calls.
  let guide = tf_view(plan, kb, "/guide.md", bundle="ops")
  let note = tf_view(plan, kb, "/releases/1.4.md", bundle="ops")
  let section = @view.Target::Part(@view.PartKey("0"))
  let count = rp_fkey("count")
  guard source.ports is [root_port, ops_port] else {
    fail("the source has \{source.ports.length()} ports, not two")
  }
  @expect.expect_all(s => {
    s.expect(guide.values_of(section, count)).to_equal(["0"])
    // The port of the bundle had one call before the first call of the port
    // of the policy root.
    s
    .expect(note.origins_of(section, count, "0"))
    .to_equal([@view.FactOrigin::PolicyRoot])
    s
    .expect(note.origins_of(section, count, "1"))
    .to_equal([@view.FactOrigin::BundleLayer(@view.LayerLabel("ops"))])
    s.expect(root_port.requests.length()).to_equal(1)
    s.expect(ops_port.requests.length()).to_equal(2)
    s
    .expect(
      source.log.map(request => {
        tf_text(tf_field(tf_json(request), "classifier"))
      }),
    )
    .to_equal(["ops-note-count", "release-note-fixes", "ops-note-count"])
  })
}

///|
test "Extension classifier fact origin: pack of a bundle and an extension of the configuration" {
  let kb = rp_knowledge([("design", [("releases/1.4.md", tf_release_note)])])
  let report_with = (rule : String) => {
    let plan = tf_plan(
      FactsSource::new(),
      root=[tf_pack("rules/root.yaml", "pack: root-notes\nrules:\n" + rule)],
      layers=[
        @packs.Layer::bundle(rp_label("design"), sources=[
          tf_pack("design/rules/notes.yaml", tf_notes_pack),
        ]),
      ],
    )
    let view = tf_view(plan, kb, "/releases/1.4.md", bundle="design")
    (view, tf_report(plan, kb).of_rule(rp_rule("note-needs-fix")).length())
  }
  let (view, without_permit) = report_with(tf_fix_rule("note-needs-fix"))
  let (_, with_permit) = report_with(
    tf_fix_rule("note-needs-fix", trust_lower=true),
  )
  @expect.expect_all(s => {
    s
    .expect(
      view.origins_of(
        Part(@view.PartKey("0.0")),
        @view.FactKey::type_key(),
        "Fix",
      ),
    )
    .to_equal([@view.FactOrigin::BundleLayer(@view.LayerLabel("design"))])
    // A rule of the policy root does not count the fact of the bundle layer.
    s.expect(without_permit).to_equal(1)
    s.expect(with_permit).to_equal(0)
  })
}

///|
test "Order of the calls of extension classifiers: two validations" {
  let tickets = ["PAY-1001", "PAY-1002", "PAY-1003"]
  let kb = rp_knowledge([
    (
      "notes",
      [
        ("releases/1.3.md", tf_note("PAY-1003")),
        ("releases/1.1.md", tf_note("PAY-1001")),
        ("releases/1.2.md", tf_note("PAY-1002")),
      ],
    ),
  ])
  let source = FactsSource::new()
  let plan = tf_plan(source)
  tf_report(plan, kb) |> ignore
  let first = source.log.copy()
  tf_validation(plan, kb) |> ignore
  let second = source.log[first.length():].to_owned()
  @expect.expect_all(s => {
    s.expect(tf_tickets(first, tickets)).to_equal(tickets)
    s.expect(second).to_equal(first)
  })
}

///|
test "Order of the calls of extension classifiers: rule that reads the last document first" {
  let tickets = ["PAY-1003", "PAY-1004"]
  let kb = rp_knowledge([
    (
      "notes",
      [
        ("releases/1.3.md", tf_note("PAY-1003")),
        ("releases/1.4.md", tf_note("PAY-1004")),
      ],
    ),
  ])
  let reads : Array[String] = []
  let reads_last_first = @knowledge.Rule::Rule(
    rp_rule("reads-last-first"),
    @knowledge.Warning,
    ctx => {
      let bundle = rp_bundle(ctx.knowledge, "notes")
      for path in ["/releases/1.4.md", "/releases/1.3.md"] {
        if ctx.view_of(bundle, rp_doc(bundle, path)) is Some(view) {
          reads.push("\{path} \{view.parts_with(type_="Fix").length()}")
        }
      }
      []
    },
  )
  let base = [@knowledge.RuleSet("team", [reads_last_first])]
  let with_rule_sets = FactsSource::new()
  tf_report(tf_plan(with_rule_sets, base~), kb) |> ignore
  let with_selections = FactsSource::new()
  tf_validation(tf_plan(with_selections, base~), kb) |> ignore
  @expect.expect_all(s => {
    // The rule read the two views, the last document first, two times.
    s
    .expect(reads)
    .to_equal([
      "/releases/1.4.md 1", "/releases/1.3.md 1", "/releases/1.4.md 1", "/releases/1.3.md 1",
    ])
    s.expect(tf_tickets(with_rule_sets.log, tickets)).to_equal(tickets)
    s.expect(tf_tickets(with_selections.log, tickets)).to_equal(tickets)
  })
}

///|
test "Documents of the calls of an extension classifier: plan of one bundle and a knowledge of five bundles" {
  let bundles : Array[(String, Array[(String, String)])] = []
  for name in ["apps", "ops", "qa", "web", "zeta"] {
    bundles.push(
      (
        name,
        [
          ("releases/1.3.md", tf_note("PAY-1003")),
          ("releases/1.4.md", tf_note("PAY-1004")),
        ],
      ),
    )
  }
  let kb = rp_knowledge(bundles)
  let source = FactsSource::new()
  let plan = tf_plan(source, scope=[rp_label("ops")])
  let (_, views) = tf_validation(plan, kb)
  let outside = tf_view(plan, kb, "/releases/1.4.md", bundle="web")
  let inside = views.filter(pair => pair.1.parts_with(type_="Fix").length() == 1)
  @expect.expect_all(s => {
    s
    .expect(tf_tickets(source.log, ["PAY-1003", "PAY-1004"]))
    .to_equal(["PAY-1003", "PAY-1004"])
    s.expect(inside.length()).to_equal(2)
    s.expect(tf_facts(outside)).to_equal(["whole type=Release Note"])
    s.expect(source.ports.length()).to_equal(1)
  })
}

///|
test "Documents of the calls of an extension classifier: two rules that read one view" {
  let rules = "rules:\n" +
    tf_fix_rule("note-needs-fix") +
    tf_fix_rule("note-needs-a-fix")
  let source = FactsSource::new()
  let plan = tf_plan(source, root=[
    tf_pack("rules/notes.yaml", tf_notes_pack_with(rules)),
  ])
  let kb = rp_knowledge([
    ("notes", [("releases/1.4.md", tf_note("No ticket:"))]),
  ])
  let report = tf_report(plan, kb)
  @expect.expect_all(s => {
    // Each of the two rules read the view: the note has no fix.
    s.expect(report.of_rule(rp_rule("note-needs-fix")).length()).to_equal(1)
    s.expect(report.of_rule(rp_rule("note-needs-a-fix")).length()).to_equal(1)
    s.expect(source.log.length()).to_equal(1)
  })
}

///|
test "View of each document of an extension classifier: plan with only an extension classifier" {
  let kb = rp_knowledge([
    (
      "notes",
      [("releases/README.md", "# Releases\n\nThe notes of each release.\n")],
    ),
  ])
  let source = tf_failing(Guest(@extension.GuestMessage("bad ticket table")))
  let plan = tf_plan(source, root=[tf_pack("rules/notes.yaml", tf_plain_pack)])
  let readme = tf_subject("notes", "/releases/README.md")
  let failed = tf_report(plan, kb)
    .of_rule(@packs.rule_rego_classifier_failed())
    .filter(finding => finding.subject == readme)
  @expect.expect_all(s => {
    s
    .expect(failed.map(finding => (finding.severity, finding.message)))
    .to_equal([
      (
        @knowledge.Error,
        "release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table",
      ),
    ])
    s.expect(plan.rules().length()).to_equal(0)
  })
}

///|
test "An extension classifier rule without a rule plan gives no fact" {
  let pack = @packs.RulePack(rp_origin("rules/notes.yaml"), tf_plain_pack)
  let base = tf_view(
    tf_plan(FactsSource::new(), root=[]),
    tf_short_kb(),
    "/releases/1.4.md",
  )
  let view = @view.build_view(
    subject=base.subject(),
    text=@text.document_text(tf_short_note),
    outline=base.outline(),
    classifiers=[(pack.classifiers()[0].to_classifier(), PolicyRoot)],
  )
  @expect.expect_all(s => {
    s.expect(base.outline().parts().length()).to_equal(1)
    s.expect(view.facts().length()).to_equal(0)
  })
}
