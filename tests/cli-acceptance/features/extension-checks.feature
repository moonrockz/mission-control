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

  # The scenarios of `kb rules test` (the change `run-extensions-in-rule-tests`). A test case
  # runs the pack alone with the extensions of `kb validate`, and gets new call ports.
  Scenario: Test case of an extension check in kb rules test
    Given the file "rules/notes.yaml":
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
      tests:
        - fixture: fixtures/open-ticket
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
      """
    And the bundle "rules/fixtures/open-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/open-ticket/notes" starts with "PAY-1042"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/notes.yaml fixtures/open-ticket"
    And the extension gets one check request for each of the release notes "PAY-1042"

  Scenario: Two test cases and one module in kb rules test
    Given the file "rules/notes.yaml":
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
      tests:
        - fixture: fixtures/open-ticket
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
        - fixture: fixtures/closed-ticket
          expect: []
      """
    And the bundle "rules/fixtures/open-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/open-ticket/notes" starts with "PAY-1042"
    And the bundle "rules/fixtures/closed-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/closed-ticket/notes" starts with "PAY-2000"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/notes.yaml fixtures/open-ticket"
    And standard output has the line "pass rules/notes.yaml fixtures/closed-ticket"
    And the command reads the content of the file "/w/extensions/team-checks.wasm" 1 times
    And the extension host of the program gets 2 modules

  Scenario: Pack without an extension in kb rules test
    Given the file "rules/decisions.yaml":
      """
      pack: decisions
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/a
          expect:
            - { rule: decision-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/a/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/a/a.md":
      """
      ---
      type: Decision
      ---
      """
    When I run "mission-control kb rules test rules/decisions.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/decisions.yaml fixtures/a"
    And the command reads no content of the file "/w/extensions/team-checks.wasm"
    And the extension host of the program gets no module

  Scenario: Rule that the configuration turns off, in kb rules test
    Given the file "mission-control.toml":
      """
      [kb]
      use = ["rules/notes.yaml"]
      disable = ["release-note-fix-has-ticket"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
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
      tests:
        - fixture: fixtures/open-ticket
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
      """
    And the bundle "rules/fixtures/open-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/open-ticket/notes" starts with "PAY-1042"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/notes.yaml fixtures/open-ticket"
    And the command reads the content of the file "/w/extensions/team-checks.wasm" 1 times

  Scenario: Forty test cases in kb rules test
    Given the pack "rules/notes.yaml" of the example has 40 test cases of the fixture "fixtures/closed-ticket"
    And the bundle "rules/fixtures/closed-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/closed-ticket/notes" starts with "PAY-2000"
    When I run "mission-control kb rules test rules/notes.yaml --format jsonl"
    Then the exit code is 0
    And standard output has 40 "test" records
    And the command reads the content of the file "/w/extensions/team-checks.wasm" 1 times
    And the extension host of the program gets 40 modules

  Scenario: Program without the permit in kb rules test
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "deny"
    And the pack "rules/notes.yaml" of the example has 1 test cases of the fixture "fixtures/closed-ticket"
    And the bundle "rules/fixtures/closed-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/closed-ticket/notes" starts with "PAY-2000"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 1
    And standard output has the line "fail rules/notes.yaml fixtures/closed-ticket"
    And standard output has a line that starts with "  error: the extension `team-checks` is unavailable: "
    And standard output mentions "extensions.project = \"allow\""
    And the command reads no content of the file "/w/extensions/team-checks.wasm"
    And the extension gets no check request

  Scenario: Configuration with a syntax error in kb rules test
    Given the file "mission-control.toml":
      """
      [kb
      use = ["rules/notes.yaml"]
      """
    And the pack "rules/notes.yaml" of the example has 2 test cases of the fixture "fixtures/closed-ticket"
    And the bundle "rules/fixtures/closed-ticket/notes"
    And the release note "1.4" of the bundle "rules/fixtures/closed-ticket/notes" starts with "PAY-2000"
    And the file "rules/decisions.yaml":
      """
      pack: decisions
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/a
          expect:
            - { rule: decision-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/a/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/a/a.md":
      """
      ---
      type: Decision
      ---
      """
    When I run "mission-control kb rules test rules/notes.yaml rules/decisions.yaml"
    Then the exit code is 1
    And standard output has 2 lines "fail rules/notes.yaml fixtures/closed-ticket"
    And standard output has 2 lines that start with "  error: cannot read the configuration:"
    And standard output has the line "pass rules/decisions.yaml fixtures/a"
    And the extension gets no check request

  Scenario: Call that reaches the instruction limit in kb rules test
    Given the pack "rules/notes.yaml" of the example has 1 test cases of the fixture "fixtures/limit"
    And the bundle "rules/fixtures/limit/notes"
    And the release note "1.4" of the bundle "rules/fixtures/limit/notes" starts with "PAY-2000"
    And the release note "1.5" of the bundle "rules/fixtures/limit/notes" starts with "PAY-2001 instruction-limit"
    When I run "mission-control kb rules test rules/notes.yaml --format jsonl"
    Then the exit code is 1
    And the test record of the fixture "fixtures/limit" has the error "/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit"

  Scenario: More than eight faults in kb rules test
    Given the pack "rules/notes.yaml" of the example has 1 test cases of the fixture "fixtures/many"
    And the bundle "rules/fixtures/many/notes" has 20 release notes that start with "PAY-2000 guest-error"
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 1
    And standard output has the line "fail rules/notes.yaml fixtures/many"
    And standard output has 9 lines that start with "  error: "
    And standard output has 8 lines that start with "  error: /releases/1.0"
    And standard output has the line "  error: /releases/1.01.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent"
    And standard output has the line "  error: /releases/1.08.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent"
    And standard output has the line "  error: 12 more faults"
  # A pack without a test case uses no extension in `kb rules test`.
  Scenario: Pack with an extension and no test case in kb rules test
    When I run "mission-control kb rules test rules/notes.yaml"
    Then the exit code is 0
    And the command reads no content of the file "/w/extensions/team-checks.wasm"
    And the extension host of the program gets no module