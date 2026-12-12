# Spec Delta

## ADDED Requirements

### Requirement: Rule commands on Windows
WHERE the command runs on Windows, the command SHALL read the targets and the pack paths of `kb rules list`, `kb rules show`, `kb rules check` and `kb rules test` as paths of Windows, and SHALL read each `kb.use` path of a project file and each fixture path of a pack relative to its file, with `/` or `\` between names.

#### Scenario: Pack path with backslash
- **WHEN** a user runs `mission-control kb rules check rules\notes.yaml` on Windows in `C:\code`, and the pack has no problem
- **THEN** the command checks `C:\code\rules\notes.yaml` and exits with 0

#### Scenario: Fixture of a pack on Windows
- **WHEN** `C:\code\rules\notes.yaml` has a test case with `fixture: fixtures/open-ticket`, and a user runs `mission-control kb rules test rules\notes.yaml` on Windows in `C:\code`
- **THEN** the command runs the test case on `C:\code\rules\fixtures\open-ticket`

#### Scenario: Extension of a test case on Windows
- **WHEN** the permit is `allow`, `C:\code\mission-control.toml` declares `team-checks` with the file `extensions/team_checks.wasm`, and a user runs `mission-control kb rules test rules\notes.yaml` on Windows in `C:\code`
- **THEN** the command reads `C:\code\extensions\team_checks.wasm` for the test case of `release-note-fix-has-ticket`, and reports the test case as passed

### Requirement: Backslash in the paths of packs and fixtures on Linux and macOS
WHERE the command runs on Linux or macOS, the command SHALL read `\` as a separator between names in each `kb.use` path of a project file and in each fixture path of a pack, as on Windows.

#### Scenario: Pack and fixture with a backslash on Linux
- **WHEN** `/code/mission-control.toml` has `kb.use = ["rules\notes.yaml"]`, `/code/rules/notes.yaml` has a test case with `fixture: fixtures\open-ticket`, and a user runs `mission-control kb rules test` on Linux in `/code`
- **THEN** the command tests the pack `/code/rules/notes.yaml`, and runs the test case on `/code/rules/fixtures/open-ticket`

### Requirement: Paths in the output of the rule commands
The rule commands SHALL name the file of a pack and the folder of a fixture in the text output in the form of the platform, and in a JSONL record with `/` between names on each system.

#### Scenario: Rule list on Windows
- **WHEN** a user runs `mission-control kb rules list` on Windows in `C:\code`, and the configuration uses `rules/notes.yaml`
- **THEN** the text output names `rules\notes.yaml` as the source of each rule of the pack, and each JSONL `rule` record of the pack has `"source":"rules/notes.yaml"`

#### Scenario: Test result on Windows
- **WHEN** a user runs `mission-control kb rules test rules\notes.yaml --format jsonl` on Windows in `C:\code`
- **THEN** each `test` record has `"pack":"rules/notes.yaml"`, and its `fixture` has `/` between names
