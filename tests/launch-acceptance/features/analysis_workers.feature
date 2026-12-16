Feature: Analysis workers keep the hub responsive
  Large workspace analysis runs in a supervised child worker process so hub RPCs stay
  responsive, warm reloads reuse the same worker, and stopping the server leaves no
  orphan worker processes behind.

  Scenario: Large workspace analysis keeps the hub responsive and leaves no orphan worker
    Given a large synthetic workspace "/big"
    And the project "/big"
    When the view "board" connects
    And the view "other" connects
    And the view "board" loads the board for "/big" while the view "other" polls the hub every 100 ms
    Then the hub stayed responsive without disconnecting
    When the view "board" reloads the warm board for "/big"
    Then the server log shows one reused worker for the default instance
    And the view "board" sees the same worker PID in Activity
    When a user runs "mission-control stop"
    Then the command exits with 0
    And no analysis worker process remains running

  # The list of the problems of a workspace comes from the analysis worker of the real
  # command. The server test "Worker and in-process executor agree on
  # list_workspace_problems" gives the same files to the executor without workers and to
  # the worker loop, and compares the two replies. This scenario expects the same problems
  # from the worker process of the command.
  Scenario: Worker and in-process executor agree on list_workspace_problems
    Given the project "/main"
    And the file "/main/mission-control.toml" with the lines:
      """
      [kb.severity]
      link-brokn = "warn"
      """
    And the file "/main/openspec/changes/add-status/proposal.md" with the lines:
      """
      # Add status

      ## Why

      Show the workflow state.

      ## What Changes

      - Status.
      """
    And the file "/main/openspec/changes/add-status/specs/status/spec.md" with the lines:
      """
      # Spec Delta

      ## Purpose

      Show the status of a workflow.

      ## ADDED Requirements

      ### Requirement: Status
      WHEN a user opens a change, the server SHALL show the status of its workflow.

      The server SHALL show the status as text.

      Status display SHALL show the value.

      #### Scenario: One
      - **WHEN** a user opens the change
      - **THEN** the server shows the status
      """
    And the file "/main/kb/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      ---
      # Notes

      * [Term](term.md) - A term of the notes.
      """
    And the file "/main/kb/term.md" with the lines:
      """
      ---
      type: Concept
      title: Term
      description: A term of the notes.
      ---
      # Term

      A term of the notes.
      """
    And the file "/main/kb/glossary.ttl" with the lines:
      """
      @prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      @prefix owl: <http://www.w3.org/2002/07/owl#> .
      @prefix ex: <https://example.org/dict/> .
      ex:workflow-status a skos:Concept ;
        skos:prefLabel "workflow status" ;
        skos:definition "The state of a workflow." .
      ex:workflow-state a skos:Concept ;
        skos:prefLabel "workflow state" ;
        owl:deprecated true ;
        skos:related ex:workflow-status .
      """
    When the view "board" connects
    And the view "board" lists the problems of the project "/main"
    Then the problem list has "error rule-plan mission-control.toml"
    And the problem list has "warning term-audit openspec/changes/add-status/proposal.md"
    And the problem list has "warning openspec-requirement-not-ears openspec/changes/add-status/specs/status/spec.md:14"
    And the problem list has no problem of the rule "validation-config-unknown-rule"
    And the problem list has no problem of the rule "dictionary-deprecated-synonym"
    And the problem list counts 1 error
    And the view "board" gets the same problem list of the project "/main" again
