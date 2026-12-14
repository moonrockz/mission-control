// Property-based law for the run of a test case of a rule pack (RUN-1 of the
// change `run-extensions-in-rule-tests`): a pack that names no extension runs
// as it ran before the change, and the run asks the source nothing.

///|
/// Generation choices for a rule pack without an extension and a fixture. Each
/// value that the case renders is valid by construction, and a shrink of the
/// choices keeps it valid.
#derive(Debug)
priv struct PackTestLawCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for PackTestLawCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for PackTestLawCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
fn PackTestLawCase::pick(self : PackTestLawCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
/// The rules that a case can put in its pack: a name and the lines of the rule
/// after its name. No rule names an extension.
let pack_law_rules : Array[(String, String)] = [
  (
    "r-require", "    select: { type: Release Note }\n    require: { fields: [owner] }\n",
  ),
  ("r-section", "    select: { type: Release Note }\n    section: Fixes\n"),
  (
    "r-one-of", "    select: { type: Release Note }\n    field: status\n    one-of: [draft, final]\n",
  ),
  (
    "r-parts", "    select: { type: Release Note }\n    parts: { of: { type: Fix }, min: 1 }\n",
  ),
  (
    "r-rego", "    select: { type: Release Note }\n    rego: |\n      package rr\n      deny contains \"no version\" if {\n        not input.document.fields.version\n      }\n",
  ),
  ("r-unique", "    select: { type: Release Note }\n    unique: title\n"),
]

///|
/// The classifier rules that a case can put in its pack: a pattern
/// classifier, a Rego classifier, and a Rego classifier whose output names a
/// part that does not exist, so it fails for each document.
let pack_law_classifiers : Array[String] = [
  "  - name: c-pattern\n    in: { type: Release Note }\n    match: { kind: paragraph }\n    assert: { type: Fix }\n",
  "  - name: c-rego\n    in: { type: Release Note }\n    rego: |\n      package cr\n      facts contains {\"part\": p.key, \"key\": \"type\", \"value\": \"Fix\"} if {\n        some p in input.parts\n        p.kind == \"paragraph\"\n      }\n",
  "  - name: c-broken\n    in: { type: Release Note }\n    rego: |\n      package cb\n      facts := [{\"part\": \"99.99\", \"key\": \"type\", \"value\": \"Fix\"}]\n",
]

///|
/// The names of the rules of the pack, each one time, in the order of the
/// table.
fn PackTestLawCase::rule_names(self : PackTestLawCase) -> Array[String] {
  let out = []
  for index, rule in pack_law_rules {
    if self.pick(index + 1, 3) > 0 {
      out.push(rule.0)
    }
  }
  if out.is_empty() {
    out.push(pack_law_rules[0].0)
  }
  out
}

///|
/// The paths of the release notes of the fixture.
fn PackTestLawCase::paths(self : PackTestLawCase) -> Array[String] {
  let n = 1 + self.pick(11, 4)
  Array::makei(n, index => "/releases/1.\{index}.md")
}

///|
/// The text of the pack, with one test case that expects findings of some of
/// its rules on some paths.
fn PackTestLawCase::pack_text(self : PackTestLawCase) -> String {
  let buf = StringBuilder()
  buf.write_string("pack: team-notes\n")
  let classifiers : Array[String] = []
  for index, text in pack_law_classifiers {
    if self.pick(index + 21, 2) == 1 {
      classifiers.push(text)
    }
  }
  if !classifiers.is_empty() {
    buf.write_string("classify:\n")
    for text in classifiers {
      buf.write_string(text)
    }
  }
  buf.write_string("rules:\n")
  let names = self.rule_names()
  for rule in pack_law_rules {
    if names.contains(rule.0) {
      buf.write_string("  - name: \{rule.0}\n")
      buf.write_string(rule.1)
    }
  }
  buf.write_string("tests:\n  - fixture: fixtures/case\n")
  let paths = self.paths()
  let expected = self.pick(31, 4)
  if expected == 0 {
    buf.write_string("    expect: []\n")
  } else {
    buf.write_string("    expect:\n")
    for index in 0..<expected {
      let rule = names[self.pick(index + 41, names.length())]
      let path = paths[self.pick(index + 51, paths.length())]
      buf.write_string("      - { rule: \{rule}, path: \{path} }\n")
    }
  }
  buf.to_string()
}

///|
/// The text of the release note at `index`: its frontmatter keys and its fix
/// paragraphs come from the choices.
fn PackTestLawCase::note_text(self : PackTestLawCase, index : Int32) -> String {
  let base = 61 + index * 7
  let lines = ["---", "type: Release Note"]
  if self.pick(base, 2) == 1 {
    lines.push("owner: app")
  }
  match self.pick(base + 1, 3) {
    0 => ()
    1 => lines.push("status: draft")
    _ => lines.push("status: open")
  }
  if self.pick(base + 2, 2) == 1 {
    lines.push("version: 1.\{index}")
  }
  lines.push("title: Note \{self.pick(base + 3, 2)}")
  lines.push("---")
  if self.pick(base + 4, 2) == 1 {
    lines.push("## Fixes")
    lines.push("")
    for fix in 0..<self.pick(base + 5, 3) {
      lines.push("PAY-10\{fix}\{index} Fix \{fix}.")
      lines.push("")
    }
  } else {
    lines.push("# Note")
    lines.push("")
  }
  lines.join("\n") + "\n"
}

///|
/// The fixture: the bundle `notes` with the release notes of the case.
fn PackTestLawCase::knowledge(self : PackTestLawCase) -> @okf.Knowledge {
  let files = [("notes/index.md", "---\nokf_version: \"0.3\"\n---\n")]
  for index, path in self.paths() {
    files.push(("notes" + path, self.note_text(index)))
  }
  @okf.discover(@okf.DocumentSet::of_texts(files)) catch {
    _ => panic()
  }
}

///|
test "law: a test case of a pack that names no extension gives the outcome of the profile path and asks the source nothing" {
  let clock = @okf.FixedClock(@okf.Instant::of_millis(0L))
  @expect.for_all(
    (input : PackTestLawCase) => {
      let pack = @packs.RulePack(
        @packs.PackOrigin("rules/notes.yaml"),
        input.pack_text(),
      )
      let knowledge = input.knowledge()
      let test_case = pack.tests()[0]
      let questions = Ref(0)
      let calls = Ref(0)
      // A source that has a loaded extension for each name.
      let source = @packs.ExtensionSource(() => {
        @extension.ExtensionSet(_ => {
          questions.val += 1
          Some(Loaded(({ calls, } : UnusedPort)))
        })
      })
      let profile_outcome = test_case.compare(
        pack,
        @knowledge.validate(knowledge, [], clock, profiles=[pack.profile()]).findings()[:],
      )
      let run = test_case.run(pack, knowledge, clock, extensions=source)
      @expect.expect_all(s => {
        s.expect(run.outcome, label="outcome").to_equal(profile_outcome)
        s.expect(run.faults.length(), label="faults").to_equal(0)
        s.expect(run.more_faults, label="more faults").to_equal(0)
        s.expect(run.loads, label="loads").to_equal(0)
        s
        .expect(test_case.extension_loads(pack), label="needed loads")
        .to_equal(0)
        s.expect(questions.val, label="questions of the source").to_equal(0)
        s.expect(calls.val, label="calls of a port").to_equal(0)
      })
    },
    count=200,
    max_size=40,
    max_shrinks=200,
    seed=0x0106_0c01UL,
  )
}
