// White-box tests for the extension classifiers of a workspace in the server (the change
// `add-classifier-extensions`). The host of the program is a test double, and each test names
// its scenario.

///|
/// What the guest of a test does with a classifier request.
priv enum FactsGuestKind {
  /// It gives no fact.
  Quiet
  /// It gives one fact `count` about the part `0`, whose value is the number of its earlier
  /// requests.
  CountsInFact
  /// It gives one fact about the part `call-N`, where N is the number of its earlier
  /// requests. A view has no such part, so the message of the finding for the reply has the
  /// number.
  CountsInMessage
  /// Each call reaches the instruction limit. As a host does, the guest stops after four
  /// failed calls, and it gets no later request.
  ReachesLimit
}

///|
/// The host of the program in a test. It keeps each module that it gets, and it gives a new
/// guest of `team-facts` for each load.
priv struct FactsHost {
  kind : FactsGuestKind
  modules : Array[@extension.ExtensionModule]
  /// The classifier requests of all the guests of this host, in the order of the calls.
  requests : Array[String]
}

///|
/// One guest of `team-facts`, with the memory of one instance: the number of its calls.
priv struct FactsGuest {
  kind : FactsGuestKind
  requests : Array[String]
  mut calls : Int32
  mut failures : Int32
  mut stop : @extension.StopReason?
}

///|
impl @extension.ExtensionHost for FactsHost with fn load(self, module_) {
  self.modules.push(module_)
  Loaded(FactsGuest::{
    kind: self.kind,
    requests: self.requests,
    calls: 0,
    failures: 0,
    stop: None,
  })
}

///|
impl @extension.ExtensionPort for FactsGuest with fn call(self, _, request) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  let earlier = self.calls
  self.calls += 1
  self.requests.push(@utf8.decode_lossy(request))
  let reply = match self.kind {
    Quiet => "{\"facts\":[]}"
    CountsInFact =>
      "{\"facts\":[{\"part\":\"0\",\"key\":\"count\",\"value\":\"\{earlier}\"}]}"
    CountsInMessage =>
      "{\"facts\":[{\"part\":\"call-\{earlier}\",\"key\":\"type\",\"value\":\"Fix\"}]}"
    ReachesLimit => {
      self.failures += 1
      if self.failures >= 4 {
        self.stop = Some(FailedCalls)
      }
      raise InstructionLimit
    }
  }
  @utf8.encode(reply)
}

///|
impl @extension.ExtensionPort for FactsGuest with fn stop_reason(self) {
  self.stop
}

///|
let team_facts_file : String = "extensions/team-facts.wasm"

///|
/// The rule pack of the example, `rules/notes.yaml` of the policy root, with a rule that
/// needs one fix in each release note.
let facts_pack : String =
  #|pack: team-notes
  #|classify:
  #|  - name: release-note-fixes
  #|    in: { type: Release Note }
  #|    extension: team-facts
  #|rules:
  #|  - name: note-needs-fix
  #|    severity: error
  #|    select: { type: Release Note }
  #|    parts: { of: { type: Fix }, min: 1 }
  #|

///|
/// A workspace whose committed configuration uses the rule pack of the example and declares
/// `team-facts`, with the module file.
async fn facts_workspace(folder : String) -> Unit {
  write_text(
    below(folder, "mission-control.toml"),
    "[kb]\nuse = [\"rules/notes.yaml\"]\n\n[kb.extensions.team-facts]\nfile = \"\{team_facts_file}\"\n",
  )
  @fs.mkdir(below(folder, "extensions"))
  @fs.write_file(
    below(below(folder, "extensions"), "team-facts.wasm"),
    module_bytes,
    create_mode=CreateOrTruncate,
  )
  @fs.mkdir(below(folder, "rules"))
  write_text(below(below(folder, "rules"), "notes.yaml"), facts_pack)
}

///|
/// A bundle with release notes. Each note has a name and the first words of its one
/// paragraph. The texts are the texts of the scenarios of `tests/cli-acceptance`, so the
/// command and the server get equal documents.
async fn facts_bundle(
  folder : String,
  name : String,
  notes : Array[(String, String)],
) -> Unit {
  let root = below(folder, name)
  @fs.mkdir(root)
  write_text(
    below(root, "index.md"),
    "---\nokf_version: \"0.3\"\ntitle: \{name}\ndescription: The release notes of \{name}\n---\n",
  )
  let releases = below(root, "releases")
  @fs.mkdir(releases)
  for note in notes {
    write_text(
      below(releases, note.0 + ".md"),
      "---\ntype: Release Note\ntitle: Release\ndescription: A release\n---\n## Fixes\n\n\{note.1} No crash on start.\n",
    )
  }
}

///|
/// One server with a workspace, and what its host and its reads got.
priv struct FactsCase {
  app : App
  workspace : @app.WorkspaceRef
  host : FactsHost
  /// The file of each read of content of a policy file, which includes each module.
  reads : Array[String]
}

///|
/// Runs `run` with a server whose workspace `setup` makes. The defaults are the permit
/// `allow` and a guest that gives no fact.
async fn with_facts(
  name : String,
  setup : async (String) -> Unit,
  run : async (FactsCase) -> Unit,
  permit~ : @core.ProjectExtensions = Allow,
  kind~ : FactsGuestKind = Quiet,
) -> Unit {
  let host = FactsHost::{ kind, modules: [], requests: [], }
  with_workspace_app(
    name,
    setup,
    async fn(app, workspace, _) {
      let reads = []
      app.on_policy_file_read.val = Some(path => reads.push(path))
      run({ app, workspace, host, reads, })
    },
    extensions=ServerExtensions(permit~, host=host as &@extension.ExtensionHost),
  )
}

///|
/// The number of reads of content of the file of `team-facts`.
fn FactsCase::module_reads(self : FactsCase) -> Int32 {
  self.reads.filter(path => path == team_facts_file).length()
}

///|
/// The reply of `read_resource_view` for a path of the workspace.
async fn FactsCase::view(
  self : FactsCase,
  path : String,
) -> @app.ResourceViewReply {
  @json.from_json(
    self.app.call(
      @app.read_resource_view.name(),
      @app.ReadResourceView::{ workspace: self.workspace, path, }.to_json(),
    ),
  )
}

///|
/// The scorecard of one document of the workspace.
async fn FactsCase::document_scorecard(
  self : FactsCase,
  path : String,
) -> @app.ScorecardReply {
  let request : @app.ReadScorecardRequest = {
    workspace: self.workspace,
    target: Document(path~),
  }
  @json.from_json(self.app.call(@app.read_scorecard.name(), request.to_json()))
}

///|
/// The classifier request of the release note whose one paragraph starts with `first_words`
/// and has the end `end`. The scenario "Two bundles" of `tests/cli-acceptance` has the same
/// two requests for the command.
fn note_request(first_words : String, end : Int32) -> String {
  let lines = "\"lines\":[{\"end\":3,\"number\":1,\"start\":0,\"text\":\"---\"},{\"end\":22,\"number\":2,\"start\":4,\"text\":\"type: Release Note\"},{\"end\":37,\"number\":3,\"start\":23,\"text\":\"title: Release\"},{\"end\":60,\"number\":4,\"start\":38,\"text\":\"description: A release\"},{\"end\":64,\"number\":5,\"start\":61,\"text\":\"---\"},{\"end\":73,\"number\":6,\"part\":\"0\",\"start\":65,\"text\":\"## Fixes\"},{\"end\":74,\"number\":7,\"part\":\"0\",\"start\":74,\"text\":\"\"},{\"end\":\{end},\"number\":8,\"part\":\"0.0\",\"start\":75,\"text\":\"\{first_words} No crash on start.\"}]"
  let parts = "\"parts\":[{\"end\":\{end + 1},\"facts\":{},\"first_line\":6,\"key\":\"0\",\"kind\":\"section\",\"last_line\":8,\"level\":2,\"start\":65,\"title\":\"Fixes\"},{\"end\":\{end},\"facts\":{},\"first_line\":8,\"key\":\"0.0\",\"kind\":\"paragraph\",\"last_line\":8,\"parent\":\"0\",\"start\":75}]"
  let resource = "\"resource\":{\"facts\":{\"description\":[\"A release\"],\"title\":[\"Release\"],\"type\":[\"Release Note\"]}}"
  "{\"classifier\":\"release-note-fixes\",\"view\":{" +
  lines +
  "," +
  parts +
  ",\"ranges\":[]," +
  resource +
  "}}"
}

///|
/// One release note of a scenario that the command and the server share: its bundle, its
/// name, and the first word of its paragraph.
priv struct SharedNote {
  bundle : String
  name : String
  first_word : String
}

///|
/// The step of `tests/cli-acceptance` that makes the note.
fn SharedNote::step(self : SharedNote) -> String {
  "the release note \"\{self.name}\" of the bundle \"\{self.bundle}\" starts with \"\{self.first_word}\""
}

///|
/// The path of the note in the workspace.
fn SharedNote::path(self : SharedNote) -> String {
  "\{self.bundle}/releases/\{self.name}.md"
}

///|
/// Makes the bundles of the notes, in the order of the notes.
async fn shared_bundles(folder : String, notes : ArrayView[SharedNote]) -> Unit {
  let bundles : Array[String] = []
  for note in notes {
    if !bundles.contains(note.bundle) {
      bundles.push(note.bundle)
    }
  }
  for bundle in bundles {
    facts_bundle(
      folder,
      bundle,
      notes
      .iter()
      .filter(note => note.bundle == bundle)
      .map(note => (note.name, note.first_word))
      .collect(),
    )
  }
}

///|
/// The notes of the scenario "Two bundles" of `tests/cli-acceptance`.
let two_bundle_notes : ReadOnlyArray[SharedNote] = [
  { bundle: "design", name: "2.0", first_word: "DES-2", },
  { bundle: "notes", name: "3.0", first_word: "PAY-3", },
]

///|
/// The requests of the scenario "Two bundles", in the order of the command: the bundles in
/// the order of their labels, and one request for each release note.
fn two_bundle_requests() -> Array[String] {
  two_bundle_notes
  .iter()
  .map(note => note_request(note.first_word, 99))
  .collect()
}

///|
/// The notes of the scenario "Same findings as the server for a guest that counts its
/// calls" of `tests/cli-acceptance`, each with the number of the earlier calls of the guest
/// of its bundle.
let counted_notes : ReadOnlyArray[(SharedNote, Int32)] = [
  ({ bundle: "design", name: "d1", first_word: "First", }, 0),
  ({ bundle: "design", name: "d2", first_word: "Second", }, 1),
  ({ bundle: "notes", name: "n1", first_word: "Third", }, 0),
  ({ bundle: "notes", name: "n2", first_word: "Fourth", }, 1),
]

///|
/// The message of the finding for the reply of a guest of the kind `CountsInMessage` that
/// had `number` earlier requests.
fn counted_message(number : Int32) -> String {
  "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-\{number}`"
}

///|
/// The feature of the command for the extension classifiers, from the folder of this
/// module.
let command_feature : String = "../../tests/cli-acceptance/features/extension-classifiers.feature"

///|
/// The two tests after this one expect the values of `two_bundle_notes` and of
/// `counted_notes` from the server. This test finds the same values in the scenarios of the
/// command, so a change of the expected values of one program fails a test until the
/// other program has the same values.
async test "Same findings as the command: the scenarios of the command have the notes, the requests and the messages of the server tests" {
  let feature = @fs.read_file(command_feature)
    .text()
    .replace_all(old="\r\n", new="\n")
  let expected : Array[String] = []
  for note in two_bundle_notes {
    expected.push("    And \{note.step()}\n")
  }
  // The doc string of the requests: one line for each request, and nothing else.
  let request_lines = two_bundle_requests()
    .map(request => "      \{request}\n")
    .join("")
  expected.push("      \"\"\"\n\{request_lines}      \"\"\"\n")
  for pair in counted_notes {
    let (note, number) = pair
    expected.push("    And \{note.step()}\n")
    expected.push(
      "    And the finding \"error rego-classifier-failed /releases/\{note.name}.md\" has the message \"\{counted_message(number)}\"\n",
    )
  }
  let missing = expected.filter(text => !feature.contains(text))
  assert_eq(missing, [])
}

///|
async test "Extension classifier of the rule plan of a workspace: equal requests in an equal order for two bundles" {
  with_facts(
    "facts-order",
    async fn(folder) {
      facts_workspace(folder)
      shared_bundles(folder, two_bundle_notes[:])
    },
    async fn(case) {
      ignore(case.document_scorecard(two_bundle_notes[1].path()))
      // The requests of the command for this workspace, in the order of the command.
      assert_eq(case.host.requests, two_bundle_requests())
      // The request reads the file of the extension one time, for all its rule plans.
      assert_eq(case.module_reads(), 1)
    },
  )
}

///|
async test "Same findings as the command: a guest that adds the number of its earlier calls to each message" {
  with_facts(
    "facts-count",
    async fn(folder) {
      facts_workspace(folder)
      shared_bundles(folder, counted_notes.map(pair => pair.0)[:])
    },
    async fn(case) {
      let found = []
      for pair in counted_notes {
        let path = pair.0.path()
        for finding in case.document_scorecard(path).findings {
          if finding.rule == "rego-classifier-failed" {
            found.push((path, finding.message))
          }
        }
      }
      // The scenario "Same findings as the server for a guest that counts its calls" of
      // `tests/cli-acceptance` has these messages for the command: the count of the guest
      // starts from zero for each bundle.
      assert_eq(
        found,
        counted_notes
        .iter()
        .map(pair => (pair.0.path(), counted_message(pair.1)))
        .collect(),
      )
    },
    kind=CountsInMessage,
  )
}

///|
/// The value of each fact `count` of a reply, with the key of its part.
fn counts_of(reply : @app.ResourceViewReply) -> Array[(String, String)] {
  reply.facts
  .iter()
  .filter_map(fact => {
    guard fact.key == "count" && fact.target is Part(key~) else { return None }
    Some((key, fact.value))
  })
  .collect()
}

///|
async test "Call port of a view request: classifier guest that counts its calls" {
  with_facts(
    "facts-view",
    async fn(folder) {
      facts_workspace(folder)
      facts_bundle(folder, "notes", [("1.4", "PAY-1042"), ("1.5", "PAY-1043")])
    },
    async fn(case) {
      let first = case.view("notes/releases/1.4.md")
      let second = case.view("notes/releases/1.4.md")
      let other = case.view("notes/releases/1.5.md")
      assert_eq(counts_of(first), [("0", "0")])
      assert_eq(counts_of(second), [("0", "0")])
      assert_eq(counts_of(other), [("0", "0")])
      assert_eq(second.facts, first.facts)
      // Each request is one use of the extension: one request for the document of the view.
      assert_eq(case.host.requests.length(), 3)
      assert_eq(case.module_reads(), 3)
    },
    kind=CountsInFact,
  )
}

///|
/// The problems of the rule plan of the policy root that are about a file.
async fn FactsCase::plan_file_problems(
  self : FactsCase,
) -> Array[(String, String)] {
  guard call_rule_plan(self.app, self.workspace, PolicyRoot) is Plan(plan) else {
    fail("the rule plan is too large")
  }
  plan.problems
  .iter()
  .filter_map(problem => {
    match problem {
      File(path~, reason~) => Some((path, reason))
      _ => None
    }
  })
  .collect()
}

///|
async test "Rule plan that uses an extension: the server reads the file of the extension for the request" {
  with_facts(
    "facts-plan",
    async fn(folder) {
      facts_workspace(folder)
      facts_bundle(folder, "notes", [("1.4", "PAY-1042")])
    },
    async fn(case) {
      assert_eq(case.plan_file_problems(), [])
      assert_eq(case.module_reads(), 1)
      assert_true(case.host.modules.length() > 0)
      for module_ in case.host.modules {
        assert_eq("\{module_.name}", "team-facts")
        assert_eq(module_.bytes, module_bytes)
      }
      // The reply has the findings of each rule, so the extension gets the request of the
      // release note.
      assert_eq(case.host.requests, [note_request("PAY-1042", 102)])
    },
  )
}

///|
async test "Rule plan that uses an extension: the reply has the problem of an extension that is unavailable" {
  with_facts(
    "facts-plan-deny",
    async fn(folder) {
      facts_workspace(folder)
      facts_bundle(folder, "notes", [("1.4", "PAY-1042")])
    },
    async fn(case) {
      let problems = case.plan_file_problems()
      guard problems is [(path, reason)] else {
        fail("the problems of the rule plan are \{@debug.to_string(problems)}")
      }
      assert_eq(path, "extension team-facts")
      assert_true(reason.contains("extensions.project"), msg=reason)
      // The server refuses before it looks at the file.
      assert_eq(case.module_reads(), 0)
      assert_eq(case.host.modules.length(), 0)
    },
    permit=Deny,
  )
}

///|
/// The findings of the rule `extension-stopped` in the rule plan of the policy root, as the
/// subject and the message of each one.
async fn FactsCase::plan_stop_findings(
  self : FactsCase,
) -> Array[(@app.WireFindingSubject, String)] {
  guard call_rule_plan(self.app, self.workspace, PolicyRoot) is Plan(plan) else {
    fail("the rule plan is too large")
  }
  let found = []
  for rule in plan.rules {
    guard rule.name == "extension-stopped" else { continue }
    for finding in rule.findings {
      found.push((finding.subject, finding.message))
    }
  }
  found
}

///|
async test "Extension that the host stopped in the server: classifier guest whose calls reach the instruction limit" {
  with_facts(
    "facts-stop",
    async fn(folder) {
      facts_workspace(folder)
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
      let failed = []
      let problems = []
      for number in 1..<=6 {
        let path = "notes/releases/n\{number}.md"
        let card = case.document_scorecard(path)
        if card.findings.iter().any(f => f.rule == "rego-classifier-failed") {
          failed.push(path)
        }
        problems.push(
          card.rule_problems
          .iter()
          .map(problem => (problem.rule, problem.subject, problem.message))
          .collect(),
        )
        // One request of the server: four calls that failed, and no call of a port that
        // its host stopped.
        assert_eq(case.host.requests.length(), 4 * number)
      }
      // Each of the four calls that failed has its own finding, and the two documents
      // after the stop have none.
      assert_eq(failed, [
        "notes/releases/n1.md", "notes/releases/n2.md", "notes/releases/n3.md", "notes/releases/n4.md",
      ])
      // The plan that made the views is not the plan that validates. The scorecard of each
      // document reports the stop one time, and it names no rule.
      let stop = "the host stopped it in the configuration: four of its calls failed"
      for of_card in problems {
        assert_eq(of_card, [(None, "extension team-facts", stop)])
      }
      let findings = case.plan_stop_findings()
      guard findings is [(Configuration(_), message)] else {
        fail("the findings of the stop are \{@debug.to_string(findings)}")
      }
      assert_eq(message, "the extension `team-facts`: \{stop}")
    },
    kind=ReachesLimit,
  )
}
