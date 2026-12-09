Feature: Extension classifiers in kb validate
  A classifier rule of a rule pack can ask an extension for its facts. The command reads the
  module of the extension one time for a run, and the extension gets one request for each
  document that the rule is in.

  Background:
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-facts]
      file = "extensions/team-facts.wasm"
      """
    And the file "extensions/team-facts.wasm":
      """
      team-facts
      """
    And the file "rules/notes.yaml":
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          extension: team-facts
      rules:
        - name: note-needs-fix
          severity: error
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
      """

  Scenario: Pack with an extension classifier
    Given the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    And the release note "1.5" of the bundle "notes" starts with "Sometimes"
    When I run "mission-control kb validate --format jsonl"
    Then the command reads the content of the file "/w/extensions/team-facts.wasm" 1 times
    And the extension host of the program gets 1 modules
    And the extension gets one classifier request for each of the release notes "PAY-1042, Sometimes"
    And the findings include "error note-needs-fix /releases/1.5.md"
    And the findings do not include "error note-needs-fix /releases/1.4.md"

  Scenario: Pack without an extension classifier
    Given the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    And the file "rules/notes.yaml":
      """
      pack: team-notes
      rules:
        - name: note-needs-fix
          severity: error
          select: { type: Release Note }
          parts: { of: { type: Fix }, min: 1 }
      """
    When I run "mission-control kb validate --format jsonl"
    Then the command reads no content of the file "/w/extensions/team-facts.wasm"
    And the extension host of the program gets no module
    And the extension gets no classifier request
    And the findings include "error note-needs-fix /releases/1.4.md"

  Scenario: Rule of the policy root and five bundles
    Given the bundle "api"
    And the release note "1.0" of the bundle "api" starts with "API-1"
    And the bundle "design"
    And the release note "2.0" of the bundle "design" starts with "DES-2"
    And the bundle "notes"
    And the release note "3.0" of the bundle "notes" starts with "PAY-3"
    And the bundle "ops"
    And the release note "4.0" of the bundle "ops" starts with "OPS-4"
    And the bundle "web"
    And the release note "5.0" of the bundle "web" starts with "WEB-5"
    When I run "mission-control kb validate --format jsonl"
    Then the command reads the content of the file "/w/extensions/team-facts.wasm" 1 times
    And the extension gets one classifier request for each of the release notes "API-1, DES-2, PAY-3, OPS-4, WEB-5"
    And the report has 0 findings of the rule "note-needs-fix"
    And the report has 0 findings of the rule "rego-classifier-failed"

  Scenario: One document that reaches a limit
    Given the bundle "api"
    And the release note "1.0" of the bundle "api" starts with "API-1"
    And the bundle "design"
    And the release note "2.0" of the bundle "design" starts with "DES-2"
    And the bundle "notes"
    And the release note "3.0" of the bundle "notes" starts with "PAY-3"
    And the bundle "ops"
    And the release note "4.0" of the bundle "ops" starts with "OPS-4 instruction-limit"
    And the release note "4.1" of the bundle "ops" starts with "OPS-41"
    And the bundle "web"
    And the release note "5.0" of the bundle "web" starts with "WEB-5"
    When I run "mission-control kb validate --format jsonl"
    Then the report has 1 findings of the rule "rego-classifier-failed"
    And the finding "error rego-classifier-failed /releases/4.0.md" mentions "extension team-facts: the call reached the instruction limit"
    And the report has 1 findings of the rule "note-needs-fix"
    And the findings include "error note-needs-fix /releases/4.0.md"
    And the report has 0 findings of the rule "extension-stopped"
    And the extension gets one classifier request for each of the release notes "API-1, DES-2, PAY-3, OPS-4 instruction-limit, OPS-41, WEB-5"

  # The server makes one rule plan for each bundle, and so does the command for a rule plan
  # that uses an extension: the count of the guest starts from zero for each bundle. The
  # test "Same findings as the command" of `pkgs/server` has the same documents and the
  # same expected numbers.
  Scenario: Same findings as the server for a guest that counts its calls
    Given the file "extensions/team-facts.wasm":
      """
      counting
      """
    And the bundle "design"
    And the release note "d1" of the bundle "design" starts with "First"
    And the release note "d2" of the bundle "design" starts with "Second"
    And the bundle "notes"
    And the release note "n1" of the bundle "notes" starts with "Third"
    And the release note "n2" of the bundle "notes" starts with "Fourth"
    When I run "mission-control kb validate --format jsonl"
    Then the report has 4 findings of the rule "rego-classifier-failed"
    And the finding "error rego-classifier-failed /releases/d1.md" mentions "invalid part key `call-0`"
    And the finding "error rego-classifier-failed /releases/d2.md" mentions "invalid part key `call-1`"
    And the finding "error rego-classifier-failed /releases/n1.md" mentions "invalid part key `call-0`"
    And the finding "error rego-classifier-failed /releases/n2.md" mentions "invalid part key `call-1`"
