# cli/kb-validate Specification

## Purpose
Let a user check OKF bundles, a set of related documents or one document from the command line, with the built-in rules, profiles and rule packs, and get findings as text or JSONL.

The targets select which findings the command reports. They do not limit what the rules read: every rule reads the whole bundle and its link graph, so a check of one file still finds a broken link to it.

```text
kb validate docs/decisions/0001.md --related
        |
        v
load the bundle that holds the file --> run every active rule on the whole bundle
        |                                          |
        v                                          v
target set = 0001.md + linked documents --> keep the findings for the target set
                                                   |
                                                   v
                                         report as text or JSONL
```

## Requirements

### Requirement: Validate command
WHEN a user runs `mission-control kb validate`, the command SHALL load the bundles that hold the targets, run the active rules over each loaded bundle, and report the findings for the target set. WHEN the user gives no target, the command SHALL use the current directory as the target.

#### Scenario: Valid bundle
- **WHEN** a user runs `mission-control kb validate docs` and the bundle under `docs` has no findings
- **THEN** the command prints a summary with zero errors and exits with 0

#### Scenario: Bundle with an error
- **WHEN** a concept of the bundle under `docs` has no `type` in a v0.2 bundle
- **THEN** the command reports a `concept-missing-type` error for that concept and exits with 1

### Requirement: Directory and file targets
WHEN a target is a directory, the command SHALL add each document of each bundle at or under that directory to the target set. WHEN a target is a Markdown file, the command SHALL load the bundle that holds the file and SHALL add only that document to the target set.

#### Scenario: One document
- **WHEN** a user runs `mission-control kb validate docs/decisions/0001.md`
- **THEN** the command reports the findings for `/decisions/0001.md` and no findings for other documents of the bundle

#### Scenario: Broken link found from the target
- **WHEN** `0001.md` links to `/decisions/0009.md` and that file does not exist
- **THEN** the report for the target `0001.md` contains the `link-broken` finding

### Requirement: Missing target
IF a target path does not exist, THEN the command SHALL print a message that names the path and SHALL exit with the usage exit code 2.

#### Scenario: Path that does not exist
- **WHEN** a user runs `mission-control kb validate nothing-here`
- **THEN** the command prints a message that names `nothing-here` and exits with 2

### Requirement: Select filter
WHEN a user gives one or more `--select KEY=VALUE` options, the command SHALL keep in the target set only the documents that match every filter. The keys `type`, `status`, `tag` and `bundle` SHALL match the concept type, the effective status, a tag and the bundle label. The command SHALL match any other key as a frontmatter field.

#### Scenario: Filter by type
- **WHEN** a user runs `mission-control kb validate docs --select type=Decision`
- **THEN** the command reports findings only for concepts with the type `Decision`

#### Scenario: Filter by field
- **WHEN** a user runs `mission-control kb validate docs --select owner=platform`
- **THEN** the command reports findings only for concepts whose `owner` field has the value `platform`

### Requirement: Targets from standard input
WHEN a user gives `--stdin`, the command SHALL read targets from standard input, one target on each line. The command SHALL read a line that starts with `{` as a JSONL record that names a bundle and a path, and SHALL read each other non-empty line as a file or directory path.

#### Scenario: Findings piped back in
- **WHEN** a user pipes the `finding` records of one run into `mission-control kb validate --stdin`
- **THEN** the target set is the documents that those findings name

#### Scenario: Record without a document
- **WHEN** a line of standard input is a JSONL record without a bundle and a path
- **THEN** the command prints a message that names the line number and exits with 2

### Requirement: Related documents
WHEN a user gives `--related`, the command SHALL add to the target set the documents that the link graph connects to the targets within the given depth. The depth SHALL default to 1 and SHALL be 1 or more. The direction SHALL default to `both`.

#### Scenario: Default depth and direction
- **WHEN** a user runs `mission-control kb validate docs/specs/auth/spec.md --related` and a change delta links to that spec
- **THEN** the target set contains the spec, the documents that the spec links to, and the change delta

#### Scenario: Depth zero
- **WHEN** a user runs `mission-control kb validate docs --related=0`
- **THEN** the command prints a usage message and exits with 2

### Requirement: Link direction
WHEN a user gives `--direction out`, the command SHALL follow only the links from a document. WHEN a user gives `--direction in`, the command SHALL follow only the links to a document. WHEN a user gives `--direction both`, the command SHALL follow the links in both directions.

#### Scenario: Only dependents
- **WHEN** a user runs `mission-control kb validate a.md --related --direction in`
- **THEN** the target set contains `a.md` and the documents that link to `a.md`, and not the documents that `a.md` links to

#### Scenario: Unknown direction
- **WHEN** a user runs `mission-control kb validate a.md --related --direction up`
- **THEN** the command prints a usage message that names `up` and exits with 2

### Requirement: Rule sources
WHEN a user gives `--use VALUE`, the command SHALL turn on the built-in profile with that name, the YAML rule pack at that path, or the standalone `.rego` policy file at that path. IF the value is not the name of a built-in profile and is not the path of a file, THEN the command SHALL print a message that names the value and SHALL exit with 2.

#### Scenario: Built-in profile
- **WHEN** a user runs `mission-control kb validate openspec --use openspec`
- **THEN** the command also runs the rules of the OpenSpec profile

#### Scenario: Rule pack
- **WHEN** a user runs `mission-control kb validate docs --use rules/decisions.yaml`
- **THEN** the command also runs the rules of that rule pack

#### Scenario: Standalone Rego policy file
- **WHEN** a user runs `mission-control kb validate docs --use rules/decisions.rego`
- **THEN** the command compiles and runs the exported OKF rules of that `.rego` policy file

### Requirement: Default rules
The command SHALL always run the OKF conformance rules and the advisory rules at their default severities, in addition to the rules of the active profiles and rule packs.

#### Scenario: No rule sources
- **WHEN** a user runs `mission-control kb validate docs` with no `--use` option and no configuration
- **THEN** the command runs the conformance and advisory rules only

### Requirement: Findings outside the target set
The command SHALL report each finding whose subject is a configuration file, a profile or a rule pack, whatever the target set is.

#### Scenario: Invalid rule pack with a file target
- **WHEN** a user checks one document with a rule pack that has an invalid rule
- **THEN** the report contains the `rule-pack-invalid` finding for that pack

### Requirement: Strict mode
WHEN a user gives `--strict`, the command SHALL fail for a warning as well as for an error. WHEN a user does not give `--strict`, the command SHALL fail only for an error.

#### Scenario: Warning only
- **WHEN** the report of a run has one warning and no error
- **THEN** the command exits with 0 without `--strict` and with 1 with `--strict`

### Requirement: Severity options
WHEN a user gives `--severity RULE=LEVEL`, the command SHALL apply that severity to the rule as a command-line layer. WHEN a user gives `--skip RULE`, the command SHALL turn off the rule as a command-line layer. The command SHALL apply both options under the layer policy of the configuration.

#### Scenario: Raise a severity
- **WHEN** a user runs `mission-control kb validate docs --severity concept-missing-title=error`
- **THEN** the command reports each missing title as an error

#### Scenario: Unknown level
- **WHEN** a user runs `mission-control kb validate docs --severity concept-missing-title=loud`
- **THEN** the command prints a usage message that names `loud` and exits with 2
