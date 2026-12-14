// Laws of the problems of a workspace (design UI-2 of the change
// `add-problems-panel`): the JSON round trip of the wire types, the limit of
// a message, and the laws of the reply that the server makes.

///|
fn law_workspace() -> @app.WorkspaceId {
  @app.WorkspaceId::WorkspaceId("urn:mc:ws:payments-11223344") catch {
    _ => panic()
  }
}

///|
/// The numbers that give one problem. Each field has a small set of values,
/// so a list of seeds has equal problems, problems of one subject, and
/// problems that differ in one field only.
#derive(Debug)
priv struct ProblemSeed {
  subject : UInt32
  line : UInt32
  severity : UInt32
  source : UInt32
  message : UInt32
  /// A free text, used for one message in four.
  text : String
}

///|
impl @quickcheck.Arbitrary for ProblemSeed with fn arbitrary(size, state) {
  let (subject, line, severity, source, message, text) : (
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    UInt32,
    String,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { subject, line, severity, source, message, text, }
}

///|
impl @shrink.Shrink for ProblemSeed with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.subject,
      self.line,
      self.severity,
      self.source,
      self.message,
      self.text,
    ),
  ).map(p => {
    subject: p.0,
    line: p.1,
    severity: p.2,
    source: p.3,
    message: p.4,
    text: p.5,
  })
}

///|
fn seed_subject(code : UInt32) -> @app.WireFindingSubject {
  match (code % 9U).reinterpret_as_int() {
    0 => Configuration(path="mission-control.toml")
    1 => Configuration(path=".mission-control/local.toml")
    2 => PolicyFile(path="rules/bad.yaml")
    3 => PolicyFile(path="rules/Bad.yaml")
    4 => Other(label="User configuration")
    5 => Other(label="docs")
    6 => Document(path="docs/a.md")
    7 => Document(path="docs/ab.md")
    _ => Document(path="docs/\u{1F600}.md")
  }
}

///|
fn seed_line(code : UInt32) -> Int32? {
  match (code % 5U).reinterpret_as_int() {
    0 | 1 => None
    2 => Some(1)
    3 => Some(14)
    _ => Some(2147483647)
  }
}

///|
fn seed_severity(code : UInt32) -> @app.WireFindingSeverity {
  match (code % 3U).reinterpret_as_int() {
    0 => Error
    1 => Warning
    _ => Info
  }
}

///|
fn seed_workflow_code(code : UInt32) -> @app.WireWorkflowProblemCode {
  match (code % 7U).reinterpret_as_int() {
    0 => OverrideRefused
    1 => ChangeRefused
    2 => ChangeNotApplied
    3 => NameConflict
    4 => NotUsable
    5 => PolicyNotApplied
    _ => PackInvalid
  }
}

///|
fn seed_source(code : UInt32) -> @app.WireProblemSource {
  match (code % 7U).reinterpret_as_int() {
    0 => Rule(rule="link-broken")
    1 => Rule(rule="frontmatter-missing")
    2 => RulePlan
    3 => Configuration
    4 => TermAudit
    _ => Workflow(code=seed_workflow_code(code / 7U))
  }
}

///|
fn seed_message(code : UInt32, text : String) -> @app.ProblemMessage {
  let raw = match (code % 4U).reinterpret_as_int() {
    0 => "The link has no target."
    1 => "the link has no target."
    2 => "Use `Requirements specification` in place of `Spec Delta`."
    _ => text
  }
  @app.ProblemMessage::cut(raw)
}

///|
/// The problem of a seed. Each seed gives a valid problem, so a shrink of a
/// seed also gives a valid problem.
fn seed_problem(seed : ProblemSeed) -> @app.WireProblem {
  let severity = seed_severity(seed.severity)
  let source = seed_source(seed.source)
  let subject = seed_subject(seed.subject)
  let message = seed_message(seed.message, seed.text)
  match seed_line(seed.line) {
    Some(line) =>
      @app.WireProblem::WireProblem(
        severity~,
        source~,
        subject~,
        line~,
        message~,
      ) catch {
        _ => panic()
      }
    None =>
      @app.WireProblem::without_line(severity~, source~, subject~, message~)
  }
}

///|
/// A list of problems that can be longer than the limit of a reply: the
/// problems of the seeds, `copies` times.
#derive(Debug)
priv struct ProblemList {
  seeds : ReadOnlyArray[ProblemSeed]
  copies : UInt32
}

///|
impl @quickcheck.Arbitrary for ProblemList with fn arbitrary(size, state) {
  let (seeds, copies) : (Array[ProblemSeed], UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { seeds: ReadOnlyArray::from_array(seeds), copies, }
}

///|
impl @shrink.Shrink for ProblemList with fn shrink(self) {
  @shrink.Shrink::shrink((self.seeds.iter().collect(), self.copies)).map(p => {
    seeds: ReadOnlyArray::from_array(p.0),
    copies: p.1,
  })
}

///|
/// The problems of a list. One list in four is repeated up to 90 times, so
/// some lists are longer than the limit of 1,000.
fn list_problems(list : ProblemList) -> Array[@app.WireProblem] {
  let once = list.seeds.iter().map(seed_problem).collect()
  let copies = if list.copies % 4U == 0U {
    1 + (list.copies / 4U % 90U).reinterpret_as_int()
  } else {
    1
  }
  let all : Array[@app.WireProblem] = []
  for _ in 0..<copies {
    all.append(once)
  }
  all
}

///|
fn severity_rank(severity : @app.WireFindingSeverity) -> Int32 {
  match severity {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
test "law: a problem is equal after JSON encoding and decoding" {
  @expect.for_all(
    (seed : ProblemSeed) => {
      let problem = seed_problem(seed)
      let read : @app.WireProblem = @json.from_json(
        @json.parse(problem.to_json().stringify()),
      ) catch {
        err =>
          fail(
            "the JSON of \{problem.to_json().stringify()} did not decode: \{err}",
          )
      }
      @expect.expect(read, label="round trip").to_equal(problem)
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4101,
  )
}

///|
test "law: a reply is equal after JSON encoding and decoding, below and above the limit" {
  @expect.for_all(
    (list : ProblemList) => {
      let reply = @app.WorkspaceProblems::of_all(
        workspace=law_workspace(),
        problems=ReadOnlyArray::from_array(list_problems(list)),
      )
      let read : @app.WorkspaceProblems = @json.from_json(
        @json.parse(reply.to_json().stringify()),
      ) catch {
        err => fail("the JSON of a reply did not decode: \{err}")
      }
      @expect.expect(read, label="round trip").to_equal(reply)
    },
    count=120,
    max_size=24,
    max_shrinks=100,
    seed=4102,
  )
}

///|
test "law: a cut message is within the limit, is a start of the text, and has whole characters" {
  @expect.for_all(
    (raw : (String, UInt32)) => {
      // One text in two is repeated, so that it is longer than the limit.
      let text = if raw.1 % 2U == 0U {
        raw.0.repeat(1 + (raw.1 / 2U % 6000U).reinterpret_as_int())
      } else {
        raw.0
      }
      let message = @app.ProblemMessage::cut(text)
      let cut_text = message.as_str()
      let is_message = try {
        let _ = @app.ProblemMessage::ProblemMessage(cut_text)
        true
      } catch {
        _ => false
      }
      let chars : Array[Char] = text.iter().collect()
      let cut_chars : Array[Char] = cut_text.iter().collect()
      let is_start = if cut_text == text {
        true
      } else {
        // The characters before the mark are the first characters of the
        // text, so the cut is not in the middle of a character.
        let kept = cut_chars.length() - 1
        kept >= 0 &&
        kept < chars.length() &&
        cut_chars[kept] == '\u{2026}' &&
        cut_chars[:kept] == chars[:kept]
      }
      @expect.expect_all(s => {
        s
        .expect(message.utf8_bytes() <= 4096, label="within the limit")
        .to_equal(true)
        s.expect(is_message, label="the cut text is a message").to_equal(true)
        s.expect(is_start, label="a start of the text").to_equal(true)
        s
        .expect(
          @app.ProblemMessage::cut(cut_text),
          label="a second cut does nothing",
        )
        .to_equal(message)
      })
    },
    count=300,
    max_size=40,
    max_shrinks=200,
    seed=4103,
  )
}

///|
test "law: the reply of all problems has exact counts, the cut by severity and one order" {
  @expect.for_all(
    (list : ProblemList) => {
      let all = list_problems(list)
      let reply = @app.WorkspaceProblems::of_all(
        workspace=law_workspace(),
        problems=ReadOnlyArray::from_array(all),
      )
      let kept = reply.problems
      let total = reply.counts.total()
      let in_order = (0)
        .until(kept.length() - 1)
        .all(i => kept[i].compare(kept[i + 1]) <= 0)
      // The lowest severity of the list. No omitted problem has a higher
      // severity than it.
      let lowest_kept = kept
        .iter()
        .fold(init=0, (rank, problem) => {
          let next = severity_rank(problem.severity)
          if next > rank {
            next
          } else {
            rank
          }
        })
      let kept_counts = @app.WireProblemCounts::of_problems(kept)
      let omitted_higher = (
          lowest_kept > 0 && kept_counts.errors < reply.counts.errors
        ) ||
        (lowest_kept > 1 && kept_counts.warnings < reply.counts.warnings)
      let valid = try {
        let _ = @app.WorkspaceProblems::WorkspaceProblems(
          workspace=law_workspace(),
          problems=kept,
          counts=reply.counts,
          omitted=reply.omitted,
        )
        true
      } catch {
        _ => false
      }
      let reversed = @app.WorkspaceProblems::of_all(
        workspace=law_workspace(),
        problems=ReadOnlyArray::from_array(all.rev()),
      )
      @expect.expect_all(s => {
        s
        .expect(reply.counts, label="counts of all problems")
        .to_equal(
          @app.WireProblemCounts::of_problems(ReadOnlyArray::from_array(all)),
        )
        s
        .expect(total, label="counts are the list plus the omitted")
        .to_equal(kept.length().to_int64() + reply.omitted.to_int64())
        s
        .expect(kept.length(), label="length of the list")
        .to_equal(if all.length() < 1000 { all.length() } else { 1000 })
        s.expect(in_order, label="the list is in order").to_equal(true)
        s
        .expect(omitted_higher, label="no omitted problem of a higher severity")
        .to_equal(false)
        s.expect(valid, label="passes the smart constructor").to_equal(true)
        s
        .expect(reversed, label="equal for the other input order")
        .to_equal(reply)
      })
    },
    count=150,
    max_size=24,
    max_shrinks=100,
    seed=4104,
  )
}

///|
/// The rule plan of the laws of `problems_of`: the built-in rules and the
/// rules of the server, with no setting.
fn law_plan() -> @packs.RulePlan {
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec=@openspec.OpenSpecProfile(),
    dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
  )
  @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
}

///|
/// The bundle `docs` of the laws of `problems_of`, with three documents.
fn law_bundle() -> @okf.Bundle raise {
  let files = [
    ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n# Docs\n"),
    ("docs/a.md", "# A\n"),
    ("docs/guides/flow.md", "# Flow\n"),
  ]
  @okf.load_bundle(
    @okf.DocumentSet::of_texts(files[:]),
    root=@okf.StoreDir("docs"),
    label=@okf.BundleLabel("docs"),
  )
}

///|
/// The path of a document of the bundle of the laws, from its folder.
fn seed_document(code : UInt32) -> String {
  match (code % 3U).reinterpret_as_int() {
    0 => "index.md"
    1 => "a.md"
    _ => "guides/flow.md"
  }
}

///|
/// The line that a rule gives. A rule can give a line that is less than 1.
fn seed_rule_line(code : UInt32) -> Int32? {
  match (code % 5U).reinterpret_as_int() {
    0 => None
    1 => Some(0)
    2 => Some(1)
    3 => Some(14)
    _ => Some(-3)
  }
}

///|
fn seed_rule(code : UInt32) -> String {
  if code % 2U == 0U {
    "link-broken"
  } else {
    "frontmatter-missing"
  }
}

///|
/// The message that a check gives. One message in four is a free text, which
/// can have control characters.
fn seed_text(code : UInt32, text : String) -> String {
  match (code % 4U).reinterpret_as_int() {
    0 => "The link has no target."
    1 => "the link has no target."
    2 => "first line\nsecond line"
    _ => text
  }
}

///|
fn seed_okf_severity(code : UInt32) -> @knowledge.Severity {
  match (code % 3U).reinterpret_as_int() {
    0 => Error
    1 => Warning
    _ => Info
  }
}

///|
/// The finding of a rule for a document of the bundle of the laws.
fn seed_document_finding(
  bundle : @okf.Bundle,
  seed : ProblemSeed,
) -> @knowledge.Finding {
  let path = @okf.BundlePath(seed_document(seed.subject)) catch { _ => panic() }
  let rule = @knowledge.RuleName(seed_rule(seed.source)) catch { _ => panic() }
  @knowledge.Finding(
    severity=seed_okf_severity(seed.severity),
    rule~,
    subject=InBundle(bundle.label(), path),
    line?=seed_rule_line(seed.line),
    message=seed_text(seed.message, seed.text),
  )
}

///|
/// The text of a message with a space in place of each control character, as
/// the requirement `Length of a problem message` says.
fn law_spaces_for_control(text : String) -> String {
  let out = StringBuilder()
  for character in text {
    let code = character.to_int()
    if code < 0x20 || code == 0x7f {
      out.write_char(' ')
    } else {
      out.write_char(character)
    }
  }
  out.to_string()
}

///|
/// The problem that the list must have for the finding of
/// `seed_document_finding`.
fn expected_document_problem(seed : ProblemSeed) -> @app.WireProblem {
  let severity = seed_severity(seed.severity)
  let source : @app.WireProblemSource = Rule(rule=seed_rule(seed.source))
  let subject : @app.WireFindingSubject = Document(
    path="docs/" + seed_document(seed.subject),
  )
  let message = @app.ProblemMessage::cut(
    law_spaces_for_control(seed_text(seed.message, seed.text)),
  )
  match seed_rule_line(seed.line) {
    Some(line) if line >= 1 =>
      @app.WireProblem::WireProblem(
        severity~,
        source~,
        subject~,
        line~,
        message~,
      ) catch {
        _ => panic()
      }
    _ => @app.WireProblem::without_line(severity~, source~, subject~, message~)
  }
}

///|
/// What the checks of a workspace reported, as lists that a law can fill and
/// give to `problems_of` in two orders.
priv struct LawReports {
  root_findings : Array[@knowledge.Finding]
  bundle_findings : Array[@knowledge.Finding]
  plan_problems : Array[@core.RulePlanProblemInput]
  configuration : Array[@core.ConfigurationProblem]
  scan_limits : Array[@core.ScanLimit]
  term_audit : Array[@app.WireTermAuditFinding]
  workflow_problems : Array[@app.WireWorkflowProblem]
}

///|
fn LawReports::new() -> LawReports {
  {
    root_findings: [],
    bundle_findings: [],
    plan_problems: [],
    configuration: [],
    scan_limits: [],
    term_audit: [],
    workflow_problems: [],
  }
}

///|
fn law_origin(path : String) -> @app.ConfigOrigin {
  @app.ConfigOrigin::ConfigOrigin(path) catch {
    _ => panic()
  }
}

///|
/// Adds the report of one check that is not a rule for a document. Each field
/// of the seed has a small set of values, so a list of seeds has equal
/// reports.
fn LawReports::add_other(self : LawReports, seed : ProblemSeed) -> Unit {
  let first = seed.subject % 2U == 0U
  let text = if seed.message % 2U == 0U {
    "the first reason"
  } else {
    "the second reason"
  }
  match (seed.source % 7U).reinterpret_as_int() {
    0 => {
      // The validation of the policy root and of each bundle report a rule
      // pack that is not valid.
      let finding = @knowledge.Finding(
        severity=Error,
        rule=@packs.rule_pack_invalid(),
        subject=PackSubject(
          if first {
            "rules/bad.yaml"
          } else {
            "rules/Bad.yaml"
          },
        ),
        message=text,
      )
      self.root_findings.push(finding)
      self.bundle_findings.push(finding)
    }
    1 =>
      self.plan_problems.push(
        Setting(
          file=ConfigurationFile("mission-control.toml"),
          key=if first { "kb.severity" } else { "kb.disable" },
          message=text,
        ),
      )
    2 =>
      self.plan_problems.push(
        NotLoaded(
          file=if first {
            ConfigurationFile(".mission-control/local.toml")
          } else {
            BundleIndex("docs/index.md")
          },
          reason=text,
        ),
      )
    3 => {
      let origin = law_origin("/home/ada/.config/mission-control.toml")
      self.configuration.push(
        match (seed.subject % 3U).reinterpret_as_int() {
          0 =>
            {
              subject: Other(label="User configuration"),
              problem: InvalidMountName(
                origin~,
                name="Team_KB",
                rule=InvalidStart,
              ),
            }
          1 =>
            {
              subject: Configuration(path="mission-control.toml"),
              problem: InvalidBundleEntry(origin~, name="docs", reason=text),
            }
          _ =>
            {
              subject: Configuration(path=".mission-control/local.toml"),
              problem: ConfigTooLarge(origin~),
            }
        },
      )
    }
    4 => {
      let limit = @core.ScanFileLimit::ScanFileLimit(1024) catch {
        _ => panic()
      }
      self.scan_limits.push(
        if first {
          Bundle(root="docs", limit~)
        } else {
          OutsideBundles(limit~)
        },
      )
    }
    5 =>
      self.term_audit.push({
        id: "audit",
        kind: "synonym_normalization",
        term: if first {
          "workflow state"
        } else {
          "Spec Delta"
        },
        suggested_label: "workflow status",
        suggested_iri: "https://org.example/status",
        document_path: "docs/a.md",
        excerpt: "workflow state",
      })
    _ => {
      let wf_name = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1") catch {
        _ => panic()
      }
      let source : @app.WireWorkflowSource? = match
        (seed.subject % 4U).reinterpret_as_int() {
        0 => Some(PackFile(".mission-control/workflows/team.yaml"))
        1 =>
          Some(
            Setting(
              file=if first {
                ".mission-control/local.toml"
              } else {
                ".mission-control/workflow.toml"
              },
              key="workflow",
            ),
          )
        2 => Some(BuiltIn(wf_name))
        _ => None
      }
      self.workflow_problems.push({
        code: seed_workflow_code(seed.line),
        message: text,
        source,
      })
    }
  }
}

///|
/// The reply of `problems_of` for the reports. With `reversed`, each list of
/// reports and the list of the validations have the other order.
fn LawReports::reply(
  self : LawReports,
  bundle : @okf.Bundle,
  plan : @packs.RulePlan,
  reversed~ : Bool,
) -> @app.WorkspaceProblems {
  let validations = [
    @core.ValidationFindings::of_bundle(
      law_ordered(self.bundle_findings, reversed),
      bundle~,
      plan~,
      index_file="docs/index.md",
    ),
    @core.ValidationFindings::of_policy_root(
      law_ordered(self.root_findings, reversed),
      plan~,
      config_file="mission-control.toml",
    ),
  ]
  let wf_name = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1") catch {
    _ => panic()
  }
  @core.problems_of(
    workspace=law_workspace(),
    inputs=@core.ProblemInputs(
      validations=law_ordered(validations, reversed),
      plan_problems=law_ordered(self.plan_problems, reversed),
      configuration=law_ordered(self.configuration, reversed),
      scan_limits=law_ordered(self.scan_limits, reversed),
      term_audit=law_ordered(self.term_audit, reversed),
      workflow_name=Some(wf_name),
      workflow_problems=law_ordered(self.workflow_problems, reversed),
    ),
  )
}

///|
/// The items in their order, or in the other order.
fn[T] law_ordered(items : Array[T], reversed : Bool) -> ReadOnlyArray[T] {
  ReadOnlyArray::from_array(if reversed { items.rev() } else { items })
}

///|
/// The reports of the checks of a workspace: the seeds of the findings of
/// documents, `copies` times, and the seeds of the other reports.
#derive(Debug)
priv struct ReportCase {
  documents : ReadOnlyArray[ProblemSeed]
  others : ReadOnlyArray[ProblemSeed]
  copies : UInt32
}

///|
impl @quickcheck.Arbitrary for ReportCase with fn arbitrary(size, state) {
  let (documents, others, copies) : (
    Array[ProblemSeed],
    Array[ProblemSeed],
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  {
    documents: ReadOnlyArray::from_array(documents),
    others: ReadOnlyArray::from_array(others),
    copies,
  }
}

///|
impl @shrink.Shrink for ReportCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.documents.iter().collect(), self.others.iter().collect(), self.copies),
  ).map(p => {
    documents: ReadOnlyArray::from_array(p.0),
    others: ReadOnlyArray::from_array(p.1),
    copies: p.2,
  })
}

///|
/// How many times a case has the findings of its documents. One case in four
/// has them up to 90 times, so some cases have more problems than the limit
/// of a reply.
fn ReportCase::document_copies(self : ReportCase) -> Int32 {
  if self.copies % 4U == 0U {
    1 + (self.copies / 4U % 90U).reinterpret_as_int()
  } else {
    1
  }
}

///|
fn ReportCase::reports(self : ReportCase, bundle : @okf.Bundle) -> LawReports {
  let reports = LawReports::new()
  for _ in 0..<self.document_copies() {
    for seed in self.documents {
      reports.bundle_findings.push(seed_document_finding(bundle, seed))
    }
  }
  for seed in self.others {
    reports.add_other(seed)
  }
  reports
}

///|
test "law: problems_of gives one problem for each finding of a document, also for equal findings" {
  let plan = law_plan()
  let bundle = law_bundle()
  @expect.for_all(
    (seeds : Array[ProblemSeed]) => {
      let findings = seeds.map(seed => seed_document_finding(bundle, seed))
      let reply = @core.problems_of(
        workspace=law_workspace(),
        inputs=@core.ProblemInputs(validations=[
          @core.ValidationFindings::of_bundle(
            ReadOnlyArray::from_array(findings),
            bundle~,
            plan~,
            index_file="docs/index.md",
          ),
        ]),
      )
      // Each finding gives the problem with its severity, its rule, its
      // document, its line and its message. Two equal findings give two
      // problems.
      let expected = seeds.map(expected_document_problem)
      expected.sort_by(@app.WireProblem::compare)
      @expect.expect_all(s => {
        s
        .expect(reply.problems.iter().collect(), label="one problem for each")
        .to_equal(expected)
        s.expect(reply.omitted, label="no omitted problem").to_equal(0)
      })
    },
    count=200,
    max_size=40,
    max_shrinks=200,
    seed=4105,
  )
}

///|
test "law: problems_of gives no equal problems that are about no document, exact counts, the cut by severity and one order" {
  let plan = law_plan()
  let bundle = law_bundle()
  @expect.for_all(
    (case : ReportCase) => {
      let reports = case.reports(bundle)
      let reply = reports.reply(bundle, plan, reversed=false)
      let kept = reply.problems
      let no_cut = reply.omitted == 0
      // The reply is in order, so two equal problems are next to each other.
      let repeated_without_document = (0)
        .until(kept.length() - 1)
        .any(i => !(kept[i].subject is Document(..)) && kept[i] == kept[i + 1])
      let in_order = (0)
        .until(kept.length() - 1)
        .all(i => kept[i].compare(kept[i + 1]) <= 0)
      let rule_problems_of_documents = kept
        .iter()
        .filter(problem => {
          problem.source is Rule(..) && problem.subject is Document(..)
        })
        .count()
      let document_findings = case.documents.length() * case.document_copies()
      // A configuration file that is too large gives one problem. The rule
      // plan problem for the same file is not in the list.
      let unloaded : @app.WireFindingSubject = Configuration(
        path=".mission-control/local.toml",
      )
      let has_unloaded = kept
        .iter()
        .any(problem => {
          problem.source == Configuration && problem.subject == unloaded
        })
      let plan_problem_of_unloaded = kept
        .iter()
        .any(problem => {
          problem.source == RulePlan && problem.subject == unloaded
        })
      let lowest_kept = kept
        .iter()
        .fold(init=0, (rank, problem) => {
          let next = severity_rank(problem.severity)
          if next > rank {
            next
          } else {
            rank
          }
        })
      let kept_counts = @app.WireProblemCounts::of_problems(kept)
      let omitted_higher = (
          lowest_kept > 0 && kept_counts.errors < reply.counts.errors
        ) ||
        (lowest_kept > 1 && kept_counts.warnings < reply.counts.warnings)
      let valid = try {
        let _ = @app.WorkspaceProblems::WorkspaceProblems(
          workspace=law_workspace(),
          problems=kept,
          counts=reply.counts,
          omitted=reply.omitted,
        )
        true
      } catch {
        _ => false
      }
      let total = kept.length().to_int64() + reply.omitted.to_int64()
      @expect.expect_all(s => {
        s
        .expect(
          repeated_without_document,
          label="equal problems that are about no document",
        )
        .to_equal(false)
        s.expect(in_order, label="the list is in order").to_equal(true)
        s
        .expect(
          no_cut && rule_problems_of_documents != document_findings,
          label="a finding of a document without its problem",
        )
        .to_equal(false)
        s
        .expect(
          has_unloaded && plan_problem_of_unloaded,
          label="two problems for a file that does not load",
        )
        .to_equal(false)
        s
        .expect(
          reply.counts.total(),
          label="counts are the list plus the omitted",
        )
        .to_equal(total)
        s
        .expect(kept.length(), label="length of the list")
        .to_equal(if total < 1000L { total.to_int() } else { 1000 })
        s
        .expect(omitted_higher, label="no omitted problem of a higher severity")
        .to_equal(false)
        s.expect(valid, label="passes the smart constructor").to_equal(true)
        s
        .expect(
          reports.reply(bundle, plan, reversed=true),
          label="equal for the other order of the reports",
        )
        .to_equal(reply)
      })
    },
    count=120,
    max_size=24,
    max_shrinks=100,
    seed=4106,
  )
}
