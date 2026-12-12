Feature: OpenSpec intent projection from ResourceView
  `list_workspace_intent` projects requirements, scenarios, tasks, and
  diagnostics from the OpenSpec profile's structured view (ADP-1).

  Scenario: Lowercase delta section heading
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/changes/c/proposal.md" contains:
      """
      # Demo Change

      Summary text.
      """
    And the intent file "/code/demo/openspec/changes/c/specs/a/spec.md" contains:
      """
      ## added requirements

      ### Requirement: Score floor
      The gate SHALL enforce the score floor.
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the change "c" has the proposed requirements specification "openspec/changes/c/specs/a/spec.md" with 1 requirement
    And requirement 0 of that specification has the change "Added" and the title "Score floor"

  Scenario: Requirement heading in a fenced code block
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/changes/c/proposal.md" contains:
      """
      # Demo Change

      Summary text.
      """
    And the intent file "/code/demo/openspec/changes/c/specs/a/spec.md" contains:
      """
      ## ADDED Requirements

      ```markdown
      ### Requirement: Example
      The example SHALL be ignored.
      ```

      ### Requirement: Real
      The system SHALL work.
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the change "c" has the proposed requirements specification "openspec/changes/c/specs/a/spec.md" with 1 requirement
    And requirement 0 of that specification has the change "Added" and the title "Real"

  Scenario: Task with a star mark
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/changes/c/proposal.md" contains:
      """
      # Demo Change

      Summary text.
      """
    And the intent file "/code/demo/openspec/changes/c/tasks.md" contains:
      """
      ## 1. Tasks

      * [x] 2.1 Add the module
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the change "c" has tasks document with 1 task
    And task 0 has code "2.1", label "Add the module", and completed "true"

  Scenario: Proposed specification with only renames gives one renamed requirement and no EmptySpec diagnostic
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/changes/c/proposal.md" contains:
      """
      # Demo Change

      Summary text.
      """
    And the intent file "/code/demo/openspec/changes/c/specs/a/spec.md" contains:
      """
      ## RENAMED Requirements

      - FROM: `### Requirement: Legacy export`
      - TO: `### Requirement: New export`
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the change "c" has the proposed requirements specification "openspec/changes/c/specs/a/spec.md" with 1 requirement
    And requirement 0 of that specification is renamed from "Legacy export" to "New export"
    And the intent projection has 0 "empty_spec" diagnostics

  Scenario: Rename after a modified requirement
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/changes/c/proposal.md" contains:
      """
      # Demo Change

      Summary text.
      """
    And the intent file "/code/demo/openspec/changes/c/specs/a/spec.md" contains:
      """
      ## MODIFIED Requirements

      ### Requirement: Gate report
      The gate SHALL write a report.

      ## RENAMED Requirements

      - FROM: `### Requirement: Minimum score`
      - TO: `### Requirement: Score floor`
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the change "c" has the proposed requirements specification "openspec/changes/c/specs/a/spec.md" with 2 requirements
    And requirement 0 of that specification has the change "Modified" and the title "Gate report"
    And requirement 1 of that specification is renamed from "Minimum score" to "Score floor"

  Scenario: Requirement of a main specification has no change
    Given an intent workspace at "/code/demo"
    And the intent file "/code/demo/openspec/specs/app/gates/spec.md" contains:
      """
      # Gates

      ## Requirements

      ### Requirement: Score floor
      The gate SHALL enforce the score floor.
      """
    When `list_workspace_intent` runs for "/code/demo"
    Then the current requirements specification "openspec/specs/app/gates/spec.md" has 1 requirement
    And requirement 0 of that specification has no change and the title "Score floor"
