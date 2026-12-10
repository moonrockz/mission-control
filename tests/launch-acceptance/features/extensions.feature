Feature: Extensions of the real command
  The real command reads the declaration of an extension only from a configuration file,
  and it reads the file of an extension only for a run that uses the extension.

  Scenario: Declared extension with its file of origin
    Given the file "/code/mission-control.yaml" with the text "kb: { extensions: { team-notes: { file: extensions/team-notes.wasm } } }"
    And the environment variable "MISSION_CONTROL__KB__EXTENSIONS__FROM_ENV__FILE" is "/opt/ext/from-env.wasm"
    When a user runs "mission-control config show" in "/code"
    Then the command exits with 0
    And standard output has "kb.extensions.team-notes.file"
    And standard output has "extensions/team-notes.wasm"
    And standard output has "/code/mission-control.yaml"
    And standard output does not have "from_env"
    And standard output does not have "from-env.wasm"

  Scenario: Permit of the environment in config show
    Given the folder "/code"
    And the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    When a user runs "mission-control config show" in "/code"
    Then the command exits with 0
    And standard output has "extensions.project"
    And standard output has "allow"

  Scenario: Permit in a file of a project
    Given the file "/code/mission-control.yaml" with the text "extensions: { project: allow }"
    When a user runs "mission-control config show" in "/code"
    Then the command exits with 0
    And standard error has "`extensions.project` has no effect in a file of a project"
    And standard output does not have "extensions.project"

  # The kb commands do not run on Windows yet.
  @unix
  Scenario: Declared extension that nothing uses
    Given the file "/code/mission-control.yaml" with the text "kb: { extensions: { team-notes: { file: extensions/absent.wasm } } }"
    And the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/code/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "/code/docs/decisions/0001.md" with the lines:
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      ---
      """
    When a user runs "mission-control kb validate docs" in "/code"
    Then the command exits with 0
    And standard output does not have "team-notes"
    And standard error does not have "team-notes"

  # The structure provider of an extension: the server of the real command gives the view of
  # a file of a declared format. Only the native form has an extension host. A server keeps
  # the permit of the command that started it, and `project add` starts the server, so the
  # variable of the permit is the first step.
  @native_form
  Scenario: View of a release note in the native form with the permit
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    And the module of the guest "team_notes" in the file "/notes/extensions/team-notes.wasm"
    And the file "/notes/releases/1.4.tnote" with the lines:
      """
      Fixes
      No crash on start.
      """
    When the view "notes" connects
    And the view "notes" reads the resource view of "releases/1.4.tnote" in the project "/notes"
    Then the resource view has the parts "Section 1 Fixes; Paragraph"
    And the resource view has no problem

  @native_form
  Scenario: View of a release note in the native form without the permit
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "deny"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    And the module of the guest "team_notes" in the file "/notes/extensions/team-notes.wasm"
    And the file "/notes/releases/1.4.tnote" with the lines:
      """
      Fixes
      No crash on start.
      """
    When the view "notes" connects
    And the view "notes" reads the resource view of "releases/1.4.tnote" in the project "/notes"
    Then the resource view has no part
    And the one problem of the resource view is of the kind no outline and has "team-notes"
    And the one problem of the resource view is of the kind no outline and has "extensions.project"

  @wasm_form
  Scenario: View of a release note in the wasm form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    And the module of the guest "team_notes" in the file "/notes/extensions/team-notes.wasm"
    And the file "/notes/releases/1.4.tnote" with the lines:
      """
      Fixes
      No crash on start.
      """
    When the view "notes" connects
    And the view "notes" reads the resource view of "releases/1.4.tnote" in the project "/notes"
    Then the resource view has no part
    And the one problem of the resource view is of the kind no outline and has "team-notes"
    And the one problem of the resource view is of the kind no outline and has "the program has no extension host"

  # The classifier of an extension: the real command asks the real module of the example for
  # the facts of each release note. The kb commands do not run on Windows yet, and only the
  # native form has an extension host. The note 1.4 names a ticket, and the note 1.5 names
  # none.
  @unix @native_form
  Scenario: Release notes with the classifier of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-facts]
      file = "extensions/team-facts.wasm"
      """
    And the module of the guest "team_facts" in the file "/notes/extensions/team-facts.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.4](/releases/1.4.md) - Release 1.4
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/docs/releases/1.4.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.4
      description: Release 1.4
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    And the file "/notes/docs/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      Sometimes no crash on start.
      """
    When a user runs "mission-control kb validate docs --format jsonl" in "/notes"
    Then the command exits with 1
    And standard output has "note-needs-fix"
    And standard output has "/releases/1.5.md"
    And standard output does not have "/releases/1.4.md"
    And standard output does not have "rego-classifier-failed"
    And standard output does not have "extension-unavailable"
    And standard output does not have "extension-stopped"

  @unix @wasm_form
  Scenario: Release notes with the classifier of the example in the wasm form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-facts]
      file = "extensions/team-facts.wasm"
      """
    And the module of the guest "team_facts" in the file "/notes/extensions/team-facts.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.4](/releases/1.4.md) - Release 1.4
      """
    And the file "/notes/docs/releases/1.4.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.4
      description: Release 1.4
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When a user runs "mission-control kb validate docs --format jsonl" in "/notes"
    Then the command exits with 1
    And standard output has "extension-unavailable"
    And standard output has "the program has no extension host"
    And standard output does not have "rego-classifier-failed"

  # The check of an extension: the real command asks the real module of the example about
  # the fixes of a release note. The first fix names the open ticket PAY-1042, which costs
  # 2 points, and the second names no ticket, which costs the weight of the rule. The kb
  # commands do not run on Windows yet, and only the native form has an extension host.
  @unix @native_form
  Scenario: Release note with the check of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/docs/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.

      Faster start of the app.
      """
    When a user runs "mission-control kb validate docs --format jsonl" in "/notes"
    Then the command exits with 0
    And standard output has "release-note-fix-has-ticket"
    And standard output has "PAY-1042 is still open"
    And standard output has "Close the ticket or move the fix."
    And standard output has "the fix names no ticket"
    And standard output does not have "extension-unavailable"
    And standard output does not have "extension-stopped"

  @unix @wasm_form
  Scenario: Release note with the check of the example in the wasm form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/docs/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.

      Faster start of the app.
      """
    When a user runs "mission-control kb validate docs --format jsonl" in "/notes"
    Then the command exits with 1
    And standard output has "extension-unavailable"
    And standard output has "the program has no extension host"
    And standard output does not have "release-note-fix-has-ticket"
    And standard output does not have "PAY-1042 is still open"
    And standard output does not have "the fix names no ticket"

  # The server of the real command gives the scorecard of the release note on each system.
  # Each fix is a part with its own score: 100 minus the points of its finding.
  @native_form
  Scenario: Scorecard of a release note with the check of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/docs/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.

      Faster start of the app.
      """
    When the view "notes" connects
    And the view "notes" reads the scorecard of "docs/releases/1.5.md" in the project "/notes"
    Then the scorecard has parts with the scores "98, 92"
    And the findings of the rule "release-note-fix-has-ticket" in the scorecard are "PAY-1042 is still open with 2 points; the fix names no ticket with 8 points"
    And the scorecard has no rule problem

  @wasm_form
  Scenario: Scorecard of a release note with the check of the example in the wasm form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["./rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/docs/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/docs/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.

      Faster start of the app.
      """
    When the view "notes" connects
    And the view "notes" reads the scorecard of "docs/releases/1.5.md" in the project "/notes"
    Then the scorecard has no finding of the rule "release-note-fix-has-ticket"
    And a rule problem of the scorecard has "the program has no extension host"

  # The tests of a rule pack: `kb rules test` runs the real module of the example in a test
  # case of the pack, with the permit and the declaration of `kb validate`. The kb commands
  # do not run on Windows yet, and only the native form has an extension host.
  @unix @native_form
  Scenario: Test case of a pack with the check of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
        - fixture: fixtures/open
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.5.md }
      """
    And the file "/notes/rules/fixtures/open/notes/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/rules/fixtures/open/notes/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When a user runs "mission-control kb rules test rules/notes.yaml" in "/notes"
    Then the command exits with 0
    And standard output has "pass rules/notes.yaml fixtures/open"
    And standard output does not have "missing:"
    And standard output does not have "error:"

  @unix @native_form
  Scenario: Test case of a pack with the classifier of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-facts]
      file = "extensions/team-facts.wasm"
      """
    And the module of the guest "team_facts" in the file "/notes/extensions/team-facts.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
    And the file "/notes/rules/fixtures/notes/notes/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.4](/releases/1.4.md) - Release 1.4
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/rules/fixtures/notes/notes/releases/1.4.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.4
      description: Release 1.4
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    And the file "/notes/rules/fixtures/notes/notes/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      Sometimes no crash on start.
      """
    When a user runs "mission-control kb rules test rules/notes.yaml" in "/notes"
    Then the command exits with 0
    And standard output has "pass rules/notes.yaml fixtures/notes"
    And standard output does not have "unexpected:"
    And standard output does not have "error:"

  @unix @wasm_form
  Scenario: Test case of a pack with the check of the example in the wasm form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
        - fixture: fixtures/open
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.5.md }
      """
    And the file "/notes/rules/fixtures/open/notes/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/rules/fixtures/open/notes/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When a user runs "mission-control kb rules test rules/notes.yaml" in "/notes"
    Then the command exits with 1
    And standard output has "fail rules/notes.yaml fixtures/open"
    And standard output has "error: the extension `team-checks` is unavailable: the program has no extension host"
  # The tests of a rule pack in the server of the real command: the analysis worker reads
  # the module of the example for the test case of the pack, with the permit that the
  # command gave to the server.
  @native_form
  Scenario: Rule plan of a pack with a test case of the check of the example in the native form
    Given the environment variable "MISSION_CONTROL__EXTENSIONS__PROJECT" is "allow"
    And the project "/notes"
    And the file "/notes/mission-control.toml" with the lines:
      """
      [kb]
      use = ["rules/notes.yaml"]

      [kb.extensions.team-checks]
      file = "extensions/team-checks.wasm"
      """
    And the module of the guest "team_checks" in the file "/notes/extensions/team-checks.wasm"
    And the file "/notes/rules/notes.yaml" with the lines:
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
        - fixture: fixtures/open
          expect:
            - { rule: release-note-fix-has-ticket, path: /releases/1.5.md }
      """
    And the file "/notes/rules/fixtures/open/notes/index.md" with the lines:
      """
      ---
      okf_version: "0.3"
      title: Notes
      description: Release notes
      ---
      * [Release 1.5](/releases/1.5.md) - Release 1.5
      """
    And the file "/notes/rules/fixtures/open/notes/releases/1.5.md" with the lines:
      """
      ---
      type: Release Note
      title: Release 1.5
      description: Release 1.5
      ---
      ## Fixes

      PAY-1042 No crash on start.
      """
    When the view "notes" connects
    And the view "notes" reads the rule plan of the project "/notes"
    Then the rule plan gives the pack "rules/notes.yaml" the tests "1 passed, 0 failed, 0 errors"