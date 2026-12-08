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

///|
test "OpenSpecIntentAdapter ignores commented-out requirements and tasks" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/comment-filter/proposal.md"),
      "# Comment Filter\n\n## Why\nIgnore hidden items.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/comment-filter/specs/demo/spec.md"),
      "## ADDED Requirements\n\n### Requirement: Visible\nThe system SHALL work.\n\n<!--\n## MODIFIED Requirements\n\n### Requirement: Hidden\nThe system SHALL stay hidden.\n-->\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/comment-filter/tasks.md"),
      "## 1. Tasks\n\n- [ ] 1.1 Real task\n<!--\n- [ ] 1.2 Hidden task\n-->\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let item = proj.items()[0]
  let packet_docs = item.packet().documents()
  assert_eq(packet_docs.length(), 3)
  let spec_doc = packet_docs[1]
  assert_eq(spec_doc.role(), SpecDelta)
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Visible")
  let tasks_doc = packet_docs[2]
  assert_eq(tasks_doc.role(), Tasks)
  assert_eq(tasks_doc.tasks().length(), 1)
  assert_eq(tasks_doc.tasks()[0].label().as_str(), "Real task")
}

///|
test "OpenSpecIntentAdapter preserves requirements after multiline inline code span containing comment opener" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/multiline-code/proposal.md"),
      "# Multiline Code\n\n## Why\nKeep following requirements.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/multiline-code/specs/demo/spec.md"),
      "Before `literal\nmarker <!--` after\n\n## ADDED Requirements\n\n### Requirement: Kept\nThe system SHALL keep this requirement.\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let spec_doc = proj.items()[0].packet().documents()[1]
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Kept")
}

///|
test "OpenSpecIntentAdapter isolates broken HTML quotes to their block and skips YAML frontmatter" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/block-and-fm/proposal.md"),
      "# Block And Frontmatter\n\n## Why\nEnsure HTML attributes and frontmatter stay scoped.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/block-and-fm/specs/demo/spec.md"),
      "<a title=\"unfinished\n\n<span title=\"<!--\">visible</span>\n\n## ADDED Requirements\n\n### Requirement: KeptAfterQuote\nThe system SHALL keep this requirement.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/block-and-fm/tasks.md"),
      "---\ntitle: Tasks\nnotes: |\n  - [ ] fake frontmatter task\n---\n\n## 1. Tasks\n\n- [x] 1.1 Real task\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let packet_docs = proj.items()[0].packet().documents()
  let spec_doc = packet_docs[1]
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "KeptAfterQuote")
  let tasks_doc = packet_docs[2]
  assert_eq(tasks_doc.tasks().length(), 1)
  assert_eq(tasks_doc.tasks()[0].label().as_str(), "Real task")
}

///|
test "OpenSpecIntentAdapter extracts requirements with multiple spaces after ATX heading hashes" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/heading-spaces/proposal.md"),
      "# Heading Spaces\n\n## Why\nMatch ATX heading grammar.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/heading-spaces/specs/demo/spec.md"),
      "## ADDED Requirements\n\n###  Requirement: A\nThe system SHALL handle A.\n\n## MODIFIED Requirements\n\n### Requirement: C\nThe system SHALL handle C.\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let spec_doc = proj.items()[0].packet().documents()[1]
  assert_eq(spec_doc.requirements().length(), 2)
  assert_eq(spec_doc.requirements()[0].kind(), Added)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "A")
  assert_eq(spec_doc.requirements()[1].kind(), Modified)
  assert_eq(spec_doc.requirements()[1].title().as_str(), "C")

  // Tab-separated headings establish block boundaries so backticks in an
  // earlier heading cannot protect `<!-- ... -->` in the next heading.
  let tab_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/tab-headings/proposal.md"),
      "# Tab Headings\n\n## Why\nMatch tab heading boundaries.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/tab-headings/specs/demo/spec.md"),
      "##\tADDED Requirements\n###\t`open\n###\tRequirement: A <!-- hidden -->\nThe system SHALL handle A.\nclose`\n",
    ),
  ]
  let tab_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    tab_docs,
  )
  let tab_spec = tab_proj.items()[0].packet().documents()[1]
  assert_eq(tab_spec.requirements().length(), 1)
  assert_eq(tab_spec.requirements()[0].title().as_str(), "A")

  // An HTML comment before an opening fence on the same line still hides
  // example requirements inside the fence and extracts real ones after it.
  let comment_fence_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/comment-fence/proposal.md"),
      "# Comment Fence\n\n## Why\nSkip fenced examples after inline comment.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/comment-fence/specs/demo/spec.md"),
      "## ADDED Requirements\n<!-- note -->```markdown\n### Requirement: Example\nThe system SHALL ignore examples.\n```\n### Requirement: Actual\nThe system SHALL extract actual requirements.\n",
    ),
  ]
  let cf_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    comment_fence_docs,
  )
  let cf_spec = cf_proj.items()[0].packet().documents()[1]
  assert_eq(cf_spec.requirements().length(), 1)
  assert_eq(cf_spec.requirements()[0].title().as_str(), "Actual")

  // A fence info string with a commented-out backtick (` ```markdown <!-- ` --> `)
  // still pairs its fences cleanly and extracts requirements after the fence.
  let info_comment_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/info-comment/proposal.md"),
      "# Info Comment\n\n## Why\nMatch UI fence opener normalization.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/info-comment/specs/demo/spec.md"),
      "## ADDED Requirements\n```markdown <!-- ` -->\n<!--\n### Requirement: Example\nThe system SHALL ignore examples.\n```\n### Requirement: Actual\nThe system SHALL extract actual requirements.\n",
    ),
  ]
  let ic_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    info_comment_docs,
  )
  let ic_spec = ic_proj.items()[0].packet().documents()[1]
  assert_eq(ic_spec.requirements().length(), 1)
  assert_eq(ic_spec.requirements()[0].title().as_str(), "Actual")

  // An unmatched backtick on the line immediately before a comment-normalized
  // fence opener cannot pair across the boundary into the opener's comment, and
  // triple backticks inside the fence body cannot consume the opener.
  let pre_tick_fence_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/pre-tick-fence/proposal.md"),
      "# Pre Tick Fence\n\n## Why\nProtect normalized fence boundaries.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/pre-tick-fence/specs/demo/spec.md"),
      "## ADDED Requirements\nPreceding inline ` code\n```markdown <!-- ` -->\ninline ```code``` inside\n<!--\n### Requirement: Example\nThe system SHALL ignore examples.\n```\n### Requirement: Actual\nThe system SHALL extract actual requirements.\n",
    ),
  ]
  let pt_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    pre_tick_fence_docs,
  )
  let pt_spec = pt_proj.items()[0].packet().documents()[1]
  assert_eq(pt_spec.requirements().length(), 1)
  assert_eq(pt_spec.requirements()[0].title().as_str(), "Actual")

  // A literal `<!--` inside a four-space indented code example never swallows
  // the rest of the document, and indented example requirements are ignored.
  let indented_code_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/indented-code/proposal.md"),
      "# Indented Code\n\n## Why\nProtect indented code blocks.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/indented-code/specs/demo/spec.md"),
      "## ADDED Requirements\n\n    <!-- literal comment opener\n    ### Requirement: Example\n\n### Requirement: Actual\nThe system SHALL extract Actual after indented code.\n",
    ),
  ]
  let ind_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    indented_code_docs,
  )
  let ind_spec = ind_proj.items()[0].packet().documents()[1]
  assert_eq(ind_spec.requirements().length(), 1)
  assert_eq(ind_spec.requirements()[0].title().as_str(), "Actual")

  // Quoted indented code immediately after a paragraph (`>     <!-- literal`),
  // top-level indented code containing a literal `>` (`    > <!-- literal`),
  // and loose nested checklist subtasks after a blank line all preserve
  // accurate requirement extraction, task progress, and change stage.
  let quote_and_nested_task_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/quote-indented/proposal.md"),
      "# Quote Indented\n\n## Why\nProtect quote/indented boundaries and loose nested tasks.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/quote-indented/specs/a/spec.md"),
      "## ADDED Requirements\n\nProse line\n>     <!-- literal\n\n### Requirement: ActualAfterQuote\nThe system SHALL keep ActualAfterQuote.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/quote-indented/specs/b/spec.md"),
      "## ADDED Requirements\n\n    > <!-- literal\n\n### Requirement: ActualAfterLiteralGt\nThe system SHALL keep ActualAfterLiteralGt.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/quote-indented/tasks.md"),
      "## 1. Tasks\n\n- [x] 1.1 First done\n- [x] 1.2 Second done\n\n    - [ ] 1.2.1 Nested open subtask\n",
    ),
  ]
  let qnt_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    quote_and_nested_task_docs,
  )
  let qnt_item = qnt_proj.items()[0]
  assert_eq(qnt_item.stage().as_str(), "implement")
  assert_eq(qnt_item.task_progress().completed(), 2)
  assert_eq(qnt_item.task_progress().total(), 3)
  let qnt_docs = qnt_item.packet().documents()
  let mut found_after_quote = false
  let mut found_after_gt = false
  for d in qnt_docs {
    for r in d.requirements() {
      if r.title().as_str() == "ActualAfterQuote" {
        found_after_quote = true
      }
      if r.title().as_str() == "ActualAfterLiteralGt" {
        found_after_gt = true
      }
    }
  }
  assert_true(found_after_quote)
  assert_true(found_after_gt)

  // Review #8 container-stack regressions:
  // 1) Quote nested inside a list item containing indented `<!-- literal`.
  // 2) Unclosed HTML comment inside a block quote stops when the quote ends.
  // 3) Four-space-indented ``` inside a fence does not close it early, and an
  //    unclosed fence inside a list item closes when the next sibling starts.
  let container_stack_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/container-stack/proposal.md"),
      "# Container Stack\n\n## Why\nVerify container-bounded comments, quotes, lists, and fences.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/container-stack/tasks.md"),
      "## 1. Nested Quote In List\n\n- [x] 1.1 Done\n\n    >     <!-- literal\n\n- [ ] 1.2 Open\n\n## 2. Unclosed Comment In Quote\n\n- [x] 2.1 Done\n\n> <!-- unclosed comment\n\n- [ ] 2.2 Open after quote comment\n\n## 3. Fence Indentation And Unclosed List Fence\n\n```\nline 1\n    ```\n- [x] 3.0 Example inside fence\n```\n\n- [x] 3.1 Done before unclosed fence\n\n  ```md\n  unclosed example\n- [ ] 3.2 Sibling open after unclosed fence\n",
    ),
  ]
  let cs_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    container_stack_docs,
  )
  let cs_item = cs_proj.items()[0]
  assert_eq(cs_item.stage().as_str(), "implement")
  assert_eq(cs_item.task_progress().completed(), 3)
  assert_eq(cs_item.task_progress().total(), 6)
}
