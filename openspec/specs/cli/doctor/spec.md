# cli/doctor Specification

## Purpose
Provide a single `mission-control doctor` command that verifies host environment, configuration layers, workspace mount trust rules, and local workspace readiness in human-readable text or versioned JSONL output.

## Requirements

### Requirement: Doctor diagnostic checks and exit codes
WHEN a user runs `mission-control doctor`, the command SHALL check the host environment, merged configuration layers, workspace mount policy, local workspace layout, `[agents]` trust-tier configuration, and agent provider availability, SHALL print each check's status (`pass`, `warn`, or `fail`) and summary, and SHALL exit with `0` when zero checks fail or `1` when any check fails.

#### Scenario: Clean environment and valid configuration pass
- **WHEN** a user runs `mission-control doctor` in a workspace with valid configuration and at least one compatible agent provider available (or all providers explicitly disabled in trusted configuration)
- **THEN** all checks pass and the command exits with 0

#### Scenario: Invalid configuration causes doctor failure
- **WHEN** a user runs `mission-control doctor` with a syntactically invalid configuration file
- **THEN** the configuration check reports `fail` with a remediation message and the command exits with 1

#### Scenario: Unknown mount option reports diagnostic problem
- **WHEN** a user runs `mission-control doctor` with an invalid `[workspace.mounts.*]` configuration
- **THEN** the workspace mounts check surfaces the configuration problem

### Requirement: Doctor JSONL output records
WHEN a user runs `mission-control doctor --format jsonl`, the command SHALL write one `doctor.check` record per diagnostic check followed by a final `doctor.summary` record with `v` set to `0.1.0`.

#### Scenario: Doctor JSONL stream ends with doctor.summary
- **WHEN** a user runs `mission-control doctor --format jsonl`
- **THEN** standard output contains `doctor.check` lines followed by one `doctor.summary` line matching the pass, warn, and fail counts

### Requirement: Agent provider and configuration doctor checks
WHEN a user runs `mission-control doctor`, the command SHALL include an `agents.config` check (`pass` when valid, `warn` when untrusted repo-local keys were refused, `fail` when trusted `[agents]` config is invalid) and an `agents.providers` check (`pass` when at least one enabled provider probes `Available` or all providers are explicitly `Disabled`, `warn` when zero providers are `Available` due to `NotFound` or `Unusable` probes).

#### Scenario: Doctor passes when a built-in CLI provider is available and config is valid
- **WHEN** a user runs `mission-control doctor --format jsonl` with valid `[agents]` configuration and an available `claude` or `codex` binary
- **THEN** the JSONL stream contains passing `doctor.check` records for `agents.config` and `agents.providers` and exits with 0

#### Scenario: Doctor warns when no CLI agent binaries are installed or usable
- **WHEN** a user runs `mission-control doctor` in an environment with neither `claude` nor `codex` available on `PATH` and valid configuration
- **THEN** `agents.providers` reports `warn` with remediation guidance and the command exits with 0

#### Scenario: Doctor warns on untrusted repo-local agent escalation
- **WHEN** a user runs `mission-control doctor` in a workspace whose repo-local config attempts to override `[agents.providers.codex] command`
- **THEN** `agents.config` reports `warn` naming the refused key and trust tier

### Requirement: Repository setup diagnostic checks

WHEN a user runs `mission-control doctor`, the command SHALL inspect the working directory (without following symlinks) for `.config/factory.lock.json`, `openspec/extensions.lock.json`, interrupted `.next` lock files, and `.gitattributes` LF rules, SHALL report `setup.factory`, `setup.openspec`, and `setup.gitattributes` checks with `pass`, `warn`, or `fail` status and remediation, and SHALL NOT write files unless `--fix` is passed.

#### Scenario: Uninitialized or hand-authored repository without locks passes

- **WHEN** a user runs `mission-control doctor` in a clean directory or a repository with hand-authored `.agents/skills/` or `openspec/schemas/` and no lock files or interrupted `.next` staging locks
- **THEN** `setup.factory`, `setup.openspec`, and `setup.gitattributes` report `pass` explaining that no managed bundle lock is installed, and the command exits with 0

#### Scenario: Broken factory setup fails doctor

- **WHEN** a user runs `mission-control doctor` in a repository whose `.config/factory.lock.json` lists a missing skill file, a CRLF managed file, or a locally edited managed file
- **THEN** `setup.factory` reports `fail` naming the affected path and remediation, and the command exits with 1

#### Scenario: Missing gitattributes LF rules report warning

- **WHEN** a user runs `mission-control doctor` in a repository with a valid `.config/factory.lock.json` whose `.gitattributes` does not cover required `eol=lf` rules for installed managed paths
- **THEN** `setup.gitattributes` reports `warn` naming the missing patterns and remediation

#### Scenario: Lock written by mission-control-tools matching embedded bundle passes

- **WHEN** a user runs `mission-control doctor` in a repository whose `.config/factory.lock.json` was written by `mission-control-tools` and whose managed files match both the lock and the embedded bundle
- **THEN** `setup.factory` reports `pass` and the command exits with 0

#### Scenario: Outdated bundle version warns when snapshot is intact

- **WHEN** a user runs `mission-control doctor` in a repository whose lock snapshot digests all match on disk but whose files differ from the newer embedded bundle
- **THEN** `setup.factory` reports `warn` with remediation to run `mission-control doctor --fix`

#### Scenario: Pre-profile factory lock reports clear remediation

- **WHEN** a user runs `mission-control doctor` or `mission-control doctor --fix` in a repository with an older factory lock that omits `"profile"`
- **THEN** `setup.factory` reports a structured problem instructing the user to run `mission-control setup` or `mission-control-tools factory install --profile <profile>` without aborting

### Requirement: Doctor automatic setup repair

WHEN a user runs `mission-control doctor --fix`, the command SHALL safely repair broken repository setup by restoring missing managed files, normalizing CRLF line endings to LF, upgrading outdated bundles with no local edits, deleting unchanged or CRLF-only retired files, and adding missing `.gitattributes` LF rules, and SHALL refuse to overwrite locally edited managed files or edited retired files unless `--force` is also passed.

#### Scenario: Safe repair restores missing files, CRLF endings, and gitattributes

- **WHEN** a user runs `mission-control doctor --fix` in a repository with a deleted managed skill file, a CRLF-converted wrapper file, and missing `.gitattributes` LF entries
- **THEN** the command restores the missing file, normalizes the wrapper to LF, appends the missing `.gitattributes` LF entries, updates the lock cleanly, reports repaired status, and exits with 0

#### Scenario: Safe repair refuses local edits without force

- **WHEN** a user runs `mission-control doctor --fix` without `--force` in a repository with a locally edited managed skill file
- **THEN** the command leaves the locally edited file untouched, reports `fail` naming the file and instructing the user to move it aside or re-run with `--fix --force`, and exits with 1

#### Scenario: Forced repair overwrites local edits

- **WHEN** a user runs `mission-control doctor --fix --force` in a repository with a locally edited managed skill file
- **THEN** the command restores the managed skill file to the canonical LF bundle bytes, commits the lock, and exits with 0

#### Scenario: Force flag requires fix flag

- **WHEN** a user runs `mission-control doctor --force` without `--fix`
- **THEN** the command reports a usage error and exits with 2

#### Scenario: Corrupt lock file cannot be guessed automatically

- **WHEN** a user runs `mission-control doctor --fix` in a repository with malformed JSON in `.config/factory.lock.json`
- **THEN** the command does not overwrite the lock, reports `fail` advising to restore the lock from version control or re-run `mission-control setup`, and exits with 1
