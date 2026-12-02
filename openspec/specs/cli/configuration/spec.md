# cli/configuration Specification

## Purpose
Let a user, a repository and a bundle set the rules of `mission-control` in configuration, with the usual file locations, and keep a rule that the repository makes mandatory from being turned off by a bundle or a flag.

The layers go from broad to specific. The configuration files merge first, with the usual rule that a more specific file wins. The merged configuration is then the policy root. The bundle layer and the command-line layer can only make the rules stricter, unless the policy root marks a rule as overridable.

```text
 system file -> user file -> project file -> local override -> environment
 \______________________________________________________________________/
                    configuration (policy root)
                               |
                               v
             bundle layer (root index.md, key x-mission-control)
                               |
                               v
             command-line layer (--use, --severity, --skip)
```

## Requirements

### Requirement: Configuration files
The command SHALL find its configuration files at the standard system, user and project locations for the application name `mission-control`, and SHALL merge them so that the more specific file wins. The project locations SHALL include `mission-control.yaml`, `.mission-control/mission-control.yaml` and `.config/mission-control/config.yaml`, found from the current directory upward.

#### Scenario: Project file in the config directory
- **WHEN** `.config/mission-control/config.yaml` in the repository root sets `kb.use` to `[openspec]` and a user runs `mission-control kb validate` in a subdirectory
- **THEN** the command runs the rules of the OpenSpec profile

#### Scenario: Local override
- **WHEN** the project file sets the severity of `concept-missing-title` to `warn` and `mission-control.local.yaml` next to it sets it to `error`
- **THEN** the effective severity is `error`

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable` and `overridable`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

### Requirement: Bundle rules
WHEN the frontmatter of the root `index.md` of a bundle has the key `x-mission-control`, the command SHALL read its `use`, `severity` and `disable` keys as the bundle layer for that bundle only. The command SHALL resolve a rule pack path in the bundle layer from the bundle root.

#### Scenario: Pack in the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [.rules/decisions.yaml] }`
- **THEN** the command runs the rules of that pack for the bundle `design` and not for other bundles

### Requirement: Stricter-only layers
WHEN the bundle layer or the command-line layer adds a rule, raises a severity or replaces a rule, the command SHALL apply the change. WHEN such a layer lowers a severity or turns off a rule that the policy root does not mark as overridable, the command SHALL refuse the change, SHALL keep the rule as the policy root sets it, and SHALL report a `rule-override-refused` finding.

#### Scenario: Raise a severity in a bundle
- **WHEN** a bundle layer sets `concept-missing-title` to `error` and the policy root sets it to `warn`
- **THEN** the effective severity for that bundle is `error`

#### Scenario: Refused disable
- **WHEN** the policy root defines `decision-needs-owner` without `overridable: true` and a bundle layer disables it
- **THEN** the rule still runs for that bundle and the report contains a `rule-override-refused` finding that names the bundle and the rule

### Requirement: Overridable rules
WHEN the policy root marks a rule as overridable, in the `kb.overridable` list of the configuration or with `overridable: true` in a rule pack, the command SHALL let the bundle layer and the command-line layer lower its severity or turn it off, and SHALL report a `rule-disabled` information finding for each rule that a layer turns off. The command SHALL treat the OKF conformance and advisory rules as overridable.

#### Scenario: Disable an overridable rule
- **WHEN** the policy root marks `decision-needs-owner` as `overridable: true` and a bundle layer disables it
- **THEN** the rule does not run for that bundle and the report contains a `rule-disabled` finding that names the bundle

### Requirement: Policy findings
The command SHALL let only the configuration files change the severity of `rule-override-refused` and `rule-disabled`. IF the bundle layer or the command-line layer changes one of these rules, THEN the command SHALL refuse the change and SHALL report a `rule-override-refused` finding.

#### Scenario: Bundle hides its refusals
- **WHEN** a bundle layer disables `rule-override-refused`
- **THEN** the rule still runs and the report contains a `rule-override-refused` finding for that change

### Requirement: Configuration display
WHEN a user runs `mission-control config show`, the command SHALL print each setting of the merged configuration with its value and the file or environment variable that set it.

#### Scenario: Origin of a setting
- **WHEN** the project file sets `kb.use` and a user runs `mission-control config show --format jsonl`
- **THEN** the output contains a `setting` record with the key `kb.use` and the path of the project file as its origin
