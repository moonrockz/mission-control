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
