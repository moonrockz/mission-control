Feature: JSONL output
  Every command writes one JSON record on each line of standard output in JSONL
  mode, with the semantic version of the record type and one record key.

  Background:
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [A](/a.md) - A
      """
    And the file "docs/a.md":
      """
      ---
      type: Note
      title: A
      description: A
      ---
      See [gone](/gone.md).
      """

  Scenario: Unknown format
    When I run "mission-control kb validate docs --format xml"
    Then the exit code is 2
    And standard error mentions "xml"

  Scenario: Finding line
    When I run "mission-control kb validate docs --format jsonl"
    Then each line has the key v and one record key

  Scenario: First version
    When I run "mission-control kb validate docs --format jsonl"
    Then the "finding" records have the version "0.1.0"
    And the "summary" records have the version "0.1.0"

  Scenario: Summary is last
    When I run "mission-control kb validate docs --format jsonl"
    Then the last line is a "summary" record

  Scenario: Unreadable configuration
    Given the file "mission-control.yaml":
      """
      kb: [unclosed
      """
    When I run "mission-control config show --format jsonl"
    Then the last line is a "error" record
    And the exit code is 1

  Scenario: Two record type keys
    Given standard input:
      """
      {"v":"0.1.0","finding":{},"summary":{}}
      """
    When I run "mission-control kb validate --stdin"
    Then the exit code is 2
    And standard error mentions "line 1"
    And standard error mentions "summary"

  Scenario: Old delivery line on standard input
    Given standard input:
      """
      {"v":"0.1.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[],"size":{"commits":0,"requirement_lines":0,"delivery_lines":0,"commits_after_delivery":0,"requirement_lines_after_delivery":0},"last_commit_at":"2025-12-03T10:11:12.345Z","pull_request":"NotOpen"}}
      """
    When I run "mission-control kb validate --stdin"
    Then the exit code is 2
    And standard error mentions "line 1"
    And standard error mentions "kind"

  Scenario: Old product line on standard input
    Given standard input:
      """
      {"v":"0.1.0","product":{"project":"urn:mc:proj:demo-01234567","workspace":"urn:mc:ws:demo-01234567","kind":"Component","title":"payments-api","description":"","bundle_label":"kb/pay","document_path":"/component.md","member_products":[],"attributes":[],"charter":{"status":"missing"},"requirements":[],"connections":[],"components":[],"problem_count":0}}
      """
    When I run "mission-control kb validate --stdin"
    Then the exit code is 2
    And standard error mentions "line 1"
    And standard error mentions "charter"

  Scenario: Text mode writes no records
    When I run "mission-control kb validate docs"
    Then standard output has the line "0 errors, 1 warnings, 0 info in 2 documents: the check passes"
