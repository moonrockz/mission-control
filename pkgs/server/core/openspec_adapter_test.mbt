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
  let spec_doc = item
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Emit audit event")
  assert_eq(spec_doc.requirements()[0].scenarios().length(), 1)
  assert_eq(
    spec_doc.requirements()[0].scenarios()[0].when_text(),
    "a user writes a concept",
  )
  assert_eq(spec_doc.requirements()[0].change(), Some(Added))
  assert_eq(proj.specs().length(), 1)
  assert_eq(proj.specs()[0].title().as_str(), "CLI Version")
  // A main specification is a current requirements specification, and its
  // requirements have no change.
  assert_eq(proj.specs()[0].role(), RequirementsSpecification(Current))
  assert_eq(proj.specs()[0].requirements().length(), 1)
  assert_eq(proj.specs()[0].requirements()[0].title().as_str(), "Print version")
  assert_eq(proj.specs()[0].requirements()[0].change(), None)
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
  assert_eq(packet_docs[2].role(), RequirementsSpecification(Proposed))
  assert_eq(packet_docs[2].title().as_str(), "Extensions / Extension Packages")
  assert_eq(packet_docs[3].role(), Tasks)
  assert_eq(packet_docs[3].title().as_str(), "Tasks: Add Extension Packages")
}

///|
test "OpenSpecIntentAdapter ignores commented-out requirements and keeps HTML-commented tasks per ADP-1" {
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
  assert_eq(spec_doc.role(), RequirementsSpecification(Proposed))
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Visible")
  let tasks_doc = packet_docs[2]
  assert_eq(tasks_doc.role(), Tasks)
  assert_eq(tasks_doc.tasks().length(), 2)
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
      "---\ntype: Tasks\ntitle: Tasks\nnotes: |\n  - [ ] fake frontmatter task\n---\n\n## 1. Tasks\n\n- [x] 1.1 Real task\n",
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
  assert_eq(spec_doc.requirements()[0].change(), Some(Added))
  assert_eq(spec_doc.requirements()[0].title().as_str(), "A")
  assert_eq(spec_doc.requirements()[1].change(), Some(Modified))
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
  assert_eq(tab_spec.requirements()[0].title().as_str(), "A <!-- hidden -->")

  // Fenced code blocks hide example requirements and extract real ones after them.
  let fenced_docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/fenced-example/proposal.md"),
      "# Fenced Example\n\n## Why\nSkip fenced examples.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/fenced-example/specs/demo/spec.md"),
      "## ADDED Requirements\n\n```markdown\n### Requirement: Example\nThe system SHALL ignore examples.\n```\n\n### Requirement: Actual\nThe system SHALL extract actual requirements.\n",
    ),
  ]
  let cf_proj = adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    fenced_docs,
  )
  let cf_spec = cf_proj.items()[0].packet().documents()[1]
  assert_eq(cf_spec.requirements().length(), 1)
  assert_eq(cf_spec.requirements()[0].title().as_str(), "Actual")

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

///|
priv struct CountingTestClassifier {
  count : Ref[Int32]
}

///|
impl @view.Classifier for CountingTestClassifier with fn name(_) {
  "counting-test"
}

///|
impl @view.Classifier for CountingTestClassifier with fn classify(self, input) {
  self.count.val += 1
  let out : Array[@view.Fact] = []
  let key = @view.FactKey("counted") catch { _ => abort("valid key") }
  for p in input.outline().all_parts() {
    if p.kind() is Section(level=2) {
      out.push(@view.Fact(target=Part(p.key()), key~, value="yes"))
      break
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
test "Task 5.1: OpenSpecIntentAdapter maps all ADP-1 scenarios from ResourceView projections" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/adp1-cases/proposal.md"),
      "# ADP-1 Cases\n\nVerify view projection mapping.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/adp1-cases/specs/demo/spec.md"),
      (
        #|### Requirement: Before delta
        #|WHEN a score is below the floor,
        #|the gate SHALL fail.
        #|
        #|#### Scenario: Clauses
        #|- **GIVEN** a gate with a floor
        #|- **AND** the floor is 90
        #|- **THEN** the gate fails
        #|- **AND** an error is shown
        #|
        #|#### Scenario: Non-bold keyword
        #|- WHEN a score is 80
        #|- **THEN** the score is checked
        #|
        #|## added requirements
        #|
        #|### Requirement: Score floor
        #|The gate SHALL check the floor.
        #|
        #|#### Scenario: Combined when
        #|- **WHEN** a score is 80
        #|- **AND** the floor is 90
        #|- **THEN** the gate fails
        #|
        #|### Requirement:
        #|Unnamed body text.
        #|
        #|```markdown
        #|### Requirement: Example
        #|The example SHALL be ignored.
        #|```
        #|
        #|## MODIFIED Requirements
        #|
        #|### Requirement: Updated floor
        #|The gate SHALL use decimal scores.
        #|
      ),
    ),
    (
      @intent.DocumentPath("openspec/changes/adp1-cases/specs/renames/spec.md"),
      (
        #|## RENAMED Requirements
        #|
        #|- FROM: `### Requirement: Legacy export`
        #|- TO: `### Requirement: New export`
        #|
      ),
    ),
    (
      @intent.DocumentPath("openspec/changes/adp1-cases/specs/empty/spec.md"),
      "## ADDED Requirements\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/adp1-cases/tasks.md"),
      (
        #|## 1. Tasks
        #|
        #|* [x] 2.1 Add the module
        #|- [~] 2.2 Wait for the review
        #|- [ ] 1. Write the docs
        #|- [ ]
        #|
      ),
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:adp1-11223344", docs)
  assert_eq(proj.items().length(), 1)
  let item = proj.items()[0]
  let packet_docs = item.packet().documents()
  let demo = packet_docs
    .iter()
    .find_first(d => d.path().as_str().has_suffix("specs/demo/spec.md"))
    .unwrap()
  // Unnamed requirement and fenced code block requirement are excluded.
  assert_eq(demo.requirements().length(), 3)
  // Requirement before the first delta section -> no change, multiline text
  // collapsed.
  let r0 = demo.requirements()[0]
  assert_eq(r0.change(), None)
  assert_eq(r0.title().as_str(), "Before delta")
  assert_eq(r0.text(), "WHEN a score is below the floor, the gate SHALL fail.")
  assert_eq(r0.scenarios().length(), 2)
  assert_eq(
    r0.scenarios()[0].when_text(),
    "a gate with a floor AND the floor is 90",
  )
  assert_eq(
    r0.scenarios()[0].then_text(),
    "the gate fails AND an error is shown",
  )
  // Non-bold keyword -> empty WHEN text.
  assert_eq(r0.scenarios()[1].when_text(), "")
  assert_eq(r0.scenarios()[1].then_text(), "the score is checked")
  // Lowercase `## added requirements` -> Added; AND joins with " AND ".
  let r1 = demo.requirements()[1]
  assert_eq(r1.change(), Some(Added))
  assert_eq(r1.title().as_str(), "Score floor")
  assert_eq(r1.scenarios()[0].when_text(), "a score is 80 AND the floor is 90")
  // MODIFIED requirement -> Modified.
  let r2 = demo.requirements()[2]
  assert_eq(r2.change(), Some(Modified))
  assert_eq(r2.title().as_str(), "Updated floor")

  // Tasks: star mark, non-x mark, non-task-number first word, empty task skipped.
  let tasks_doc = item.packet().document_by_role(Tasks).unwrap()
  assert_eq(tasks_doc.tasks().length(), 3)
  assert_eq(tasks_doc.tasks()[0].code(), "2.1")
  assert_eq(tasks_doc.tasks()[0].label().as_str(), "Add the module")
  assert_eq(tasks_doc.tasks()[0].completed(), true)
  assert_eq(tasks_doc.tasks()[1].code(), "2.2")
  assert_eq(tasks_doc.tasks()[1].label().as_str(), "Wait for the review")
  assert_eq(tasks_doc.tasks()[1].completed(), false)
  assert_eq(tasks_doc.tasks()[2].code(), "")
  assert_eq(tasks_doc.tasks()[2].label().as_str(), "1. Write the docs")
  assert_eq(tasks_doc.tasks()[2].completed(), false)

  // Rename-only delta -> one requirement with the change Renamed.
  let renames = packet_docs
    .iter()
    .find_first(d => d.path().as_str().has_suffix("specs/renames/spec.md"))
    .unwrap()
  assert_eq(renames.requirements().length(), 1)
  assert_eq(renames.requirements()[0].title().as_str(), "New export")
  assert_eq(
    renames.requirements()[0].change(),
    Some(Renamed(from=@intent.IntentTitle("Legacy export"))),
  )

  // Rename-only delta -> NO EmptySpec; empty delta -> 1 EmptySpec.
  let empty_paths = proj
    .diagnostics()
    .iter()
    .filter(d => d.kind() == EmptySpec)
    .map(d => d.path().map(p => p.as_str()).unwrap_or(""))
    .collect()
  assert_eq(empty_paths, ["openspec/changes/adp1-cases/specs/empty/spec.md"])
}

///|
test "Task 5.1: workspace pack Requirement fact ignored, snapshot stability, and ParseProblem diagnostics" {
  // 1. Workspace pack giving a section `type: Requirement` + `name: Extra` is ignored.
  let fake_req_pack = @packs.RulePack(
    @packs.PackOrigin("ws-pack.yaml"),
    (
      #|pack: ws-pack
      #|classify:
      #|  - name: fake-req
      #|    match:
      #|      kind: section
      #|      level: 2
      #|      title: "Notes"
      #|    assert:
      #|      type: Requirement
      #|      name: Extra
      #|
    ),
  )
  let ws_cls : Array[(&@view.Classifier, @view.FactOrigin)] = fake_req_pack
    .classifiers()
    .iter()
    .map(r => (r.to_classifier(), @view.FactOrigin::PolicyRoot))
    .collect()
  let adapter = @core.OpenSpecIntentAdapter(
    context=@core.OpenSpecAdapterContext(classifiers_for_path=_ => ws_cls),
  )
  let spec_content = "## ADDED Requirements\n\n### Requirement: Real\nThe system SHALL work.\n\n## Notes\n\nNot a requirement.\n"
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", [
    (
      @intent.DocumentPath("openspec/changes/c/proposal.md"),
      "# C\n\nSummary.\n",
    ),
    (@intent.DocumentPath("openspec/changes/c/specs/a/spec.md"), spec_content),
  ])
  let reqs = proj.items()[0]
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
    .requirements()
  assert_eq(reqs.length(), 1)
  assert_eq(reqs[0].title().as_str(), "Real")

  // 2. Snapshot isolation: changing an external backing map after snapshot does not change project().
  let disk_files : Map[String, String] = Map([
    ("openspec/changes/snap/proposal.md", "# Snap\n\nSummary.\n"),
    (
      "openspec/changes/snap/specs/a/spec.md", "## ADDED Requirements\n\n### Requirement: Score floor\nThe gate SHALL check.\n",
    ),
  ])
  let snapshot : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/snap/proposal.md"),
      disk_files.get("openspec/changes/snap/proposal.md").unwrap(),
    ),
    (
      @intent.DocumentPath("openspec/changes/snap/specs/a/spec.md"),
      disk_files.get("openspec/changes/snap/specs/a/spec.md").unwrap(),
    ),
  ]
  // Mutate backing map after snapshot (simulating file change on disk).
  disk_files["openspec/changes/snap/specs/a/spec.md"] = "## ADDED Requirements\n"
  let snap_proj = @core.OpenSpecIntentAdapter().project(
    workspace_urn="urn:mc:ws:demo-11223344",
    snapshot,
  )
  let snap_reqs = snap_proj.items()[0]
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
    .requirements()
  assert_eq(snap_reqs.length(), 1)
  assert_eq(snap_reqs[0].title().as_str(), "Score floor")

  // 3. Frontmatter `classifier-problem: none` with no classifier failure -> 0 ParseProblem diagnostics.
  let fm_ok_proj = @core.OpenSpecIntentAdapter().project(
    workspace_urn="urn:mc:ws:demo-11223344",
    [
      (
        @intent.DocumentPath("openspec/specs/a/spec.md"),
        "---\ntype: Requirements Specification\nbaseline: current\nclassifier-problem: none\n---\n## Requirements\n\n### Requirement: Ok\nThe system SHALL work.\n",
      ),
    ],
  )
  assert_eq(fm_ok_proj.diagnostics().length(), 0)

  // 4. Rename classifier failing (tight per_classifier_steps = 1):
  //    requirements still extracted + 1 ParseProblem naming `openspec-renames`.
  let tight_limits = @packs.RegoClassifierLimits(per_classifier_steps=1)
  let tight_adapter = @core.OpenSpecIntentAdapter(
    context=@core.OpenSpecAdapterContext(limits=tight_limits),
  )
  let fail_delta_md = "## ADDED Requirements\n\n### Requirement: Score floor\nThe gate SHALL check.\n"
  let fail_proj = tight_adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    [
      (
        @intent.DocumentPath("openspec/changes/f/proposal.md"),
        "# F\n\nSummary.\n",
      ),
      (
        @intent.DocumentPath("openspec/changes/f/specs/a/spec.md"),
        fail_delta_md,
      ),
    ],
  )
  let fail_reqs = fail_proj.items()[0]
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
    .requirements()
  assert_eq(fail_reqs.length(), 1)
  assert_eq(fail_reqs[0].title().as_str(), "Score floor")
  let fail_diags = fail_proj.diagnostics()
  assert_eq(fail_diags.length(), 1)
  assert_true(fail_diags[0].kind() is ParseProblem(_))
  assert_true(fail_diags[0].message().contains("openspec-renames"))
  let exact_problem = fail_diags[0].message()

  // 5. Frontmatter `classifier-problem` equal to the exact failure -> still 1 ParseProblem!
  let escaped_problem = exact_problem.replace_all(old="\"", new="\\\"")
  let fm_dup_md = "---\ntype: Requirements Specification\nbaseline: proposed\nclassifier-problem: \"\{escaped_problem}\"\n---\n" +
    fail_delta_md
  let fm_dup_proj = tight_adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    [
      (
        @intent.DocumentPath("openspec/changes/f2/proposal.md"),
        "# F2\n\nSummary.\n",
      ),
      (@intent.DocumentPath("openspec/changes/f2/specs/a/spec.md"), fm_dup_md),
    ],
  )
  let dup_parse_diags = fm_dup_proj
    .diagnostics()
    .iter()
    .filter(d => d.kind() is ParseProblem(_))
    .collect()
  assert_eq(dup_parse_diags.length(), 1)
  assert_true(dup_parse_diags[0].message().contains("openspec-renames"))

  // 6. Policy root disabling `rego-classifier-failed` -> ParseProblem STILL stays!
  let openspec_prof = @openspec.OpenSpecProfile()
  let policy = @packs.PolicyLayer(sources=[ProfileSource(openspec_prof)], disabled=[
    @packs.rule_rego_classifier_failed(),
  ])
  let plan = @packs.RulePlan::merge([], policy, [], limits=tight_limits)
  let plan_adapter = @core.OpenSpecIntentAdapter(
    context=@core.OpenSpecAdapterContext(
      classifiers_for_path=_ => {
        @core.extra_classifiers_from_plan(plan, limits=tight_limits)
      },
      limits=tight_limits,
    ),
  )
  let disabled_proj = plan_adapter.project(
    workspace_urn="urn:mc:ws:demo-11223344",
    [
      (
        @intent.DocumentPath("openspec/changes/f3/proposal.md"),
        "# F3\n\nSummary.\n",
      ),
      (
        @intent.DocumentPath("openspec/changes/f3/specs/a/spec.md"),
        fail_delta_md,
      ),
    ],
  )
  let disabled_parse_diags = disabled_proj
    .diagnostics()
    .iter()
    .filter(d => d.kind() is ParseProblem(_))
    .collect()
  assert_eq(disabled_parse_diags.length(), 1)
  assert_true(disabled_parse_diags[0].message().contains("openspec-renames"))
}

///|
test "Task 5.1: counting classifier runs once per document in a project-and-score request" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:once-11223344")
  let delta_path = "openspec/changes/c/specs/a/spec.md"
  let proposal_path = "openspec/changes/c/proposal.md"
  let proposal_md = "# C\n\nSummary paragraph.\n\nDetail.\n"
  let delta_md = "## ADDED Requirements\n\n### Requirement: Score floor\nThe gate SHALL check the floor.\n\n#### Scenario: Check\n- **WHEN** checked\n- **THEN** scored\n"
  let counter : Ref[Int32] = Ref(0)
  let cls : &@view.Classifier = CountingTestClassifier::{ count: counter, }
  let extra : Array[(&@view.Classifier, @view.FactOrigin)] = [
    (cls, @view.FactOrigin::PolicyRoot),
  ]

  // Build shared per-request view cache once for all documents.
  let shared_views : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([],
  )
  for pair in [(proposal_path, proposal_md), (delta_path, delta_md)] {
    let (p, content) = pair
    let text = @text.document_text(content)
    let subject = @view.Subject::Unbound(
      at=@resource.Location::InWorkspace(@resource.WorkspacePath(p)),
    )
    let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
      @core.live_intent_id_for_path(ws_id, p) {
      Some(id) =>
        [
          @scoring.containment_fact(
            @scoring.ContainerRef(id=Show::to_string(id)),
          ),
        ]
      None => []
    }
    let out = @core.resource_view_of(
      text,
      @core.ViewContext(
        subject~,
        classifiers=extra[:],
        caller_facts=caller_facts[:],
      ),
    )
    shared_views[p] = (text, out.view)
  }
  assert_eq(counter.val, 2)

  // Project intent using the shared precomputed views lookup.
  let adapter = @core.OpenSpecIntentAdapter(
    context=@core.OpenSpecAdapterContext(classifiers_for_path=_ => extra, precomputed_views=p => {
      shared_views.get(p)
    }),
  )
  let proj = adapter.project(workspace_urn=ws_id.to_string(), [
    (@intent.DocumentPath(proposal_path), proposal_md),
    (@intent.DocumentPath(delta_path), delta_md),
  ])
  let intent = @core.intent_projection_to_wire(ws_id, proj)
  // Still 2 (adapter reused the precomputed views without re-evaluating!).
  assert_eq(counter.val, 2)

  // Score the workspace reusing the exact same shared_views!
  let openspec = @openspec.OpenSpecProfile()
  let dict : @app.WorkspaceDictionary = {
    workspace: ws_id,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  let dictionary = @core.DictionaryProfile::of_workspace(dict, intent)
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary~,
  )
  let plan = @packs.RulePlan::merge([], policy, [])
  let set = @okf.DocumentSet::of_texts([
    (proposal_path, proposal_md),
    (delta_path, delta_md),
  ])
  let os_bundle = @knowledge.load_bundle(
    set,
    root=@okf.StoreDir("openspec"),
    label=@okf.BundleLabel("openspec"),
    profiles=[openspec],
  )
  let scored = @core.evaluate_workspace_scorecards(
    workspace=ws_id,
    intent~,
    dict~,
    workflow=@core.WorkspaceWorkflow::default(),
    root_plan=plan,
    bundles=[
      @core.ScoringBundleInput(root_rel="openspec", bundle=os_bundle, plan~),
    ],
    precomputed_views=shared_views,
  )
  // Classifier STILL ran only once per document (2 total: 1 proposal + 1 requirements specification)!
  assert_eq(counter.val, 2)
  assert_true(scored.doc_replies.contains(delta_path))
  assert_eq(intent.items.length(), 1)
  assert_eq(intent.items[0].packet.documents[1].requirements.length(), 1)
}

///|
/// The requirements of the one requirements specification of the change
/// `add-status`, as `(title, change)` pairs.
fn projected_requirements(
  spec_text : String,
) -> Array[(String, @intent.RequirementChange?)] raise {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/add-status/proposal.md"),
      "# Add Status\n\n## Why\nShow the status of a gate.\n",
    ),
    (
      @intent.DocumentPath(
        "openspec/changes/add-status/specs/app/gates/spec.md",
      ),
      spec_text,
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  let doc = proj.items()[0]
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
  doc.requirements().iter().map(r => (r.title().as_str(), r.change())).collect()
}

///|
fn renamed_from(title : String) -> @intent.RequirementChange? raise {
  Some(Renamed(from=@intent.IntentTitle(title)))
}

///|
test "OpenSpecIntentAdapter gives the change of the delta section to each requirement" {
  let requirements = projected_requirements(
    (
      #|# Spec Delta
      #|
      #|### Requirement: Before sections
      #|The gate SHALL have a name.
      #|
      #|## ADDED Requirements
      #|
      #|### Requirement: Hide status
      #|The gate SHALL hide its status.
      #|
      #|## MODIFIED Requirements
      #|
      #|### Requirement: Score floor
      #|The score SHALL be at least 80.
      #|
      #|## REMOVED Requirements
      #|
      #|### Requirement: Old report
      #|**Reason**: The report has no reader.
      #|
      #|## RENAMED Requirements
      #|
      #|### Requirement: Heading in a rename section
      #|The gate SHALL keep this text.
      #|
    ),
  )
  assert_eq(requirements, [
    ("Before sections", None),
    ("Hide status", Some(Added)),
    ("Score floor", Some(Modified)),
    ("Old report", Some(Removed)),
    ("Heading in a rename section", None),
  ])
}

///|
test "OpenSpecIntentAdapter gives one renamed requirement for each complete rename" {
  // One rename.
  assert_eq(
    projected_requirements(
      (
        #|# Spec Delta
        #|
        #|## RENAMED Requirements
        #|
        #|- FROM: `### Requirement: Minimum score`
        #|- TO: `### Requirement: Score floor`
        #|
      ),
    ),
    [("Score floor", renamed_from("Minimum score"))],
  )
  // A rename after a modified requirement: the order is the order of the lines.
  assert_eq(
    projected_requirements(
      (
        #|# Spec Delta
        #|
        #|## MODIFIED Requirements
        #|
        #|### Requirement: Gate report
        #|The gate SHALL write a report.
        #|
        #|## RENAMED Requirements
        #|
        #|- FROM: `### Requirement: Minimum score`
        #|- TO: `### Requirement: Score floor`
        #|
      ),
    ),
    [
      ("Gate report", Some(Modified)),
      ("Score floor", renamed_from("Minimum score")),
    ],
  )
  // A rename before an added requirement.
  assert_eq(
    projected_requirements(
      (
        #|# Spec Delta
        #|
        #|## RENAMED Requirements
        #|
        #|- FROM: `### Requirement: Status row`
        #|- TO: `### Requirement: Status line`
        #|
        #|## ADDED Requirements
        #|
        #|### Requirement: Hide status
        #|The gate SHALL hide its status.
        #|
      ),
    ),
    [("Status line", renamed_from("Status row")), ("Hide status", Some(Added))],
  )
}

///|
test "OpenSpecIntentAdapter gives no requirement and no EmptySpec for an incomplete rename" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/changes/add-status/proposal.md"),
      "# Add Status\n\n## Why\nShow the status of a gate.\n",
    ),
    (
      @intent.DocumentPath(
        "openspec/changes/add-status/specs/app/gates/spec.md",
      ),
      "# Spec Delta\n\n## RENAMED Requirements\n\n- FROM: `### Requirement: Minimum score`\n",
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  let doc = proj.items()[0]
    .packet()
    .document_by_role(RequirementsSpecification(Proposed))
    .unwrap()
  assert_eq(doc.requirements().length(), 0)
  assert_eq(
    proj.diagnostics().iter().filter(d => d.kind() == EmptySpec).count(),
    0,
  )
}

///|
test "intent_projection_to_wire writes the role, the change and the missing artifact text" {
  let ws_id = @app.WorkspaceId::WorkspaceId("urn:mc:ws:demo-11223344")
  let spec_path = @intent.DocumentPath(
    "openspec/changes/add-status/specs/app/gates/spec.md",
  )
  let current = @intent.PacketDocument::standalone(
    @intent.DocumentInput(
      role=RequirementsSpecification(Current),
      title=@intent.IntentTitle("Gates"),
      path=@intent.DocumentPath("openspec/specs/app/gates/spec.md"),
      requirements=[
        @intent.Requirement(
          title=@intent.IntentTitle("Score floor"),
          text="The score SHALL be at least 80.",
        ),
        @intent.Requirement(
          change=Renamed(from=@intent.IntentTitle("Minimum score")),
          title=@intent.IntentTitle("Score limit"),
          text="",
        ),
        @intent.Requirement(
          change=Removed,
          title=@intent.IntentTitle("Old report"),
          text="",
        ),
      ],
    ),
  )
  let projection = @intent.IntentProjection(specs=[current], diagnostics=[
    @intent.IntentDiagnostic(
      kind=MissingArtifact(RequirementsSpecification(Proposed)),
      path=Some(spec_path),
      message="The change has no requirements specification.",
    ),
    @intent.IntentDiagnostic(
      kind=MissingArtifact(RequirementsSpecification(Current)),
      message="The capability has no requirements specification.",
    ),
    @intent.IntentDiagnostic(
      kind=MissingArtifact(Design),
      message="The change has no design.",
    ),
  ])
  let wire = @core.intent_projection_to_wire(ws_id, projection)
  assert_eq(wire.specs[0].role, RequirementsSpecification(Current))
  assert_eq(wire.specs[0].requirements.map(r => r.change), [
    None,
    Some(Renamed(from="Minimum score")),
    Some(Removed),
  ])
  assert_eq(wire.diagnostics.map(d => d.kind), [
    "missing_artifact:Requirements specification (proposed)", "missing_artifact:Requirements specification (current)",
    "missing_artifact:Design",
  ])
}

///|
test "OpenSpecIntentAdapter gives no change and no rename to a current specification" {
  let adapter = @core.OpenSpecIntentAdapter()
  let docs : ReadOnlyArray[(@intent.DocumentPath, String)] = [
    (
      @intent.DocumentPath("openspec/specs/app/gates/spec.md"),
      (
        #|# Gates
        #|
        #|## Requirements
        #|
        #|### Requirement: Score floor
        #|The score SHALL be at least 80.
        #|
        #|## ADDED Requirements
        #|
        #|### Requirement: Hide status
        #|The gate SHALL hide its status.
        #|
        #|## RENAMED Requirements
        #|
        #|- FROM: `### Requirement: Minimum score`
        #|- TO: `### Requirement: Score limit`
        #|
      ),
    ),
  ]
  let proj = adapter.project(workspace_urn="urn:mc:ws:demo-11223344", docs)
  assert_eq(proj.specs().length(), 1)
  assert_eq(
    proj.specs()[0]
    .requirements()
    .iter()
    .map(r => (r.title().as_str(), r.change()))
    .collect(),
    [("Score floor", None), ("Hide status", None)],
  )
}
