// The fixture rule plan of a test case and the profile path give the same
// findings for the rules of a pack without an extension (the risk "The
// fixture plan differs from the profile path" of the change
// `run-extensions-in-rule-tests`).

///|
/// A call port that gives one fixed reply for each call.
priv struct NoFindingsPort {
  reply : String
}

///|
impl @extension.ExtensionPort for NoFindingsPort with fn call(self, _, _) {
  @utf8.encode(self.reply)
}

///|
impl @extension.ExtensionPort for NoFindingsPort with fn stop_reason(self) {
  ignore(self)
  None
}

///|
/// The pack of the comparison: a pattern classifier, a Rego rule, a rule that
/// counts the parts of the classifier, and a rule with an extension check.
let wb_pack_text : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|rules:
  #|  - name: release-note-has-version
  #|    select: { type: Release Note }
  #|    rego: |
  #|      package notes
  #|      deny contains "the release note has no version" if {
  #|        not input.document.fields.version
  #|      }
  #|  - name: release-note-one-fix
  #|    select: { type: Release Note }
  #|    parts: { of: { type: Fix }, min: 1, max: 1 }
  #|  - name: release-note-needs-owner
  #|    select: { type: Release Note }
  #|    require: { fields: [owner] }
  #|  - name: release-note-fix-has-ticket
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// A finding as a line of text, without the message of a pack subject.
fn wb_row(finding : @knowledge.Finding) -> String {
  let line = finding.line.map(line => line.to_string()).unwrap_or("-")
  "\{finding.rule} \{finding.subject.path_text().unwrap_or("-")} line \{line}: \{finding.message}"
}

///|
test "Fixture rule plan: the rules without an extension give the findings of the profile path" {
  let pack = RulePack(PackOrigin("rules/notes.yaml"), wb_pack_text)
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("notes/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      (
        "notes/releases/1.3.md", "---\ntype: Release Note\nversion: 1.3\nowner: app\n---\n## Fixes\n\nPAY-1003 Fix.\n",
      ),
      (
        "notes/releases/1.4.md", "---\ntype: Release Note\n---\n## Fixes\n\nPAY-1004 Fix.\n\nFaster start.\n",
      ),
      ("notes/releases/1.5.md", "---\ntype: Release Note\n---\n# Empty\n"),
    ]),
  )
  let clock = @okf.FixedClock(@okf.Instant::of_millis(1700000000000L))
  let without_extension = pack.rules
    .iter()
    .filter(rule => rule.extension_name() is None)
    .map(rule => rule.name)
    .collect()
  let rows = (report : @knowledge.Report) => {
    report
    .findings()
    .iter()
    .filter(finding => without_extension.contains(finding.rule))
    .map(wb_row)
    .collect()
  }
  let profile_rows = rows(
    @knowledge.validate(knowledge, [], clock, profiles=[pack.profile()]),
  )
  let source = ExtensionSource(() => {
    @extension.ExtensionSet(_ => {
      Some(Loaded(({ reply: "{\"findings\":[]}", } : NoFindingsPort)))
    })
  })
  let plan_rows = rows(
    fixture_report(
      fixture_plan(pack, source, RegoClassifierLimits::default()),
      knowledge,
      clock,
    ),
  )
  @expect.expect_all(s => {
    s.expect(plan_rows).to_equal(profile_rows)
    // Each rule without an extension gives a finding, so the comparison
    // covers each kind of rule.
    s.expect(profile_rows.length() >= 4).to_equal(true)
  })
}
