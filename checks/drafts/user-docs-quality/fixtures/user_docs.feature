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

      The web UI separates the sidebar, top bar, command palette, drawer, and dialog state into pure transitions.
      """
    When the document is analyzed
    Then the score is 100
    And there are no findings
