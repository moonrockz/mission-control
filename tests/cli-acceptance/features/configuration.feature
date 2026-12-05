Feature: Configuration
  The command reads its settings from configuration files and from the root
  index of each bundle. Bundles and flags can only make the rules stricter,
  unless the configuration marks a rule as overridable.

  Background:
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "docs/decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      ---
      """
    And the file "rules/house.yaml":
      """
      pack: house
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
      """

  Scenario: Project file in the config directory
    Given the file ".config/mission-control/config.yaml":
      """
      kb:
        use: [./rules/house.yaml]
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "error decision-needs-owner /decisions/0001.md"
    And the exit code is 1

  Scenario: Local override
    Given the file "mission-control.yaml":
      """
      kb:
        severity: { concept-missing-title: info }
      """
    And the file "mission-control.local.yaml":
      """
      kb:
        severity: { link-broken: error }
      """
    And the file "docs/decisions/0002.md":
      """
      ---
      type: Decision
      title: Gone
      description: Gone
      ---
      See [gone](/gone.md).
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "error link-broken /decisions/0002.md"

  Scenario: Misspelled key
    Given the file "mission-control.yaml":
      """
      kb:
        sevrity: { link-broken: error }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"

  Scenario: Pack in the bundle
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        use: [.rules/decisions.yaml]
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "docs/.rules/decisions.yaml":
      """
      pack: design
      rules:
        - name: decision-needs-context
          select: { type: Decision }
          section: Context
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn decision-needs-context /decisions/0001.md"

  Scenario: Raise a severity in a bundle
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        severity: { concept-not-indexed: error }
      ---
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "error concept-not-indexed /decisions/0001.md"

  Scenario: Refused disable
    Given the file "mission-control.yaml":
      """
      kb:
        use: [./rules/house.yaml]
      """
    And the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        disable: [decision-needs-owner]
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "error decision-needs-owner /decisions/0001.md"
    And the findings include "warn rule-override-refused config"

  Scenario: Disable an overridable rule
    Given the file "mission-control.yaml":
      """
      kb:
        use: [./rules/house.yaml]
        overridable: [decision-needs-owner]
      """
    And the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        disable: [decision-needs-owner]
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings do not include "error decision-needs-owner /decisions/0001.md"
    And the findings include "info rule-disabled config"

  Scenario: Bundle hides its refusals
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        disable: [rule-override-refused]
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn rule-override-refused config"

  Scenario: Origin of a setting
    Given the file "mission-control.yaml":
      """
      kb:
        use: [openspec]
      """
    When I run "mission-control config show --format jsonl"
    Then the setting "kb.use" comes from "/w/mission-control.yaml"

  Scenario: Project TOML file in the config directory
    Given the file ".config/mission-control/config.toml":
      """
      [kb]
      use = ["./rules/house.yaml"]
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "error decision-needs-owner /decisions/0001.md"
    And the exit code is 1

  Scenario: TOML overrides YAML at the same directory
    Given the file "mission-control.yaml":
      """
      kb:
        severity: { link-broken: info }
      """
    And the file "mission-control.toml":
      """
      [kb.severity]
      link-broken = "error"
      """
    When I run "mission-control config show --format jsonl"
    Then the setting "kb.severity.link-broken" comes from "/w/mission-control.toml"

  Scenario: Workspace mount settings shown with origin and env vars ignored
    Given the environment variable "HOME" is "/home/ada"
    And the environment variable "XDG_CONFIG_HOME" is "/home/ada/.config"
    And the environment variable "MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH" is "/etc"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [workspace.mounts.org-kb]
      kind = "folder"
      role = "knowledge-base"
      path = "/org/pci-kb"
      branch = "main"
      """
    When I run "mission-control config show --format jsonl"
    Then the exit code is 0
    And the setting "workspace.mounts.org-kb" comes from "/home/ada/.config/mission-control/mission-control.toml"
    And standard output does not mention "workspace.mounts.evil"
    And standard error mentions "workspace.mounts.org-kb.branch"

  Scenario: Refused project mount shown in config show
    Given the file "mission-control.toml":
      """
      [workspace.mounts.host]
      kind = "folder"
      role = "knowledge-base"
      path = "/etc"
      """
    When I run "mission-control config show"
    Then the exit code is 0
    And standard output mentions "workspace.mounts.host"
    And standard output mentions "AbsolutePath"
    And standard output mentions "/w/mission-control.toml"

  Scenario: Invalid mount role fails config show
    Given the file "mission-control.toml":
      """
      [workspace.mounts.shared]
      kind = "folder"
      role = "unknown"
      path = "docs"
      """
    When I run "mission-control config show"
    Then the exit code is 1
    And standard error mentions "workspace.mounts.shared.role"
    And standard error mentions "/w/mission-control.toml"
