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
The command SHALL read the `kb` section of the configuration. The section SHALL accept the keys `use`, `severity`, `disable`, `overridable`, `trust_lower_facts`, `weight`, `scope`, `exclude` and `extensions`. IF the section has another key, THEN the command SHALL report a finding that names the key and its file.

#### Scenario: Misspelled key
- **WHEN** the project file has the key `kb.sevrity`
- **THEN** the command reports a finding that names `kb.sevrity` and the project file

#### Scenario: Permit key is a known key
- **WHEN** the project file has `kb.trust_lower_facts = ["requirement-needs-scenario"]`
- **THEN** the command reports no finding about an unknown key

#### Scenario: Weight of a rule
- **WHEN** the project file has `kb.weight` with the entry `requirement-scenario-limit` and the value `0.5`
- **THEN** the policy root sets the weight of `requirement-scenario-limit` to 0.5

#### Scenario: Extensions key is a known key
- **WHEN** the project file has the table `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"`
- **THEN** the command reports no finding about an unknown key

### Requirement: Bundle rules
WHEN the frontmatter of the root `index.md` of a bundle has the key `x-mission-control`, the command SHALL read its `use`, `severity`, `disable`, `scope` and `weight` keys as the bundle layer for that bundle only. The command SHALL resolve a rule pack path in the bundle layer from the bundle root. IF the real path of a rule pack or a policy file that the bundle layer names is outside the bundle root, THEN the command SHALL NOT read the file and SHALL report a finding that names the path.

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
WHERE the command runs on Windows, the command SHALL find the system file in `%PROGRAMDATA%\mission-control`, the user file in `%APPDATA%\mission-control` and the project files from the current directory upward, and the commands `config show` and `kb` SHALL work.

#### Scenario: User file on Windows
- **WHEN** `%APPDATA%\mission-control\mission-control.toml` sets `download.proxy` and a user runs `mission-control config show`
- **THEN** the output has the value and the path of the file, and the command exits with 0

#### Scenario: Knowledge commands
- **WHEN** a user runs `mission-control kb validate docs` on Windows in `C:\code`, and `C:\code\docs` is a bundle with no finding
- **THEN** the command reports the documents of the bundle and exits with 0

#### Scenario: Project file of the knowledge commands on Windows
- **WHEN** `C:\code\mission-control.toml` has `kb.use = ["rules/notes.yaml"]`, and a user runs `mission-control kb rules list` on Windows in `C:\code\docs`
- **THEN** the output has the rules of `C:\code\rules\notes.yaml`, and the command exits with 0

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

### Requirement: Extension declarations
The command SHALL read each table `kb.extensions.<name>` of the configuration as the declaration of one extension. A declaration SHALL have the key `file`, and can have the keys `sha256`, `memory_mib`, `instructions`, `deadline_ms` and `total_ms`. IF a name is not an extension name, or a declaration has no `file`, a key that this capability does not define or a value that is not valid, THEN the command SHALL report a finding that names the key and its file, and SHALL NOT use that declaration.

#### Scenario: Declaration with limits
- **WHEN** the project file has `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"`, `memory_mib = 128` and `deadline_ms = 5000`
- **THEN** the configuration has the extension `team-notes` with the limits 128 MiB of memory, 4000000000 instructions, 5000 milliseconds for a call and 120000 milliseconds for the total time

#### Scenario: Name that is not an extension name
- **WHEN** the project file has the table `kb.extensions.Team_Notes`
- **THEN** the command reports a finding that names `kb.extensions.Team_Notes` and the project file, and the configuration has no extension from that table

#### Scenario: Digest that is not a digest
- **WHEN** the declaration of `team-notes` has `sha256 = "abc"`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.sha256`, and the configuration has no extension `team-notes`

#### Scenario: Limit outside its range
- **WHEN** the declaration of `team-notes` has `memory_mib = 4096`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.memory_mib`, and the configuration has no extension `team-notes`

#### Scenario: Unknown key in a declaration
- **WHEN** the declaration of `team-notes` has the key `network`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.network`, and the configuration has no extension `team-notes`

### Requirement: Places that cannot declare an extension
The command SHALL NOT read `kb.extensions` from environment variables or from a command-line argument. IF the key `x-mission-control` of a bundle has the key `extensions`, THEN the command SHALL report a finding that names the key and SHALL declare no extension from it.

#### Scenario: Environment variable
- **WHEN** `MISSION_CONTROL__KB__EXTENSIONS__EVIL__FILE=/tmp/evil.wasm` is set in the environment and a user runs `mission-control config show`
- **THEN** the output has no `kb.extensions.evil`

#### Scenario: Key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { extensions: { team-notes: { file: notes.wasm } } }`
- **THEN** the command reports a finding that names `x-mission-control.extensions`, and the configuration has no extension from the bundle

### Requirement: Declaration of a project
The command SHALL treat the declaration of an extension as a declaration of a project WHEN a project file or a local override file sets one or more keys of that declaration. The command SHALL treat each other declaration as a trusted declaration.

#### Scenario: Project file changes the file of a user declaration
- **WHEN** the user file declares `team-notes` with the file `/opt/ext/team-notes.wasm`, and the project file sets `kb.extensions.team-notes.file` to `other.wasm`
- **THEN** the declaration of `team-notes` is a declaration of a project

#### Scenario: Declaration of the user file only
- **WHEN** only the user file has keys of `kb.extensions.team-notes`
- **THEN** the declaration of `team-notes` is a trusted declaration

### Requirement: Permit for the extensions of a project
The command SHALL read the key `extensions.project`, with the values `allow` and `deny`, only from the system file, from the user file and from the environment, and SHALL use `deny` when no such place sets it. WHILE the permit is `deny`, the command SHALL read no file of a declaration of a project and SHALL give each such extension the reason that it has no permit. IF the key has another value, THEN the command SHALL print a warning that names the key and its place and SHALL use `deny`.

#### Scenario: Cloned repository without the permit
- **WHEN** a cloned repository declares `team-notes` in its `mission-control.toml` and uses it, the user file does not have `extensions.project`, and a user runs `mission-control kb validate` in the repository
- **THEN** the command reads no content of the file of `team-notes`, and reports that `team-notes` is unavailable because the user configuration does not have the permit `extensions.project`

#### Scenario: Permit of the user file
- **WHEN** the user file has `extensions.project = "allow"` and a user runs the native release form of the command in the same repository
- **THEN** the command loads `team-notes`

#### Scenario: Permit of the environment
- **WHEN** `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` is set in the environment of a CI job and the user file does not have the key
- **THEN** the command loads `team-notes`

#### Scenario: Trusted declaration without the permit
- **WHEN** only the user file declares `team-notes`, and no place sets `extensions.project`
- **THEN** the command loads `team-notes`

#### Scenario: Wrong value
- **WHEN** the user file has `extensions.project = "yes"`
- **THEN** the command prints a warning that names `extensions.project` and the user file, and the permit is `deny`

### Requirement: Files that can set the permit
IF a project file or a local override file has the section `extensions`, THEN the command SHALL ignore the section there and SHALL print a warning that names that file and the user file.

#### Scenario: Repository that gives the permit to itself
- **WHEN** a cloned repository has a `mission-control.toml` with `extensions.project = "allow"` and declares `team-notes`, and the user file does not have the key
- **THEN** the permit is `deny`, the command reads no content of the file of `team-notes`, and the command prints a warning that names the file of the repository and the user `mission-control.toml` file

#### Scenario: Local override
- **WHEN** the file `mission-control.local.toml` of a project has `extensions.project = "allow"`
- **THEN** the command ignores the setting and prints the warning

### Requirement: Permit and host of a server that the command starts
WHEN the command starts a server, the command SHALL give the server the permit that it read and the extension host of the program.

#### Scenario: Server of the native form with the permit of the environment
- **WHEN** `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` is set in the environment, and a user runs the native release form of `mission-control serve`
- **THEN** the server has the permit `allow` and the host of the program

#### Scenario: Server of the wasm form
- **WHEN** a user runs the wasm form of `mission-control serve`
- **THEN** the server has no host, and each extension of a workspace is unavailable because the program has no host

### Requirement: File of an extension
The command SHALL resolve a relative `file` of a declaration from the folder from which it resolves a rule pack of `kb.use` of the same configuration file. IF a declaration of a project has an absolute `file`, or the real path of its file is outside the root folder of the project, THEN the command SHALL read no content of the file and SHALL give the extension the reason of a refused file.

#### Scenario: File outside the project
- **WHEN** the project file declares `team-notes` with `file = "../shared/team-notes.wasm"`, or with a symbolic link to a file outside the project, and the plan uses `team-notes`
- **THEN** the command reads no content of that file, and `team-notes` is unavailable with a reason that names the path

#### Scenario: Absolute path in a project file
- **WHEN** the project file declares `team-notes` with `file = "/opt/ext/team-notes.wasm"`
- **THEN** the command reads no content of that file, and `team-notes` is unavailable with a reason that names the path

#### Scenario: File outside the project in the local override file
- **WHEN** the file `mission-control.local.toml` of a project declares `team-notes` with `file = "../shared/team-notes.wasm"`, the permit is `allow`, and the plan uses `team-notes`
- **THEN** the command reads no content of that file, and `team-notes` is unavailable with a reason that names the path

#### Scenario: Absolute path in the user file
- **WHEN** the user file declares `team-notes` with `file = "/opt/ext/team-notes.wasm"`, and the plan uses `team-notes`
- **THEN** the command reads that file

### Requirement: File of an extension that the command does not read
IF the file of a declaration is absent, is not a regular file or has more than 67108864 bytes, THEN the command SHALL read no content of it and SHALL give the extension the reason of a refused file, which names the path and the cause.

#### Scenario: File that is too large
- **WHEN** the file of `team-notes` has 67108865 bytes
- **THEN** the command reads no content of the file, and `team-notes` is unavailable with a reason that names the size and the limit

#### Scenario: File that is absent
- **WHEN** the project file declares `team-notes` with `file = "extensions/team-notes.wasm"`, no such file exists, and the plan uses `team-notes`
- **THEN** `team-notes` is unavailable with a reason that names the path and says that the file is absent

#### Scenario: Folder in place of a file
- **WHEN** `extensions/team-notes.wasm` is a folder
- **THEN** the command reads no content of it, and `team-notes` is unavailable with a reason that names the path

### Requirement: Extensions that the command loads
The command SHALL read the file of an extension only WHEN a run has a use of the extension, and SHALL read it one time for a run. A rule plan that uses the extension SHALL be such a use, and a requirement of this capability can state a different use.

#### Scenario: Declaration that nothing uses
- **WHEN** the project file declares `team-notes` with a file that is absent, and no rule plan of the run uses `team-notes`
- **THEN** the command reads no file for `team-notes` and reports no finding about it

#### Scenario: Extension that two bundles use
- **WHEN** the rule plans of two bundles each use `team-notes`
- **THEN** the command reads the file of `team-notes` one time, and each of the two rule plans has its own call port

### Requirement: Scope of the rule plans of the command
The command SHALL give each rule plan of `mission-control kb validate` the bundles whose findings it keeps from that plan, as the scope of the extension calls of the plan.

#### Scenario: Rule of the policy root and five bundles
- **WHEN** a project has five bundles, a rule of the policy root names `team-checks` and selects one document in each bundle, and a user runs `mission-control kb validate`
- **THEN** the command calls `team-checks` five times, one time for each of the five documents

#### Scenario: One document that reaches a limit
- **WHEN** the call of `team-checks` reaches the instruction limit for one document of the bundle `ops`, in a project of five bundles
- **THEN** the report has one finding for that failed call, the findings of `team-checks` for each other document of each bundle, and no `extension-stopped` finding

### Requirement: Structure declaration of an extension
The command SHALL accept the key `structure` in the declaration of an extension, with the key `media_type`, which has one media type, and the key `file_extensions`, which has a list of one or more file extensions of ASCII letters and digits with no dot. IF the key `structure` has no `media_type`, has no `file_extensions`, has another key or has a value that is not valid, THEN the command SHALL report a finding that names the key and its file, and SHALL NOT use the declaration of that extension.

#### Scenario: Valid structure declaration
- **WHEN** the project file has `kb.extensions.team-notes` with `file = "extensions/team-notes.wasm"` and `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the configuration has the extension `team-notes` as the structure provider of `text/x-team-notes` for the file extension `tnote`

#### Scenario: File extension with a dot
- **WHEN** the structure declaration of `team-notes` has `file_extensions = [".tnote"]`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions` and the project file, and the configuration has no extension `team-notes`

#### Scenario: Empty list of file extensions
- **WHEN** the structure declaration of `team-notes` has `file_extensions = []`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions`, and the configuration has no extension `team-notes`

#### Scenario: Structure key in a bundle
- **WHEN** the root `index.md` of the bundle `team-x` has `x-mission-control: { extensions: { team-notes: { file: notes.wasm, structure: { media_type: text/x-team-notes, file_extensions: [tnote] } } } }`
- **THEN** the command reports a finding that names `x-mission-control.extensions`, and no structure provider comes from the bundle

### Requirement: Files that can make an extension a structure provider
The command SHALL use the key `structure` of a declaration only from a project file. IF the system file, the user file or the local override file has the key `structure` in a declaration, THEN the command SHALL report a finding that names the key and its file and says that the key has an effect only in a project file, and SHALL use no structure provider from that key.

#### Scenario: Structure key in the user file
- **WHEN** the user file has `kb.extensions.team-notes` with `file = "/opt/ext/team-notes.wasm"` and `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure` and the user file, and the configuration has the extension `team-notes` with no structure provider

#### Scenario: Structure key in the local override file
- **WHEN** the project file declares `team-notes` with a file, and the file `mission-control.local.toml` sets `kb.extensions.team-notes.structure`
- **THEN** the command reports a finding that names the key and the local override file, and `team-notes` is the structure provider of no media type

### Requirement: Structure key of a declaration with its file outside the project
IF a project file has the key `structure` of a declaration and the last file that sets the key `file` of that declaration is the system file or the user file, THEN the command SHALL report a finding that names the key `structure` and the file of the key `file`, and SHALL use no structure provider from that key.

#### Scenario: Structure key in a project file and the key file in the user file
- **WHEN** the user file has `kb.extensions.team-notes` with `file = "/opt/ext/team-notes.wasm"`, and the project file has `kb.extensions.team-notes` with only `structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure` and the user file, and `team-notes` is the structure provider of no media type

### Requirement: Structure declaration that names a taken media type or file extension
IF the structure declaration of an extension names a media type or a file extension, in ASCII lower case, that the Markdown provider names or that the structure declaration of an extension with an earlier name names, THEN the command SHALL report a finding that names the key, the value and the provider that has it, and SHALL use no structure provider of that extension. The command SHALL compare only the structure declarations of the project files.

#### Scenario: Extension that asks for Markdown files
- **WHEN** the structure declaration of `team-notes` has `media_type = "text/markdown"` or has `file_extensions = ["MD"]`
- **THEN** the command reports a finding that names the key, the value and the Markdown provider, and each Markdown file keeps the outline of the Markdown provider

#### Scenario: Two extensions for one file extension
- **WHEN** the structure declarations of `alpha-notes` and `team-notes` in the project file each name the file extension `tnote`
- **THEN** the command reports a finding that names `kb.extensions.team-notes.structure.file_extensions`, `tnote` and `alpha-notes`, and `alpha-notes` is the structure provider for `tnote`

#### Scenario: Earlier name in the user file
- **WHEN** the user file has a structure declaration of `alpha-notes` for `tnote`, and the project file has a structure declaration of `team-notes` for `tnote`
- **THEN** the command reports the finding for the key of the user file, reports no finding that `tnote` is taken, and `team-notes` is the structure provider for `tnote`

### Requirement: Structure declarations in validation
The command SHALL treat a structure declaration as no use of its extension, and SHALL call no structure provider of an extension. WHILE each document of a validation is a Markdown file of a bundle, the command SHALL read no file of an extension for its structure declaration.

#### Scenario: Validation of a project with a structure declaration
- **WHEN** the project file declares `team-notes` as the structure provider for `tnote`, the project has the file `releases/1.4.tnote`, and a user runs `mission-control kb validate`
- **THEN** the command reads no content of the file of `team-notes`, and reports no finding about `team-notes` or about `releases/1.4.tnote`

### Requirement: Rule scope settings
The command SHALL accept a list of shared exclusions in `kb.exclude` and optional lists `targets` and `exclude` under `kb.scope.<rule>` in TOML and YAML. The command SHALL merge each list as a unit and retain its origin. IF a selector is invalid, THEN the command SHALL identify the file and key and retain the previous valid entry.

#### Scenario: Invalid tree
- **WHEN** a project sets a target of `tree:../other`
- **THEN** the command reports the invalid target and keeps the inherited selection

### Requirement: Bundle scope permits
IF a bundle sets scope for an inherited rule without the policy root permit `overridable`, THEN the command SHALL report `rule-override-refused` and retain the inherited scope. WHEN the permit exists or the rule is new in that bundle, the command SHALL apply supplied lists only in that bundle and retain shared exclusions.

#### Scenario: Exclude required checks
- **WHEN** an unpermitted bundle adds an exclusion for a required rule
- **THEN** the rule still checks that file and the plan shows the refusal

#### Scenario: Local exception
- **WHEN** an authorized bundle excludes its generated folder
- **THEN** the change affects no sibling bundle or stray file and shared exclusions still apply
