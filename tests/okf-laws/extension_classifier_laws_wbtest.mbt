// Property-based laws for the extension classifier of a rule pack (the change
// `add-classifier-extensions`): the view of a request is the input of a Rego
// classifier at the same place, a reply is all of its facts or none, and the
// requests of a validation do not depend on the order of the rules or on the
// scope of the rule plan.

///|
/// The choices of one case: the documents of one to three bundles, the rule
/// pack of the policy root, and a rule pack of one bundle. Every value that a
/// case renders is valid by construction, and a shrink keeps it valid.
#derive(Debug)
priv struct ClassifierLawCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for ClassifierLawCase with fn arbitrary(size, state) {
  let choices : ReadOnlyArray[UInt32] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { choices, }
}

///|
impl @shrink.Shrink for ClassifierLawCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
fn ClassifierLawCase::pick(
  self : ClassifierLawCase,
  i : Int32,
  n : Int32,
) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
/// A text with one surrogate that is not in a pair.
fn cl_lone_surrogate() -> String {
  let buf = StringBuilder()
  buf.write_char((0xD83D).unsafe_to_char())
  buf.to_string()
}

///|
/// The bundles of the case: one to three.
fn ClassifierLawCase::bundle_names(self : ClassifierLawCase) -> Array[String] {
  let all = ["apps", "ops", "web"]
  let names = []
  for index in 0..<(1 + self.pick(0, 3)) {
    names.push(all[index])
  }
  names
}

///|
/// The text of one document: a release note, a guide or a document without
/// frontmatter, with one or two sections of one or two paragraphs. A title or
/// a line can have a character outside the Basic Multilingual Plane or a
/// surrogate that is not in a pair.
///
/// Each release note and each guide has the same frontmatter title, and a
/// document can end with a link to the first document of the next bundle. The
/// rules `unique` and `links` of a case thus read documents of two bundles.
fn ClassifierLawCase::document_text(
  self : ClassifierLawCase,
  bundle : Int32,
  doc : Int32,
) -> String {
  let at = 20 + bundle * 31 + doc * 7
  let lone = cl_lone_surrogate()
  let titles = ["Fixes", "Notes", "Ünï 🌙", "Fix" + lone + "es"]
  let lines = [
    "PAY-1042 No crash on start.",
    "Sometimes no crash on start.",
    "OPS-0007 The disk is full 🌙.",
    "A " + lone + " line.",
    "ABC-1234",
  ]
  let buf = StringBuilder()
  // The first document of the first bundle is a release note, so each case
  // has a document that each classifier of the case applies to.
  let kind = if bundle == 0 && doc == 0 { 0 } else { self.pick(at, 3) }
  if kind == 0 {
    buf.write_string("---\ntype: Release Note\ntitle: Notes\n---\n")
  } else if kind == 1 {
    buf.write_string("---\ntype: Guide\ntitle: Notes\n---\n")
  }
  for section in 0..<(1 + self.pick(at + 1, 2)) {
    buf.write_string("## ")
    buf.write_string(titles[self.pick(at + 2 + section, titles.length())])
    buf.write_string("\n\n")
    for paragraph in 0..<(1 + self.pick(at + 4 + section, 2)) {
      buf.write_string(
        lines[self.pick(at + 6 + section * 2 + paragraph, lines.length())],
      )
      buf.write_string("\n\n")
    }
  }
  if self.pick(at + 12, 2) == 0 {
    let names = self.bundle_names()
    let next = names[(bundle + 1) % names.length()]
    buf.write_string("See [the other notes](../../\{next}/releases/n0.md).\n")
  }
  buf.to_string()
}

///|
/// The knowledge of the case, or with `only` the same documents of that one
/// bundle.
fn ClassifierLawCase::knowledge(
  self : ClassifierLawCase,
  only? : String,
) -> @okf.Knowledge raise {
  let files : Array[(String, String)] = []
  for bundle, name in self.bundle_names() {
    guard only is None || only == Some(name) else { continue }
    files.push(("\{name}/index.md", "---\nokf_version: \"0.3\"\n---\n"))
    for doc in 0..<(1 + self.pick(10 + bundle, 3)) {
      files.push(
        ("\{name}/releases/n\{doc}.md", self.document_text(bundle, doc)),
      )
    }
  }
  @okf.discover(@okf.DocumentSet::of_texts(files))
}

///|
/// What stands in the place of the classifier rule `release-note-fixes`.
priv enum ClassifierPlace {
  /// The extension classifier.
  Extension
  /// A Rego classifier that gives its input as the value of the fact `seen`
  /// about the part `0`.
  RegoEcho
}

///|
/// The rules of the rule pack of the case, in the order of the pack.
fn ClassifierLawCase::rules(self : ClassifierLawCase) -> Array[String] {
  let all = [
    "  - name: note-needs-fix\n    severity: error\n    select: { type: Release Note }\n    parts: { of: { type: Fix }, min: 1 }\n",
    "  - name: guide-needs-fix\n    severity: warn\n    select: { type: Guide }\n    parts: { of: { type: Fix }, min: 1 }\n",
    "  - name: note-needs-owner\n    severity: warn\n    select: { type: Release Note }\n    require: { fields: [owner] }\n",
    // These two rules read the documents of each bundle of the knowledge.
     "  - name: note-unique-title\n    severity: warn\n    select: { type: Release Note }\n    unique: title\n",
    "  - name: note-links-note\n    severity: warn\n    select: { type: Release Note }\n    links: { to: { type: Release Note }, min: 1 }\n",
  ]
  // The places 46 and 47 are the places of the rule layers of the case.
  let places = [43, 44, 45, 48, 49]
  let rules = []
  for index, rule in all {
    if self.pick(places[index], 3) != 0 {
      rules.push(rule)
    }
  }
  rules
}

///|
/// The rule pack `rules/notes.yaml` of the policy root: the classifier rule
/// `release-note-fixes` with or without a document selector, a pattern
/// classifier before it, after it or not at all, a second extension
/// classifier or none, and the rules of the case.
fn ClassifierLawCase::root_pack(
  self : ClassifierLawCase,
  place~ : ClassifierPlace = Extension,
  reversed~ : Bool = false,
) -> String {
  let topic = "  - name: section-topic\n    match: { kind: section, title: \"{topic}\" }\n    assert: { topic: \"{topic}\" }\n"
  let topic_place = self.pick(40, 3)
  let buf = StringBuilder()
  buf.write_string("pack: team-notes\nclassify:\n")
  if topic_place == 0 {
    buf.write_string(topic)
  }
  buf.write_string("  - name: release-note-fixes\n")
  if self.pick(41, 2) == 0 {
    buf.write_string("    in: { type: Release Note }\n")
  }
  match place {
    Extension => buf.write_string("    extension: team-facts\n")
    RegoEcho =>
      buf.write_string(
        "    rego: |\n      package echo\n      facts contains {\"part\": \"0\", \"key\": \"seen\", \"value\": json.marshal(input)}\n",
      )
  }
  if topic_place == 1 {
    buf.write_string(topic)
  }
  if self.pick(42, 3) == 0 {
    buf.write_string(
      "  - name: release-note-owners\n    extension: team-facts\n",
    )
  }
  let rules = if reversed { self.rules().rev() } else { self.rules() }
  if !rules.is_empty() {
    buf.write_string("rules:\n")
    for rule in rules {
      buf.write_string(rule)
    }
  }
  buf.to_string()
}

///|
/// The rule layers of the bundles: none, or one bundle with a rule pack that
/// has an extension classifier for each of its documents.
fn ClassifierLawCase::layers(
  self : ClassifierLawCase,
) -> Array[@packs.Layer] raise {
  guard self.pick(46, 2) == 0 else { return [] }
  let names = self.bundle_names()
  let name = names[self.pick(47, names.length())]
  let pack = "pack: \{name}-more\nclassify:\n  - name: \{name}-note-fixes\n    extension: team-facts\n"
  [
    @packs.Layer::bundle(@okf.BundleLabel(name), sources=[
      PackSource(
        @packs.PackLoad::read(
          @packs.PackOrigin("\{name}/rules/more.yaml"),
          pack,
        ),
      ),
    ]),
  ]
}

///|
/// A call port whose reply is a function of its request. It records each
/// request in the record of its source.
priv struct LawPort {
  log : Array[String]
  /// False for a request whose bytes are not valid UTF-8.
  valid : Array[Bool]
  answer : (String) -> String
}

///|
impl @extension.ExtensionPort for LawPort with fn call(
  self,
  _export_name,
  request,
) {
  let (text, valid) = try @utf8.decode(request) catch {
    _ => (@utf8.decode_lossy(request), false)
  } noraise {
    text => (text, true)
  }
  self.log.push(text)
  self.valid.push(valid)
  @utf8.encode((self.answer)(text))
}

///|
impl @extension.ExtensionPort for LawPort with fn stop_reason(_self) {
  None
}

///|
fn cl_json(text : String) -> Json {
  @json.parse(text) catch {
    _ => Json::null()
  }
}

///|
fn cl_field(json : Json, key : String) -> Json {
  match json {
    Object(fields) => fields.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
/// The key, the start and the end of each part of the view of a request.
fn cl_parts(request : String) -> Array[(String, Int32, Int32)] {
  let found = []
  if cl_field(cl_field(cl_json(request), "view"), "parts") is Array(parts) {
    for part in parts {
      if part
        is {
          "key": String(key),
          "start": Number(start, ..),
          "end": Number(end, ..),
          ..
        } {
        found.push((key, start.to_int(), end.to_int()))
      }
    }
  }
  found
}

///|
/// True when the text starts with a ticket, such as `PAY-1042`.
fn cl_starts_with_ticket(text : String) -> Bool {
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
fn cl_example_reply(request : String) -> String {
  let view = cl_field(cl_json(request), "view")
  guard cl_field(view, "parts") is Array(parts) &&
    cl_field(view, "lines") is Array(lines) else {
    return "{\"facts\":[]}"
  }
  let facts : Array[String] = []
  for part in parts {
    guard part
      is {
        "kind": String("paragraph"),
        "key": String(key),
        "start": Number(start, ..),
        ..
      } else {
      continue
    }
    for line in lines {
      guard line
        is { "start": Number(line_start, ..), "text": String(text), .. } &&
        line_start == start else {
        continue
      }
      if cl_starts_with_ticket(text) {
        let from = start.to_int()
        let to = from + 8
        let ticket = text[:8].to_owned()
        facts.push("{\"part\":\"\{key}\",\"key\":\"type\",\"value\":\"Fix\"}")
        facts.push(
          "{\"part\":\"\{key}\",\"start\":\{from},\"end\":\{to},\"key\":\"ticket\",\"value\":\"\{ticket}\"}",
        )
      }
      break
    }
  }
  "{\"facts\":[" + facts.join(",") + "]}"
}

///|
/// A guest that gives each part of its request the fact `law: v`. With
/// `bad`, the list also has one fact object that is not valid, at a place and
/// of a kind that the two numbers give.
fn cl_law_reply(bad : (Int32, Int32)?) -> (String) -> String {
  request => {
    let parts = cl_parts(request)
    let facts : Array[String] = parts.map(part => {
      "{\"part\":\"\{part.0}\",\"key\":\"law\",\"value\":\"v\"}"
    })
    if bad is Some((place, kind)) {
      let (key, start, end) = if parts.is_empty() {
        ("0", 0, 0)
      } else {
        parts[0]
      }
      let past = end + 1000
      let object = match kind {
        0 => "{\"part\":\"9.9.9\",\"key\":\"law\",\"value\":\"v\"}"
        1 =>
          "{\"part\":\"\{key}\",\"start\":\{start},\"end\":\{past},\"key\":\"law\",\"value\":\"v\"}"
        2 =>
          "{\"part\":\"\{key}\",\"key\":\"law\",\"value\":\"v\",\"origin\":\"policy-root\"}"
        _ => "{\"part\":\"\{key}\",\"key\":\"law\",\"value\":null}"
      }
      facts.insert(place % (facts.length() + 1), object)
    }
    "{\"facts\":[" + facts.join(",") + "]}"
  }
}

///|
/// The record of the requests of a rule plan.
priv struct LawRecord {
  log : Array[String]
  valid : Array[Bool]
}

///|
fn LawRecord::new() -> LawRecord {
  { log: [], valid: [], }
}

///|
/// A rule plan of the case with a test double for `team-facts`. Each question
/// of the plan for the extension gives a new call port.
fn ClassifierLawCase::plan(
  self : ClassifierLawCase,
  record : LawRecord,
  answer~ : (String) -> String = cl_example_reply,
  place~ : ClassifierPlace = Extension,
  reversed~ : Bool = false,
  scope? : String,
  base~ : Array[@knowledge.RuleSet] = [],
) -> @packs.RulePlan raise {
  let policy = @packs.PolicyLayer(sources=[
    PackSource(
      @packs.PackLoad::read(
        @packs.PackOrigin("rules/notes.yaml"),
        self.root_pack(place~, reversed~),
      ),
    ),
  ])
  let layers = self.layers()
  let extensions = @packs.ExtensionSource(() => {
    @extension.ExtensionSet(name => {
      guard name.as_str() == "team-facts" else { return None }
      let port : LawPort = { log: record.log, valid: record.valid, answer, }
      Some(Loaded(port))
    })
  })
  // The Rego classifier of a case gives its input as one value, which has
  // more code points than the default limit of a small document.
  let limits = @packs.RegoClassifierLimits(max_code_points_base=4000000)
  match scope {
    Some(bundle) =>
      @packs.RulePlan::merge(base, policy, layers, extensions~, limits~, scope=[
        @okf.BundleLabel(bundle),
      ])
    None => @packs.RulePlan::merge(base, policy, layers, extensions~, limits~)
  }
}

///|
/// The facts of a view that are not the fact of a problem, as text.
fn cl_facts(view : @view.ResourceView) -> Array[String] {
  let out : Array[String] = []
  for fact in view.facts() {
    guard fact.key().as_str() != "classifier-problem" else { continue }
    let target = match fact.target() {
      Whole => "whole"
      Part(key) => key.as_str()
      Within(key, range) => "\{key.as_str()}[\{range.start()}..\{range.end()}]"
    }
    out.push("\{target} \{fact.key().as_str()}=\{fact.value()}")
  }
  out
}

///|
/// The text with U+FFFD in the place of each surrogate that is not in a pair.
fn cl_replace_lone_surrogates(text : String) -> String {
  let buf = StringBuilder()
  let length = text.length()
  let mut index = 0
  while index < length {
    let unit = text.code_unit_at(index).to_int()
    if unit >= 0xD800 && unit <= 0xDBFF && index + 1 < length {
      let next = text.code_unit_at(index + 1).to_int()
      if next >= 0xDC00 && next <= 0xDFFF {
        buf.write_string(text[index:index + 2].to_owned())
        index += 2
        continue
      }
    }
    if unit >= 0xD800 && unit <= 0xDFFF {
      buf.write_char('\u{FFFD}')
    } else {
      buf.write_string(text[index:index + 1].to_owned())
    }
    index += 1
  }
  buf.to_string()
}

///|
/// The requests of one validation of the knowledge with the plan, and the
/// findings of its report.
fn cl_validate(
  plan : @packs.RulePlan,
  knowledge : @okf.Knowledge,
) -> ReadOnlyArray[@knowledge.Finding] {
  plan
  .validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(1700000000000L)),
  )
  .report()
  .findings()
}

///|
/// A rule that reads the view of each document, the last document first.
fn cl_reads_last_first() -> @knowledge.RuleSet raise {
  @knowledge.RuleSet("team", [
    @knowledge.Rule::Rule(@knowledge.RuleName("reads-last-first"), Warning, ctx => {
      for pair in ctx.knowledge.documents().rev() {
        ctx.view_of(pair.0, pair.1) |> ignore
      }
      []
    }),
  ])
}

///|
test "law: the view of the request of an extension classifier is the input of a Rego classifier at the same place" {
  @expect.for_all(
    (input : ClassifierLawCase) => {
      let knowledge = input.knowledge()
      let record = LawRecord::new()
      let with_extension = input.plan(record)
      let with_rego = input.plan(LawRecord::new(), place=RegoEcho)
      let section = @view.Target::Part(@view.PartKey("0"))
      let seen_key = @view.FactKey("seen")
      let different : Array[String] = []
      let mut compared = 0
      for pair in knowledge.documents() {
        let (bundle, doc) = pair
        let path = doc.path().to_string()
        // The index of a bundle has no part, so a Rego classifier can give
        // no fact about it.
        guard path != "/index.md" else { continue }
        let before = record.log.length()
        with_extension.view_of(bundle, doc).view() |> ignore
        let requests = record.log[before:]
          .iter()
          .filter(request => {
            cl_field(cl_json(request), "classifier")
            is String("release-note-fixes")
          })
          .collect()
        let seen = with_rego
          .view_of(bundle, doc)
          .view()
          .value_of(section, seen_key)
        match (requests, seen) {
          ([], None) => ()
          ([request], Some(seen)) => {
            compared += 1
            let rego_input = cl_json(cl_replace_lone_surrogates(seen))
            if rego_input is Null ||
              cl_field(cl_json(request), "view") != rego_input {
              different.push(path)
            }
          }
          _ =>
            different.push(
              "\{path}: \{requests.length()} requests and the input \{seen is Some(_)}",
            )
        }
      }
      @expect.expect_all(s => {
        s.expect(different, label="documents").to_equal([])
        s.expect(compared > 0, label="compared documents").to_equal(true)
        s
        .expect(record.valid.contains(false), label="request not UTF-8")
        .to_equal(false)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0301UL,
  )
}

///|
test "law: a reply with one fact object that is not valid gives no fact" {
  @expect.for_all(
    (input : (ClassifierLawCase, UInt32, UInt32)) => {
      let (case, place_raw, kind_raw) = input
      let place = (place_raw % 64U).reinterpret_as_int()
      let kind = (kind_raw % 4U).reinterpret_as_int()
      let knowledge = case.knowledge()
      let record = LawRecord::new()
      let with_bad = case.plan(record, answer=cl_law_reply(Some((place, kind))))
      let with_valid = case.plan(LawRecord::new(), answer=cl_law_reply(None))
      let with_none = case.plan(LawRecord::new(), answer=_ => "{\"facts\":[]}")
      let wrong : Array[String] = []
      let mut refused = 0
      let mut given = 0
      for pair in knowledge.documents() {
        let (bundle, doc) = pair
        let path = doc.path().to_string()
        let before = record.log.length()
        let bad_view = with_bad.view_of(bundle, doc).view()
        let calls = record.log.length() - before
        let problems = @packs.classifier_problems_of_view(bad_view).length()
        // Each call of the document gave a reply that is not valid: the view
        // has one problem for each call and the facts of a view without a
        // fact of the extension.
        if problems != calls ||
          cl_facts(bad_view) != cl_facts(with_none.view_of(bundle, doc).view()) {
          wrong.push(path)
        }
        refused += calls
        given += cl_facts(with_valid.view_of(bundle, doc).view())
          .filter(fact => fact.has_suffix(" law=v"))
          .length()
      }
      @expect.expect_all(s => {
        s.expect(wrong, label="documents").to_equal([])
        s.expect(refused > 0, label="refused replies").to_equal(true)
        // The same list without the object that is not valid gives its facts.
        s.expect(given > 0, label="facts of the valid list").to_equal(true)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0302UL,
  )
}

///|
test "law: two validations of equal inputs make equal requests in the same order" {
  @expect.for_all(
    (input : ClassifierLawCase) => {
      let first = LawRecord::new()
      let second = LawRecord::new()
      let first_findings = cl_validate(input.plan(first), input.knowledge())
      let second_findings = cl_validate(input.plan(second), input.knowledge())
      @expect.expect_all(s => {
        s.expect(first.log.is_empty(), label="no request").to_equal(false)
        s.expect(second.log, label="requests").to_equal(first.log)
        s.expect(second_findings, label="findings").to_equal(first_findings)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0303UL,
  )
}

///|
test "law: the requests of a validation do not change when the rules of the plan change their order" {
  @expect.for_all(
    (input : ClassifierLawCase) => {
      let knowledge = input.knowledge()
      let in_order = LawRecord::new()
      let reversed = LawRecord::new()
      let last_first = LawRecord::new()
      cl_validate(input.plan(in_order), knowledge) |> ignore
      cl_validate(input.plan(reversed, reversed=true), knowledge) |> ignore
      // A rule that reads the views in the reverse order runs before the
      // rules of the pack.
      cl_validate(
        input.plan(last_first, reversed=true, base=[cl_reads_last_first()]),
        knowledge,
      )
      |> ignore
      @expect.expect_all(s => {
        s.expect(in_order.log.is_empty(), label="no request").to_equal(false)
        s
        .expect(reversed.log, label="rules in the reverse order")
        .to_equal(in_order.log)
        s
        .expect(last_first.log, label="rule that reads the last view first")
        .to_equal(in_order.log)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0304UL,
  )
}

///|
test "law: the findings for the documents of a scope are equal with the scope and without it" {
  let fewer : Ref[Int32] = Ref(0)
  let across_unique : Ref[Int32] = Ref(0)
  let across_links : Ref[Int32] = Ref(0)
  @expect.for_all(
    (input : ClassifierLawCase) => {
      let knowledge = input.knowledge()
      let names = input.bundle_names()
      let scope = names[input.pick(60, names.length())]
      let label = @okf.BundleLabel(scope)
      let in_scope = (findings : ReadOnlyArray[@knowledge.Finding]) => {
        findings
        .iter()
        .filter(finding => {
          finding.subject is InBundle(found, _) && found == label
        })
        .collect()
      }
      let scoped = LawRecord::new()
      let full = LawRecord::new()
      let alone = LawRecord::new()
      let scoped_findings = in_scope(
        cl_validate(input.plan(scoped, scope~), knowledge),
      )
      let full_findings = in_scope(cl_validate(input.plan(full), knowledge))
      // The requests for the documents of the scope: a validation of a
      // knowledge that has only that bundle. A request has no path, so the
      // record of the full plan does not show which requests these are.
      cl_validate(input.plan(alone), input.knowledge(only=scope)) |> ignore
      if scoped.log.length() < full.log.length() {
        fewer.val += 1
      }
      // A finding of `unique` names each other document with the same title,
      // and a document of a different bundle has the label of its bundle.
      if scoped_findings
        .iter()
        .any(finding => {
          finding.rule.to_string() == "note-unique-title" &&
          finding.message.contains(":/releases/")
        }) {
        across_unique.val += 1
      }
      // The rule `links` reads a different bundle when a release note of the
      // scope has the link to the next bundle.
      if names.length() > 1 &&
        input.rules().iter().any(rule => rule.contains("note-links-note")) &&
        knowledge
        .documents()
        .iter()
        .any(pair => {
          pair.0.label() == label &&
          pair.1.text().contains("type: Release Note") &&
          pair.1.text().contains("](../../")
        }) {
        across_links.val += 1
      }
      @expect.expect_all(s => {
        s.expect(scoped_findings, label="findings").to_equal(full_findings)
        // The plan with the scope asks for the documents of the scope, in
        // the same order, and for no other document.
        s.expect(scoped.log, label="requests").to_equal(alone.log)
      })
    },
    count=100,
    max_size=50,
    max_shrinks=200,
    seed=0xe106_0305UL,
  )
  // The law is about something only when the scope leaves documents out, and
  // when a rule of the case reads a document of a different bundle.
  @expect.expect_all(s => {
    s.expect(fewer.val > 0, label="cases with fewer requests").to_equal(true)
    s
    .expect(across_unique.val > 0, label="cases with a finding of unique")
    .to_equal(true)
    s
    .expect(across_links.val > 0, label="cases with a link to the next bundle")
    .to_equal(true)
  })
}
