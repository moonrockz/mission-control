// White-box tests for the extension checks of a workspace in the server (the change
// `add-check-extensions`). The host of the program is a test double, and each test names its
// scenario.

///|
/// What the guest of a test does with a check request.
priv enum ChecksGuestKind {
  /// The guest of the example: a target that starts with the open ticket `PAY-1042` gets a
  /// finding with 2 points, and a target that starts with no ticket gets a finding without
  /// points.
  Example
  /// It gives one finding on the first target, whose message is `call N`, where N is the
  /// number of its earlier requests.
  CountsInMessage
  /// It reports the error `ticket table is absent` for each request.
  ReportsError
}

///|
/// The host of the program in a test. It gives a new guest of `team-checks` for each load.
priv struct ChecksHost {
  kind : ChecksGuestKind
  /// The check requests of all the guests of this host, in the order of the calls.
  requests : Array[String]
  /// The number of modules that the server gave to this host.
  loads : Ref[Int32]
}

///|
/// One guest of `team-checks`, with the memory of one instance: the number of its calls.
priv struct ChecksGuest {
  kind : ChecksGuestKind
  requests : Array[String]
  mut calls : Int32
}

///|
impl @extension.ExtensionHost for ChecksHost with fn load(self, _) {
  self.loads.val += 1
  Loaded(ChecksGuest::{ kind: self.kind, requests: self.requests, calls: 0, })
}

///|
/// The text of the first line of each target of a check request, with the key of the
/// target.
fn check_targets(request : String) -> Array[(String, String)] {
  let found = []
  let parsed = @json.parse(request) catch { _ => Json::null() }
  guard parsed is Object(fields) &&
    fields.get("targets") is Some(Array(targets)) &&
    fields.get("view") is Some(Object(view)) &&
    view.get("parts") is Some(Array(parts)) &&
    view.get("lines") is Some(Array(lines)) else {
    return found
  }
  for target in targets {
    guard target is String(key) else { continue }
    for part in parts {
      guard part is Object(part_fields) &&
        part_fields.get("key") is Some(String(part_key)) &&
        part_key == key &&
        part_fields.get("start") is Some(Number(start, ..)) else {
        continue
      }
      for line in lines {
        guard line is Object(line_fields) &&
          line_fields.get("start") is Some(Number(line_start, ..)) &&
          line_start == start &&
          line_fields.get("text") is Some(String(text)) else {
          continue
        }
        found.push((key, text))
        break
      }
      break
    }
  }
  found
}

///|
impl @extension.ExtensionPort for ChecksGuest with fn call(self, _, request) {
  let earlier = self.calls
  self.calls += 1
  let text = @utf8.decode_lossy(request)
  self.requests.push(text)
  let targets = check_targets(text)
  let reply = match self.kind {
    Example => {
      let findings = []
      for target in targets {
        let (key, line) = target
        if line.has_prefix("PAY-1042 ") {
          findings.push(
            "{\"part\":\"\{key}\",\"message\":\"PAY-1042 is still open\",\"hint\":\"Close the ticket or move the fix.\",\"points\":\"2\"}",
          )
        } else if !line.has_prefix("PAY-") {
          findings.push(
            "{\"part\":\"\{key}\",\"message\":\"the fix names no ticket\"}",
          )
        }
      }
      "{\"findings\":[" + findings.join(",") + "]}"
    }
    CountsInMessage =>
      match targets {
        [(key, _), ..] =>
          "{\"findings\":[{\"part\":\"\{key}\",\"message\":\"call \{earlier}\"}]}"
        [] => "{\"findings\":[]}"
      }
    ReportsError =>
      raise Guest(@extension.GuestMessage("ticket table is absent"))
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for ChecksGuest with fn stop_reason(_) {
  None
}

///|
/// The rule pack of the example, `rules/notes.yaml` of the policy root: each paragraph of a
/// release note is a fix, and the rule asks `team-checks` about each fix.
let checks_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    match: { kind: paragraph }
  #|    assert: { type: Fix }
  #|rules:
  #|  - name: release-note-fix-has-ticket
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note, part: { type: Fix } }
  #|    extension: team-checks
  #|

///|
/// A workspace whose committed configuration uses the rule pack of the example and declares
/// `team-checks`, with the module file.
async fn checks_workspace(folder : String) -> Unit {
  write_text(
    below(folder, "mission-control.toml"),
    "[kb]\nuse = [\"rules/notes.yaml\"]\n\n[kb.extensions.team-checks]\nfile = \"extensions/team-checks.wasm\"\n",
  )
  @fs.mkdir(below(folder, "extensions"))
  @fs.write_file(
    below(below(folder, "extensions"), "team-checks.wasm"),
    module_bytes,
    create_mode=CreateOrTruncate,
  )
  @fs.mkdir(below(folder, "rules"))
  write_text(below(below(folder, "rules"), "notes.yaml"), checks_pack)
}

///|
/// A bundle with one release note of two fixes: the first paragraph starts with
/// `PAY-1042`, and the second starts with no ticket.
async fn two_fix_bundle(folder : String, name : String) -> Unit {
  let root = below(folder, name)
  @fs.mkdir(root)
  write_text(
    below(root, "index.md"),
    "---\nokf_version: \"0.3\"\ntitle: \{name}\ndescription: The release notes of \{name}\n---\n",
  )
  let releases = below(root, "releases")
  @fs.mkdir(releases)
  write_text(
    below(releases, "1.5.md"),
    "---\ntype: Release Note\ntitle: Release\ndescription: A release\n---\n## Fixes\n\nPAY-1042 No crash on start.\n\nFaster start of the app.\n",
  )
}

///|
/// Runs `run` with a server whose workspace `setup` makes, with the permit `allow`, and
/// gives it the application, the workspace and the host.
async fn with_checks(
  name : String,
  setup : async (String) -> Unit,
  run : async (App, @app.WorkspaceRef, ChecksHost) -> Unit,
  kind~ : ChecksGuestKind = Example,
) -> Unit {
  let host = ChecksHost::{ kind, requests: [], loads: Ref(0), }
  with_workspace_app(
    name,
    setup,
    async fn(app, workspace, _) { run(app, workspace, host) },
    extensions=ServerExtensions(
      permit=Allow,
      host=host as &@extension.ExtensionHost,
    ),
  )
}

///|
/// The scorecard of one document of the workspace.
async fn check_scorecard(
  app : App,
  workspace : @app.WorkspaceRef,
  path : String,
) -> @app.ScorecardReply {
  let request : @app.ReadScorecardRequest = {
    workspace,
    target: Document(path~),
  }
  @json.from_json(app.call(@app.read_scorecard.name(), request.to_json()))
}

///|
/// The findings of the rule of the example in the entries of a scorecard: the label of the
/// entry, its score, and the message and the points of each finding.
fn check_entries(
  card : @app.ScorecardReply,
) -> Array[(String, Array[(String, String)])] {
  card.entries
  .iter()
  .map(entry => {
    let score = match entry.outcome {
      Scored(score~, ..) => "\{score}"
      Unscored => "unscored"
    }
    (
      score,
      entry.findings
      .iter()
      .filter(finding => finding.rule == "release-note-fix-has-ticket")
      .map(finding => (finding.message, "\{finding.points}"))
      .collect(),
    )
  })
  .collect()
}

///|
async test "Scoring rules: the scorecard reply has the points of each finding of an extension check" {
  with_checks(
    "checks-points",
    async fn(folder) {
      checks_workspace(folder)
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, host) {
      let card = check_scorecard(app, workspace, "notes/releases/1.5.md")
      // The first finding has its 2 points, and the second has the weight of the rule.
      assert_eq(check_entries(card), [
        ("98", [("PAY-1042 is still open", "2")]),
        ("92", [("the fix names no ticket", "8")]),
      ])
      assert_eq(card.rule_problems.length(), 0)
      // One request of the server is one request of the extension for the document.
      assert_eq(host.requests.length(), 1)
      assert_true(
        host.requests[0].has_prefix(
          "{\"rule\":\"release-note-fix-has-ticket\",\"view\":{",
        ),
      )
      assert_true(
        host.requests[0].has_suffix(",\"targets\":[\"0.0\",\"0.1\"]}"),
      )
    },
  )
}

///|
async test "Findings now of a rule: the rule plan reply has the points that the scorecard takes for each finding of an extension check" {
  with_checks(
    "checks-plan-points",
    async fn(folder) {
      checks_workspace(folder)
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, _) {
      let plan = expect_rule_plan(app, workspace, PolicyRoot)
      let found : Array[Array[(String, String)]] = plan.rules
        .iter()
        .filter(rule => rule.name == "release-note-fix-has-ticket")
        .map(rule => {
          rule.findings
          .iter()
          .map(finding => (finding.message, "\{finding.points}"))
          .collect()
        })
        .collect()
      // The first finding has its 2 points, and the second has the weight of the rule, as
      // in the scorecard of the document.
      assert_eq(found, [
        [("PAY-1042 is still open", "2"), ("the fix names no ticket", "8")],
      ])
    },
  )
}

///|
async test "Call port of an extension check: the count of a guest starts from zero for each bundle" {
  with_checks(
    "checks-count",
    async fn(folder) {
      checks_workspace(folder)
      two_fix_bundle(folder, "design")
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, host) {
      let found = []
      for path in ["design/releases/1.5.md", "notes/releases/1.5.md"] {
        let card = check_scorecard(app, workspace, path)
        for entry in check_entries(card) {
          for finding in entry.1 {
            found.push((path, finding.0))
          }
        }
      }
      // The scenario "Guest that counts its calls in two bundles" of `tests/cli-acceptance`
      // has the same rule for the command: each bundle has its own call port.
      assert_eq(found, [
        ("design/releases/1.5.md", "call 0"),
        ("notes/releases/1.5.md", "call 0"),
      ])
      // Each of the two requests of the server validates the two bundles.
      assert_eq(host.requests.length(), 4)
    },
    kind=CountsInMessage,
  )
}

///|
async test "Extension check failure: the scorecard has one rule problem for a failed call and no lost points" {
  with_checks(
    "checks-failure",
    async fn(folder) {
      checks_workspace(folder)
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, _) {
      let card = check_scorecard(app, workspace, "notes/releases/1.5.md")
      assert_eq(check_entries(card), [("100", []), ("100", [])])
      let problems = card.rule_problems
        .iter()
        .map(problem => (problem.rule, problem.subject, problem.count))
        .collect()
      assert_eq(problems, [
        (Some("release-note-fix-has-ticket"), "rules/notes.yaml", 1),
      ])
      assert_true(
        card.rule_problems[0].message.contains(
          "/releases/1.5.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent",
        ),
        msg=card.rule_problems[0].message,
      )
    },
    kind=ReportsError,
  )
}

///|
/// The number of reads of content of the module file of `team-checks`.
fn module_reads(reads : Array[String]) -> Int32 {
  reads.filter(path => path.has_suffix("team-checks.wasm")).length()
}

///|
async test "Use of an extension by a rule: the server reads no module file for a rule that the configuration turns off" {
  with_checks(
    "checks-off",
    async fn(folder) {
      checks_workspace(folder)
      write_text(
        below(folder, "mission-control.toml"),
        "[kb]\nuse = [\"rules/notes.yaml\"]\ndisable = [\"release-note-fix-has-ticket\"]\n\n[kb.extensions.team-checks]\nfile = \"extensions/team-checks.wasm\"\n",
      )
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, host) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      let card = check_scorecard(app, workspace, "notes/releases/1.5.md")
      // The permit is `allow` and the program has a host, so only the rule plan decides:
      // it does not use `team-checks`.
      assert_eq(module_reads(reads), 0)
      assert_eq(host.loads.val, 0)
      assert_eq(host.requests, [])
      assert_eq(card.rule_problems.length(), 0)
      for entry in check_entries(card) {
        assert_eq(entry.1, [])
      }
    },
  )
}

///|
async test "Use of an extension by a rule: the server reads the module file one time for a request with an active rule" {
  with_checks(
    "checks-on",
    async fn(folder) {
      checks_workspace(folder)
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, host) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      ignore(check_scorecard(app, workspace, "notes/releases/1.5.md"))
      assert_eq(module_reads(reads), 1)
      assert_true(host.loads.val > 0)
      assert_eq(host.requests.length(), 1)
    },
  )
}

///|
/// A rule pack in which one extension is the classifier of the release notes and the check
/// of a rule that selects each release note.
let classifies_and_checks_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|rules:
  #|  - name: release-note-is-reviewed
  #|    severity: warn
  #|    weight: "8"
  #|    select: { type: Release Note }
  #|    extension: team-facts
  #|

///|
async test "Extension check and a stopped call port: the server makes no check call after the stop of the classifier of the same extension" {
  with_facts(
    "checks-after-stop",
    async fn(folder) {
      facts_workspace(folder)
      write_text(
        below(below(folder, "rules"), "notes.yaml"),
        classifies_and_checks_pack,
      )
      facts_bundle(folder, "notes", [
        ("n1", "First"),
        ("n2", "Second"),
        ("n3", "Third"),
        ("n4", "Fourth"),
        ("n5", "Fifth"),
        ("n6", "Sixth"),
      ])
    },
    async fn(case) {
      let card = case.document_scorecard("notes/releases/n6.md")
      // The server makes the views with one set of rule plans and validates with a second
      // set, which has new call ports. The four classifier calls reach the limit, and the
      // host stops the call port of the first set. The command has one rule plan, so its
      // check makes no call after that stop, and the server does the same.
      let check_requests = case.host.requests.filter(request => {
        request.has_prefix("{\"rule\":")
      })
      assert_eq(check_requests, [])
      assert_eq(case.host.requests.length(), 4)
      // The stop has its one problem, and the check has no finding of a failure.
      let stop = "the host stopped it in the configuration: four of its calls failed"
      let problems = card.rule_problems
        .iter()
        .map(problem => (problem.rule, problem.subject, problem.message))
        .collect()
      assert_eq(problems, [(None, "extension team-facts", stop)])
    },
    kind=ReachesLimit,
  )
}

// The tests of a rule pack with an extension check in the server (the change
// `run-extensions-in-rule-tests`): the scenarios of the ADDED requirements of
// `app/rule-views`.

///|
/// The pack of the example with one test case: the fixture `fixtures/open` and the
/// findings of the rule of the example that it expects.
fn tested_checks_pack(expect : Array[String]) -> String {
  let expected = if expect.is_empty() {
    "    expect: []\n"
  } else {
    "    expect:\n" +
    expect
    .map(path => {
      "      - { rule: release-note-fix-has-ticket, path: \{path} }\n"
    })
    .join("")
  }
  checks_pack + "tests:\n  - fixture: fixtures/open\n" + expected
}

///|
/// The fixture `rules/fixtures/open` with the bundle `notes` and one release note whose
/// one fix starts with the open ticket `PAY-1042`.
async fn open_ticket_fixture(folder : String) -> Unit {
  let fixtures = below(below(folder, "rules"), "fixtures")
  @fs.mkdir(fixtures)
  let open = below(fixtures, "open")
  @fs.mkdir(open)
  let root = below(open, "notes")
  @fs.mkdir(root)
  write_text(
    below(root, "index.md"),
    "---\nokf_version: \"0.3\"\ntitle: notes\ndescription: The release notes\n---\n",
  )
  let releases = below(root, "releases")
  @fs.mkdir(releases)
  write_text(
    below(releases, "1.4.md"),
    "---\ntype: Release Note\ntitle: Release\ndescription: A release\n---\n## Fixes\n\nPAY-1042 No crash on start.\n",
  )
}

///|
/// The test results of the pack of the example in a rule plan reply.
fn tested_pack_tests(
  plan : @app.WorkspaceRulePlan,
) -> @app.WirePolicyTests raise {
  guard rpw_find_policy(plan, "root:pack:rules/notes.yaml").file
    is Some(Read(check=Passed, tests~, ..)) else {
    fail("expected a read pack `rules/notes.yaml`")
  }
  tests
}

///|
/// The problems of a rule plan reply that name the fixture `fixtures/open`.
fn open_fixture_problems(plan : @app.WorkspaceRulePlan) -> Array[String] {
  plan.problems
  .iter()
  .filter_map(problem => {
    match problem {
      File(path="fixtures/open", reason~) => Some(reason)
      _ => None
    }
  })
  .collect()
}

///|
async test "Extensions in the tests of a rule pack: test case of an extension check" {
  with_checks(
    "checks-test-case",
    async fn(folder) {
      checks_workspace(folder)
      write_text(
        below(below(folder, "rules"), "notes.yaml"),
        tested_checks_pack(["/releases/1.4.md"]),
      )
      open_ticket_fixture(folder)
    },
    async fn(app, workspace, host) {
      let plan = expect_rule_plan(app, workspace, PolicyRoot)
      assert_eq(
        tested_pack_tests(plan),
        Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
      )
      assert_eq(open_fixture_problems(plan), [])
      assert_true(host.requests.length() > 0)
    },
  )
}

///|
async test "Extensions in the tests of a rule pack: server without the permit" {
  let host = ChecksHost::{ kind: Example, requests: [], loads: Ref(0), }
  with_workspace_app(
    "checks-test-deny",
    async fn(folder) {
      checks_workspace(folder)
      write_text(
        below(below(folder, "rules"), "notes.yaml"),
        tested_checks_pack([]),
      )
      open_ticket_fixture(folder)
    },
    async fn(app, workspace, _) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      let plan = expect_rule_plan(app, workspace, PolicyRoot)
      assert_eq(module_reads(reads), 0)
      assert_eq(host.loads.val, 0)
      assert_eq(
        tested_pack_tests(plan),
        Ran(passed=0, failed=0, skipped=0, errors=1, not_run=None),
      )
      let problems = open_fixture_problems(plan)
      assert_eq(problems.length(), 1, msg=@debug.to_string(problems))
      assert_true(
        problems[0].contains("team-checks") &&
        problems[0].contains("extensions.project"),
        msg=problems[0],
      )
    },
    extensions=ServerExtensions(
      permit=Deny,
      host=host as &@extension.ExtensionHost,
    ),
  )
}

///|
async test "Tests of a rule that the configuration turns off: the test case reads the module file" {
  with_checks(
    "checks-test-off",
    async fn(folder) {
      checks_workspace(folder)
      write_text(
        below(folder, "mission-control.toml"),
        "[kb]\nuse = [\"rules/notes.yaml\"]\ndisable = [\"release-note-fix-has-ticket\"]\n\n[kb.extensions.team-checks]\nfile = \"extensions/team-checks.wasm\"\n",
      )
      write_text(
        below(below(folder, "rules"), "notes.yaml"),
        tested_checks_pack(["/releases/1.4.md"]),
      )
      open_ticket_fixture(folder)
    },
    async fn(app, workspace, host) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      let plan = expect_rule_plan(app, workspace, PolicyRoot)
      assert_eq(module_reads(reads), 1)
      assert_true(host.loads.val > 0)
      assert_eq(
        tested_pack_tests(plan),
        Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
      )
    },
  )
}

///|
async test "Extensions in the tests of a rule pack: classifier limits of the server" {
  // The pack has a Rego classifier of the fixes and the check of the example.
  let pack =
    #|pack: team-notes
    #|classify:
    #|  - name: release-note-work
    #|    in: { type: Release Note }
    #|    rego: |
    #|      package work
    #|      facts contains {"part": p.key, "key": "type", "value": "Fix"} if {
    #|        some p in input.parts
    #|        p.kind == "paragraph"
    #|      }
    #|rules:
    #|  - name: release-note-fix-has-ticket
    #|    severity: warn
    #|    weight: "8"
    #|    select: { type: Release Note, part: { type: Fix } }
    #|    extension: team-checks
    #|tests:
    #|  - fixture: fixtures/open
    #|    expect:
    #|      - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
    #|
  with_checks(
    "checks-test-limits",
    async fn(folder) {
      checks_workspace(folder)
      write_text(below(below(folder, "rules"), "notes.yaml"), pack)
      open_ticket_fixture(folder)
    },
    async fn(app, workspace, _) {
      let wide = expect_rule_plan(app, workspace, PolicyRoot)
      assert_eq(
        tested_pack_tests(wide),
        Ran(passed=1, failed=0, skipped=0, errors=0, not_run=None),
      )
      // The scorecard of the same document has the failed classifier with these limits.
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        per_classifier_steps=1,
      )
      let narrow = expect_rule_plan(app, workspace, PolicyRoot)
      assert_eq(
        tested_pack_tests(narrow),
        Ran(passed=0, failed=0, skipped=0, errors=1, not_run=None),
      )
    },
  )
}

///|
async test "Use of an extension by a rule: the rule plan reply reads no module file for a pack without a test case" {
  with_checks(
    "checks-plan-off",
    async fn(folder) {
      checks_workspace(folder)
      write_text(
        below(folder, "mission-control.toml"),
        "[kb]\nuse = [\"rules/notes.yaml\"]\ndisable = [\"release-note-fix-has-ticket\"]\n\n[kb.extensions.team-checks]\nfile = \"extensions/team-checks.wasm\"\n",
      )
      two_fix_bundle(folder, "notes")
    },
    async fn(app, workspace, host) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      ignore(expect_rule_plan(app, workspace, PolicyRoot))
      // The rule is turned off and the pack has no test case, so nothing uses
      // `team-checks`.
      assert_eq(module_reads(reads), 0)
      assert_eq(host.loads.val, 0)
    },
  )
}
