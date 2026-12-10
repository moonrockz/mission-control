# Spec Delta

## ADDED Requirements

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
