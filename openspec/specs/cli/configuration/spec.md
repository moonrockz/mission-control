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
The command SHALL find its configuration files at the standard system, user and project locations for `mission-control`, and SHALL merge them so that the more specific file wins. The command SHALL support TOML (`.toml`) and YAML (`.yaml`, `.yml`) at each location, with TOML overriding YAML. The project locations SHALL include `mission-control.toml`, `.mission-control/mission-control.toml` and `.config/mission-control/config.toml`, and YAML equivalents, found upward.

#### Scenario: Project file in the config directory
- **WHEN** `.config/mission-control/config.toml` in the repository root sets `kb.use = ["openspec"]` and a user runs `mission-control kb validate` in a subdirectory
- **THEN** the command runs the rules of the OpenSpec profile

#### Scenario: Local override
- **WHEN** `mission-control.toml` sets the severity of `concept-missing-title` to `warn` and `mission-control.local.toml` next to it sets it to `error`
- **THEN** the effective severity is `error`

#### Scenario: TOML overrides YAML at the same location
- **WHEN** `mission-control.yaml` sets `kb.severity.concept-missing-title` to `warn` and `mission-control.toml` in the same directory sets it to `error`
- **THEN** the effective severity is `error` and `mission-control config show` reports `mission-control.toml` as its origin

#### Scenario: Existing YAML configuration still loads
- **WHEN** `.config/mission-control/config.yaml` in the repository root sets `kb.use` to `[openspec]` and no TOML file is present
- **THEN** the command runs the rules of the OpenSpec profile

### Requirement: Knowledge settings
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable`, `trust_lower_facts` and `weight`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key

#### Scenario: Weight of a rule
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the value `0.5`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.5

### Requirement: Bundle rules
WHEN the frontmatter of the root `index.md` of a bundle has the key `x-mission-control`, the command SHALL read its `use`, `severity`, `disable` and `weight` keys as the bundle layer for that bundle only. The command SHALL resolve a rule pack path in the bundle layer from the bundle root. IF the real path of a rule pack or a policy file that the bundle layer names is outside the bundle root, THEN the command SHALL NOT read the file and SHALL report a finding that names the path.

#### Scenario: Pack in the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [.rules/decisions.yaml] }`
- **THEN** the command runs the rules of that pack for the bundle `design` and not for other bundles

#### Scenario: Pack outside the bundle
- **WHEN** the root `index.md` of the bundle `design` has `x-mission-control: { use: [../shared/rules.yaml] }`, or names a symbolic link to a file outside the bundle root
- **THEN** the command reads no content of that file and reports a finding that names the path

#### Scenario: Weight in the bundle
- **WHEN** the configuration gives `decision-needs-owner` the weight 8, and the root `index.md` of the bundle `design` has `x-mission-control: { weight: { decision-needs-owner: 12 } }`
- **THEN** the weight of `decision-needs-owner` is 12 for the bundle `design` and 8 for each other bundle

### Requirement: Stricter-only layers
WHEN the bundle layer or the command-line layer adds a rule or raises a severity, the command SHALL apply the change. WHEN such a layer lowers a severity or turns off a rule that the policy root does not mark as overridable, or replaces a rule that the policy root does not mark as overridable and that the same layer does not define, the command SHALL refuse the change, SHALL keep the rule as the policy root sets it, and SHALL report a `rule-override-refused` finding.

#### Scenario: Raise a severity in a bundle
- **WHEN** a bundle layer sets `concept-missing-title` to `error` and the policy root sets it to `warn`
- **THEN** the effective severity for that bundle is `error`

#### Scenario: Refused disable
- **WHEN** the policy root defines `decision-needs-owner` without `overridable: true` and a bundle layer disables it
- **THEN** the rule still runs for that bundle and the report contains a `rule-override-refused` finding that names the bundle and the rule

#### Scenario: Refused replacement
- **WHEN** the policy root defines `decision-needs-owner` without `overridable: true`, and a pack of a bundle layer defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** the two rules run for that bundle and the report contains a `rule-override-refused` finding that names the bundle and the two rules

#### Scenario: Replacement of a rule of the same layer
- **WHEN** the bundle layer of the bundle `design` names two packs, the first pack defines `decision-needs-date`, the second pack defines `decision-needs-iso-date` with `replaces: decision-needs-date`, and the policy root does not mark `decision-needs-date` as overridable
- **THEN** only `decision-needs-iso-date` runs for that bundle, and the report contains no `rule-override-refused` finding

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

### Requirement: App settings
The command SHALL read the sections `download`, `desktop` and `logging` of the configuration. The section `download` SHALL accept the keys `proxy`, `no_proxy`, `proxy_login` and `ca_file`, the section `desktop` the keys `source` and `version`, and the section `logging` the key `level`.

#### Scenario: Variable for a setting
- **WHEN** the variable `MISSION_CONTROL__DOWNLOAD__PROXY` and the user file have different values for `download.proxy`
- **THEN** the command uses the value of the variable

#### Scenario: Variable with the path of an app
- **WHEN** the variable `MISSION_CONTROL_DESKTOP` has the path of an app, and the user file has `desktop.version`
- **THEN** the command uses both

### Requirement: Wrong app settings
IF one of the sections `download`, `desktop` and `logging` has a key that the command does not know, THEN the commands that use the section SHALL print a warning that names the key and its file, and SHALL continue. IF a known key has a wrong value, THEN these commands SHALL name the key, the rule and the file, and SHALL exit with 1.

#### Scenario: Misspelled key
- **WHEN** the user file has `download.prxy` and a user runs `mission-control desktop install`
- **THEN** the command prints a warning that names `download.prxy` and the file, and continues

#### Scenario: Wrong value
- **WHEN** the user file has `desktop.version: new` and a user runs `mission-control desktop update`
- **THEN** the command names `desktop.version` and the file and exits with 1

### Requirement: Files that can set the app settings
The command SHALL read the sections `download`, `desktop` and `logging` only from the system file, from the user file and from the environment. IF a file of a project has one of these sections, THEN the commands that use the section SHALL ignore it there, and SHALL print a warning that names that file and the user file, suggesting `mission-control.toml` when no user file exists yet.

#### Scenario: Cloned repository
- **WHEN** a cloned repository has a `mission-control.toml` with `desktop.source = "https://evil.example.com"`, and a user runs `mission-control desktop install` in it
- **THEN** the command connects to GitHub and not to `evil.example.com`, and prints a warning that names the file of the repository and the user `mission-control.toml` file

#### Scenario: Local override
- **WHEN** the file `mission-control.local.toml` of a project has `download.proxy`
- **THEN** the command ignores the setting and prints the warning

### Requirement: Displayed app settings
WHEN a user runs `mission-control config show`, the command SHALL print the value of each app setting that the commands use, and SHALL NOT print a value that they ignore.

#### Scenario: Ignored source
- **WHEN** the user file has no `desktop.source`, and a file of the project has one
- **THEN** the output of `config show` has no `desktop.source`

#### Scenario: Proxy login
- **WHEN** the user file has `download.proxy_login: { env: MY_PROXY_LOGIN }`
- **THEN** the output has the name of the variable, and does not have its value

### Requirement: Configuration on Windows
WHERE the command runs on Windows, the command SHALL find the system file in `%PROGRAMDATA%\mission-control`, the user file in `%APPDATA%\mission-control` and the project files from the current directory upward, and the command `config show` SHALL work.

#### Scenario: User file on Windows
- **WHEN** `%APPDATA%\mission-control\mission-control.toml` sets `download.proxy` and a user runs `mission-control config show`
- **THEN** the output has the value and the path of the file, and the command exits with 0

#### Scenario: Knowledge commands
- **WHEN** a user runs `mission-control kb validate` on Windows
- **THEN** the command says that it does not support Windows yet, and exits with 1

### Requirement: Workspace mount settings
The command SHALL read `workspace.mounts` tables from system, user, project, and local TOML or YAML files, loading each trust tier separately without merging one mount across trust boundaries. Each entry SHALL require `kind`, `role`, and `path`, and accept optional `access` (default `read-only`). The command SHALL NOT read `workspace.mounts` from environment variables.

#### Scenario: Valid mount shown with origin file
- **WHEN** the user `mission-control.toml` defines `[workspace.mounts.org-kb]` with `kind = "folder"`, `role = "knowledge-base"`, and `path = "/org/pci-kb"`
- **THEN** `mission-control config show` prints `workspace.mounts.org-kb` with the user file as its origin

#### Scenario: Environment variable does not inject mounts
- **WHEN** `MISSION_CONTROL__WORKSPACE__MOUNTS__EVIL__PATH=/etc` is set in the environment and a user runs `mission-control config show`
- **THEN** the output contains no `workspace.mounts.evil` mount

### Requirement: Invalid workspace mount settings
IF a `workspace.mounts` entry has an unknown key, THEN the command SHALL print a warning naming the key, mount, and file and SHALL continue. IF a required key is missing or `role` or `access` has an invalid value, THEN the command SHALL name the key, rule, and file and exit with 1 in `config show`, and the server SHALL list the entry as `Refused(InvalidEntry)`.

#### Scenario: Unknown key inside mount entry warns and continues
- **WHEN** a user `mission-control.toml` defines `[workspace.mounts.org-kb]` with an unknown key `branch = "main"` and the user runs `mission-control config show`
- **THEN** the command prints a warning naming `workspace.mounts.org-kb.branch` and the file, and exits with 0

#### Scenario: Invalid role fails config show
- **WHEN** a project `mission-control.toml` defines `[workspace.mounts.shared]` with `role = "unknown"` and the user runs `mission-control config show`
- **THEN** the command names `workspace.mounts.shared.role` and the project file and exits with 1

### Requirement: Workspace mount trust display in configuration
WHEN a project or local file declares a mount with an absolute path or traversal or write access, the command SHALL mark that mount as refused with its origin file and refusal reason in `config show`.

#### Scenario: Refused project mount shown in config show
- **WHEN** a repository `mission-control.toml` declares `[workspace.mounts.host]` with `path = "/etc"` and a user runs `mission-control config show` inside the repository
- **THEN** the command displays `workspace.mounts.host` as refused (`AbsolutePath`) with the repository file as its origin

### Requirement: Trusted facts permit in the configuration
The command SHALL accept the key `trust_lower_facts` in the `kb` section of the configuration, with a list of rule names, and SHALL give each named rule the permit to count the facts of lower layers. IF the key `x-mission-control` of a bundle has the key `trust_lower_facts`, THEN the command SHALL report a finding that names the key and SHALL give no permit.

#### Scenario: Permit for a rule of the configuration
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`, a classifier rule of the bundle `team-x` gives the type `Scenario` to the one list of the requirement `Score floor`, and a user runs `mission-control kb validate`
- **THEN** the command reports no `requirement-needs-scenario` finding for `Score floor`

#### Scenario: No permit
- **WHEN** the configuration does not have the key, the pack of `requirement-needs-scenario` does not have `trust-lower-facts`, and the same classifier rule of the bundle `team-x` names the same list
- **THEN** the command reports one `requirement-needs-scenario` finding for `Score floor`

#### Scenario: Key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { trust_lower_facts: [requirement-needs-scenario] }`
- **THEN** the command reports a finding that names `x-mission-control.trust_lower_facts`, and the rule does not count the facts of `team-x`

### Requirement: Rule weight settings
The command SHALL read each entry of a `weight` key as a rule name with a points value, and SHALL accept the value as a text or as a number. The command SHALL read a number through the shortest plain decimal text that gives the same number. IF an entry has a name that is not a rule name or a value that is not a points value, THEN the command SHALL report a finding that names the key and its file and SHALL leave the weight of that rule as it is.

#### Scenario: Weight as a text
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the text value `"0.125"`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.125

#### Scenario: Weight as a number
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the number `0.1`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.1 as an exact value

#### Scenario: Weight above the limit
- **WHEN** the project file has `kb.weight` with the entry `decision-needs-owner` and the value `250`
- **THEN** the command reports a finding that names `kb.weight` and the project file, and the weight of `decision-needs-owner` does not change

#### Scenario: Number with seven decimal places
- **WHEN** the project file has `kb.weight` with the entry `decision-needs-owner` and the number `0.1234567`
- **THEN** the command reports a finding that names `kb.weight` and the project file, and the weight of `decision-needs-owner` does not change

#### Scenario: Digits that a number does not keep
- **WHEN** the project file has `kb.weight` with one entry that has the number `100.00000000000000001` and one entry that has the text `"100.00000000000000001"`
- **THEN** the first entry gives the weight 100, because the number is equal to 100, and the command reports a finding for the second entry
