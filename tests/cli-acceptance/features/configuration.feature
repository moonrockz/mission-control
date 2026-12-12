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

  Scenario: Permit key in the project file lets a configuration rule count bundle classifier facts
    Given the file "rules/specs.yaml":
      """
      pack: specs
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      title: Team X
      description: Team X specs
      x-mission-control:
        use: [.rules/team-x.yaml]
      ---
      * [Score](/spec.md) - Score
      """
    And the file "team-x/.rules/team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      title: Score
      description: Score
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/specs.yaml"]
      trust_lower_facts = ["requirement-needs-scenario"]
      """
    When I run "mission-control kb validate team-x --format jsonl"
    Then the findings do not include "error requirement-needs-scenario /spec.md"
    And the findings do not include "warn config-invalid config"

  Scenario: Permit key in x-mission-control of a bundle is refused
    Given the file "rules/specs.yaml":
      """
      pack: specs
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      title: Team X
      description: Team X specs
      x-mission-control:
        use: [.rules/team-x.yaml]
        trust_lower_facts: [requirement-needs-scenario]
      ---
      * [Score](/spec.md) - Score
      """
    And the file "team-x/.rules/team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      title: Score
      description: Score
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/specs.yaml"]
      """
    When I run "mission-control kb validate team-x --format jsonl"
    Then the findings include "warn config-invalid config"
    And the findings include "error requirement-needs-scenario /spec.md"
    And standard output mentions "x-mission-control.trust_lower_facts"

  Scenario: Refused lower weight in a bundle
    Given the file "mission-control.toml":
      """
      [kb]
      use = ["./rules/house.yaml"]

      [kb.weight]
      decision-needs-owner = "8"
      """
    And the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        weight:
          decision-needs-owner: 2
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn rule-override-refused config"
    And standard output mentions "decision-needs-owner"

  Scenario: Extensions key is a known key
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      memory_mib = 128
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings do not include "warn config-invalid config"
    And the exit code is 0

  Scenario: Origin of an extension declaration
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    When I run "mission-control config show --format jsonl"
    Then the setting "kb.extensions.team-notes.file" comes from "/w/mission-control.toml"

  Scenario: Unknown key in an extension declaration
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      network = true
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.network"

  Scenario: Extension declaration in a bundle
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        extensions:
          team-notes:
            file: notes.wasm
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "x-mission-control.extensions"

  Scenario: Environment variable declares no extension
    Given the environment variable "MISSION_CONTROL__KB__EXTENSIONS__EVIL__FILE" is "/tmp/evil.wasm"
    And the environment variable "MISSION_CONTROL__KB__DISABLE" is "[\"link-broken\"]"
    When I run "mission-control config show --format jsonl"
    Then the exit code is 0
    And standard output does not mention "kb.extensions.evil"
    And the setting "kb.disable" comes from "MISSION_CONTROL__KB__DISABLE"

  Scenario: Declared extension that no rule plan uses
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/absent.wasm"
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings do not include "error extension-unavailable config"
    And the exit code is 0

  Scenario: Wrong value of the permit for the extensions of a project
    Given the environment variable "HOME" is "/home/ada"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "yes"
      """
    When I run "mission-control config show"
    Then the exit code is 0
    And standard error mentions "`extensions.project` has a wrong value"
    And standard error mentions "/home/ada/.config/mission-control/mission-control.toml"
    And standard output does not mention "extensions.project"

  Scenario: Permit of the user file is a setting
    Given the environment variable "HOME" is "/home/ada"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [extensions]
      project = "allow"
      """
    When I run "mission-control config show --format jsonl"
    Then the setting "extensions.project" comes from "/home/ada/.config/mission-control/mission-control.toml"

  Scenario: Repository that gives the permit to itself
    Given the environment variable "HOME" is "/home/ada"
    And the file "mission-control.toml":
      """
      [extensions]
      project = "allow"

      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    When I run "mission-control config show"
    Then the exit code is 0
    And standard error mentions "`extensions.project` has no effect in a file of a project"
    And standard error mentions "/w/mission-control.toml"
    And standard error mentions "/home/ada/.config/mission-control/mission-control.toml"
    And standard output does not mention "extensions.project"

  Scenario: Permit in the local override file of a project
    Given the environment variable "HOME" is "/home/ada"
    And the file "mission-control.toml":
      """
      [kb]
      disable = ["link-broken"]
      """
    And the file "mission-control.local.toml":
      """
      [extensions]
      project = "allow"
      """
    When I run "mission-control config show"
    Then standard error mentions "`extensions.project` has no effect in a file of a project"
    And standard error mentions "/w/mission-control.local.toml"
    And standard output does not mention "extensions.project"

  Scenario: Valid structure declaration
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings do not include "warn config-invalid config"
    And the exit code is 0

  Scenario: File extension with a dot
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = [".tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.structure.file_extensions"
    And standard output mentions "\"message\":\"mission-control.toml: "

  Scenario: Empty list of file extensions
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = [] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.structure.file_extensions"

  Scenario: Structure key in a bundle
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        extensions:
          team-notes:
            file: notes.wasm
            structure:
              media_type: text/x-team-notes
              file_extensions: [tnote]
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "x-mission-control.extensions"
    And standard output does not mention "is not a structure provider"

  Scenario: Structure key in the user file
    Given the environment variable "HOME" is "/home/ada"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "`kb.extensions.team-notes.structure` has an effect only in a project file"
    And standard output mentions "/home/ada/.config/mission-control/mission-control.toml"

  Scenario: Structure key in the local override file
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      """
    And the file "mission-control.local.toml":
      """
      [kb.extensions.team-notes]
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "`kb.extensions.team-notes.structure` has an effect only in a project file"
    And standard output mentions "\"message\":\"mission-control.local.toml: "

  Scenario: Structure key in a project file and the key file in the user file
    Given the environment variable "HOME" is "/home/ada"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "/opt/ext/team-notes.wasm"
      """
    And the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "`kb.extensions.team-notes.structure` has an effect only when a file of the project has the key `file` of the same declaration"
    And standard output mentions "/home/ada/.config/mission-control/mission-control.toml"

  Scenario: Extension that asks for Markdown files
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["MD"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.structure.file_extensions"
    And standard output mentions "the Markdown provider has the file extension `md`"
    And standard output mentions "\"message\":\"mission-control.toml: "
    And the findings do not include "error link-broken /index.md"
    And the exit code is 0

  Scenario: Extension that asks for the media type of Markdown
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/markdown", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.structure.media_type"
    And standard output mentions "the Markdown provider has the media type `text/markdown`"

  Scenario: Two extensions for one file extension
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }

      [kb.extensions.alpha-notes]
      file = "extensions/alpha-notes.wasm"
      structure = { media_type = "text/x-alpha-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "kb.extensions.team-notes.structure.file_extensions"
    And standard output mentions "the extension `alpha-notes` has the file extension `tnote`"
    And standard output does not mention "kb.extensions.alpha-notes"

  Scenario: Earlier name in the user file
    Given the environment variable "HOME" is "/home/ada"
    And the absolute file "/home/ada/.config/mission-control/mission-control.toml":
      """
      [kb.extensions.alpha-notes]
      file = "/opt/ext/alpha-notes.wasm"
      structure = { media_type = "text/x-alpha-notes", file_extensions = ["tnote"] }
      """
    And the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    When I run "mission-control kb validate docs --format jsonl"
    Then the findings include "warn config-invalid config"
    And standard output mentions "`kb.extensions.alpha-notes.structure` has an effect only in a project file"
    And standard output mentions "/home/ada/.config/mission-control/mission-control.toml"
    And standard output does not mention "has the file extension `tnote`"
    And standard output does not mention "kb.extensions.team-notes"

  Scenario: Validation of a project with a structure declaration
    Given the file "mission-control.toml":
      """
      [kb.extensions.team-notes]
      file = "extensions/team-notes.wasm"
      structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
      """
    And the file "extensions/team-notes.wasm":
      """
      The bytes of a module.
      """
    And the file "releases/1.4.tnote":
      """
      Fixes
      No crash on start.
      """
    When I run "mission-control kb validate --format jsonl"
    Then the command reads no content of the file "/w/extensions/team-notes.wasm"
    And the extension host of the program gets no module
    And standard output does not mention "team-notes"
    And standard output does not mention "1.4.tnote"
    And the exit code is 0
