# cli/kb-rules Specification

## Purpose
Let a user see which rules and profiles are active, where each rule comes from, and whether a rule pack is valid and does what its author expects, before the rules run in `kb validate`.

## Requirements

### Requirement: Rule list
WHEN a user runs `mission-control kb rules list`, the command SHALL print each active rule with its name, its effective severity, its source and the layer that set its severity. The command SHALL use the same configuration, bundle keys and `--use` options as `kb validate`.

#### Scenario: Built-in and pack rules
- **WHEN** a user runs `mission-control kb rules list --use rules/decisions.yaml`
- **THEN** the list contains the advisory rule `concept-missing-title` with the source `advisory` and each rule of the pack with the source `rules/decisions.yaml`

#### Scenario: Rule list as JSONL
- **WHEN** a user runs `mission-control kb rules list --format jsonl`
- **THEN** each line is a `rule` record

### Requirement: Rule details
WHEN a user runs `mission-control kb rules show RULE`, the command SHALL print the rule name, its description, its default and effective severity, its source, whether it is overridable, the rule that it replaces, and each layer that changed it. IF no active rule has that name, THEN the command SHALL print a message that names the rule and SHALL exit with 1.

#### Scenario: Replaced rule
- **WHEN** the policy root marks `decision-needs-owner` as overridable, and a bundle pack defines `design-decision-needs-owner` that replaces `decision-needs-owner`
- **THEN** `kb rules show design-decision-needs-owner` names `decision-needs-owner` as the rule that it replaces

#### Scenario: Refused replacement
- **WHEN** the policy root defines `decision-needs-owner` without the overridable mark, and a bundle pack defines `design-decision-needs-owner` with `replaces: decision-needs-owner`
- **THEN** `kb rules show design-decision-needs-owner` prints no replaced rule, and `kb rules show decision-needs-owner` shows a rule that is active

#### Scenario: Unknown rule
- **WHEN** a user runs `mission-control kb rules show no-such-rule`
- **THEN** the command prints a message that names `no-such-rule` and exits with 1

### Requirement: Rule pack check
WHEN a user runs `mission-control kb rules check [PACK...]`, the command SHALL parse each given YAML rule pack or standalone `.rego` policy file, or each active pack and `.rego` policy when the user gives none, and SHALL report each problem as a `rule-pack-invalid` finding with the file path and the line. The command SHALL exit with 1 when it reports a problem.

#### Scenario: Valid pack
- **WHEN** a user runs `mission-control kb rules check rules/decisions.yaml` and the pack is valid
- **THEN** the command reports no finding and exits with 0

#### Scenario: Rule name not in kebab case
- **WHEN** a rule of the pack has the name `Decision_Owner`
- **THEN** the command reports a `rule-pack-invalid` finding with the line of that name and exits with 1

#### Scenario: Invalid standalone Rego policy
- **WHEN** a user runs `mission-control kb rules check rules/bad.rego` and the file has a Rego syntax error, or has no rule with `custom.okf.rule` metadata and no rule with `custom.okf.classifier` metadata
- **THEN** the command reports a `rule-pack-invalid` finding naming `rules/bad.rego` and exits with 1

#### Scenario: Standalone Rego policy with only classifiers
- **WHEN** a user runs `mission-control kb rules check rules/risk.rego` and the only annotated rule of the file has `custom.okf.classifier: decision-risk`
- **THEN** the command reports no finding and exits with 0

#### Scenario: Check and classifier on one rule
- **WHEN** a user runs `mission-control kb rules check rules/mixed.rego` and one `# METADATA` block of the file has `custom.okf.rule` and `custom.okf.classifier`
- **THEN** the command reports a `rule-pack-invalid` finding that names `rules/mixed.rego` and the key `custom.okf.classifier`, and exits with 1

### Requirement: Rule pack tests
WHEN a user runs `mission-control kb rules test [PACK...]`, the command SHALL run each fixture test case of each YAML rule pack (including packs with embedded `rego:` checks) and SHALL run every Rego `test_*` and `todo_test_*` rule of each standalone `.rego` policy file (compiling an adjacent `<stem>_test.rego` file when present) via the pure Rego test runner. The command SHALL exit with 1 when any test fails or errors.

#### Scenario: Passing test case
- **WHEN** a test case expects one `decision-needs-owner` finding at `/decisions/0001.md` and the fixture gives that finding only
- **THEN** the command reports the test case as passed and exits with 0

#### Scenario: Unexpected finding
- **WHEN** the fixture also gives a finding that the test case does not expect
- **THEN** the command reports the test case as failed, names the unexpected finding and exits with 1

#### Scenario: Standalone Rego policy unit tests
- **WHEN** a user runs `mission-control kb rules test rules/decisions.rego` and `rules/decisions_test.rego` defines a passing `test_owner_required` rule and a skipped `todo_test_future` rule
- **THEN** the command reports `test_owner_required` as passed, `todo_test_future` as skipped, and exits with 0

### Requirement: Profile list
WHEN a user runs `mission-control kb profiles list`, the command SHALL print the name and the description of each built-in profile, including `openspec` and `product`. WHEN a user runs `mission-control kb profiles show NAME`, the command SHALL print the vocabulary keys and the rule names of that profile.

#### Scenario: OpenSpec profile
- **WHEN** a user runs `mission-control kb profiles list`
- **THEN** the list contains the profile `openspec`

#### Scenario: Product profile
- **WHEN** a user runs `mission-control kb profiles list` and `mission-control kb profiles show product`
- **THEN** the list contains `product` and `show product` prints its vocabulary keys and rule names

#### Scenario: Unknown profile
- **WHEN** a user runs `mission-control kb profiles show nope`
- **THEN** the command prints a message that names `nope` and exits with 1

### Requirement: Extensions in rule pack tests
WHEN `mission-control kb rules test` runs a test case of a rule pack that names an extension, the command SHALL load that extension with the declarations, the permit `extensions.project` and the limits that `kb validate` uses in the same folder, and SHALL read the file of each such extension at most one time for the run. The command SHALL print the warnings of the permit as `kb validate` does.

#### Scenario: Test case of an extension check
- **WHEN** the permit is `allow`, `mission-control.toml` declares `team-checks`, and a test case of `rules/notes.yaml` expects the finding of `release-note-fix-has-ticket` on `/releases/1.4.md` that `team-checks` gives
- **THEN** `mission-control kb rules test rules/notes.yaml` reports the test case as passed and exits with 0

#### Scenario: Two test cases and one module
- **WHEN** `rules/notes.yaml` has two test cases with the extension `team-checks`
- **THEN** the command reads the content of the file of `team-checks` one time

#### Scenario: Pack without an extension
- **WHEN** `mission-control.toml` declares `team-checks`, and the tested pack names no extension
- **THEN** the command reads no content of the file of `team-checks`

### Requirement: Rule pack test of a rule that the configuration turns off
WHEN the configuration turns off a rule with an extension check and `mission-control kb rules test` runs a test case of its pack, the command SHALL run that rule and SHALL load its extension, because a test case runs the pack alone.

#### Scenario: Turned-off rule in a test case
- **WHEN** `mission-control.toml` has `disable = ["release-note-fix-has-ticket"]`, and a test case of `rules/notes.yaml` expects the finding of that rule on `/releases/1.4.md`
- **THEN** the command reads the content of the file of `team-checks` one time and reports the test case as passed

### Requirement: Extension loads of a rule pack test run
WHEN `mission-control kb rules test` runs, the command SHALL run each test case of each pack that names an extension, with no limit on the number of extension loads of the run.

#### Scenario: Forty test cases
- **WHEN** `rules/notes.yaml` names `team-checks` and has 40 test cases
- **THEN** the command reports a result for each of the 40 test cases, and no test case is reported as not run

### Requirement: Extension fault in rule pack tests
IF a test case of `mission-control kb rules test` has an extension fault, THEN the command SHALL report the test case as failed, SHALL print one line `error:` with the message of each fault below the line of the test case, SHALL write the messages in the key `error` of its JSONL record `test`, and SHALL exit with 1.

#### Scenario: Program without the permit
- **WHEN** the permit is `deny`, `mission-control.toml` declares `team-checks`, and a test case of `rules/notes.yaml` expects no finding
- **THEN** the command reports the test case as failed with an `error:` line that names `team-checks` and the permit `extensions.project = "allow"`, and exits with 1

#### Scenario: Error in a JSONL record
- **WHEN** a user runs `mission-control kb rules test rules/notes.yaml --format jsonl`, and the call of `team-checks` for `/releases/1.5.md` of the fixture reaches the instruction limit
- **THEN** the record `test` of that test case has the key `error` with the message ``/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit``

#### Scenario: More than eight faults
- **WHEN** the guest of `team-checks` reports an error for each of the 20 release notes of a fixture
- **THEN** the command prints 8 `error:` lines with the messages of the first 8 release notes and one `error:` line `12 more faults`

### Requirement: Rule pack tests with a configuration that does not load
IF the configuration does not load in `mission-control kb rules test`, THEN the command SHALL report each test case of a pack that names an extension as failed with an `error:` line that gives the cause, and SHALL run each test case of a pack that names no extension as before.

#### Scenario: Configuration with a syntax error
- **WHEN** `mission-control.toml` has a TOML syntax error, and the user runs `mission-control kb rules test rules/notes.yaml rules/decisions.yaml`
- **THEN** each test case of `rules/notes.yaml` fails with an `error:` line that starts with `cannot read the configuration:`, each test case of `rules/decisions.yaml` has its result as before, and the command exits with 1

### Requirement: Rule pack tests in a program without a host
WHEN `mission-control` without an extension host, such as the WebAssembly program that `moonx` runs, runs a test case of a rule pack that names an extension, the command SHALL report the test case as failed with the reason that the program has no extension host.

#### Scenario: WebAssembly program
- **WHEN** a user runs the WebAssembly form of `mission-control kb rules test rules/notes.yaml`
- **THEN** each test case of the pack is failed with an `error:` line ``the extension `team-checks` is unavailable: the program has no extension host``, and the command exits with 1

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
