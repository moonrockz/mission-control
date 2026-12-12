# Spec Delta

## ADDED Requirements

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
