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

### Requirement: Containment facts in validation
WHEN the command validates a document of a live change of the OpenSpec tree, the command SHALL give the resource view of that document the containment fact that the server gives it, from the same function of the canonical identity of the workspace and the path in it, with the identifier of the live intent item as its value and with the built-in origin. The command SHALL give no containment fact to a document of an archived change.

#### Scenario: Pack rule that selects the containment fact
- **WHEN** the project configuration has `kb.use = ["openspec", "./rules/owner.yaml"]`, the pack `rules/owner.yaml` has a rule that selects `member-of` with the identifier of the live change `add-status` and requires the field `owner`, and `proposal.md` of `add-status` has no field `owner`
- **THEN** `mission-control kb validate openspec` reports the finding on `proposal.md`, and the scorecard of `proposal.md` in the server has the same finding

#### Scenario: Document of an archived change
- **WHEN** the command validates a document of an archived change that has no written field `member-of`, with the same pack
- **THEN** the rule does not select the document

#### Scenario: Same identifier in two checkouts
- **WHEN** two checkouts of one project are in two folders, and in each folder `kb validate openspec` and the server give the containment fact to `proposal.md` of `add-status`
- **THEN** in each folder the two values are the same identifier, and the identifiers of the two folders are different

### Requirement: Pack vocabulary in validation
WHEN the command validates a bundle, the command SHALL give each rule only the vocabulary that the library gives it for its permit (`Pack vocabulary that a rule counts` of `okf/rule-packs`). The command SHALL report a field that only a bundle pack defines for a rule of the policy root without the permit for the facts of lower layers.

#### Scenario: Root rule that used a bundle vocabulary
- **WHEN** `guide.md` of the bundle `team-x` has the key `audience`, only a pack of the bundle layer of `team-x` defines `audience` in its vocabulary, and a user runs `mission-control kb validate team-x`
- **THEN** the command reports `frontmatter-unknown-key` for `audience` on `guide.md`, which the release before this change did not report

#### Scenario: Pack rule with the profile of the command line
- **WHEN** the project configuration names only a pack with an error rule that selects `type: Change` and requires `owner`, a proposal has no frontmatter, and a user runs `mission-control kb validate openspec --use openspec`
- **THEN** the command reports the error of that rule on the proposal, as the release before this change does

### Requirement: Reads of the policy files in validation
WHEN the command makes a rule plan, the command SHALL check, before it reads a configuration file, a rule pack or a standalone Rego policy, that the file is a regular file of at most 2 MiB, that the real path of a source that a bundle layer names is in the bundle root, and that the real path of a source that a project file names is in the workspace root. The command SHALL load each source with the loader of `Rego classifier admission before reads` of `okf/rego-rules`.

#### Scenario: Bundle pack larger than the read limit
- **WHEN** a pack of the bundle layer of `docs` has 2200134 bytes and a valid rule, and a user runs `mission-control kb validate docs`
- **THEN** the command reads no content of the pack, reports `rule-pack-invalid` that names the pack and the limit, runs no rule of the pack, and the rule plan of the server for `docs` is the same

#### Scenario: Project pack outside the workspace
- **WHEN** `mission-control.toml` names `rules/team.yaml`, which is a symbolic link to a file outside the workspace
- **THEN** the command reads no content of that file and reports `rule-pack-invalid` that names the path

#### Scenario: Pack that the user file names
- **WHEN** the user file names a pack in the home folder of the person, and that pack is a regular file of 10 KiB
- **THEN** the command loads the pack

### Requirement: Built-in product profile
WHEN a user runs `mission-control kb validate` with `--use product`, the CLI SHALL recognize `product` as a built-in OKF profile and SHALL run the `ProductProfile` vocabulary, relations, and validation rules on the target bundles.

#### Scenario: Validate a product bundle with --use product
- **WHEN** a user runs `mission-control kb validate kb/billing --use product` on a bundle with a product missing a charter
- **THEN** the command reports a `product-missing-charter` error and exits with 1

#### Scenario: Standalone component bundle passes without --strict
- **WHEN** a user runs `mission-control kb validate kb/payments-api --use product` on a component-only bundle with a valid charter and no enclosing product
- **THEN** the command reports a `component-missing-product` warning and exits with 0

### Requirement: Paths of targets on Windows
WHERE the command runs on Windows, the command SHALL read a target as a path of Windows: a path with a drive and `\` or `/`, the same path in double quotes, a path that starts with `\\?\` and a drive, a path with a root and no drive, which is on the drive of the working folder, and a relative path with `\` or `/`.

#### Scenario: Absolute drive path
- **WHEN** a user runs `mission-control kb validate C:\Users\ana\kb` on Windows in `C:\code`, and `C:\Users\ana\kb` is a bundle
- **THEN** the command validates the documents of that bundle

#### Scenario: Relative path with backslash
- **WHEN** a user runs `mission-control kb validate docs\decisions\0001.md` on Windows in `C:\code`
- **THEN** the command reports the findings for `/decisions/0001.md` of the bundle `docs`

#### Scenario: Path in double quotes
- **WHEN** a user runs `mission-control kb validate "C:\code\docs"` on Windows, and the shell gives the double quotes to the command
- **THEN** the command validates the bundle at `C:\code\docs`

#### Scenario: Root without a drive
- **WHEN** a user runs `mission-control kb validate \code\docs` on Windows in `D:\work`
- **THEN** the command validates the bundle at `D:\code\docs`

### Requirement: Path forms that the command refuses
IF a target is a path relative to the current folder of a drive (`C:x`), a network path (`\\server\share\x` or `\\?\UNC\server\share\x`) or a device path (`\\.\x`), THEN the command SHALL print a message that names the path and the reason, SHALL read no file, and SHALL exit with the usage exit code 2.

#### Scenario: Path relative to the current folder of a drive
- **WHEN** a user runs `mission-control kb validate C:acme_retail` on Windows
- **THEN** the command prints a message that names `C:acme_retail` and says that a path with a drive needs `\` after the drive, and exits with 2

#### Scenario: Network path
- **WHEN** a user runs `mission-control kb validate \\fileserver\team\kb` on Windows
- **THEN** the command prints a message that names `\\fileserver\team\kb`, says that the `kb` commands do not read a network path, and tells the user to map the share to a drive letter, and exits with 2

### Requirement: Names that Windows does not open as a file
IF the command runs on Windows and a name of a target or of a path of a committed file is a name of only dots and spaces other than `.` and `..` (such as `...`), a device name in any case with or without an extension (`CON`, `PRN`, `AUX`, `NUL`, `COM1` to `COM9`, `LPT1` to `LPT9`), or a name with `:`, THEN the command SHALL refuse the path as not a path of a file or a folder, SHALL read no file, and SHALL exit with the usage exit code 2.

#### Scenario: Name of only dots on Windows
- **WHEN** a user runs `mission-control kb validate docs\...` on Windows
- **THEN** the command prints a message that names `docs\...` and says that it is not a path of a file or a folder, and exits with 2

#### Scenario: Device name on Windows
- **WHEN** a user runs `mission-control kb validate NUL` or `mission-control kb validate docs\a.md::$DATA` on Windows
- **THEN** the command prints a message that names the target and says that it is not a path of a file or a folder, reads no file, and exits with 2

#### Scenario: Device name on Linux
- **WHEN** a user runs `mission-control kb validate nul` on Linux in a folder with the bundle `nul`
- **THEN** the command validates the bundle `nul`

### Requirement: Working folder on a network path
IF the working folder of a `kb` command on Windows is a network path, THEN the command SHALL print a message that names the folder, says that the `kb` commands do not read a network path, and tells the user to map the share to a drive letter, and SHALL exit with 1.

#### Scenario: Shell in a share
- **WHEN** a user runs `mission-control kb validate` in PowerShell in `\\fileserver\team\kb`
- **THEN** the command prints the message that names `\\fileserver\team\kb`, and exits with 1

### Requirement: Backslash in a name on Linux and macOS
IF the command runs on Linux or macOS, and a target on the command line has a name that contains `\`, THEN the command SHALL print a message that names the path and says that the `kb` commands cannot read a name with `\`, and SHALL exit with 2.

#### Scenario: Name with a backslash
- **WHEN** a user runs `mission-control kb validate 'notes\old'` on Linux
- **THEN** the command prints a message that names `notes\old`, reads no file of `notes` or `old`, and exits with 2

### Requirement: Backslash in a path of a project file
WHEN the command reads a path from a committed file, such as the file of an extension declaration in a project file, the command SHALL read `\` and `/` as separators between names on each system.

#### Scenario: Extension file with a backslash on Linux
- **WHEN** the permit is `allow`, `/code/mission-control.toml` declares `team-checks` with the file `extensions\team_checks.wasm`, and a user runs `mission-control kb validate docs` on Linux in `/code`
- **THEN** the command reads `/code/extensions/team_checks.wasm` for the rules of `team-checks`

#### Scenario: Extension file with a backslash on Windows
- **WHEN** the permit is `allow`, `C:\code\mission-control.toml` declares `team-checks` with the file `extensions\team_checks.wasm`, and a user runs `mission-control kb validate docs` on Windows in `C:\code`
- **THEN** the command reads `C:\code\extensions\team_checks.wasm` for the rules of `team-checks`

### Requirement: Bundles below a folder whose name starts with a dot
WHEN the command looks for bundles at, above or below a folder, the command SHALL find a bundle whose path has a name that starts with `.` above the folder of the search. It SHALL ignore a name that starts with `.` only below the folder of the search.

#### Scenario: Worktree in a dot folder
- **WHEN** a user runs `mission-control kb validate docs` in `/home/ana/.t3/worktrees/repo`, and `docs` is a bundle
- **THEN** the command validates the documents of `docs`, and does not print "no OKF bundle is at or above"

#### Scenario: Dot folder below the search
- **WHEN** a user runs `mission-control kb validate` in `/home/ana/repo`, and `/home/ana/repo/.cache/kb/index.md` declares `okf_version`
- **THEN** the command does not validate `.cache/kb`

### Requirement: Label of a bundle outside the working folder on Windows
WHERE the command runs on Windows, the label of a bundle outside the working folder SHALL be the drive letter followed by the names of the folder of the bundle, with `/` between them. WHEN `--stdin` gives a record with such a label, the command SHALL read the bundle at that folder of that drive.

#### Scenario: Bundle on another drive
- **WHEN** a user runs `mission-control kb validate D:\kb --format jsonl` on Windows in `C:\code`, and `D:\kb\a.md` has a finding
- **THEN** the `finding` record has `"bundle":"D/kb"` and `"path":"/a.md"`

#### Scenario: Label read back
- **WHEN** a user pipes that record into `mission-control kb validate --stdin` on Windows in `C:\code`
- **THEN** the target set is `/a.md` of the bundle at `D:\kb`

### Requirement: One folder with two spellings on Windows
WHERE the command runs on Windows, the command SHALL treat two paths that differ only in the case of letters, or in dots and spaces at the end of a name, as one folder or one file, and SHALL load and report each bundle, each file target and each rule pack one time.

#### Scenario: Two spellings of one bundle
- **WHEN** a user runs `mission-control kb validate C:\Code\Docs c:\code\docs` on Windows, and the folder is a bundle with one finding
- **THEN** the command reports the finding one time

#### Scenario: Two spellings in two file targets
- **WHEN** a user runs `mission-control kb validate B\other.md b\bad.md` on Windows in `C:\code`, `C:\code\b` is a bundle, and `bad.md` has one finding
- **THEN** the command reports the finding of `bad.md`, and exits with 1

#### Scenario: Name with a dot at the end
- **WHEN** a user runs `mission-control kb validate b b.` on Windows in `C:\code`, and `C:\code\b` is a bundle with one finding
- **THEN** the command reports the finding one time

#### Scenario: Two spellings of one pack in kb.use
- **WHEN** `kb.use` of the project file names `rules/notes.yaml` and `RULES/Notes.yaml`, and a user runs `mission-control kb validate docs --format jsonl` on Windows in `C:\code`
- **THEN** the command loads the pack one time and reports no `rule-override-refused` finding

### Requirement: Entry that the command cannot read
IF a folder that the command loads has an entry that the command cannot read, THEN the command SHALL print a message that names the path of the entry in the form of the platform and the reason that the system gave, and SHALL exit with 1. The command SHALL still find a folder that has such an entry as a folder.

#### Scenario: Locked entry in a bundle
- **WHEN** `C:\code\docs\locked.md` cannot be opened ("Access is denied"), and a user runs `mission-control kb validate docs` on Windows in `C:\code`
- **THEN** the command prints a message that names `C:\code\docs\locked.md` and the reason `Access is denied`, does not say that `C:\code\docs` does not exist, and exits with 1

### Requirement: Paths in the messages and the text output
The `kb` commands SHALL name each path of the machine in a message and in the text output in the form of the platform: relative to the working folder with the separator of the platform when the path is below it, and else absolute. A message SHALL name the path that the command read, with its drive or root.

#### Scenario: Finding in the text form on Windows
- **WHEN** a user runs `mission-control kb validate docs` on Windows in `C:\code`, and `/decisions/0001.md` of the bundle has a `concept-missing-type` error on line 1
- **THEN** the line of the finding starts with `docs\decisions\0001.md:1:`

#### Scenario: Missing bundle on Windows
- **WHEN** a user runs `mission-control kb validate C:\Users\ana\empty` on Windows, and no bundle is at or above the folder
- **THEN** the message names `C:\Users\ana\empty`

#### Scenario: Path longer than the limit of Windows
- **WHEN** a user runs `mission-control kb validate` with a target of 300 characters on Windows, and the target exists
- **THEN** the message names the target and the limit of 260 characters, and does not say that the target does not exist

#### Scenario: Missing bundle on Linux
- **WHEN** a user runs `mission-control kb validate /srv/empty` on Linux in `/home/ana`, and no bundle is at or above the folder
- **THEN** the message names `/srv/empty`

### Requirement: Paths in the JSONL records of the knowledge commands
The `kb` commands SHALL write each path in each field of a JSONL record, also in a message or a reason, with `/` between names on each system, SHALL write a path below the working folder relative to it, and SHALL name no absolute folder of the host except as the requirement "Paths outside the working folder in the JSONL records" states. WHEN two runs on two systems have the same folders below the working folder and no such path, the records SHALL be equal.

#### Scenario: Same records on Windows and Linux
- **WHEN** a user runs `mission-control kb validate docs --format jsonl` in a copy of the same project on Windows and on Linux
- **THEN** the two outputs are equal

#### Scenario: Absent extension file on Windows
- **WHEN** the permit is `allow`, the project file declares `team-checks` with the file `extensions/absent.wasm`, which does not exist, and a user runs `mission-control kb validate docs --format jsonl` on Windows in `C:\code` and on Linux in `/code`
- **THEN** the `extension-unavailable` finding of the run on Windows names `extensions/absent.wasm`, and is equal to the finding of the run on Linux

### Requirement: Paths outside the working folder in the JSONL records
WHEN a JSONL record of a `kb` command names a path that is outside the working folder and outside each target, such as a rule pack that `kb.use` of a project file in a parent folder names, the `kb` commands SHALL write that path absolute, with `/` between names on each system. WHEN the reason of an extension file names a file outside the working folder, the `kb` commands SHALL write the text of the declaration with `/` between names instead.

#### Scenario: Rule pack of a parent folder on Windows and Linux
- **WHEN** the project file `mission-control.toml` in the project folder names the rule pack `rules/house.yaml` in `kb.use`, and a user runs `mission-control kb rules list --format jsonl` on Windows in `C:\code\docs` and on Linux in `/code/docs`
- **THEN** the `source` of each rule of the pack is `C:/code/rules/house.yaml` in the run on Windows and `/code/rules/house.yaml` in the run on Linux

### Requirement: Automatic OpenSpec tree discovery
WHEN a user runs `mission-control kb validate` on a directory containing a child `openspec/` tree, on an `openspec/` directory, or on a file inside an `openspec/` tree without `--use openspec`, the command SHALL discover that `openspec/` tree (checking a direct child `openspec/` before any enclosing `openspec/` ancestor) and SHALL activate the built-in `openspec` profile on the policy root layer.

#### Scenario: Validate openspec directory without --use flag
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate openspec`
- **THEN** the command loads the `openspec/` tree with the built-in `openspec` profile active on the policy root layer and reports OpenSpec findings

#### Scenario: Validate workspace root with openspec tree and no OKF bundle
- **WHEN** a repository has an `openspec/` tree and no OKF bundle, and a user runs `mission-control kb validate .` from the repository root
- **THEN** the command discovers `openspec/` under the target directory, activates the `openspec` profile, and reports findings for its documents

#### Scenario: Non-openspec ancestor with specs and config is not treated as an OpenSpec tree
- **WHEN** an ancestor folder not named `openspec` contains `config.yaml` and `specs/`, and a user runs `mission-control kb validate .` in a child folder with no OKF bundle and no `openspec/` tree
- **THEN** the command does not treat that ancestor as an OpenSpec tree and exits with 2

#### Scenario: Validate single OpenSpec file without --use flag
- **WHEN** a user runs `mission-control kb validate openspec/specs/status/spec.md` with no `--use` option and no configuration
- **THEN** the command loads the enclosing `openspec/` tree with the `openspec` profile active and reports findings for that specification only

#### Scenario: Mixed workspace validates both OKF bundles and openspec
- **WHEN** a workspace contains both `kb/index.md` and `openspec/`, and a user runs `mission-control kb validate .` without `--use openspec`
- **THEN** the command validates both `kb` and `openspec` with the `openspec` profile active

### Requirement: Rule scope in validation
WHEN a user runs `kb validate`, the command SHALL intersect the requested targets with each rule's effective selection and use the same workspace-relative paths as the server for the same project.

#### Scenario: Explicit selection
- **WHEN** a user selects two files and the rule excludes one
- **THEN** the excluded file gives no finding for that rule and other rules can check it

### Requirement: Declared types in the validation
WHEN a user runs `mission-control kb validate` in a workspace, the command SHALL use the declared types of that workspace. WHERE the command and the server use the same profiles and the same rule settings, the command SHALL give the same findings about a resource of a declared subtype as the server. The command SHALL report each ambiguous or circular declaration, and each RDF file that it cannot read, as a warning with the path of its file.

#### Scenario: Same result as the server
- **WHEN** a workspace with `product` in `kb.use` declares `Enterprise Suite` and has a document of that type without a charter
- **THEN** the command and the Problems panel both report `product-missing-charter` for that document

#### Scenario: Product profile is not active
- **WHEN** the same workspace does not have `product` in `kb.use` and the user does not give `--use product`
- **THEN** the command reports no finding of the product profile, as for a document with `type: Product Suite`

#### Scenario: Dictionary file with a syntax error
- **WHEN** the file `.mission-control/dictionary/types.ttl` has a Turtle syntax error and a user runs the command with `--strict`
- **THEN** the command reports the warning `declared-type-invalid` with the path of that file and the line of the error, and exits with 1

#### Scenario: Bundle outside a workspace
- **WHEN** a user validates a bundle folder that is in no workspace
- **THEN** the command uses the RDF files of that bundle only
