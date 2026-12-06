///|
fn run_fake_intent_inquiry(
  inquiry : @core.Inquiry[@app.WorkspaceIntent],
  folders : Array[String],
  files : Map[String, String],
  real_paths : Map[String, String],
  listings : Map[String, Array[String]],
) -> @app.WorkspaceIntent {
  let mut cur = inquiry
  while true {
    match cur {
      Done(value) => return value
      Run(_, resume_fn) => cur = resume_fn(NotInstalled)
      Look(path, resume_fn) => {
        let p = path.to_string()
        let looked : @core.Looked = if folders.contains(p) {
          Folder
        } else if files.contains(p) {
          File
        } else {
          Missing
        }
        cur = resume_fn(looked)
      }
      Names(path, resume_fn) => {
        let p = path.to_string()
        let listing : @core.Listing = match listings.get(p) {
          Some(entries) => Entries(ReadOnlyArray::from_array(entries))
          None => Missing
        }
        cur = resume_fn(listing)
      }
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let p = path.to_string()
        let text : @core.FileText = match files.get(p) {
          Some(content) => Found(content)
          None => Missing
        }
        cur = resume_fn(text)
      }
      RealPath(path, resume_fn) => {
        let p = path.to_string()
        let resolved_str = match real_paths.get(p) {
          Some(r) => r
          None => p
        }
        let ans : @core.RealPathAnswer = match
          (Some(@core.FolderPath::FolderPath(resolved_str, Linux)) catch {
            _ => None
          }) {
          Some(fp) => Resolved(fp)
          None => Missing
        }
        cur = resume_fn(ans)
      }
    }
  } nobreak {
    abort("unreachable")
  }
}

///|
test "OpenSpecIntentAdapter parses active changes, deltas, tasks, and main specs" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/add-audit/proposal.md"),
      "# Change Proposal: Add Audit Log\n\nRecord all workspace mutations.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/add-audit/design.md"),
      "# Design: Audit Architecture\n\nAppend-only event log.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/add-audit/specs/audit/spec.md"),
      "# Audit Spec\n\n## ADDED Requirements\n\n### Requirement: Emit audit event\nThe server SHALL emit an audit record on write.\n\n#### Scenario: Write succeeded\n- **WHEN** a user writes a concept\n- **THEN** an audit entry is appended\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/add-audit/tasks.md"),
      "# Tasks\n\n- [x] 1.1 Define audit DTO\n- [ ] 1.2 Wire server handler\n",
    ),
    (
      @intent.DocumentPath(
        "openspec/changes/archive/2026-12-05-old/proposal.md",
      ),
      "# Archived Proposal\n\nMust be ignored.\n",
    ),
    (
      @intent.DocumentPath("openspec/specs/cli/version/spec.md"),
      "# CLI Version\n\n## Requirements\n\n### Requirement: Print version\nThe CLI SHALL print the version.\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let item = proj.items()[0]
  assert_eq(item.slug(), "add-audit")
  assert_eq(item.title().as_str(), "Add Audit Log")
  assert_eq(item.stage().as_str(), "implement")
  assert_eq(item.status(), Active)
  assert_eq(item.task_progress().completed(), 1)
  assert_eq(item.task_progress().total(), 2)
  assert_eq(item.packet().step_count(), 4)
  let spec_doc = item.packet().document_by_role(SpecDelta).unwrap()
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Emit audit event")
  assert_eq(spec_doc.requirements()[0].scenarios().length(), 1)
  assert_eq(
    spec_doc.requirements()[0].scenarios()[0].when_text(),
    "a user writes a concept",
  )
  assert_eq(proj.specs().length(), 1)
  assert_eq(proj.specs()[0].title().as_str(), "CLI Version")
}

///|
test "OpenSpecIntentAdapter infers explore, propose, implement, and verify stages" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/a-explore/proposal.md"),
      "# Early Idea\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/b-propose/proposal.md"),
      "# Ready Proposal\n",
    ),
    (@intent.DocumentPath("openspec/changes/b-propose/design.md"), "# Design\n"),
    (
      @intent.DocumentPath("openspec/changes/c-verify/proposal.md"),
      "# Finished Work\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/c-verify/tasks.md"),
      "- [x] 1.1 Done\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 3)
  assert_eq(proj.items()[0].stage().as_str(), "explore")
  assert_eq(proj.items()[1].stage().as_str(), "propose")
  assert_eq(proj.items()[2].stage().as_str(), "verify")
  assert_eq(proj.items()[2].status(), ReadyToVerify)
}

///|
test "inspect_workspace_intent traverses openspec/ and skips symlink escapes" {
  let ws_id = @app.WorkspaceId::WorkspaceId("urn:mc:ws:demo-11223344")
  let root = @core.FolderPath::FolderPath("/repo", Linux)
  let folders = [
    "/repo", "/repo/openspec", "/repo/openspec/changes", "/repo/openspec/changes/live-feature",
    "/repo/openspec/changes/escape", "/repo/openspec/specs",
  ]
  let files : Map[String, String] = Map([
    (
      "/repo/openspec/changes/live-feature/proposal.md", "# Live Feature\n\nReal workspace change.\n",
    ),
    ("/repo/openspec/changes/escape/proposal.md", "# Secret Outside File\n"),
  ])
  let real_paths : Map[String, String] = Map([
    ("/repo/openspec/changes/escape/proposal.md", "/etc/passwd"),
  ])
  let listings : Map[String, Array[String]] = Map([
    ("/repo/openspec/changes", ["live-feature", "escape", "archive"]),
    ("/repo/openspec/changes/live-feature", ["proposal.md"]),
    ("/repo/openspec/changes/escape", ["proposal.md"]),
    ("/repo/openspec/specs", []),
  ])
  let wire = run_fake_intent_inquiry(
    @core.inspect_workspace_intent(ws_id, root),
    folders,
    files,
    real_paths,
    listings,
  )
  assert_eq(wire.items.length(), 1)
  assert_eq(wire.items[0].slug, "live-feature")
  assert_eq(wire.items[0].title, "Live Feature")
  assert_eq(wire.diagnostics.length(), 1)
  assert_eq(wire.diagnostics[0].kind, "parse_problem:symlink_escape")
}

///|
test "OpenSpecIntentAdapter replaces generic headings with slug/domain titles and orders reading packets canonically" {
  let adapter = @core.OpenSpecIntentAdapter()
  // Deliberately pass files out of canonical order with generic H1 titles.
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath(
        "openspec/changes/add-extension-packages/specs/extensions/extension-packages/spec.md",
      ),
      "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Package descriptor\nA descriptor SHALL declare package metadata.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/add-extension-packages/tasks.md"),
      "# Tasks\n\n- [x] 1.1 Add schema\n- [ ] 1.2 Wire loader\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/add-extension-packages/design.md"),
      "# Design\n\nPackage format design notes.\n",
    ),
    (
      @intent.DocumentPath(
        "openspec/changes/add-extension-packages/proposal.md",
      ),
      "# Proposal\n\n## Why\nBundle multi-file extensions.\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let item = proj.items()[0]
  assert_eq(item.title().as_str(), "Add Extension Packages")
  let packet_docs = item.packet().documents()
  assert_eq(packet_docs.length(), 4)
  assert_eq(packet_docs[0].role(), Proposal)
  assert_eq(packet_docs[0].title().as_str(), "Add Extension Packages")
  assert_eq(packet_docs[1].role(), Design)
  assert_eq(packet_docs[1].title().as_str(), "Design: Add Extension Packages")
  assert_eq(packet_docs[2].role(), SpecDelta)
  assert_eq(packet_docs[2].title().as_str(), "Extensions / Extension Packages")
  assert_eq(packet_docs[3].role(), Tasks)
  assert_eq(packet_docs[3].title().as_str(), "Tasks: Add Extension Packages")
}
