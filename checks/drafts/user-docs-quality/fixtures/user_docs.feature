Feature: User documentation quality scoring

  Scenario: Clean guide with summary frontmatter and visual variety scores grade A
    Given a Markdown document "guide.md" with:
      """
      ---
      title: Quickstart Guide
      summary: Install the CLI and verify your first bundle in two minutes.
      ---
      # Quickstart Guide

      Install the tool and run your first check.

      ## Install

      1. Install with mise.
      2. Confirm the version.

      ```shell
      mission-control version
      ```

      > [!TIP]
      > Pin versions in `.config/mise/config.toml`.

      ## Common flags

      | Flag | Purpose |
      | --- | --- |
      | `--strict` | Fail on warnings |
      """
    When the document is analyzed
    Then the score is 100
    And the grade is "A"
    And there are no findings

  Scenario: Four-backtick fence wraps inner three-backtick example cleanly
    Given a Markdown document "nested.md" with:
      """
      ---
      title: Nested Fences
      summary: Show how to document Markdown code fences cleanly.
      ---
      # Nested Fences

      Wrap inner code fences with four backticks, and note that inline code like `![](example.png)` is ignored:

      ````text
      ```moonbit notest
      let version = "1.0.0"
      ```
      ````
      """
    When the document is analyzed
    Then the score is 100
    And there are no findings

  Scenario: Nested mermaid inside a four-backtick fence counts only as code-block
    Given a Markdown document "nested-mermaid.md" with:
      """
      ---
      title: Nested Diagram Example
      description: Demonstrates a four-backtick code block wrapping a three-backtick mermaid snippet.
      ---
      # Nested Diagram Example

      This page uses sections and short paragraphs to stay readable, while including only one outer visual element: a four-backtick Markdown code fence that quotes a three-backtick mermaid block inside it.

      ## Why four backticks matter

      When you document Markdown examples inside Markdown pages, wrap the inner fence with four backticks so parsers treat the inner fence as literal text rather than an active diagram block.

      This ensures the outer block counts as a single code block rather than both a code block and a diagram.

      ````markdown
      ```mermaid
      flowchart LR
        A --> B
      ```
      ````

      ## Keeping visual variety balanced

      A long page over three hundred and fifty body words should still mix at least two distinct visual or structural kinds, such as combining code blocks with a summary table, a bulleted list, or a callout note.

      Adding a second structural element helps readers scan the key takeaways without needing to read every paragraph from start to finish.

      When a page relies on only one kind of visual block across hundreds of words, eyes still encounter a repetitive rhythm between paragraphs.

      ## Checking the result

      Run the user documentation rules against the page after drafting to see whether visual variety meets the rubric threshold.

      If the check flags low visual variety, convert an inline enumeration into a bulleted list or summarize key parameters in a compact table.

      Small structural upgrades make long explanatory pages far easier to skim on a second visit.

      ## Next steps

      Review the readability guidelines for examples of how tables, lists, callouts, and diagrams complement each other on user guides.

      Consistent structure across every page in a documentation set builds reader trust and speeds up onboarding for new contributors.

      Verify every edited page with both the OKF rule pack and the draft factory check before opening a pull request so that scores stay aligned across tools.

      ## Maintenance notes

      When a documentation page grows over time, revisit its outline during each release cycle to ensure every section stays short, focused, and easy to scan for returning readers who are looking for one specific answer.

      Keep code examples aligned with the latest released syntax and make sure any nested Markdown snippets use matching fence lengths so static site generators and automated linters parse them identically across platforms.
      """
    When the document is analyzed
    Then the score is 90
    And findings include rule "user-docs-low-visual-variety"

  Scenario: Wall of text triggers all four readability rules
    Given a Markdown document "dense.md" with:
      """
      ---
      title: Dense Guide
      description: Unbroken prose with no sections or visual breaks.
      ---
      # Dense Guide

      This opening paragraph keeps going far past the hundred word readability limit because it tries to explain every single concept, option, configuration file, runtime flag, caching rule, network retry, permission check, diagnostic message, logging level, output schema, extension contract, migration note, compatibility matrix, and troubleshooting hint inside one uninterrupted block of prose without ever pausing for a heading, a bulleted list, a comparison table, a callout note, a diagram, or a code example, forcing every busy reader to hunt line by line through a heavy gray block of words until their eyes lose track of where the actual task begins and ends and why they opened this page in the first place.

      This second paragraph continues the unbroken prose run with more narrative text about how the system stores configuration files across workspaces and environments without offering a table or command example for the reader to scan quickly.

      This third paragraph adds still more unbroken explanation about background services, sockets, ports, startup order, shutdown signals, and log rotation so that the prose run grows even denser and harder to skim under time pressure.

      This fourth consecutive paragraph pushes the run past three unbroken paragraphs while still offering zero lists, zero tables, zero code blocks, zero callouts, zero diagrams, and zero images across the entire document.

      This fifth paragraph keeps talking in uninterrupted narrative prose about deployment pipelines, release artifacts, version numbers, environment flags, backup schedules, and upgrade windows without presenting any structured checklist or visual cue for the reader.

      This sixth paragraph explains error handling, audit logs, workspace locks, cache invalidation, and diagnostics in even more plain narrative sentences so that the document crosses well past three hundred and fifty total body words with zero structural variety and zero section headings below the title.

      This seventh paragraph continues describing team workflows, branching models, review checklists, release tagging, artifact verification, and rollback procedures in plain prose without adding any bulleted list, numbered checklist, summary table, admonition callout, diagram, or code snippet for the reader to scan.

      This eighth paragraph finishes the unstructured narrative by discussing telemetry toggles, offline mode, proxy certificates, local caches, environment overrides, and plugin discovery in one more continuous prose block so the page is unmistakably over three hundred and fifty body words.
      """
    When the document is analyzed
    Then the score is 62
    And the grade is "D"
    And findings include rule "user-docs-missing-sections"
    And findings include rule "user-docs-long-paragraph"
    And findings include rule "user-docs-unbroken-prose-run"
    And findings include rule "user-docs-low-visual-variety"

  Scenario: Missing orientation, heading skips, unlabeled fence, and image without alt text
    Given a Markdown document "defects.md" with:
      """
      ---
      title: Broken Page
      ---
      # Broken Page

      # Second Title

      #### Skipped Level

      ```
      echo "no lang"
      ```

      ![](diagram.png)
      """
    When the document is analyzed
    Then findings include rule "user-docs-missing-orientation"
    And findings include rule "user-docs-heading-hierarchy"
    And findings include rule "user-docs-unlabeled-code-fence"
    And findings include rule "user-docs-image-missing-alt"
    And the error count is 1

  Scenario: Frontmatterless page requires both H1 and opening lead-in paragraph
    Given a Markdown document "bare.md" with:
      """
      # Bare Title

      ## First Section

      Some text after the first section.
      """
    When the document is analyzed
    Then findings include rule "user-docs-missing-orientation"

  Scenario: CRLF line endings produce the same score as LF
    Given a Markdown document "crlf.md" using CRLF with:
      """
      ---
      title: Windows Guide
      summary: Verify CRLF line endings work cleanly.
      ---
      # Windows Guide

      Short intro paragraph.

      ## Setup

      - Step one
      - Step two

      ```powershell
      mission-control version
      ```
      """
    When the document is analyzed
    Then the score is 100
    And there are no findings

  Scenario: UI guide without screenshots is flagged
    Given a Markdown document "ui-guide.md" with:
      """
      ---
      title: Workspace UI Guide
      summary: Navigate the sidebar, top bar, command palette, and dialog controls.
      ---
      # Workspace UI Guide

      Open the web UI and use the sidebar, top bar, command palette, and modal dialog to manage projects.

      ## Navigation landmarks

      - Use the sidebar to pick a project.
      - Open the command palette from the top bar button.
      """
    When the document is analyzed
    Then the score is 90
    And findings include rule "user-docs-ui-needs-screenshots"

  Scenario: UI guide with orientation screenshot passes
    Given a Markdown document "ui-with-shot.md" with:
      """
      ---
      title: Workspace UI Guide
      summary: Navigate the sidebar, top bar, command palette, and dialog controls.
      ---
      # Workspace UI Guide

      ![Mission Control workspace showing the icon strip, project sidebar, and main area](/assets/app-light.png)

      Open the web UI and use the sidebar, top bar, command palette, and modal dialog to manage projects.

      ## Navigation landmarks

      - Use the sidebar to pick a project.
      - Open the command palette from the top bar button.
      """
    When the document is analyzed
    Then the score is 100
    And there are no findings

  Scenario: Architecture doc opts out of UI screenshot heuristic with has_ui false
    Given a Markdown document "ui-arch.md" with:
      """
      ---
      title: UI Architecture Notes
      summary: Explains internal layout layers without guiding end-user clicks.
      has_ui: false
      ---
      # UI Architecture Notes

      The web UI separates the sidebar, top bar, command palette, drawer, and dialog state into pure state transitions.
      """
    When the document is analyzed
    Then the score is 100
    And there are no findings

  Scenario: Graduated density rules catch moderate prose runs, dense bullet walls, and heavy unanchored spans
    Given a Markdown document "heavy-guide.md" with:
      """
      ---
      title: Heavy Specification Guide
      summary: Passes coarse structural rules while hiding walls of text behind long bullets and long unanchored stretches.
      ---
      # Heavy Specification Guide

      Trace explicit dependencies across local folders without modifying your workspace.

      ## Quick lookup

      | Field | Interpretation |
      | --- | --- |
      | `depends-on` | Explicit prerequisite edge followed in reverse during queries. |
      | `source` | Display reference pointing back to the defining document. |

      ```sh
      tool impact workspace concept --dictionary suite=../suite/dictionary
      ```

      ## Working with external folders

      Keep the default layout when one team owns every definition and requirement in a single checkout. When another team maintains shared vocabulary or product requirements in a separate repository, pass each folder explicitly on the command line so you avoid duplicating files or maintaining fragile symbolic links across local clones during day-to-day maintenance.

      Relative paths resolve from your current working directory, and every selected folder contributes all matching files to the in-memory graph before any traversal begins. If two folders define conflicting preferred labels or descriptions for the same identifier in the same language, the query stops and reports the exact conflict rather than silently picking one winner over the other.

      Remember to keep saved forecast history outside every selected input folder so repeated inspection runs never alter the baseline digest or leave unexpected files inside version-controlled source trees. Moving a checkout to another parent directory keeps the same logical paths and baseline digest as long as you keep the same folder name on subsequent commands.

      ## Detailed output contract

      - `baseline` is a SHA-256 digest of the relative names and bytes of all contributing input files, each prefixed by a four-byte big-endian length so the loader reads dictionary files first, then graph files, then requirement maps and their linked documents in relative path order while keeping unrelated Markdown files out of the digest and rejecting any concurrent modification detected on a second read.
      - Each report begins with the queried concept and lists every reachable dependent using a breadth-first traversal that picks one deterministic shortest path by sorting competing edges on subject, predicate, and source file before emitting steps from prerequisite to dependent.
      - Mapped subjects include trace metadata describing whether the node represents a requirement, a planned check, or an implementation claim along with the revision identifier, evidence reference, and stated limits recorded in the source document.
      - Coverage counts distinct publishing routes inside the selected scope, including the root when applicable, so a failing observation increases the observed count while leaving the passing count unchanged and an absent observation stays unknown.
      - Comparison differences list both root identifiers and every reachable subject unique to each scope, remaining null for single-concept queries while workspace gaps collect every unresolved dependency across the entire loaded graph.

      ## Additional constraints and lifecycle rules

      Keep your local declarations trustworthy because the offline reader accepts assertions from the workspace without authenticating producers or verifying external file contents behind source links. Every input file is loaded directly into memory, and no network requests are made to resolve identifiers or fetch remote schemas while evaluating a query.

      When a document moves or a heading changes, its generated workspace identifier changes with it. Update any saved references or rerun your planning comparison against the new revision before relying on earlier applicability assessments, because stale identifiers no longer match the updated graph nodes during reassessment.

      Reopening an older history archive created before scorecards or applicability checks existed returns empty assessment lists for those earlier forecasts so historical conclusions are never fabricated retroactively. Teams comparing forecasts across tool upgrades should review the baseline digest alongside each saved version to verify which inputs changed between runs.

      ### Automation and exit status

      For automation scripts, pass `--json` as the final argument after all positional arguments and folder selections so downstream tooling can parse structured output cleanly. Standard output carries the formatted report while standard error carries argument, lookup, and input validation failures without mixing diagnostics into machine-readable payloads.

      A successful query always exits with status zero even when workspace gaps exist so pipelines can inspect open gaps explicitly. Unreadable files or malformed inputs exit with status one, while unknown flags, ambiguous labels, and missing subjects exit with status two so callers can distinguish broken inputs from command-line mistakes.

      Teams integrating offline queries into continuous verification should archive the JSON payload alongside the baseline digest so reviewers can compare route counts, open responsibility gaps, and trace metadata across consecutive revisions without re-running queries against older working copies or reconstructing transient terminal logs after a build completes.
      """
    When the document is analyzed
    Then the score is 76
    And the grade is "C"
    And findings include rule "user-docs-prose-run-moderate"
    And findings include rule "user-docs-long-list-item"
    And findings include rule "user-docs-dense-list-run"
    And findings include rule "user-docs-visual-pacing-heavy"

  Scenario: Moderate unanchored text span triggers only the moderate visual-pacing tier
    Given a Markdown document "moderate-pacing.md" with:
      """
      ---
      title: Moderate Visual Pacing Guide
      summary: Demonstrates a 401-650 word stretch without a table, code block, callout, diagram, or image.
      ---
      # Moderate Visual Pacing Guide

      This guide begins with one short example and then continues through several sections of plain prose and short bullets without another visual anchor.

      ```sh
      tool status workspace
      ```

      ## Workspace discovery

      When you launch a query against a local folder, the tool locates every dictionary file and every impact file beneath the standard configuration directory before building the in-memory graph.

      Unrelated notes, drafts, and temporary scratch folders stay out of the baseline calculation so routine editing elsewhere in the repository never invalidates a clean comparison.

      ## Resolving conflicts

      - Keep names unique across checkouts so paths remain predictable.
      - Use stable identifiers when two concepts share a common display name.
      - Check the error output for the exact file path and line number.

      If two definitions disagree in the same language, resolve the conflict in the owning dictionary before rerunning the comparison across workspaces.

      ## Baseline stability

      Moving a checkout to another parent directory preserves every logical document identity as long as you keep the same folder name on the command line.

      Changing the order of folder options also preserves the baseline because inputs are sorted deterministically before hashing their names and contents.

      Renaming a source file or changing a heading that a requirement map targets updates the generated identifier and marks earlier references for reassessment.

      ## Review boundaries

      Offline checks trace explicit relationships recorded in your workspace. They never infer missing edges from free-form prose, contact remote services, or authenticate external producers.

      Use separate commands when you want to save a comparison snapshot, inspect an open responsibility gap, or compare a saved forecast against newer test results.

      ## Sharing across repositories

      Teams often keep product requirements in one repository and service code in another. Point the command at each local checkout so you can inspect cross-repository dependencies without duplicating files.

      Keep history folders outside all input trees so repeated reassessments never alter the baseline digest or pollute version control with temporary snapshots.

      ## Preparing for automation

      For scripts and continuous integration jobs, request structured output so downstream steps can inspect gaps, route counts, and exit codes reliably without scraping terminal text.

      Always verify the exit status before trusting downstream artifacts, because an unreadable workspace exits differently from an unknown concept label or an ambiguous lookup.

      ## Closing notes

      Review the generated gaps with the responsible team before turning an exploratory comparison into a formal change proposal or release gate. Recording who owns each unresolved check keeps follow-up work visible when priorities shift across sprints.

      When new verification evidence arrives later, rerun the comparison against the updated workspace so every reviewer can see which earlier assessments still apply and which gaps remain open before release.

      If a team expands this workspace with additional repositories over time, keep folder names stable across developer machines and automated runners so baseline digests stay comparable across environments.
      """
    When the document is analyzed
    Then the score is 95
    And the grade is "A"
    And findings include rule "user-docs-visual-pacing-moderate"
