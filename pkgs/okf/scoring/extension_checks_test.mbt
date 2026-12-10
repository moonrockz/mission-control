// The points of a finding of an extension check in a scorecard (PTS-1 of the
// change `add-check-extensions`): the new scenarios of "Scoring rules" and the
// scenario "Failure of a scoring rule in a scorecard".

///|
/// A call port that gives one fixed reply, or the error that a test gives.
priv struct CheckPort {
  reply : String
  error : @extension.ExtensionCallError?
  mut calls : Int32
}

///|
impl @extension.ExtensionPort for CheckPort with fn call(
  self,
  _export_name,
  _request,
) {
  self.calls += 1
  if self.error is Some(error) {
    raise error
  }
  @utf8.encode(self.reply)
}

///|
impl @extension.ExtensionPort for CheckPort with fn stop_reason(_self) {
  None
}

///|
/// The rule pack of the example, with the weight that the caller gives.
fn check_pack(weight : String) -> @packs.RuleSource {
  let yaml = "pack: team-notes\n" +
    "classify:\n" +
    "  - name: release-note-fixes\n" +
    "    in: { type: Release Note }\n" +
    "    match: { kind: paragraph }\n" +
    "    assert: { type: Fix }\n" +
    "rules:\n" +
    "  - name: release-note-fix-has-ticket\n" +
    "    severity: warn\n" +
    "    weight: \"\{weight}\"\n" +
    "    select: { type: Release Note, part: { type: Fix } }\n" +
    "    extension: team-checks\n"
  @packs.PackSource(@packs.PackLoad::read(po("rules/notes.yaml"), yaml))
}

///|
/// A release note with two fixes: the parts `0.0` and `0.1`.
let check_note : String =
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
/// The scorecard of each document of `knowledge` that is not an index, in
/// the order of the knowledge, from one validation with `plan`.
fn check_cards(
  plan : @packs.RulePlan,
  knowledge : @okf.Knowledge,
) -> Array[@scoring.Scorecard] raise {
  let validation = plan.validate_with_selections(
    knowledge,
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
  )
  let report = validation.report()
  let cards = []
  for pair in knowledge.documents() {
    let (bundle, doc) = pair
    guard doc.path().to_string() != "/index.md" else { continue }
    let key = @okf.DocKey::of(bundle, doc)
    let findings = report
      .findings()
      .iter()
      .filter(finding => {
        match finding.subject {
          InBundle(label, path) => label == key.bundle && path == key.path
          _ => true
        }
      })
      .collect()
    cards.push(
      @scoring.score_resource(
        plan,
        plan.view_of(bundle, doc).view(),
        @text.document_text(doc.text()),
        findings[:],
        validation.selections_for(key)[:],
      ),
    )
  }
  cards
}

///|
fn check_knowledge(
  bundle : String,
  docs : Array[(String, String)],
) -> @okf.Knowledge raise {
  let files : Array[(String, String)] = [
    ("\{bundle}/index.md", "---\nokf_version: \"0.3\"\n---\n"),
  ]
  for pair in docs {
    files.push(("\{bundle}/\{pair.0}", pair.1))
  }
  @okf.discover(@okf.DocumentSet::of_texts(files))
}

///|
/// The points of the findings of the rule of the example in a scorecard, and
/// the score of each part entry, as text.
fn check_summary(card : @scoring.Scorecard) -> (Array[String], Array[String]) {
  let scored : Array[@scoring.ScoredFinding] = card.findings.iter().collect()
  for entry in card.entries {
    for finding in entry.findings {
      scored.push(finding)
    }
  }
  let findings = scored
    .iter()
    .filter(finding => finding.rule == rn("release-note-fix-has-ticket"))
    .map(finding => {
      let part = match finding.part {
        Some(part) => part.as_str()
        None => "-"
      }
      "\{part} \{finding.points}"
    })
    .collect()
  findings.sort()
  let entries = card.entries
    .iter()
    .filter_map(entry => {
      match (entry.kind, entry.outcome) {
        (PartEntry(key), Scored(score, _)) => Some("\{key.as_str()} \{score}")
        (PartEntry(key), Unscored) => Some("\{key.as_str()} unscored")
        _ => None
      }
    })
    .collect()
  (findings, entries)
}

///|
/// The reply of the example.
let check_example_reply : String =
  #|{"findings":[{"part":"0.0","message":"PAY-1042 is still open","hint":"Close the ticket or move the fix.","points":"2"},{"part":"0.1","message":"the fix names no ticket"}]}

///|
test "Scoring rules: points of an extension check" {
  let port : CheckPort = { reply: check_example_reply, error: None, calls: 0, }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[check_pack("8")]),
    [],
    extensions=source_of(Some(Loaded(port))),
  )
  let cards = check_cards(
    plan,
    check_knowledge("notes", [("releases/1.5.md", check_note)]),
  )
  guard cards is [card] else { fail("there are \{cards.length()} scorecards") }
  let (findings, entries) = check_summary(card)
  @expect.expect_all(s => {
    s.expect(port.calls).to_equal(1)
    // The first finding has its 2 points, and the second has the weight.
    s.expect(findings).to_equal(["0.0 2", "0.1 8"])
    s.expect(entries).to_equal(["0.0 98", "0.1 92"])
    s.expect(card.rule_problems.length()).to_equal(0)
  })
}

///|
test "Scoring rules: points above the weight" {
  let reply = "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"8\"}]}"
  let port : CheckPort = { reply, error: None, calls: 0, }
  // The plan of the bundle `design`, whose layer sets the weight to 4.
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[check_pack("8")], overridable=[
      rn("release-note-fix-has-ticket"),
    ]),
    [
      @packs.Layer::bundle(bl("design"), weights=[
        (rn("release-note-fix-has-ticket"), pts("4")),
      ]),
    ],
    extensions=source_of(Some(Loaded(port))),
  )
  let cards = check_cards(
    plan,
    check_knowledge("design", [("releases/1.5.md", check_note)]),
  )
  guard cards is [card] else { fail("there are \{cards.length()} scorecards") }
  let (findings, entries) = check_summary(card)
  @expect.expect_all(s => {
    s.expect(findings).to_equal(["0.0 4"])
    s.expect(entries).to_equal(["0.0 96", "0.1 100"])
  })
}

///|
test "Scoring rules: points that are equal to the weight and points of zero" {
  let reply = "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"8\"},{\"part\":\"0.1\",\"message\":\"m\",\"points\":\"0\"}]}"
  let port : CheckPort = { reply, error: None, calls: 0, }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[check_pack("8")]),
    [],
    extensions=source_of(Some(Loaded(port))),
  )
  let cards = check_cards(
    plan,
    check_knowledge("notes", [("releases/1.5.md", check_note)]),
  )
  guard cards is [card] else { fail("there are \{cards.length()} scorecards") }
  let (findings, entries) = check_summary(card)
  @expect.expect_all(s => {
    s.expect(findings).to_equal(["0.0 8", "0.1 0"])
    s.expect(entries).to_equal(["0.0 92", "0.1 100"])
  })
}

///|
test "Scoring rules: points of a rule without a weight" {
  let reply = "{\"findings\":[{\"part\":\"0.0\",\"message\":\"m\",\"points\":\"8\"}]}"
  let port : CheckPort = { reply, error: None, calls: 0, }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[check_pack("0")]),
    [],
    extensions=source_of(Some(Loaded(port))),
  )
  let cards = check_cards(
    plan,
    check_knowledge("notes", [("releases/1.5.md", check_note)]),
  )
  guard cards is [card] else { fail("there are \{cards.length()} scorecards") }
  let (findings, entries) = check_summary(card)
  @expect.expect_all(s => {
    s.expect(port.calls).to_equal(1)
    s.expect(findings).to_equal(["0.0 0"])
    // The rule selects no target for a score.
    s.expect(entries).to_equal([])
    s
    .expect(
      plan.scoring_rules().iter().map(rule => rule.name.to_string()).collect(),
    )
    .to_equal([])
  })
}

///|
test "Extension check failure: failure of a scoring rule in a scorecard" {
  let port : CheckPort = {
    reply: "",
    error: Some(Guest(@extension.GuestMessage("ticket table is absent"))),
    calls: 0,
  }
  let plan = @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(sources=[check_pack("8")]),
    [],
    extensions=source_of(Some(Loaded(port))),
  )
  let docs : Array[(String, String)] = []
  for index in 0..<10 {
    docs.push(("releases/1.\{index}.md", check_note))
  }
  let cards = check_cards(plan, check_knowledge("notes", docs))
  @expect.expect_all(s => {
    s.expect(port.calls).to_equal(10)
    s.expect(cards.length()).to_equal(10)
    for card in cards {
      let (findings, entries) = check_summary(card)
      // No target loses points for the failures.
      s.expect(findings).to_equal([])
      s.expect(entries).to_equal(["0.0 100", "0.1 100"])
      s
      .expect(
        card.rule_problems
        .iter()
        .map(problem => {
          (
            problem.rule.map(rule => rule.to_string()),
            problem.subject,
            problem.finding_count,
          )
        })
        .collect(),
      )
      .to_equal([(Some("release-note-fix-has-ticket"), "rules/notes.yaml", 10)])
    }
  })
}
