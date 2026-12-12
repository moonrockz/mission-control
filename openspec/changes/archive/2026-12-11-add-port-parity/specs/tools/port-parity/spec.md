# tools/port-parity Specification

## Purpose

Track cross-language port campaigns through a committed manifest (`openspec/port.yaml`) and portable `mission-control-tools port` commands so a consumer repository pins an immutable upstream source commit, maps every source OpenSpec capability to its parity status, verifies target specs, reports parity counts in text or JSON, and detects source spec drift after the pin without requiring MoonBit or network access.

Example manifest (`openspec/port.yaml`):

```yaml
format: 1
source:
  repository: https://github.com/moonrockz/eventing
  tag: v0.5.0
  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
capabilities:
  - source: event-primitives
    target: event-primitives
    status: ported
    wave: A
    modules:
      - eventing-core
    note: Mapped to eventing-core (Wave A).
```

## ADDED Requirements

### Requirement: Port manifest schema and status invariants
WHEN the tools CLI parses a port manifest, the tools CLI SHALL require `format: 1`, `source` (`repository`, 40- or 64-char hex `commit`, optional `tag`), and `capabilities` with unique `source`, `status` in `not-started | in-progress | ported | partial | out-of-scope`, and optional `target`, `note`, `wave`, `modules`. IF unknown keys, non-string scalars, `ported`/`partial` without `target`, or `partial`/`out-of-scope` without `note` appear, THEN the tools CLI SHALL exit with code 1.

#### Scenario: Valid port manifest parses
- **WHEN** `openspec/port.yaml` declares `format: 1`, a valid `source` with a 40-character commit SHA, and valid `capabilities` entries covering each status including optional `wave` and `modules`
- **THEN** the tools CLI parses the manifest with zero schema errors

#### Scenario: Mutable branch pin rejected
- **WHEN** `openspec/port.yaml` sets `source.commit` to `main` instead of a full lowercase hex commit SHA
- **THEN** the tools CLI reports an invalid commit pin error and exits with code 1

#### Scenario: Unquoted non-string YAML scalar rejected
- **WHEN** `openspec/port.yaml` sets `source.tag` to unquoted `1.0` instead of `"1.0"`
- **THEN** the tools CLI reports that `source.tag` must be a quoted string and exits with code 1

#### Scenario: Duplicate source capability rejected
- **WHEN** `openspec/port.yaml` lists two entries with `source: event-primitives`
- **THEN** the tools CLI reports the duplicate source capability and exits with code 1

#### Scenario: Partial or out-of-scope entry without a note rejected
- **WHEN** an entry sets `status: partial` or `status: out-of-scope` and omits `note` or leaves it blank
- **THEN** the tools CLI reports the missing note requirement and exits with code 1

#### Scenario: Ported entry without a target rejected
- **WHEN** an entry sets `status: ported` and omits `target`
- **THEN** the tools CLI reports the missing target capability and exits with code 1

#### Scenario: Unknown manifest key rejected
- **WHEN** `openspec/port.yaml` includes an unrecognized key such as `upstream: foo`
- **THEN** the tools CLI reports the unknown key and exits with code 1

### Requirement: Port command group and usage errors
The tools CLI SHALL provide `port help`, `port status [--repo PATH] [--manifest PATH] [--json]`, and `port check --source PATH [--compare REV] [--repo PATH] [--manifest PATH] [--json]`. IF a subcommand or option is unknown, repeated, missing a value, missing `--source` on `port check`, gives a `--compare` starting with `-`, or has an extra argument, THEN the tools CLI SHALL print usage to standard error and exit with code 2 before I/O.

#### Scenario: Port help lists subcommands and options
- **WHEN** a user runs `mission-control-tools port help`
- **THEN** the tools CLI prints the usage of `port status` and `port check` with their options and exits with code 0

#### Scenario: Port without a subcommand
- **WHEN** a user runs `mission-control-tools port`
- **THEN** the tools CLI prints a usage error naming `status` and `check` to standard error and exits with code 2

#### Scenario: Port check without source option
- **WHEN** a user runs `mission-control-tools port check` without `--source`
- **THEN** the tools CLI prints a missing `--source` usage error to standard error and exits with code 2 before reading any file

#### Scenario: Compare revision starting with dash rejected
- **WHEN** a user runs `mission-control-tools port check --source ../src --compare --exec=evil`
- **THEN** the tools CLI prints a usage error to standard error and exits with code 2 before starting Git

### Requirement: Target parity status without a source checkout
WHEN a user runs `mission-control-tools port status`, the tools CLI SHALL read `openspec/port.yaml` (or `--manifest`) inside `--repo`, SHALL verify every `ported` and `partial` entry has a regular non-symlink `openspec/specs/<target>/spec.md`, and SHALL report parity counts (`total`, `ported`, `partial`, `in_progress`, `not_started`, `out_of_scope`) without a source checkout. IF a target spec is missing, THEN the tools CLI SHALL report it and exit with code 1.

#### Scenario: Target specs present for ported entries
- **WHEN** `openspec/port.yaml` marks `event-primitives` as `ported` with `target: event-primitives`, marks `sqlite-event-store` as `not-started`, and `openspec/specs/event-primitives/spec.md` exists
- **THEN** `mission-control-tools port status` reports `total: 2`, `ported: 1`, `not_started: 1` and exits with code 0

#### Scenario: Missing target spec for a ported entry
- **WHEN** `openspec/port.yaml` marks `event-primitives` as `ported` with `target: event-primitives` and `openspec/specs/event-primitives/spec.md` does not exist
- **THEN** `mission-control-tools port status` names `event-primitives` as a missing target spec and exits with code 1

#### Scenario: Symlinked manifest or target spec refused
- **WHEN** `openspec/port.yaml` or `openspec/specs/event-primitives/spec.md` is a symbolic link
- **THEN** `mission-control-tools port status` refuses the symbolic link and exits with code 1

### Requirement: Source capability coverage at the pinned commit
WHEN a user runs `mission-control-tools port check --source PATH`, the tools CLI SHALL require `PATH` to be a Git repository root containing `source.commit`, SHALL discover every capability at `openspec/specs/<capability>/spec.md` in that commit, and SHALL exit with code 1 naming every unmapped source capability and every manifest entry whose `source` capability does not exist at `source.commit`.

#### Scenario: All pinned source capabilities are mapped
- **WHEN** the source repository at `source.commit` contains `openspec/specs/event-primitives/spec.md` and `openspec/specs/storage/jsonl/spec.md` and both appear in `openspec/port.yaml` with valid target specs
- **THEN** `mission-control-tools port check --source <src>` exits with code 0 and reports the parity counts

#### Scenario: Unmapped source capability fails check
- **WHEN** the source repository at `source.commit` contains `openspec/specs/testing-kits/spec.md` and `openspec/port.yaml` omits `testing-kits`
- **THEN** `mission-control-tools port check --source <src>` names `testing-kits` as an unmapped source capability and exits with code 1

#### Scenario: Unknown mapped source capability fails check
- **WHEN** `openspec/port.yaml` lists `source: removed-cap` which does not exist at `source.commit`
- **THEN** `mission-control-tools port check --source <src>` names `removed-cap` as unknown at the pinned commit and exits with code 1

#### Scenario: Source path pointing to a subdirectory fails check
- **WHEN** a user passes a subdirectory of a Git repository to `--source`
- **THEN** `mission-control-tools port check` reports that `--source` must be the repository root and exits with code 1

### Requirement: Source spec drift detection after the pin
WHEN a user runs `mission-control-tools port check --source PATH --compare REV`, the tools CLI SHALL require `REV` to resolve to a commit that is equal to or a descendant of `source.commit` and SHALL compare capability sets and files under `openspec/specs/` between `source.commit` and `REV`. IF any capability's files changed, THEN the tools CLI SHALL name each changed capability (`added`, `modified`, or `deleted` from the two capability sets) in sorted order and SHALL exit with code 1.

#### Scenario: Compare commit equals the pinned commit
- **WHEN** `--compare` resolves to the exact same commit as `source.commit`
- **THEN** `mission-control-tools port check` reports zero drift, prints a note that the compared commit equals the pin, and exits with code 0

#### Scenario: Source specs unchanged at newer commit
- **WHEN** a descendant commit after `source.commit` changes only code outside `openspec/specs/`
- **THEN** `mission-control-tools port check --source <src> --compare origin/main` reports zero drift and exits with code 0

#### Scenario: Source capability spec modified and nested capability changed after pin
- **WHEN** a descendant commit edits `openspec/specs/storage/jsonl/spec.md`, adds `openspec/specs/event-primitives/design.md` to existing capability `event-primitives`, and adds `openspec/specs/snapshots/spec.md`
- **THEN** `mission-control-tools port check --source <src> --compare origin/main` reports `event-primitives` (`modified`), `snapshots` (`added`), and `storage/jsonl` (`modified`) and exits with code 1

#### Scenario: Compare revision older than or unrelated to pin rejected
- **WHEN** `--compare` resolves to an ancestor commit before `source.commit` or an unrelated commit
- **THEN** the tools CLI prints an error stating that the compared commit is not a descendant of `source.commit` and exits with code 1

#### Scenario: Unknown compare revision
- **WHEN** a user runs `mission-control-tools port check --source <src> --compare no-such-ref`
- **THEN** the tools CLI prints the Git error to standard error and exits with code 1

### Requirement: JSON output of port commands
WHEN a user passes `--json` to `port status` or `port check`, the tools CLI SHALL print one compact JSON line with `tool`, `version`, `command`, `repository`, `manifest`, `ok`, `source`, `compare`, `counts`, `capabilities`, `drift`, and `problems` (sorted by `code`, `capability`), with the same exit code as text mode. IF an I/O, schema, symlink, or Git error occurs before a report exists, THEN the tools CLI SHALL write nothing to standard output and SHALL print the error to standard error.

#### Scenario: JSON parity report on passing check
- **WHEN** a user runs `mission-control-tools port check --source <src> --json` on a matching fixture
- **THEN** standard output is one compact JSON line with `"ok":true`, `"counts":{"total":...,"ported":...,"partial":...,"in_progress":...,"not_started":...,"out_of_scope":...}`, `"drift":[]`, and `"problems":[]`, and the command exits with code 0

#### Scenario: JSON drift report on changed source spec
- **WHEN** a user runs `mission-control-tools port check --source <src> --compare origin/main --json` after a source spec edit
- **THEN** standard output is one compact JSON line with `"ok":false`, `"drift":[{"capability":"event-primitives","change":"modified"}]`, and a matching `problems` entry with `"code":"source-drift"`, and the command exits with code 1

#### Scenario: Schema or Git error with JSON prints nothing on stdout
- **WHEN** a user runs `mission-control-tools port status --json` with a malformed `openspec/port.yaml` or `port check --source <src> --compare no-such-ref --json`
- **THEN** standard output is empty, standard error contains the error, and the command exits with code 1

### Requirement: Isolated Git execution and cross-platform path safety
WHEN `port check` invokes Git against `--source`, the tools CLI SHALL resolve `git` from absolute `PATH` entries, SHALL pass `--no-replace-objects`, `-c core.quotePath=false`, `-c diff.renames=false`, `-c diff.relative=false`, `-c diff.ignoreSubmodules=none`, `--end-of-options`, and `-z`, SHALL strip local `GIT_*` vars, SHALL set `GIT_ATTR_NOSYSTEM=1` and `GIT_CONFIG_NOSYSTEM=1`, and SHALL run no network command. The tools CLI SHALL restrict `--manifest` to a non-escaping path inside `--repo`.

#### Scenario: Git settings, replace refs, and hook environment do not alter port check
- **WHEN** the source repository sets `core.quotePath=false`, `color.ui=always`, `diff.renames=copies`, and a `git replace` object on `source.commit`, and the caller environment sets `GIT_DIR` to another repository
- **THEN** `mission-control-tools port check --source <src>` reads the real pinned commit in `--source` and returns the same result

#### Scenario: Escaping manifest path rejected
- **WHEN** a user runs `mission-control-tools port status --manifest ../outside.yaml`
- **THEN** the tools CLI refuses the escaping manifest path before reading outside `--repo` and exits with code 2

### Requirement: Real-binary smoke check of port commands
WHEN the tools release workflow smoke-checks a native binary, the smoke check SHALL build temporary source and target Git repositories with isolated Git settings and no `moon` or `moonx` on `PATH`, and SHALL verify `port status`, `port check --source` passing at the pin, failing on an unmapped source capability, and failing with the changed capability name after a source spec edit via `--compare` (in text and `--json` forms).

#### Scenario: Port smoke round-trip passes on release platforms
- **WHEN** `scripts/smoke-tools.mbtx` runs against the built `mission-control-tools` binary on Linux, macOS, and Windows
- **THEN** `port check` passes at the pinned commit, exits with 1 naming an unmapped capability when omitted, and exits with 1 naming a modified capability when compared against a newer source branch commit
