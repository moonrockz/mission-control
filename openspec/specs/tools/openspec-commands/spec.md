# tools/openspec-commands Specification

## Purpose
Give consumer repositories the shared OpenSpec commands as one released binary, so that a consumer runs a pinned tool and does not compile a script with its own MoonBit toolchain.

## Requirements

### Requirement: Snapshot check
WHEN a user runs `mission-control-tools openspec check`, the tools CLI SHALL compare each file that the lock records with its SHA-256 digest, SHALL check that the lock has the supported format and the file set of the schema that it names, and SHALL check that the default schema in `openspec/config.yaml` is that schema, without writing files.

#### Scenario: Valid snapshot
- **WHEN** the lock, the managed files and the config agree
- **THEN** the command prints `html-design snapshot: OK` and exits with 0

#### Scenario: Valid moonrockz-design snapshot
- **WHEN** the lock names `moonrockz-design` and the lock, the seven schema files and the config agree
- **THEN** the command prints `moonrockz-design snapshot: OK` and exits with 0

#### Scenario: Edited template
- **WHEN** a user edits `openspec/schemas/html-design/templates/design.html`
- **THEN** the command prints `openspec-ext: Extension drift: openspec/schemas/html-design/templates/design.html` to standard error, exits with 1 and keeps the edit

#### Scenario: Edited moonrockz-design template
- **WHEN** the lock names `moonrockz-design` and a user edits `openspec/schemas/moonrockz-design/templates/design.md`
- **THEN** the command prints `openspec-ext: Extension drift: openspec/schemas/moonrockz-design/templates/design.md` and exits with 1

#### Scenario: Wrong default schema
- **WHEN** `openspec/config.yaml` selects `spec-driven`
- **THEN** the command prints `openspec-ext: Default schema must be html-design` and exits with 1

#### Scenario: Wrong default schema for moonrockz-design
- **WHEN** the lock names `moonrockz-design` and `openspec/config.yaml` selects `html-design`
- **THEN** the command prints `openspec-ext: Default schema must be moonrockz-design` and exits with 1

### Requirement: Script messages
The tools CLI SHALL print the problem texts of the shared script: `Unsupported extension lock`, `Unexpected extension file set`, `Missing digest: <path>`, `Extension drift: <path>`, the line-endings text of the managed-bundles capability, and `Default schema must be <schema>` with the schema that the check selects, each after `openspec-ext: ` on standard error, without the source location that the script added.

#### Scenario: Malformed lock
- **WHEN** the lock is a JSON object without the format field
- **THEN** the command prints `openspec-ext: Unsupported extension lock` and exits with 1

#### Scenario: Schema text for html-design
- **WHEN** the check selects `html-design` and `openspec/config.yaml` selects `spec-driven`
- **THEN** the schema line is `openspec-ext: Default schema must be html-design`, as before this change

#### Scenario: CRLF template
- **WHEN** a managed template differs from its recorded digest only by CRLF line endings
- **THEN** the command prints `openspec-ext: Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.` and exits with 1

### Requirement: Missing inputs
WHEN the lock, a managed file or the config does not exist, the tools CLI SHALL report `Missing file: <path>` for that path and exit with 1.

#### Scenario: Deleted template
- **WHEN** a user deletes `openspec/schemas/html-design/templates/tasks.md`
- **THEN** the check prints `openspec-ext: Missing file: openspec/schemas/html-design/templates/tasks.md` and exits with 1

### Requirement: All problems in one run
WHEN a check finds more than one problem, the tools CLI SHALL report each problem in the order lock, managed files, config, and SHALL exit with 1.

#### Scenario: Drift and wrong schema
- **WHEN** a template is edited and the config selects `spec-driven`
- **THEN** the output has the drift line before the schema line

### Requirement: Bundle check
WHEN a user runs `mission-control-tools openspec check --bundle`, the tools CLI SHALL also report a problem when the lock does not record this tool module and version or when a managed file differs from the bundle in the binary, and WHEN the lock records a different tool module or version, the tools CLI SHALL report that problem first and then only the problems of the snapshot check.

#### Scenario: Pin moved without install
- **WHEN** the lock records tool version 0.1.0 and the binary is version 0.2.0
- **THEN** the command prints `openspec-ext: Extension lock records mission-control-tools 0.1.0; this is mission-control-tools 0.2.0. Run mission-control-tools openspec install.` and exits with 1

#### Scenario: Snapshot of the same version
- **WHEN** the repository was installed by the same tool version and nothing is edited
- **THEN** the command prints `html-design snapshot: OK` and exits with 0

#### Scenario: Same version of moonrockz-design
- **WHEN** the lock names `moonrockz-design`, the repository was installed by the same tool version and nothing is edited
- **THEN** the command prints `moonrockz-design snapshot: OK` and exits with 0

### Requirement: Repository argument
The tools CLI SHALL take one optional repository path after the `openspec` command and options, and SHALL use the current directory when no path is given.

#### Scenario: Check another repository
- **WHEN** a user runs `mission-control-tools openspec check ../consumer`
- **THEN** the command checks `../consumer` and reads no file of the current directory

### Requirement: Usage errors
WHEN the arguments name an unknown command, an unknown option or more than one repository path, the tools CLI SHALL print its usage to standard error and exit with 2 before it reads a file.

#### Scenario: Unknown command
- **WHEN** a user runs `mission-control-tools openspec lint`
- **THEN** the command prints the usage and exits with 2

### Requirement: Install
WHEN a user runs `mission-control-tools openspec install`, the tools CLI SHALL install the bundle of the selected schema of its version with the safety rules of the openspec-extensions and managed-bundles capabilities, SHALL write a format 2 lock that names the schema, and SHALL print `<schema>: OK (mission-control-tools <version>)`.

#### Scenario: Fresh repository
- **WHEN** a user installs into a directory without OpenSpec
- **THEN** the `html-design` schema files, `openspec/config.yaml` and the lock exist and the command exits with 0

#### Scenario: Fresh moonrockz-design repository
- **WHEN** a user runs `mission-control-tools openspec install --schema moonrockz-design` in a directory without OpenSpec
- **THEN** the seven files under `openspec/schemas/moonrockz-design/`, an `openspec/config.yaml` with `schema: moonrockz-design` and a lock with `"extension": "moonrockz-design"` exist, the command prints `moonrockz-design: OK (mission-control-tools <version>)` and exits with 0

#### Scenario: Hand copy of the released zip
- **WHEN** a repository has the files of `moonrockz-design.zip` of the same tools version, no lock, and a user runs `mission-control-tools openspec install --schema moonrockz-design`
- **THEN** the install keeps the files, because they have the bundle bytes, and writes the lock

#### Scenario: Hand-edited copy
- **WHEN** a repository has a copy of `openspec/schemas/moonrockz-design/` with an edited `schema.yaml` and no lock
- **THEN** the install prints `openspec-ext: Local or unmanaged file: openspec/schemas/moonrockz-design/schema.yaml. Review and move it aside before installing.`, exits with 1 and writes no file

### Requirement: Setup
WHEN a user runs `mission-control-tools openspec setup`, the tools CLI SHALL run the snapshot check of the schema that the lock names, SHALL refuse an OpenSpec CLI whose version is outside 1.14.3, 1.16.x, 2.2.x and 2.3.x with `Setup requires OpenSpec 1.14.3, 1.16.x, 2.2.x or 2.3.x`, and SHALL run `openspec init` for the core profile in the repository, with `--scope project` for OpenSpec 2, and with a temporary configuration directory that it removes after the process ends.

#### Scenario: Personal preferences differ
- **WHEN** the user's global OpenSpec preference is delivery by commands
- **THEN** setup generates the core skills and the global preference file is unchanged

#### Scenario: Setup of a moonrockz-design repository
- **WHEN** the lock names `moonrockz-design`, the snapshot check passes and `openspec --version` prints `2.3.0`
- **THEN** setup prints `moonrockz-design snapshot: OK`, runs `openspec init --scope project` for the core profile and exits with 0

#### Scenario: Wrong OpenSpec version
- **WHEN** `openspec --version` prints `1.13.0`, `1.14.2`, `1.15.0`, `1.17.0`, `2.1.1` or `2.4.0`
- **THEN** setup prints `openspec-ext: Setup requires OpenSpec 1.14.3, 1.16.x, 2.2.x or 2.3.x`, exits with 1 and runs no init

#### Scenario: OpenSpec 1.16 patch release
- **WHEN** `openspec --version` prints `1.16.0` or `1.16.1` and the snapshot check passes
- **THEN** setup runs `openspec init` for the core profile without `--scope` and exits with 0

#### Scenario: OpenSpec 2.2 patch release
- **WHEN** `openspec --version` prints `2.2.0` or `2.2.1` and the snapshot check passes
- **THEN** setup runs `openspec init --scope project` for the core profile and exits with 0

#### Scenario: OpenSpec 2.3 patch release
- **WHEN** `openspec --version` prints `2.3.0` or `2.3.1` and the snapshot check passes
- **THEN** setup runs `openspec init --scope project` for the core profile and exits with 0

#### Scenario: Unreadable OpenSpec version
- **WHEN** `openspec --version` cannot run, or prints a text that is not three numbers joined with `.`, such as `1.16` or `1.16.1-beta.1`
- **THEN** setup prints `openspec-ext: Setup requires OpenSpec 1.14.3, 1.16.x, 2.2.x or 2.3.x`, exits with 1 and runs no init

### Requirement: JSON check report
WHEN a user adds `--json` to `openspec check`, the tools CLI SHALL print one JSON object on standard output with the tool name and version, the check level, the repository path, an `ok` value and a list of problems, each with a code, an optional path and a message, and SHALL keep the exit code of the text mode.

#### Scenario: Drift as JSON
- **WHEN** a user runs `mission-control-tools openspec check --json` and a template is edited
- **THEN** standard output is a JSON object with `"ok": false` and one problem with the code `drift` and the template path, and the exit code is 1

#### Scenario: Unreadable repository as JSON
- **WHEN** a user runs `mission-control-tools openspec check --json /no/such/repo`
- **THEN** standard output is a JSON object with `"ok": false` and one problem with the code `error`, and the exit code is 1

### Requirement: Version command
WHEN a user runs `mission-control-tools version`, the tools CLI SHALL print `mission-control-tools <version>`.

#### Scenario: Plain version
- **WHEN** a user runs `mission-control-tools version`
- **THEN** the output is `mission-control-tools 0.1.0` for version 0.1.0

### Requirement: JSON version
WHEN a user runs `mission-control-tools version --json`, the tools CLI SHALL print a JSON object with the tool name, the version, the html-design bundle name in `"bundle"`, and the names of each bundle in the binary in `"bundles"`.

#### Scenario: Version for an agent
- **WHEN** an agent runs `mission-control-tools version --json`
- **THEN** the output is `{"tool":"mission-control-tools","version":"0.3.0","bundle":"html-design","bundles":["html-design","moonrockz-design","factory"]}` for version 0.3.0

### Requirement: Schema of an install
WHEN a user runs `openspec install`, the tools CLI SHALL select the schema that `--schema` names, else the schema that the lock names, else the schema that `openspec/config.yaml` names when it is `html-design` or `moonrockz-design`, else `html-design`.

#### Scenario: Update without the option
- **WHEN** the lock names `moonrockz-design` and a user runs `mission-control-tools openspec install` with a later tool version
- **THEN** the install updates the `moonrockz-design` files and the lock names `moonrockz-design`

#### Scenario: Config selects moonrockz-design
- **WHEN** a repository has no lock, `openspec/config.yaml` selects `moonrockz-design`, and a user runs `mission-control-tools openspec install`
- **THEN** the install installs `moonrockz-design` and does not change the schema line of the config

#### Scenario: Config selects a different schema
- **WHEN** a repository has no lock and `openspec/config.yaml` selects `spec-driven`
- **THEN** the install installs `html-design` and selects it in the config, as before this change

#### Scenario: Unknown schema name
- **WHEN** a user runs `mission-control-tools openspec install --schema spec-driven`
- **THEN** the command prints `unknown schema 'spec-driven'` and the usage to standard error and exits with 2 before it reads a file

### Requirement: No change of the installed schema
WHEN the lock names one schema and the install selects a different schema, the tools CLI SHALL stop with `Lock records <locked>; this install selects <selected>. Remove openspec/extensions.lock.json and the files of <locked> first to change the schema.` and exit with 1 before it writes a file.

#### Scenario: html-design lock and moonrockz-design option
- **WHEN** the lock names `html-design` and a user runs `mission-control-tools openspec install --schema moonrockz-design`
- **THEN** the command prints the message with `html-design` and `moonrockz-design`, exits with 1 and each file keeps its bytes

### Requirement: Schema of a check without a lock
WHEN the repository has no lock, or has a lock that the tools CLI cannot read as a supported lock, the tools CLI SHALL check the schema that `openspec/config.yaml` names when it is `html-design` or `moonrockz-design`, and `html-design` in each other case.

#### Scenario: moonrockz-design without a lock
- **WHEN** `openspec/config.yaml` selects `moonrockz-design` and the repository has no lock
- **THEN** the check prints `openspec-ext: Missing file: openspec/extensions.lock.json` and does not print `Default schema must be html-design`

#### Scenario: Unreadable lock in a moonrockz-design repository
- **WHEN** `openspec/config.yaml` selects `moonrockz-design` and the lock is the JSON object `{}`
- **THEN** the check prints `openspec-ext: Unsupported extension lock`, checks the files of `moonrockz-design`, and does not print `Default schema must be html-design`
