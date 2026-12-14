// Tests of the list of the problems of a workspace: the pure projection
// `problems_of`, the subject of a configuration problem, and the list that the
// evaluation of a workspace makes.

///|
fn problems_ws() -> @app.WorkspaceId {
  @app.WorkspaceId::WorkspaceId("urn:mc:ws:payments-11223344") catch {
    _ => abort("the workspace id of the tests is valid")
  }
}

///|
/// The JSON of each problem of a reply, in the order of the reply.
fn problem_lines(reply : @app.WorkspaceProblems) -> Array[String] {
  reply.problems.iter().map(problem => problem.to_json().stringify()).collect()
}

///|
/// The numbers of errors, warnings and infos of a reply, and the number of
/// omitted problems.
fn problem_numbers(
  reply : @app.WorkspaceProblems,
) -> (Int32, Int32, Int32, Int32) {
  (
    reply.counts.errors,
    reply.counts.warnings,
    reply.counts.infos,
    reply.omitted,
  )
}

///|
/// A plan with the built-in rules and the rules of the server, with the
/// settings of the policy root.
fn problems_plan(
  settings~ : @packs.KbSettings = @packs.KbSettings::empty(),
) -> @packs.RulePlan {
  let policy = @core.build_server_policy_layer(
    settings,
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
fn problems_rule(name : String) -> @knowledge.RuleName {
  @knowledge.RuleName(name) catch {
    _ => abort("the rule name of the test is valid: \{name}")
  }
}

///|
/// A finding of a document of a bundle. `path` is the path of the document
/// from the folder of the bundle.
fn document_finding(
  bundle : @okf.Bundle,
  path : String,
  rule~ : String,
  severity~ : @knowledge.Severity = Error,
  line? : Int32,
  message~ : String,
) -> @knowledge.Finding raise {
  @knowledge.Finding(
    severity~,
    rule=problems_rule(rule),
    subject=InBundle(bundle.label(), @okf.BundlePath(path)),
    line?,
    message~,
  )
}

///|
/// A finding of the rule `rule-pack-invalid` for a rule pack.
fn pack_finding(path : String) -> @knowledge.Finding {
  @knowledge.Finding(
    severity=Error,
    rule=@packs.rule_pack_invalid(),
    subject=PackSubject(path),
    message="the rule pack is not valid YAML",
  )
}

///|
/// The bundle `docs` with the documents `docs/index.md` and
/// `docs/guides/flow.md`.
fn docs_bundle() -> @okf.Bundle raise {
  rp_load_bundle("docs", [
    ("docs/index.md", "---\nokf_version: \"0.3\"\n---\n# Docs\n"),
    ("docs/guides/flow.md", "# Flow\n\nThe flow of a change.\n"),
  ])
}

///|
/// The reply for the findings of the bundle `docs` only.
fn docs_reply(
  bundle : @okf.Bundle,
  findings : Array[@knowledge.Finding],
) -> @app.WorkspaceProblems {
  @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(validations=[
      @core.ValidationFindings::of_bundle(
        ReadOnlyArray::from_array(findings),
        bundle~,
        plan=problems_plan(),
        index_file="docs/index.md",
      ),
    ]),
  )
}

///|
/// A dictionary with the Prose Term Audit findings of the running example
/// when `audit` is true.
fn problems_dictionary(
  workspace : @app.WorkspaceId,
  audit~ : Bool = true,
) -> @app.WorkspaceDictionary {
  let findings : Array[@app.WireTermAuditFinding] = if audit {
    [
      {
        id: "audit-1",
        kind: "synonym_normalization",
        term: "workflow state",
        suggested_label: "workflow status",
        suggested_iri: "https://org.example/status",
        document_path: "openspec/changes/add-status/proposal.md",
        excerpt: "workflow state",
      },
    ]
  } else {
    []
  }
  {
    workspace,
    graphs: [],
    concepts: [],
    findings: ReadOnlyArray::from_array(findings),
    ambiguities: [],
    problems: [],
  }
}

///|
/// The proposal of the change `add-status` of the running example.
let status_proposal : String =
  #|# Add status
  #|
  #|## Why
  #|
  #|Show the workflow state.
  #|
  #|## What Changes
  #|
  #|- Status.
  #|

///|
/// The spec delta of the change `add-status` of the running example. The
/// sentence of line 14 is not in EARS form.
let status_spec_delta : String =
  #|# Spec Delta
  #|
  #|## Purpose
  #|
  #|Show the status of a workflow.
  #|
  #|## ADDED Requirements
  #|
  #|### Requirement: Status
  #|WHEN a user opens a change, the server SHALL show the status of its workflow.
  #|
  #|The server SHALL show the status as text.
  #|
  #|Status display SHALL show the value.
  #|
  #|#### Scenario: One
  #|- **WHEN** a user opens the change
  #|- **THEN** the server shows the status
  #|

///|
/// The settings of the `kb` section of a `mission-control.toml` with this
/// text.
fn settings_of_toml(text : String) -> @packs.KbSettings raise {
  guard @core.parse_committed_project_kb_settings([
      ("mission-control.toml", text),
    ])
    is Loaded(settings~, problems~, ..) else {
    fail("the configuration file of the test loads")
  }
  assert_eq(problems.length(), 0)
  settings
}

///|
/// The evaluation of the running example: a requirement that is not in EARS
/// form on line 14, a setting that changes the rule `link-brokn`, and the
/// non-preferred label `workflow state` in the proposal.
fn running_example(
  toml~ : String = "[kb.severity]\nlink-brokn = \"warn\"\n",
) -> @core.WorkspaceScorecards raise {
  let workspace = problems_ws()
  @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace),
    @core.WorkspaceWorkflow::default(),
    settings=settings_of_toml(toml),
    docs=[
      ("openspec/changes/add-status/proposal.md", status_proposal),
      ("openspec/changes/add-status/specs/status/spec.md", status_spec_delta),
    ],
  )
}

///|
let not_ears_problem : String =
  #|{"severity":"Warning","source":{"Rule":{"rule":"openspec-requirement-not-ears"}},"subject":{"Document":{"path":"openspec/changes/add-status/specs/status/spec.md"}},"line":14,"message":"the sentence `Status display SHALL show the value.` of `Status` is not EARS: it has no subject that the dialects know"}

///|
let term_audit_problem : String =
  #|{"severity":"Warning","source":"TermAudit","subject":{"Document":{"path":"openspec/changes/add-status/proposal.md"}},"message":"Use `workflow status` in place of `workflow state`."}

///|
let unknown_rule_problem : String =
  #|{"severity":"Error","source":"RulePlan","subject":{"Configuration":{"path":"mission-control.toml"}},"message":"No layer defines the rule `link-brokn`. The setting `kb.severity` names it."}

///|
test "Workspace problem list: three kinds of problem in one reply" {
  let result = running_example()
  // The plan of the bundle has the problem of the policy root again. The list
  // has it one time.
  assert_eq(problem_lines(result.problems), [
    unknown_rule_problem, term_audit_problem, not_ears_problem,
  ])
  assert_eq(problem_numbers(result.problems), (1, 2, 0, 0))
  assert_eq(result.problems.workspace, problems_ws())
}

///|
test "Workspace problem list: a workspace with no problem" {
  let workspace = problems_ws()
  let result = @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace, audit=false),
    @core.WorkspaceWorkflow::default(),
    docs=[
      (
        "openspec/changes/add-status/proposal.md", "# Add status\n\n## Why\n\nShow the status.\n",
      ),
    ],
  )
  assert_eq(problem_lines(result.problems), [])
  assert_eq(problem_numbers(result.problems), (0, 0, 0, 0))
}

///|
test "Workspace problem list: a Prose Term Audit finding is one problem, and not also a problem of a rule" {
  let result = running_example()
  let audit = result.problems.problems
    .iter()
    .filter(problem => {
      problem.subject ==
      Document(path="openspec/changes/add-status/proposal.md")
    })
    .collect()
  assert_eq(audit.length(), 1)
  assert_eq(audit[0].source, TermAudit)
  for problem in result.problems.problems {
    if problem.source is Rule(rule~) {
      assert_false(rule.has_prefix("dictionary-"))
    }
  }
}

///|
test "Equal reports that are about no document: a rule pack that two bundles use gives one problem" {
  let plan = problems_plan()
  let openspec = rp_load_bundle("openspec", [
    ("openspec/index.md", "---\nokf_version: \"0.3\"\n---\n# OpenSpec\n"),
  ])
  let design = rp_load_bundle("design", [
    ("design/index.md", "---\nokf_version: \"0.3\"\n---\n# Design\n"),
  ])
  let finding = pack_finding("rules/bad.yaml")
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(validations=[
      @core.ValidationFindings::of_bundle(
        [finding],
        bundle=openspec,
        plan~,
        index_file="openspec/index.md",
      ),
      @core.ValidationFindings::of_bundle(
        [finding],
        bundle=design,
        plan~,
        index_file="design/index.md",
      ),
      @core.ValidationFindings::of_policy_root(
        [finding],
        plan~,
        config_file="mission-control.toml",
      ),
    ]),
  )
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Error","source":{"Rule":{"rule":"rule-pack-invalid"}},"subject":{"PolicyFile":{"path":"rules/bad.yaml"}},"message":"the rule pack is not valid YAML"}
    ),
  ])
  assert_eq(problem_numbers(reply), (1, 0, 0, 0))
}

///|
test "Equal reports that are about no document: two equal findings in one document give two problems" {
  let docs = docs_bundle()
  let finding = document_finding(
    docs,
    "guides/flow.md",
    rule="link-broken",
    message="the link `missing.md` has no target",
  )
  let reply = docs_reply(docs, [finding, finding])
  let line =
    #|{"severity":"Error","source":{"Rule":{"rule":"link-broken"}},"subject":{"Document":{"path":"docs/guides/flow.md"}},"message":"the link `missing.md` has no target"}
  assert_eq(problem_lines(reply), [line, line])
  assert_eq(problem_numbers(reply), (2, 0, 0, 0))
}

///|
test "Rule findings of each document: a document outside the live changes" {
  let workspace = problems_ws()
  let result = @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace, audit=false),
    @core.WorkspaceWorkflow::default(),
    docs=[
      (
        "openspec/specs/status/spec.md", "# Status\n\n## Purpose\n\nShow the status.\n\n## Requirements\n\n### Requirement: Old\nThe server SHALL show the status.\n",
      ),
    ],
  )
  assert_eq(problem_lines(result.problems), [
    (
      #|{"severity":"Error","source":{"Rule":{"rule":"openspec-requirement-no-scenario"}},"subject":{"Document":{"path":"openspec/specs/status/spec.md"}},"line":9,"message":"the requirement `Old` has no scenario"}
    ),
  ])
}

///|
test "Rule findings of each document: a Markdown file outside the bundles" {
  // The validation of the policy root has the paths of the files outside the
  // bundles. The rule `stray-markdown` reports each of them.
  let plan = problems_plan()
  let root = plan.validate_with_selections(
    @okf.Knowledge([], strays=[@okf.StorePath("README.md")]),
    @okf.FixedClock::at("2026-01-01T00:00:00Z"),
  )
  let docs = docs_bundle()
  // The validation of a bundle reports the same file again. The list takes
  // the finding of the policy root only.
  let of_bundle = plan.validate_with_selections(
    @okf.Knowledge([docs], strays=[@okf.StorePath("README.md")]),
    @okf.FixedClock::at("2026-01-01T00:00:00Z"),
  )
  assert_true(
    of_bundle
    .report()
    .findings()
    .iter()
    .any(finding => finding.subject is Stray(_)),
  )
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(validations=[
      @core.ValidationFindings::of_bundle(
        of_bundle.report().findings(),
        bundle=docs,
        plan~,
        index_file="docs/index.md",
      ),
      @core.ValidationFindings::of_policy_root(
        root.report().findings(),
        plan~,
        config_file="mission-control.toml",
      ),
    ]),
  )
  let of_readme = problem_lines(reply).filter(line => line.contains("README.md"))
  assert_eq(of_readme, [
    (
      #|{"severity":"Warning","source":{"Rule":{"rule":"stray-markdown"}},"subject":{"Document":{"path":"README.md"}},"message":"the Markdown file belongs to no bundle"}
    ),
  ])
}

///|
test "Rule findings of each document: a workspace with no document" {
  let workspace = problems_ws()
  let loaded : Map[String, @packs.RuleSource] = Map([
    (
      "./rules/bad.yaml",
      PackSource(
        @packs.PackLoad::read(rp_origin("./rules/bad.yaml"), "pack: [bad"),
      ),
    ),
  ])
  let result = @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace, audit=false),
    @core.WorkspaceWorkflow::default(),
    settings=settings_of_toml("[kb]\nuse = [\"./rules/bad.yaml\"]\n"),
    loaded_root_sources=loaded,
  )
  assert_eq(result.problems.problems.length(), 1)
  let problem = result.problems.problems[0]
  assert_eq(problem.severity, Error)
  assert_eq(problem.source, Rule(rule="rule-pack-invalid"))
  assert_eq(problem.subject, PolicyFile(path="./rules/bad.yaml"))
}

///|
test "Rule findings of each document: a rule with more than 50 findings" {
  let docs = docs_bundle()
  let findings : Array[@knowledge.Finding] = []
  for line in 1..<=120 {
    findings.push(
      document_finding(
        docs,
        "guides/flow.md",
        rule="openspec-requirement-not-ears",
        severity=Warning,
        line~,
        message="the sentence is not EARS",
      ),
    )
  }
  let reply = docs_reply(docs, findings)
  assert_eq(reply.problems.length(), 120)
  assert_eq(problem_numbers(reply), (0, 120, 0, 0))
}

///|
test "Rule findings of each document: a severity that a layer changed" {
  let result = running_example(
    toml="[kb.severity]\nopenspec-requirement-not-ears = \"error\"\n",
  )
  let of_rule = result.problems.problems
    .iter()
    .filter(problem => {
      problem.source == Rule(rule="openspec-requirement-not-ears")
    })
    .collect()
  assert_eq(of_rule.length(), 1)
  assert_eq(of_rule[0].severity, Error)
  assert_eq(of_rule[0].line, Some(14))
}

///|
test "Rule findings of each document: a line that is less than 1 gives a problem without a line" {
  let docs = docs_bundle()
  let reply = docs_reply(docs, [
    document_finding(
      docs,
      "guides/flow.md",
      rule="link-broken",
      line=0,
      message="the link has no target",
    ),
  ])
  assert_eq(reply.problems.length(), 1)
  assert_eq(reply.problems[0].line, None)
}

///|
test "Length of a problem message: a long message of a rule" {
  let docs = docs_bundle()
  let reply = docs_reply(docs, [
    document_finding(
      docs,
      "guides/flow.md",
      rule="link-broken",
      message="é".repeat(10000),
    ),
  ])
  let message = reply.problems[0].message
  assert_true(message.utf8_bytes() <= @app.max_problem_message_bytes)
  assert_true(message.as_str().has_suffix(@app.problem_message_cut_mark))
  // The cut is between two characters: each character before the mark is `é`.
  let start = message
    .as_str()
    .strip_suffix(@app.problem_message_cut_mark)
    .unwrap()
    .to_owned()
  assert_eq(start, "é".repeat(start.length()))
}

///|
test "Length of a problem message: a control character becomes a space" {
  let docs = docs_bundle()
  let reply = docs_reply(docs, [
    document_finding(
      docs,
      "guides/flow.md",
      rule="link-broken",
      message="first line\nsecond\tline\u{01}end\u{7f}",
    ),
  ])
  assert_eq(reply.problems[0].message.as_str(), "first line second line end ")
}

///|
test "Length of a problem message: a reply with 1,000 long messages is smaller than the frame limit" {
  let docs = docs_bundle()
  // Each of these characters has the longest JSON form of its kind: a control
  // character has six bytes, and a quotation mark has two.
  for unit in ["x", "\u{01}", "\"", "\\"] {
    let findings : Array[@knowledge.Finding] = []
    for line in 1..<=1000 {
      findings.push(
        document_finding(
          docs,
          "guides/flow.md",
          rule="link-broken",
          line~,
          message=unit.repeat(20000),
        ),
      )
    }
    let reply = docs_reply(docs, findings)
    assert_eq(reply.problems.length(), 1000)
    for problem in reply.problems {
      assert_true(
        problem.message.utf8_bytes() <= @app.max_problem_message_bytes,
      )
      assert_true(
        problem.message.as_str().has_suffix(@app.problem_message_cut_mark),
      )
    }
    let bytes = @utf8.encode(reply.to_json().stringify()).length()
    assert_true(bytes < @core.FrameByteLimit::default().to_int())
  }
}

///|
test "Order of problems in the reply: two findings in one document" {
  let docs = docs_bundle()
  let reply = docs_reply(docs, [
    document_finding(
      docs,
      "guides/flow.md",
      rule="link-broken",
      line=20,
      message="the link has no target",
    ),
    document_finding(
      docs,
      "guides/flow.md",
      rule="concept-missing-title",
      severity=Warning,
      line=3,
      message="the concept has no title",
    ),
  ])
  assert_eq(reply.problems.iter().map(problem => problem.line).collect(), [
    Some(3),
    Some(20),
  ])
}

///|
test "Order of problems in the reply: same files, same reply" {
  let first = running_example()
  let second = running_example()
  assert_eq(first.problems, second.problems)
  // The order of the inputs does not change the reply.
  let docs = docs_bundle()
  let findings = [
    document_finding(docs, "index.md", rule="b-rule", line=2, message="b"),
    document_finding(docs, "guides/flow.md", rule="a-rule", message="a"),
    document_finding(
      docs,
      "guides/flow.md",
      rule="a-rule",
      severity=Info,
      line=7,
      message="c",
    ),
  ]
  let reversed = findings.rev()
  assert_eq(docs_reply(docs, findings), docs_reply(docs, reversed))
}

///|
test "Limit and counts of the problem list: more problems than the limit" {
  let docs = docs_bundle()
  let findings : Array[@knowledge.Finding] = []
  let add = (count : Int32, severity : @knowledge.Severity) => {
    for _ in 0..<count {
      findings.push(
        document_finding(
          docs,
          "guides/flow.md",
          rule="link-broken",
          severity~,
          line=findings.length() + 1,
          message="the link has no target",
        ),
      )
    }
  }
  // The infos come first in the input, and the list keeps the errors and the
  // warnings.
  add(300, Info)
  add(900, Warning)
  add(40, Error)
  let reply = docs_reply(docs, findings)
  assert_eq(reply.problems.length(), 1000)
  assert_eq(problem_numbers(reply), (40, 900, 300, 240))
  assert_eq(problem_numbers_of_kept(reply), (40, 900, 60))
}

///|
/// The numbers of errors, warnings and infos among the problems that the reply
/// has.
fn problem_numbers_of_kept(
  reply : @app.WorkspaceProblems,
) -> (Int32, Int32, Int32) {
  let kept = @app.WireProblemCounts::of_problems(reply.problems)
  (kept.errors, kept.warnings, kept.infos)
}

///|
test "Limit and counts of the problem list: fewer problems than the limit" {
  let docs = docs_bundle()
  let findings : Array[@knowledge.Finding] = []
  for line in 1..<=12 {
    findings.push(
      document_finding(
        docs,
        "guides/flow.md",
        rule="link-broken",
        line~,
        message="the link has no target",
      ),
    )
  }
  let reply = docs_reply(docs, findings)
  assert_eq(reply.problems.length(), 12)
  assert_eq(problem_numbers(reply), (12, 0, 0, 0))
}

///|
fn linux_root() -> @core.FolderPath {
  @core.FolderPath::FolderPath("/code/payments", Linux) catch {
    _ => abort("the root of the tests is valid")
  }
}

///|
fn windows_root() -> @core.FolderPath {
  @core.FolderPath::FolderPath("C:\\code\\payments", Windows) catch {
    _ => abort("the root of the tests is valid")
  }
}

///|
fn config_origin(path : String) -> @app.ConfigOrigin {
  @app.ConfigOrigin::ConfigOrigin(path) catch {
    _ => abort("the origin of the tests is valid")
  }
}

///|
/// The result of the loader of the mount configuration for these files on
/// Linux, with the workspace root `/code/payments` and the home folder
/// `/home/ada`.
fn linux_mounts(files : Map[String, @core.FileText]) -> @core.MountConfigResult {
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada"), ("XDG_CONFIG_HOME", "/home/ada/.config")],
  }
  run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(linux_root()), env),
    files,
  )
}

///|
/// Runs the loader of the mount configuration with files of a Windows host.
/// The keys of `files` are paths with `\\`.
fn run_windows_mount_inquiry(
  inquiry : @core.Inquiry[@core.MountConfigResult],
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult {
  let mut step = inquiry
  for _ in 0..<2048 {
    match step {
      Done(value) => return value
      ReadFile(path, next) | ReadFileUpTo(path, _, next) =>
        step = next(files.get(path.to_string()).unwrap_or(Missing))
      Names(dir, next) => {
        let folder = dir.to_string()
        let prefix = if folder.has_suffix("\\") {
          folder
        } else {
          folder + "\\"
        }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("\\") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        step = next(
          if entries.is_empty() {
            Missing
          } else {
            Entries(ReadOnlyArray::from_array(entries))
          },
        )
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  abort("the inquiry of the test did not finish")
}

///|
/// The result of the loader for these files on Windows, with the workspace
/// root `C:\\code\\payments` and the user `ada`.
fn windows_mounts(
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult {
  let env : @core.HostEnv = {
    platform: Windows,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [
      ("USERPROFILE", "C:\\Users\\ada"),
      ("APPDATA", "C:\\Users\\ada\\AppData\\Roaming"),
      ("PROGRAMDATA", "C:\\ProgramData"),
    ],
  }
  run_windows_mount_inquiry(
    @core.load_workspace_mounts(None, Some(windows_root()), env),
    files,
  )
}

///|
let bad_mount_toml : String =
  #|[workspace.mounts."Bad Name"]
  #|path = "/org/kb"
  #|

///|
/// The reply for the configuration problems of a loader result only.
fn configuration_reply(
  mount : @core.MountConfigResult,
  root : @core.FolderPath,
  composed~ : ReadOnlyArray[@app.SourceProblem] = mount.source_problems(),
) -> @app.WorkspaceProblems {
  @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(
      configuration=@core.configuration_problems_of(mount, composed, root),
    ),
  )
}

///|
test "Subject of a configuration problem: a workspace on Linux" {
  let mount = linux_mounts({
    "/code/payments/mission-control.toml": Found(bad_mount_toml),
  })
  let reply = configuration_reply(mount, linux_root())
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Error","source":"Configuration","subject":{"Configuration":{"path":"mission-control.toml"}},"message":"The mount name `Bad Name` is not valid: its first character is not a lower-case letter or a digit."}
    ),
  ])
}

///|
test "Subject of a configuration problem: a workspace on Windows" {
  let root = windows_root()
  assert_eq(
    @core.configuration_subject(
      Workspace,
      config_origin(
        "C:\\code\\payments\\.mission-control\\mission-control.toml",
      ),
      root,
    ),
    Configuration(path=".mission-control/mission-control.toml"),
  )
  // The case of a letter and the kind of a separator make no difference on
  // Windows.
  assert_eq(
    @core.configuration_subject(
      Workspace,
      config_origin("c:/Code/payments/mission-control.toml"),
      root,
    ),
    Configuration(path="mission-control.toml"),
  )
  // The loader on Windows gives the same subject, and the list has no path of
  // the host: the library writes the path of the file with `/` in its reason.
  let mount = windows_mounts({
    "C:\\code\\payments\\.mission-control\\mission-control.toml": Found(
      bad_mount_toml,
    ),
    "C:\\Users\\ada\\AppData\\Roaming\\mission-control\\mission-control.toml": Found(
      "not = [valid toml",
    ),
  })
  let reply = configuration_reply(mount, root)
  assert_eq(reply.problems.iter().map(problem => problem.subject).collect(), [
    Configuration(path=".mission-control/mission-control.toml"),
    Other(label="User configuration"),
  ])
  let text = reply.to_json().stringify()
  assert_false(text.contains("C:"))
  assert_false(text.contains("ada"))
  assert_true(
    reply.problems[1].message
    .as_str()
    .has_prefix(
      "The server cannot parse the configuration file: Failed to parse TOML configuration mission-control.toml:",
    ),
  )
}

///|
test "Subject of a configuration problem: a configuration file of the user" {
  let mount = linux_mounts({
    "/home/ada/.config/mission-control/mission-control.toml": Found(
      "not = [valid toml",
    ),
  })
  let reply = configuration_reply(mount, linux_root())
  assert_eq(reply.problems.length(), 1)
  assert_eq(reply.problems[0].subject, Other(label="User configuration"))
  assert_eq(reply.problems[0].source, Configuration)
  assert_eq(reply.problems[0].severity, Error)
  assert_false(reply.to_json().stringify().contains("/home/ada"))
}

///|
test "Subject of a configuration problem: a configuration file of the system" {
  let env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: Some(
      @core.FolderPath::FolderPath("/etc/mission-control", Linux),
    ),
    user_config_dir: None,
    env_vars: [("HOME", "/home/ada"), ("XDG_CONFIG_HOME", "/home/ada/.config")],
  }
  let mount = run_mount_inquiry(
    @core.load_workspace_mounts(None, Some(linux_root()), env),
    {
      "/etc/mission-control/mission-control.toml": Found(bad_mount_toml),
      "/home/ada/.config/mission-control/mission-control.toml": Found(
        bad_mount_toml,
      ),
      "/code/payments/mission-control.toml": Found(bad_mount_toml),
    },
  )
  // The loader pairs each problem with its layer, in the order of its passes.
  assert_eq(mount.problems.length(), 3)
  assert_eq(mount.problems.iter().map(entry => entry.layer).collect(), [
    System,
    User,
    Workspace,
  ])
  let reply = configuration_reply(mount, linux_root())
  assert_eq(reply.problems.iter().map(problem => problem.subject).collect(), [
    Configuration(path="mission-control.toml"),
    Other(label="System configuration"),
    Other(label="User configuration"),
  ])
  let text = reply.to_json().stringify()
  assert_false(text.contains("/etc/"))
  assert_false(text.contains("/home/ada"))
  assert_false(text.contains("/code/payments"))
}

///|
test "Subject of a configuration problem: a workspace file outside the root has a label" {
  assert_eq(
    @core.configuration_subject(
      Workspace,
      config_origin("/code/other/mission-control.toml"),
      linux_root(),
    ),
    Other(label="Workspace configuration"),
  )
  // A folder whose name starts with the name of the root is not in the root.
  assert_eq(
    @core.workspace_relative_path(
      "/code/payments-old/mission-control.toml",
      linux_root(),
    ),
    None,
  )
  assert_eq(@core.workspace_relative_path("/code/payments", linux_root()), None)
}

///|
test "One problem for a configuration file that does not load: a file that does not parse" {
  let mount = linux_mounts({
    "/code/payments/mission-control.toml": Found("not = [valid toml"),
  })
  // The loader reports the file more than one time, and the rule plan
  // reports the same file as a file that did not load.
  assert_true(mount.problems.length() > 1)
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(
      configuration=@core.configuration_problems_of(
        mount,
        mount.source_problems(),
        linux_root(),
      ),
      plan_problems=[
        NotLoaded(
          file=ConfigurationFile("mission-control.toml"),
          reason="The server cannot parse the file.",
        ),
      ],
    ),
  )
  assert_eq(reply.problems.length(), 1)
  assert_eq(reply.problems[0].severity, Error)
  assert_eq(reply.problems[0].source, Configuration)
  assert_eq(
    reply.problems[0].subject,
    Configuration(path="mission-control.toml"),
  )
  assert_false(reply.to_json().stringify().contains("/code/payments"))
}

///|
test "Subject of a configuration problem: a reason has no path of the host" {
  let origin = config_origin(
    "/home/ada/.config/mission-control/mission-control.toml",
  )
  let mount : @core.MountConfigResult = {
    ..linux_mounts({}),
    problems: [
      {
        layer: User,
        problem: ConfigReadFailed(
          origin~,
          reason="cannot open /home/ada/.config/mission-control/mission-control.toml: permission denied",
        ),
      },
    ],
  }
  let composed : ReadOnlyArray[@app.SourceProblem] = [
    DiscoveryScopeUnreadable(
      container=Workspace,
      strategy=@app.StrategyId::okf_scan(),
      reason="cannot list /code/payments/docs/private: permission denied",
    ),
    DiscoveryScopeUnreadable(
      container=Workspace,
      strategy=@app.StrategyId::okf_scan(),
      reason="cannot list /code/payments: permission denied",
    ),
  ]
  let reply = configuration_reply(mount, linux_root(), composed~)
  assert_eq(
    reply.problems.iter().map(problem => problem.message.as_str()).collect(),
    [
      "The server cannot read the configuration file: cannot open mission-control.toml: permission denied",
      "The discovery strategy `okf-scan` cannot read this container: cannot list .: permission denied",
      "The discovery strategy `okf-scan` cannot read this container: cannot list docs/private: permission denied",
    ],
  )
}

///|
test "One problem for a configuration file that does not load: a different file keeps its rule plan problem" {
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(plan_problems=[
      NotLoaded(
        file=ConfigurationFile("mission-control.yaml"),
        reason="The server cannot parse the file.",
      ),
      NotLoaded(
        file=BundleIndex("docs/index.md"),
        reason="The server cannot read the index file.",
      ),
      Setting(
        file=ConfigurationFile("mission-control.toml"),
        key="kb.severity.link-broken",
        message="`kb.severity.link-broken` must be error, warn or info",
      ),
    ]),
  )
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Error","source":"RulePlan","subject":{"Configuration":{"path":"mission-control.toml"}},"message":"The setting `kb.severity.link-broken` is not valid: `kb.severity.link-broken` must be error, warn or info"}
    ),
    (
      #|{"severity":"Error","source":"RulePlan","subject":{"Configuration":{"path":"mission-control.yaml"}},"message":"The server cannot parse the file."}
    ),
    (
      #|{"severity":"Error","source":"RulePlan","subject":{"Document":{"path":"docs/index.md"}},"message":"The server cannot read the index file."}
    ),
  ])
}

///|
test "Severity of problems that are not rule findings: a discovery limit" {
  let mount = linux_mounts({})
  assert_eq(mount.problems.length(), 0)
  let composed : ReadOnlyArray[@app.SourceProblem] = [
    DiscoveryLimitReached(
      container=Workspace,
      strategy=@app.StrategyId::okf_scan(),
      limit=Folders(2000),
    ),
    DiscoveryScopeUnreadable(
      container=Workspace,
      strategy=@app.StrategyId::okf_scan(),
      reason="permission denied",
    ),
  ]
  let reply = configuration_reply(mount, linux_root(), composed~)
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Warning","source":"Configuration","subject":{"Other":{"label":"Workspace"}},"message":"The discovery strategy `okf-scan` cannot read this container: permission denied"}
    ),
    (
      #|{"severity":"Warning","source":"Configuration","subject":{"Other":{"label":"Workspace"}},"message":"The discovery strategy `okf-scan` stopped at its limit of 2000 folders. It did not read the other folders."}
    ),
  ])
  assert_eq(problem_numbers(reply), (0, 2, 0, 0))
}

///|
test "Severity of problems that are not rule findings: the source composition repeats the problems of the loader" {
  let mount = linux_mounts({
    "/code/payments/mission-control.toml": Found(bad_mount_toml),
  })
  // The composition has the problem of the loader again. The list has it one
  // time.
  let reply = configuration_reply(
    mount,
    linux_root(),
    composed=mount.source_problems(),
  )
  assert_eq(reply.problems.length(), 1)
}

///|
test "Scan limit of a folder: a bundle with more files than the limit" {
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(scan_limits=[
      @core.ScanLimit::bundle(root="docs", limit=1024),
      @core.ScanLimit::bundle(root="", limit=1024),
      @core.ScanLimit::outside_bundles(limit=1024),
    ]),
  )
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Warning","source":"Configuration","subject":{"Other":{"label":"Workspace root"}},"message":"The scan of the Markdown files of this bundle stopped at its limit of 1024 files. The checks did not read the other files."}
    ),
    (
      #|{"severity":"Warning","source":"Configuration","subject":{"Other":{"label":"Workspace root"}},"message":"The scan of the Markdown files outside the bundles stopped at its limit of 1024 files. The list has no problem for the other files."}
    ),
    (
      #|{"severity":"Warning","source":"Configuration","subject":{"Other":{"label":"docs"}},"message":"The scan of the Markdown files of this bundle stopped at its limit of 1024 files. The checks did not read the other files."}
    ),
  ])
  // Non-positive limits are refused by ScanFileLimit / ScanLimit constructors.
  for bad in [0, -1, -100] {
    let refused = try @core.ScanFileLimit::ScanFileLimit(bad) catch {
      NonPositiveLimit(n) => Some(n)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(bad))
  }
}

///|
test "Rule plan problems: a rule with two definitions, and a rule that a bundle names" {
  let design = @okf.BundleLabel("design")
  let reply = @core.problems_of(
    workspace=problems_ws(),
    inputs=@core.ProblemInputs(plan_problems=[
      Merge(
        DuplicateDefinition(
          rule=problems_rule("decision-needs-owner"),
          source="rules/team.yaml",
          layer=PolicyRoot,
        ),
      ),
      Merge(
        UnknownRule(
          rule=problems_rule("link-brokn"),
          source=Setting(file="design/index.md", key="severity"),
          layer=BundleLayer(design),
        ),
      ),
    ]),
  )
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Error","source":"RulePlan","subject":{"PolicyFile":{"path":"rules/team.yaml"}},"message":"The rule `decision-needs-owner` has more than one definition in the policy root."}
    ),
    (
      #|{"severity":"Error","source":"RulePlan","subject":{"Document":{"path":"design/index.md"}},"message":"No layer defines the rule `link-brokn`. The setting `severity` names it."}
    ),
  ])
}

///|
test "The text of the problems of a scorecard reply does not change" {
  // The scorecard replies keep their own text for the problems of the plan.
  // The list of problems is a different projection of the same facts.
  let result = running_example()
  let workspace = problems_ws()
  let without = @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace),
    @core.WorkspaceWorkflow::default(),
    settings=settings_of_toml("[kb.severity]\nlink-brokn = \"warn\"\n"),
    docs=[
      ("openspec/changes/add-status/proposal.md", status_proposal),
      ("openspec/changes/add-status/specs/status/spec.md", status_spec_delta),
    ],
    problem_sources=@core.ProblemSources(scan_limits=[
      @core.ScanLimit::outside_bundles(limit=1024),
    ]),
  )
  assert_eq(result.workspace_reply, without.workspace_reply)
  assert_eq(result.doc_replies, without.doc_replies)
  assert_eq(result.sdlc, without.sdlc)
  // The sources of the shell are in the list only.
  assert_eq(
    without.problems.problems.length(),
    result.problems.problems.length() + 1,
  )
}

///|
test "Severity of problems that are not rule findings: workflow that the server does not use" {
  // Cycle in workspace workflow pack chain (NotUsable -> Error) plus a setting
  // override refused by the policy root (OverrideRefused -> Warning).
  let workspace = problems_ws()
  let cycle_a =
    #|workflow: cycle-a
    #|extends: cycle-b
    #|title: Cycle A
    #|
  let cycle_b =
    #|workflow: cycle-b
    #|extends: cycle-a
    #|title: Cycle B
    #|
  let files : @core.WorkflowFiles = {
    settings_text: Some("preset = \"cycle-a\"\nmin_scorecard = 50\n"),
    policy: @core.CommittedWorkflowPolicy::none(),
    policy_packs: [],
    workspace_packs: [
      PackText(path=".mission-control/workflows/cycle-a.yaml", text=cycle_a),
      PackText(path=".mission-control/workflows/cycle-b.yaml", text=cycle_b),
    ],
    folder_file_count: None,
  }
  let wf = @core.WorkspaceWorkflow::of_files(files)
  // Also verify via problems_of directly with NotUsable + OverrideRefused.
  let result = @core.evaluate_sdlc_pure(
    workspace,
    empty_intent(workspace),
    problems_dictionary(workspace, audit=false),
    wf,
  )
  assert_true(
    result.problems.problems
    .iter()
    .any(p => {
      p.severity == Error &&
      p.source == Workflow(code=NotUsable) &&
      p.line == None
    }),
  )
  // Scenario `Workflow that the server does not use`: NotUsable is Error and
  // OverrideRefused is Warning.
  let default_wf = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1")
  let direct = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(workflow_name=Some(default_wf), workflow_problems=[
      {
        code: NotUsable,
        message: "the workflow chain has a cycle",
        source: Some(PackFile(".mission-control/workflows/cycle-a.yaml")),
      },
      {
        code: OverrideRefused,
        message: "the workspace cannot lower the score floor",
        source: Some(
          Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
        ),
      },
    ]),
  )
  assert_eq(problem_numbers(direct), (1, 1, 0, 0))
  assert_eq(problem_lines(direct), [
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"OverrideRefused"}},"subject":{"Configuration":{"path":".mission-control/workflow.toml"}},"message":"the workspace cannot lower the score floor"}
    ),
    (
      #|{"severity":"Error","source":{"Workflow":{"code":"NotUsable"}},"subject":{"PolicyFile":{"path":".mission-control/workflows/cycle-a.yaml"}},"message":"the workflow chain has a cycle"}
    ),
  ])
}

///|
test "Workflow problems: each WireWorkflowSource case, no source, and each code severity" {
  let workspace = problems_ws()
  let built_in = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1")
  let regulated = @app.WireWorkflowName::WireWorkflowName("regulated-bpmn-v1")
  let reply = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(workflow_name=Some(regulated), workflow_problems=[
      {
        code: PackInvalid,
        message: "pack syntax error\non line 2\t!",
        source: Some(PackFile(".mission-control/workflows/team.yaml")),
      },
      {
        code: OverrideRefused,
        message: "override refused",
        source: Some(
          Setting(file=".mission-control/workflow.toml", key="min_scorecard"),
        ),
      },
      {
        code: ChangeRefused,
        message: "cannot turn off initial stage",
        source: Some(BuiltIn(built_in)),
      },
      {
        code: NotUsable,
        message: "workflow policy cannot be read",
        source: None,
      },
      {
        code: ChangeNotApplied,
        message: "stage not found",
        source: Some(PackFile(".mission-control/workflows/extra.yaml")),
      },
      {
        code: NameConflict,
        message: "duplicate workflow name",
        source: Some(PackFile(".mission-control/workflows/dup.yaml")),
      },
      {
        code: PolicyNotApplied,
        message: "policy pack does not apply",
        source: Some(PackFile("policies/org.yaml")),
      },
    ]),
  )
  // PackInvalid + NotUsable = 2 errors; the other 5 codes = 5 warnings.
  assert_eq(problem_numbers(reply), (2, 5, 0, 0))
  assert_eq(problem_lines(reply), [
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"OverrideRefused"}},"subject":{"Configuration":{"path":".mission-control/workflow.toml"}},"message":"override refused"}
    ),
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"NameConflict"}},"subject":{"PolicyFile":{"path":".mission-control/workflows/dup.yaml"}},"message":"duplicate workflow name"}
    ),
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"ChangeNotApplied"}},"subject":{"PolicyFile":{"path":".mission-control/workflows/extra.yaml"}},"message":"stage not found"}
    ),
    (
      #|{"severity":"Error","source":{"Workflow":{"code":"PackInvalid"}},"subject":{"PolicyFile":{"path":".mission-control/workflows/team.yaml"}},"message":"pack syntax error on line 2 !"}
    ),
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"PolicyNotApplied"}},"subject":{"PolicyFile":{"path":"policies/org.yaml"}},"message":"policy pack does not apply"}
    ),
    (
      #|{"severity":"Warning","source":{"Workflow":{"code":"ChangeRefused"}},"subject":{"Other":{"label":"openspec-sdlc-v1"}},"message":"cannot turn off initial stage"}
    ),
    (
      #|{"severity":"Error","source":{"Workflow":{"code":"NotUsable"}},"subject":{"Other":{"label":"regulated-bpmn-v1"}},"message":"workflow policy cannot be read"}
    ),
  ])
  // Missing workflow name falls back to `Workflow` for a problem with no source.
  let fallback = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(workflow_name=None, workflow_problems=[
      { code: NotUsable, message: "cannot use workflow", source: None, },
    ]),
  )
  assert_eq(problem_lines(fallback), [
    (
      #|{"severity":"Error","source":{"Workflow":{"code":"NotUsable"}},"subject":{"Other":{"label":"Workflow"}},"message":"cannot use workflow"}
    ),
  ])
}

///|
test "Workflow problems: unloaded configuration file suppresses duplicate PackInvalid on that file" {
  let workspace = problems_ws()
  let origin = @app.ConfigOrigin::ConfigOrigin("/code/mission-control.toml")
  let wf_name = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1")
  let reply = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(
      configuration=[
        {
          subject: Configuration(path="mission-control.toml"),
          problem: ConfigParseFailed(origin~, reason="syntax error"),
        },
      ],
      workflow_name=Some(wf_name),
      unloaded_workflow_file=Some("mission-control.toml"),
      workflow_problems=[
        {
          code: PackInvalid,
          message: "cannot read committed configuration `mission-control.toml`",
          source: Some(Setting(file="mission-control.toml", key="workflow")),
        },
        {
          code: NotUsable,
          message: "the workflow policy of the policy root cannot be read; the merge uses `openspec-sdlc-v1`",
          source: None,
        },
      ],
    ),
  )
  // `mission-control.toml` has only the `Configuration` problem; the fallback
  // `NotUsable` on `openspec-sdlc-v1` stays so the user knows the workflow
  // fell back to the default.
  assert_eq(problem_numbers(reply), (2, 0, 0, 0))
  assert_eq(
    reply.problems
    .iter()
    .filter(p => p.subject == Configuration(path="mission-control.toml"))
    .count(),
    1,
  )
  assert_true(
    reply.problems
    .iter()
    .any(p => {
      p.source == Workflow(code=NotUsable) &&
      p.subject == Other(label="openspec-sdlc-v1")
    }),
  )
}

///|
test "ADV-3: Workflow PackInvalid deduplicates against RulePlan NotLoaded and preserves post-parse schema errors" {
  let workspace = problems_ws()
  let wf_name = @app.WireWorkflowName::WireWorkflowName("openspec-sdlc-v1")
  // 1. Committed file failed in RulePlan NotLoaded AND workflow LoadFailed
  //    (with no mount Configuration problem): deduplicate to one RulePlan error.
  let plan_only = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(
      plan_problems=[
        NotLoaded(
          file=ConfigurationFile("mission-control.yaml"),
          reason="cannot parse YAML",
        ),
      ],
      workflow_name=Some(wf_name),
      unloaded_workflow_file=Some("mission-control.yaml"),
      workflow_problems=[
        {
          code: PackInvalid,
          message: "cannot read `mission-control.yaml`",
          source: Some(Setting(file="mission-control.yaml", key="workflow")),
        },
      ],
    ),
  )
  assert_eq(plan_only.problems.length(), 1)
  assert_eq(plan_only.problems[0].source, RulePlan)
  assert_eq(
    plan_only.problems[0].subject,
    Configuration(path="mission-control.yaml"),
  )

  // 2. Valid TOML between 1-2 MiB: mount loader emits ConfigTooLarge, while
  //    workflow reader parsed it and hit a post-parse schema error (`workflow = 123`,
  //    so `unloaded_workflow_file` is `None`). Both problems MUST stay.
  let origin = @app.ConfigOrigin::ConfigOrigin(
    "/code/payments/mission-control.toml",
  )
  let schema_error = @core.problems_of(
    workspace~,
    inputs=@core.ProblemInputs(
      configuration=[
        {
          subject: Configuration(path="mission-control.toml"),
          problem: ConfigTooLarge(origin~),
        },
      ],
      workflow_name=Some(wf_name),
      unloaded_workflow_file=None,
      workflow_problems=[
        {
          code: PackInvalid,
          message: "the key `workflow` of `mission-control.toml` must be a section",
          source: Some(Setting(file="mission-control.toml", key="workflow")),
        },
      ],
    ),
  )
  assert_eq(schema_error.problems.length(), 2)
  assert_true(
    schema_error.problems
    .iter()
    .any(p => {
      p.source == Configuration &&
      p.subject == Configuration(path="mission-control.toml")
    }),
  )
  assert_true(
    schema_error.problems
    .iter()
    .any(p => {
      p.source == Workflow(code=PackInvalid) &&
      p.subject == Configuration(path="mission-control.toml")
    }),
  )
}

///|
test "ADV-2 & CR-4: ambiguous User/System config redaction, Windows case matching, and sibling-prefix guard" {
  // 1. Ambiguous .yaml + .yml in User config on Linux: no /home/ada or .config leak.
  let linux_ambiguous = linux_mounts({
    "/home/ada/.config/mission-control/mission-control.yaml": Found("a: 1\n"),
    "/home/ada/.config/mission-control/mission-control.yml": Found("a: 2\n"),
  })
  let linux_reply = configuration_reply(linux_ambiguous, linux_root())
  assert_true(linux_reply.problems.length() >= 1)
  let linux_json = linux_reply.to_json().stringify()
  assert_false(linux_json.contains("/home/ada"), msg=linux_json)
  assert_false(linux_json.contains(".config"), msg=linux_json)
  assert_true(linux_json.contains("mission-control.yaml"), msg=linux_json)
  assert_true(linux_json.contains("mission-control.yml"), msg=linux_json)

  // 2. Ambiguous .yaml + .yml in User config on Windows: no C:\Users\ada or AppData leak.
  let win_ambiguous = windows_mounts({
    "C:\\Users\\ada\\AppData\\Roaming\\mission-control\\mission-control.yaml": Found(
      "a: 1\n",
    ),
    "C:\\Users\\ada\\AppData\\Roaming\\mission-control\\mission-control.yml": Found(
      "a: 2\n",
    ),
  })
  let win_reply = configuration_reply(win_ambiguous, windows_root())
  assert_true(win_reply.problems.length() >= 1)
  let win_json = win_reply.to_json().stringify()
  assert_false(win_json.contains("C:"), msg=win_json)
  assert_false(win_json.contains("ada"), msg=win_json)
  assert_false(win_json.contains("AppData"), msg=win_json)

  // 3. Windows case-mismatched workspace root in reason is scrubbed, while
  //    sibling prefix `/code/payments-extra/a.toml` on Linux is NOT corrupted.
  let win_mount : @core.MountConfigResult = {
    ..windows_mounts({}),
    problems: [
      {
        layer: Workspace,
        problem: ConfigReadFailed(
          origin=config_origin("c:\\Code\\Payments\\mission-control.toml"),
          reason="cannot open C:/CODE/PAYMENTS/sub/file.toml under C:\\CODE\\PAYMENTS",
        ),
      },
    ],
  }
  let win_case_reply = configuration_reply(win_mount, windows_root())
  let win_msg = win_case_reply.problems[0].message.as_str()
  assert_false(win_msg.contains("C:/CODE"), msg=win_msg)
  assert_false(win_msg.contains("C:\\CODE"), msg=win_msg)
  assert_true(win_msg.contains("sub/file.toml"), msg=win_msg)

  let sibling_composed : ReadOnlyArray[@app.SourceProblem] = [
    DiscoveryScopeUnreadable(
      container=Workspace,
      strategy=@app.StrategyId::okf_scan(),
      reason="cannot read /code/payments-extra/a.toml next to /code/payments/b.toml",
    ),
  ]
  let sibling_reply = configuration_reply(
    linux_mounts({}),
    linux_root(),
    composed=sibling_composed,
  )
  let sib_msg = sibling_reply.problems[0].message.as_str()
  assert_true(sib_msg.contains("/code/payments-extra/a.toml"), msg=sib_msg)
  assert_false(sib_msg.contains(".-extra"), msg=sib_msg)
  assert_true(sib_msg.contains("next to b.toml"), msg=sib_msg)
}
