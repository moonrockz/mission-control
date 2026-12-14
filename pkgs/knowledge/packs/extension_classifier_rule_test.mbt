// The key, the request and the reply of an extension classifier: the
// scenarios of the capability `okf/extension-classifiers`.

///|
/// The rule pack of the example without a document selector.
let tf_plain_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    extension: team-facts
  #|

///|
/// A document in which the range of the paragraph `0.0` is 6 to 40.
let tf_short_note : String = "## Ab\nPAY-1042 No crash on start of app.\n"

///|
fn tf_kb() -> @okf.Knowledge raise {
  rp_knowledge([("notes", [("releases/1.4.md", tf_release_note)])])
}

///|
fn tf_short_kb() -> @okf.Knowledge raise {
  rp_knowledge([("notes", [("releases/1.4.md", tf_short_note)])])
}

///|
/// A source whose guest gives one fixed reply.
fn tf_fixed(reply : String) -> FactsSource {
  FactsSource::new(answer=(_, _) => reply)
}

///|
/// The line and the problem of a rule pack that does not parse.
fn tf_parse_problem(yaml : String) -> (Int32, @packs.PackProblem)? {
  try @packs.RulePack(rp_origin("rules/notes.yaml"), yaml) catch {
    PackError(line~, problem~) => Some((line, problem))
  } noraise {
    _ => None
  }
}

///|
/// The values of the facts `classifier-problem` of a view.
fn tf_problems(view : @view.ResourceView) -> Array[String] {
  @packs.classifier_problems_of_view(view).iter().map(pair => pair.0).collect()
}

///|
fn tf_lone_surrogate() -> String {
  let buf = StringBuilder()
  buf.write_char((0xD83D).unsafe_to_char())
  buf.to_string()
}

///|
fn tf_count(text : String, wanted : Char) -> Int32 {
  let mut count = 0
  for char in text {
    if char == wanted {
      count += 1
    }
  }
  count
}

///|
/// The pack of a view test: a pattern classifier, and then the classifier
/// `release-note-fixes` with the body that the test gives.
fn tf_pack_with_body(body : String) -> String {
  let buf = StringBuilder()
  buf.write_string(
    (
      #|pack: team-notes
      #|classify:
      #|  - name: section-topic
      #|    match: { kind: section, title: "{topic}" }
      #|    assert: { topic: "{topic}" }
      #|  - name: release-note-fixes
      #|    in: { type: Release Note }
      #|
    ),
  )
  buf.write_string(body)
  buf.to_string()
}

///|
/// The body of a Rego classifier that gives its input as the value of a fact
/// about the part `0`.
let tf_echo_body : String =
  #|    rego: |
  #|      package echo
  #|      facts contains {"part": "0", "key": "seen", "value": json.marshal(input)}
  #|

///|
/// The `view` of the request of the extension classifier, and the input of a
/// Rego classifier at the same place for the same document.
fn tf_view_and_rego_input(
  kb : @okf.Knowledge,
  path : String,
) -> (FactsSource, Json, Json) raise {
  let source = FactsSource::new()
  let with_extension = tf_plan(source, root=[
    tf_pack(
      "rules/notes.yaml",
      tf_pack_with_body("    extension: team-facts\n"),
    ),
  ])
  tf_view(with_extension, kb, path) |> ignore
  let with_rego = tf_plan(FactsSource::new(), root=[
    tf_pack("rules/notes.yaml", tf_pack_with_body(tf_echo_body)),
  ])
  let seen = tf_view(with_rego, kb, path).value_of(
    Part(@view.PartKey("0")),
    rp_fkey("seen"),
  )
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  guard seen is Some(seen) else { fail("the Rego classifier gave no fact") }
  (source, tf_field(tf_json(request), "view"), tf_json(seen))
}

///|
test "Extension classifier rule: rule with a document selector" {
  let pack = @packs.RulePack(rp_origin("rules/notes.yaml"), tf_notes_pack)
  let kb = rp_knowledge([
    (
      "notes",
      [
        ("releases/1.4.md", tf_release_note),
        (
          "guide.md", "---\ntype: Guide\n---\n## Fixes\n\nPAY-1042 No crash on start.\n",
        ),
      ],
    ),
  ])
  let source = FactsSource::new()
  let plan = tf_plan(source)
  let note = tf_view(plan, kb, "/releases/1.4.md")
  let guide = tf_view(plan, kb, "/guide.md")
  guard pack.classifiers()[:] is [rule] else {
    fail(
      "the pack has \{pack.classifiers().length()} classifier rules, not one",
    )
  }
  @expect.expect_all(s => {
    s
    .expect(rule.extension_name().map(name => name.as_str()))
    .to_equal(Some("team-facts"))
    s.expect(rule.in_selector() is Some(_)).to_equal(true)
    s.expect(rule.is_rego()).to_equal(false)
    s.expect(pack.extension_classifier_count()).to_equal(1)
    s.expect(tf_facts(note).contains("0.0 type=Fix")).to_equal(true)
    s.expect(tf_facts(guide).contains("0.0 type=Fix")).to_equal(false)
    s.expect(source.log.length()).to_equal(1)
  })
}

///|
test "Extension classifier rule: extension together with a pattern" {
  let conflicts = [
    ("match", "match: { kind: paragraph }"),
    ("where", "where: { n: [a] }"),
    ("ignore-case", "ignore-case: true"),
    ("assert", "assert: { type: Fix }"),
    ("rego", "rego: package x"),
  ]
  @expect.expect_all(s => {
    for pair in conflicts {
      let (key, entry) = pair
      let yaml = "pack: team-notes\nclassify:\n  - name: release-note-fixes\n    extension: team-facts\n    \{entry}\n"
      let expected : (Int32, @packs.PackProblem)? = Some(
        (
          4,
          InvalidRuleKey(
            "release-note-fixes",
            "extension",
            "cannot be combined with `\{key}`",
          ),
        ),
      )
      s.expect(tf_parse_problem(yaml)).to_equal(expected)
    }
    let message = @packs.PackProblem::InvalidRuleKey(
      "release-note-fixes", "extension", "cannot be combined with `match`",
    ).message()
    s.expect(message.contains("release-note-fixes")).to_equal(true)
    s.expect(message.contains("`match`")).to_equal(true)
  })
}

///|
test "Extension classifier rule: value that is not an extension name" {
  let not_a_name = "pack: team-notes\nclassify:\n  - name: release-note-fixes\n    extension: Team Facts\n"
  let not_a_text = "pack: team-notes\nclassify:\n  - name: release-note-fixes\n    extension: { name: team-facts }\n"
  let name_problem : (Int32, @packs.PackProblem)? = Some(
    (
      4,
      InvalidRuleKey(
        "release-note-fixes", "extension", "`Team Facts` is not an extension name: lower-case letters, digits and single hyphens, with a letter first",
      ),
    ),
  )
  let text_problem : (Int32, @packs.PackProblem)? = Some(
    (
      4,
      InvalidRuleKey(
        "release-note-fixes", "extension", "must be the name of an extension",
      ),
    ),
  )
  @expect.expect_all(s => {
    s.expect(tf_parse_problem(not_a_name)).to_equal(name_problem)
    s.expect(tf_parse_problem(not_a_text)).to_equal(text_problem)
  })
}

///|
test "Classifier rules in packs: extension classifier rule in a pack" {
  let pack = @packs.RulePack(
    rp_origin("rules/notes.yaml"),
    (
      #|pack: team-notes
      #|classify:
      #|  - name: first-mark
      #|    match: { kind: paragraph }
      #|    assert: { type: Note }
      #|  - name: release-note-fixes
      #|    extension: team-facts
      #|  - name: last-mark
      #|    match: { kind: section }
      #|    assert: { type: Topic }
      #|
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(
      pack
      .classifiers()
      .map(rule => {
        (rule.name().to_string(), rule.extension_name().map(n => n.as_str()))
      }),
    )
    .to_equal([
      ("first-mark", None),
      ("release-note-fixes", Some("team-facts")),
      ("last-mark", None),
    ])
    s
    .expect(pack.extension_names().map(name => name.as_str()))
    .to_equal(["team-facts"])
  })
}

///|
test "Extension classifier request: view that is equal to the input of a Rego classifier" {
  let (source, view, rego_input) = tf_view_and_rego_input(
    tf_kb(),
    "/releases/1.4.md",
  )
  guard source.ports is [port] else {
    fail("the source has \{source.ports.length()} ports, not one")
  }
  @expect.expect_all(s => {
    s.expect(view).to_equal(rego_input)
    // The view has a fact of the classifier before it, so the two inputs are
    // not equal only because they are empty.
    s.expect(source.log[0].contains("\"topic\":[\"Fixes\"]")).to_equal(true)
    s.expect(port.exports).to_equal(["classify_v1"])
  })
}

///|
test "Extension classifier request: fact of a lower layer" {
  let kb = rp_knowledge([("ops", [("releases/1.4.md", tf_release_note)])])
  let step_pack =
    #|pack: ops-steps
    #|classify:
    #|  - name: ops-step
    #|    match: { kind: paragraph }
    #|    assert: { type: Step }
    #|
  // The policy root has the extension classifier, and the bundle gives a fact.
  let root_source = FactsSource::new()
  let root_plan = tf_plan(root_source, layers=[
    @packs.Layer::bundle(rp_label("ops"), sources=[
      tf_pack("ops/rules/steps.yaml", step_pack),
    ]),
  ])
  let root_view = tf_view(root_plan, kb, "/releases/1.4.md", bundle="ops")
  // The bundle has the extension classifier, and the policy root gives a fact.
  let bundle_source = FactsSource::new()
  let bundle_plan = tf_plan(
    bundle_source,
    root=[tf_pack("rules/steps.yaml", step_pack)],
    layers=[
      @packs.Layer::bundle(rp_label("ops"), sources=[
        tf_pack("ops/rules/notes.yaml", tf_notes_pack),
      ]),
    ],
  )
  tf_view(bundle_plan, kb, "/releases/1.4.md", bundle="ops") |> ignore
  guard root_source.log is [root_request] else {
    fail("the extension of the policy root has no single request")
  }
  guard bundle_source.log is [bundle_request] else {
    fail("the extension of the bundle has no single request")
  }
  @expect.expect_all(s => {
    // The bundle gave the fact, so the test does not pass without it.
    s.expect(tf_facts(root_view).contains("0.0 type=Step")).to_equal(true)
    s.expect(root_request.contains("Step")).to_equal(false)
    // A lower layer trusts the policy root, so its request has the fact.
    s.expect(bundle_request.contains("\"type\":[\"Step\"]")).to_equal(true)
  })
}

///|
test "Extension classifier request: fact of a lower layer that the view has before the classifier" {
  // The classifiers of the policy root run before the classifiers of a
  // bundle, so the fact of the test above is not in the view at the time of
  // the request. A fact of the caller is in the view before each classifier:
  // only the trust of the rule layer keeps such a fact of a bundle out of the
  // request of the policy root.
  let kb = rp_knowledge([("ops", [("releases/1.4.md", tf_release_note)])])
  let paragraph = @view.Target::Part(@view.PartKey("0.0"))
  let request_and_view = (origin : @view.FactOrigin) => {
    let source = FactsSource::new()
    let plan = @packs.RulePlan::merge(
      [],
      @packs.PolicyLayer(sources=[tf_pack("rules/notes.yaml", tf_notes_pack)]),
      [],
      extensions=source.source(),
      caller_facts=(_, _) => {
        [
          (
            @view.Fact(target=paragraph, key=rp_fkey("area"), value="Deploy"),
            origin,
          ),
        ]
      },
    )
    let view = tf_view(plan, kb, "/releases/1.4.md", bundle="ops")
    (source.log, tf_facts(view).contains("0.0 area=Deploy"))
  }
  let (of_bundle, bundle_in_view) = request_and_view(
    BundleLayer(@view.LayerLabel("ops")),
  )
  let (of_program, program_in_view) = request_and_view(BuiltIn)
  guard of_bundle is [bundle_request] else {
    fail("the extension has no single request for the fact of the bundle")
  }
  guard of_program is [program_request] else {
    fail("the extension has no single request for the fact of the program")
  }
  @expect.expect_all(s => {
    s.expect(bundle_in_view).to_equal(true)
    s.expect(bundle_request.contains("Deploy")).to_equal(false)
    // The policy root trusts a fact of the program, so the request has it:
    // the request above is without the fact only because of its origin.
    s.expect(program_in_view).to_equal(true)
    s.expect(program_request.contains("\"area\":[\"Deploy\"]")).to_equal(true)
  })
}

///|
test "Extension classifier request: request without a path" {
  let kb = rp_knowledge([
    (
      "notes",
      [
        ("releases/1.4.md", tf_release_note),
        (
          "releases/1.3.md", "---\ntype: Release Note\n---\n## Fixes\n\nOTHER-DOCUMENT text.\n",
        ),
      ],
    ),
  ])
  let source = FactsSource::new()
  tf_view(tf_plan(source), kb, "/releases/1.4.md") |> ignore
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  let document = tf_json(request)
  let view = tf_field(document, "view")
  let part_keys : Array[String] = []
  for part in tf_items(tf_field(view, "parts")) {
    for key in tf_keys(part) {
      if !part_keys.contains(key) {
        part_keys.push(key)
      }
    }
  }
  part_keys.sort_by((a, b) => @okf.lexical_compare(a, b))
  @expect.expect_all(s => {
    s.expect(tf_keys(document)).to_equal(["classifier", "view"])
    s.expect(tf_keys(view)).to_equal(["lines", "parts", "ranges", "resource"])
    s.expect(tf_keys(tf_field(view, "resource"))).to_equal(["facts"])
    s
    .expect(part_keys)
    .to_equal([
      "end", "facts", "first_line", "key", "kind", "last_line", "level", "parent",
      "start", "title",
    ])
    for absent in ["1.4", "releases", "OTHER-DOCUMENT", "origin", "notes/"] {
      s.expect((absent, request.contains(absent))).to_equal((absent, false))
    }
  })
}

///|
test "Extension classifier request: two rules for one extension" {
  let two_rules =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-fixes
    #|    extension: team-facts
    #|  - name: release-note-owners
    #|    extension: team-facts
    #|
  let source = FactsSource::new()
  let plan = tf_plan(source, root=[tf_pack("rules/notes.yaml", two_rules)])
  tf_view(plan, tf_kb(), "/releases/1.4.md") |> ignore
  @expect.expect_all(s => {
    s
    .expect(
      source.log.map(request => {
        tf_text(tf_field(tf_json(request), "classifier"))
      }),
    )
    .to_equal(["release-note-fixes", "release-note-owners"])
    // The two rules are in one rule layer, so they call through one port.
    s.expect(source.ports.length()).to_equal(1)
    s
    .expect(plan.extensions().map(planned => planned.name.as_str()))
    .to_equal(["team-facts"])
  })
}

///|
test "Text of an extension classifier request: line with a surrogate that is not in a pair" {
  let lone = tf_lone_surrogate()
  // The surrogate is in a title, in a line of a paragraph, and, through the
  // classifier `section-topic`, in the value of a fact.
  let text = "---\ntype: Release Note\n---\n## Fix\{lone}es\n\nPAY-1042 No \{lone}crash on start.\n"
  let kb = rp_knowledge([("notes", [("releases/1.4.md", text)])])
  let (source, view, rego_input) = tf_view_and_rego_input(
    kb, "/releases/1.4.md",
  )
  guard source.ports is [port] else {
    fail("the source has \{source.ports.length()} ports, not one")
  }
  let request = source.log[0]
  @expect.expect_all(s => {
    s.expect(port.valid_utf8).to_equal([true])
    s.expect(request.contains(lone)).to_equal(false)
    // The line of the title, the title of the part, the value of the fact
    // `topic` and the line of the paragraph.
    s.expect(tf_count(request, '\u{FFFD}')).to_equal(4)
    s.expect(request.contains("\"topic\":[\"Fix\u{FFFD}es\"]")).to_equal(true)
    s.expect(view).to_equal(rego_input)
  })
}

///|
test "Extension classifier reply: reply of the example" {
  let source = tf_fixed(
    (
      #|{
      #|  "facts": [
      #|    { "part": "0.0", "key": "type", "value": "Fix" },
      #|    { "part": "0.0", "start": 6, "end": 14, "key": "ticket", "value": "PAY-1042" }
      #|  ]
      #|}
    ),
  )
  let plan = tf_plan(source, root=[tf_pack("rules/notes.yaml", tf_plain_pack)])
  let view = tf_view(plan, tf_short_kb(), "/releases/1.4.md")
  guard source.log is [request] else {
    fail("the extension has \{source.log.length()} requests, not one")
  }
  let paragraph = tf_items(
      tf_field(tf_field(tf_json(request), "view"), "parts"),
    )
    .iter()
    .find_first(part => tf_text(tf_field(part, "key")) == "0.0")
    .unwrap_or(Json::null())
  @expect.expect_all(s => {
    s
    .expect(
      (tf_int(tf_field(paragraph, "start")), tf_int(tf_field(paragraph, "end"))),
    )
    .to_equal((6, 40))
    s
    .expect(tf_facts(view))
    .to_equal(["0.0 type=Fix", "0.0[6..14] ticket=PAY-1042"])
    s.expect(tf_problems(view)).to_equal([])
  })
}

///|
test "Extension classifier reply: reply without a fact" {
  let source = tf_fixed("{ \"facts\": [] }")
  let plan = tf_plan(source, root=[tf_pack("rules/notes.yaml", tf_plain_pack)])
  let view = tf_view(plan, tf_short_kb(), "/releases/1.4.md")
  @expect.expect_all(s => {
    s.expect(source.log.length()).to_equal(1)
    s.expect(tf_facts(view)).to_equal([])
    s.expect(tf_problems(view)).to_equal([])
  })
}

///|
/// The facts and the problems of the short note for one reply of the guest.
fn tf_refused(reply : String) -> (Array[String], Array[String]) raise {
  let plan = tf_plan(tf_fixed(reply), root=[
    tf_pack("rules/notes.yaml", tf_plain_pack),
  ])
  let view = tf_view(plan, tf_short_kb(), "/releases/1.4.md")
  let problems = tf_problems(view)
  (
    tf_facts(view).filter(fact => !fact.contains("classifier-problem")),
    problems,
  )
}

///|
test "Extension classifier reply that is not valid: part that the outline does not have" {
  let (facts, problems) = tf_refused(
    "{\"facts\":[{\"part\":\"9\",\"key\":\"type\",\"value\":\"Fix\"}]}",
  )
  @expect.expect_all(s => {
    s.expect(facts).to_equal([])
    s
    .expect(problems)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: unknown part `9`",
    ])
  })
}

///|
test "Extension classifier reply that is not valid: one fact object that is not valid" {
  let (facts, problems) = tf_refused(
    "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\"},{\"part\":\"0.0\",\"start\":6,\"end\":99,\"key\":\"ticket\",\"value\":\"PAY-1042\"}]}",
  )
  @expect.expect_all(s => {
    s.expect(facts).to_equal([])
    s
    .expect(problems)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: range 6..99 is outside part `0.0`",
    ])
  })
}

///|
test "Extension classifier reply that is not valid: control characters of the reply do not reach the finding" {
  // A reply decides the text of an unknown key and of an unknown part. A line
  // end in that text starts a new line in the output of `kb validate`, and
  // U+001B starts a command of a terminal.
  let has_control = (text : String) => {
    text
    .iter()
    .any(char => {
      let code = char.to_int()
      code <= 0x1F || (code >= 0x7F && code <= 0x9F)
    })
  }
  let (_, of_key) = tf_refused(
    "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\",\"a\\ndocs/a.md: error forged\\u001b[2J\":1}]}",
  )
  let (_, of_part) = tf_refused(
    "{\"facts\":[{\"part\":\"9\\ndocs/a.md: error forged\\u001b[2J\\u0085\",\"key\":\"type\",\"value\":\"Fix\"}]}",
  )
  @expect.expect_all(s => {
    s
    .expect(of_key)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: unknown key `a\u{FFFD}docs/a.md: error forged\u{FFFD}[2J` in fact object",
    ])
    s
    .expect(of_part)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `9\u{FFFD}docs/a.md: error forged\u{FFFD}[2J\u{FFFD}`",
    ])
    s.expect((of_key + of_part).any(has_control)).to_equal(false)
  })
}

///|
test "Extension classifier reply: control characters of a fact value do not reach the finding of a rule" {
  // A valid fact has a value that the guest decides. The check `parts` writes the value
  // of the fact `name` of a part into its message.
  let pack =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-fixes
    #|    extension: team-facts
    #|rules:
    #|  - name: fix-names-a-ticket
    #|    severity: error
    #|    select: { part: { type: Fix } }
    #|    parts: { of: { type: Ticket }, min: 1 }
    #|
  let reply = "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\"},{\"part\":\"0.0\",\"key\":\"name\",\"value\":\"x\\nerror fake /a.md\\u001b[2J\"}]}"
  let plan = tf_plan(tf_fixed(reply), root=[tf_pack("rules/notes.yaml", pack)])
  // A rule selects a document that has metadata.
  let kb = rp_knowledge([
    (
      "notes",
      [
        (
          "releases/1.4.md", "---\ntype: Release Note\n---\n## Ab\nPAY-1042 No crash on start of app.\n",
        ),
      ],
    ),
  ])
  let messages = tf_report(plan, kb)
    .findings()
    .filter(finding => finding.rule.to_string() == "fix-names-a-ticket")
    .map(finding => finding.message)
  let has_control = (text : String) => {
    text
    .iter()
    .any(char => {
      let code = char.to_int()
      code <= 0x1F || (code >= 0x7F && code <= 0x9F)
    })
  }
  @expect.expect_all(s => {
    s
    .expect(messages)
    .to_equal([
      "`x\u{FFFD}error fake /a.md\u{FFFD}[2J` has 0 matching parts, and the rule needs at least 1",
    ])
    s.expect(messages.any(has_control)).to_equal(false)
  })
}

///|
test "Extension classifier reply that is not valid: origin in the reply" {
  let (facts, problems) = tf_refused(
    "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":\"Fix\",\"origin\":\"policy-root\"}]}",
  )
  @expect.expect_all(s => {
    s.expect(facts).to_equal([])
    s
    .expect(problems)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: unknown key `origin` in fact object",
    ])
  })
}

///|
test "Extension classifier reply that is not valid: value that is nested too deep" {
  let levels = 2000000
  let reply = "{\"facts\":[{\"part\":\"0.0\",\"key\":\"type\",\"value\":" +
    "[".repeat(levels) +
    "]".repeat(levels) +
    "}]}"
  let (facts, problems) = tf_refused(reply)
  @expect.expect_all(s => {
    s.expect(facts).to_equal([])
    s
    .expect(problems)
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: the reply is nested more than 128 deep",
    ])
  })
}

///|
/// The number of the facts of a reply for a text without parts, or the
/// message of the refusal.
fn tf_read(reply : BytesView) -> Result[Int32, String] {
  let text = @text.document_text("abc")
  try
    @packs.read_classify_reply(
      reply,
      @view.Outline::empty_for(text),
      text,
      @packs.RegoClassifierLimits::default(),
    )
  catch {
    error => Err(error.message())
  } noraise {
    facts => Ok(facts.length())
  }
}

///|
test "Extension classifier reply that is not valid: a reply that is not the object of the contract" {
  let read = (reply : String) => tf_read(@utf8.encode(reply))
  @expect.expect_all(s => {
    s.expect(read("{\"facts\":[]}")).to_equal(Ok(0))
    s.expect(read("[]")).to_equal(Err("the reply is not an object"))
    s
    .expect(read("{\"facts\":[],\"more\":1}"))
    .to_equal(
      Err("the reply has the key `more`, which the contract does not have"),
    )
    s
    .expect(read("{}"))
    .to_equal(Err("the reply does not have the key `facts`"))
    s
    .expect(read("{\"facts\":{}}"))
    .to_equal(Err("the value of `facts` is not a list"))
    s
    .expect(
      read("{\"facts\":[").map_err(message => {
        message.has_prefix("the reply is not one JSON document")
      }),
    )
    .to_equal(Err(true))
    s.expect(tf_read(b"\xff")).to_equal(Err("the reply is not valid UTF-8"))
    s
    .expect(read(" ".repeat(4194305)))
    .to_equal(
      Err("the reply has 4194305 bytes, and the limit is 4194304 bytes"),
    )
    // The value of a key that an object has two times is its last value.
    s
    .expect(
      read(
        "{\"facts\":[{\"part\":\"9\",\"key\":\"type\",\"value\":\"Fix\"}],\"facts\":[]}",
      ),
    )
    .to_equal(Ok(0))
    s
    .expect(
      read("{\"facts\":[{\"part\":\"9\",\"key\":\"type\",\"value\":null}]}")
      is Err(_),
    )
    .to_equal(true)
  })
}

///|
test "Extension classifier limits: too many fact objects" {
  let facts : Array[String] = []
  for index in 0..<9 {
    facts.push("{\"part\":\"0\",\"key\":\"k\",\"value\":\"v\{index}\"}")
  }
  let source = tf_fixed("{\"facts\":[" + facts.join(",") + "]}")
  let limits = @packs.RegoClassifierLimits(max_fact_objects_base=4)
  let plan = tf_plan(
    source,
    root=[tf_pack("rules/notes.yaml", tf_plain_pack)],
    limits~,
  )
  // A document of 2 lines: the limit is 4 times 2.
  let kb = rp_knowledge([("notes", [("releases/1.4.md", "## Ab\nPAY-1042 x")])])
  let view = tf_view(plan, kb, "/releases/1.4.md")
  @expect.expect_all(s => {
    s
    .expect(tf_problems(view))
    .to_equal([
      "release-note-fixes in rules/notes.yaml: extension team-facts: output has more than 8 fact objects",
    ])
    s
    .expect(tf_facts(view).filter(fact => !fact.contains("classifier-problem")))
    .to_equal([])
  })
}

///|
test "Same input, same request: same document two times" {
  let source = FactsSource::new()
  let plan = tf_plan(source)
  let kb = tf_kb()
  let first = tf_view(plan, kb, "/releases/1.4.md")
  let second = tf_view(plan, kb, "/releases/1.4.md")
  guard source.log is [first_request, second_request] else {
    fail("the extension has \{source.log.length()} requests, not two")
  }
  @expect.expect_all(s => {
    s.expect(first_request).to_equal(second_request)
    s.expect(tf_facts(first)).to_equal(tf_facts(second))
    s.expect(tf_facts(first).contains("0.0 type=Fix")).to_equal(true)
  })
}

///|
test "Same input, same request: guest that counts its calls" {
  let source = FactsSource::new(answer=(earlier, _) => {
    "{\"facts\":[{\"part\":\"0\",\"key\":\"count\",\"value\":\"\{earlier}\"}]}"
  })
  let plan = tf_plan(source)
  let kb = tf_kb()
  let first = tf_view(plan, kb, "/releases/1.4.md")
  let second = tf_view(plan, kb, "/releases/1.4.md")
  guard source.log is [first_request, second_request] else {
    fail("the extension has \{source.log.length()} requests, not two")
  }
  let section = @view.Target::Part(@view.PartKey("0"))
  @expect.expect_all(s => {
    s.expect(first_request).to_equal(second_request)
    s.expect(first.values_of(section, rp_fkey("count"))).to_equal(["0"])
    s.expect(second.values_of(section, rp_fkey("count"))).to_equal(["1"])
    s.expect(tf_problems(first) + tf_problems(second)).to_equal([])
    // The two calls went through the one call port of the rule layer.
    s.expect(source.ports.length()).to_equal(1)
  })
}
