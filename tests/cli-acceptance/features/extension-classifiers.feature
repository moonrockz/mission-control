Feature: Extension classifiers in kb validate
  A classifier rule of a rule pack can ask an extension for its facts. The command reads the
  module of the extension one time for a run, and the extension gets one request for each
  document that the rule is in.

  Background:
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]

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

  # These are the files that `scripts/extension-guests.mbtx --smoke-project` writes for the
  # Release workflow, which runs them with a real module and each released program. The
  # steps about standard output are the conditions of that check. A test of the script
  # reads this feature and fails when a file of the project has a different text here.
  Scenario: Project of the release check
    Given the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-facts]
      file = "extensions/team-facts.wasm"
      """
    And the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.4](/releases/1.4.md) - Release 1.4
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "docs/releases/1.4.md":
      """
      ---
      type: Release Note
      title: Release 1.4
      description: Release 1.4
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    And the file "docs/releases/1.5.md":
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      Sometimes no crash on start.
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the exit code is 1
    And the findings include "error note-needs-fix /releases/1.5.md"
    And the report has 1 findings of the rule "note-needs-fix"
    And standard output mentions "\"summary\""
    And standard output does not mention "/releases/1.4.md"
    And standard output does not mention "rego-classifier-failed"
    And standard output does not mention "extension-unavailable"
    And standard output does not mention "extension-stopped"
    And standard output does not mention "rule-pack-invalid"
    And standard output does not mention "config-invalid"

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

  # The test "equal requests in an equal order for two bundles" of `pkgs/server` has the same
  # two requests for the server. A test of `pkgs/server` reads the steps of this scenario and
  # fails when they are different from the values of the server tests.
  Scenario: Two bundles
    Given the bundle "design"
    And the release note "2.0" of the bundle "design" starts with "DES-2"
    And the bundle "notes"
    And the release note "3.0" of the bundle "notes" starts with "PAY-3"
    When I run "mission-control kb validate --format jsonl"
    Then the extension gets the classifier requests:
      """
      {"classifier":"release-note-fixes","view":{"lines":[{"end":3,"number":1,"start":0,"text":"---"},{"end":22,"number":2,"start":4,"text":"type: Release Note"},{"end":37,"number":3,"start":23,"text":"title: Release"},{"end":60,"number":4,"start":38,"text":"description: A release"},{"end":64,"number":5,"start":61,"text":"---"},{"end":73,"number":6,"part":"0","start":65,"text":"## Fixes"},{"end":74,"number":7,"part":"0","start":74,"text":""},{"end":99,"number":8,"part":"0.0","start":75,"text":"DES-2 No crash on start."}],"parts":[{"end":100,"facts":{},"first_line":6,"key":"0","kind":"section","last_line":8,"level":2,"start":65,"title":"Fixes"},{"end":99,"facts":{},"first_line":8,"key":"0.0","kind":"paragraph","last_line":8,"parent":"0","start":75}],"ranges":[],"resource":{"facts":{"description":["A release"],"title":["Release"],"type":["Release Note"]}}}}
      {"classifier":"release-note-fixes","view":{"lines":[{"end":3,"number":1,"start":0,"text":"---"},{"end":22,"number":2,"start":4,"text":"type: Release Note"},{"end":37,"number":3,"start":23,"text":"title: Release"},{"end":60,"number":4,"start":38,"text":"description: A release"},{"end":64,"number":5,"start":61,"text":"---"},{"end":73,"number":6,"part":"0","start":65,"text":"## Fixes"},{"end":74,"number":7,"part":"0","start":74,"text":""},{"end":99,"number":8,"part":"0.0","start":75,"text":"PAY-3 No crash on start."}],"parts":[{"end":100,"facts":{},"first_line":6,"key":"0","kind":"section","last_line":8,"level":2,"start":65,"title":"Fixes"},{"end":99,"facts":{},"first_line":8,"key":"0.0","kind":"paragraph","last_line":8,"parent":"0","start":75}],"ranges":[],"resource":{"facts":{"description":["A release"],"title":["Release"],"type":["Release Note"]}}}}
      """

  # The server makes one rule plan for each bundle, and so does the command for a rule plan
  # that uses an extension: the count of the guest starts from zero for each bundle. The
  # test "Same findings as the command" of `pkgs/server` has the same documents and the
  # same expected numbers, and a test of `pkgs/server` reads the steps of this scenario.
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
    And the finding "error rego-classifier-failed /releases/d1.md" has the message "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-0`"
    And the finding "error rego-classifier-failed /releases/d2.md" has the message "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-1`"
    And the finding "error rego-classifier-failed /releases/n1.md" has the message "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-0`"
    And the finding "error rego-classifier-failed /releases/n2.md" has the message "release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-1`"

  # The scenarios of `kb rules test` (the change `run-extensions-in-rule-tests`). Each test
  # case gets new call ports, so the count of a guest starts from zero in each test case.
  Scenario: Test case of an extension classifier in kb rules test
    Given the file "rules/notes.yaml":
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
      tests:
        - fixture: fixtures/notes
          expect:
            - { rule: note-needs-fix, path: /releases/1.5.md }
      """
    And the bundle "rules/fixtures/notes/notes"
    And the release note "1.4" of the bundle "rules/fixtures/notes/notes" starts with "PAY-1042"
    And the release note "1.5" of the bundle "rules/fixtures/notes/notes" starts with "Sometimes"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/notes.yaml fixtures/notes"
    And the command reads the content of the file "/w/extensions/team-facts.wasm" 1 times
    And the extension gets one classifier request for each of the release notes "PAY-1042, Sometimes"

  Scenario: Guest that counts its calls in two test cases of kb rules test
    Given the file "extensions/team-facts.wasm":
      """
      counting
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
      tests:
        - fixture: fixtures/notes
          expect: []
        - fixture: fixtures/notes
          expect: []
      """
    And the bundle "rules/fixtures/notes/notes"
    And the release note "1.4" of the bundle "rules/fixtures/notes/notes" starts with "PAY-1042"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 1
    And standard output has 2 lines "fail rules/notes.yaml fixtures/notes"
    And standard output has 2 lines "  error: release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-0`"
    And standard output has 0 lines that start with "  error: release-note-fixes in rules/notes.yaml: extension team-facts: invalid part key `call-1`"