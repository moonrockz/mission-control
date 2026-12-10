Feature: Extension checks in kb validate
  A rule of a rule pack can ask an extension for its findings. The command reads the module
  of the extension one time for a run, and the extension gets one request for each document
  that the rule selects.

  Background:
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the file "extensions/team-checks.wasm":
      """
      team-checks
      """
    And the file "rules/notes.yaml":
      """
      pack: team-notes
      classify:
        - name: release-note-fixes
          in: { type: Release Note }
          match: { kind: paragraph }
          assert: { type: Fix }
      rules:
        - name: release-note-fix-has-ticket
          severity: warn
          weight: "8"
          select: { type: Release Note, part: { type: Fix } }
          extension: team-checks
      """

  Scenario: Pack with an extension check
    Given the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    And the release note "1.5" of the bundle "notes" starts with "Sometimes"
    And the release note "1.6" of the bundle "notes" starts with "PAY-2000"
    When I run "mission-control kb validate --format jsonl"
    Then the command reads the content of the file "/w/extensions/team-checks.wasm" 1 times
    And the extension host of the program gets 1 modules
    And the extension gets one check request for each of the release notes "PAY-1042, Sometimes, PAY-2000"
    And the report has 2 findings of the rule "release-note-fix-has-ticket"
    And the finding "warn release-note-fix-has-ticket /releases/1.4.md" has the message "PAY-1042 is still open"
    And the finding "warn release-note-fix-has-ticket /releases/1.4.md" has the hint "Close the ticket or move the fix."
    And the finding "warn release-note-fix-has-ticket /releases/1.4.md" has the line 8
    And the finding "warn release-note-fix-has-ticket /releases/1.5.md" has the message "the fix names no ticket"
    And the report has 0 findings of the rule "extension-unavailable"
    And the report has 0 findings of the rule "rule-pack-invalid"

  Scenario: Pack without an extension check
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
    Then the command reads no content of the file "/w/extensions/team-checks.wasm"
    And the extension host of the program gets no module
    And the extension gets no check request
    And the findings include "error note-needs-fix /releases/1.4.md"

  # The command makes one rule plan for each bundle, and the rule of the policy root is in
  # each of them. The scope of a plan keeps the calls to the documents of its bundle, so a
  # document costs one request, and the finding of a failed call is in the result one time.
  Scenario: Rule of the policy root and five bundles
    Given the bundle "api"
    And the release note "1.0" of the bundle "api" starts with "API-1"
    And the bundle "design"
    And the release note "2.0" of the bundle "design" starts with "DES-2"
    And the bundle "notes"
    And the release note "3.0" of the bundle "notes" starts with "PAY-1042"
    And the bundle "ops"
    And the release note "4.0" of the bundle "ops" starts with "OPS-4 instruction-limit"
    And the release note "4.1" of the bundle "ops" starts with "Sometimes"
    And the bundle "web"
    And the release note "5.0" of the bundle "web" starts with "WEB-5"
    When I run "mission-control kb validate --format jsonl"
    Then the command reads the content of the file "/w/extensions/team-checks.wasm" 1 times
    And the extension gets one check request for each of the release notes "API-1, DES-2, PAY-1042, OPS-4 instruction-limit, Sometimes, WEB-5"
    And the report has 3 findings of the rule "release-note-fix-has-ticket"
    And the finding "error release-note-fix-has-ticket rules/notes.yaml" has the message "/releases/4.0.md in the bundle ops: extension team-checks: the call reached the instruction limit"
    And the finding "warn release-note-fix-has-ticket /releases/3.0.md" has the message "PAY-1042 is still open"
    And the finding "warn release-note-fix-has-ticket /releases/4.1.md" has the message "the fix names no ticket"
    And the report has 0 findings of the rule "extension-stopped"

  # The server makes one rule plan for each bundle, and so does the command: the count of the
  # guest starts from zero for each bundle.
  Scenario: Guest that counts its calls in two bundles
    Given the file "extensions/team-checks.wasm":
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
    Then the report has 4 findings of the rule "release-note-fix-has-ticket"
    And the finding "warn release-note-fix-has-ticket /releases/d1.md" has the message "call 0"
    And the finding "warn release-note-fix-has-ticket /releases/d2.md" has the message "call 1"
    And the finding "warn release-note-fix-has-ticket /releases/n1.md" has the message "call 0"
    And the finding "warn release-note-fix-has-ticket /releases/n2.md" has the message "call 1"

  # The permit is `allow`, and the program has a host. So only the rule plan decides: a
  # rule that the configuration turns off is no use of its extension, and the command
  # reads no content of the module file.
  Scenario: Rule that the configuration turns off
    Given the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]
      disable = ["release-note-fix-has-ticket"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    When I run "mission-control kb validate --format jsonl"
    Then the command reads no content of the file "/w/extensions/team-checks.wasm"
    And the extension host of the program gets no module
    And the extension gets no check request
    And the report has 0 findings of the rule "release-note-fix-has-ticket"
    And the report has 0 findings of the rule "extension-unavailable"

  Scenario: Rule that the configuration turns off, in a program without the permit
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "deny"
    And the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]
      disable = ["release-note-fix-has-ticket"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    When I run "mission-control kb validate --format jsonl"
    Then the extension gets no check request
    And the report has 0 findings of the rule "release-note-fix-has-ticket"
    And the report has 0 findings of the rule "extension-unavailable"

  Scenario: Active rule in a program without the permit
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "deny"
    And the bundle "notes"
    And the release note "1.4" of the bundle "notes" starts with "PAY-1042"
    When I run "mission-control kb validate --format jsonl"
    Then the extension gets no check request
    And the report has 0 findings of the rule "release-note-fix-has-ticket"
    And the report has 1 findings of the rule "extension-unavailable"
