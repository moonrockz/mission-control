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
