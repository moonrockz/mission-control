# Proposal

## Why

`mission-control-tools` can install, lock and check only one set of files: the `html-design` OpenSpec schema. Consumer repositories also need the `moonrockz-design` schema and the portable parts of the software factory, and today they copy these files by hand. After the copy, no command shows drift from the released version.

Evidence from campaign #149 (gap 9, comment on #144): `moonrockz/eventing` has a hand-edited copy of `openspec/schemas/moonrockz-design/` that is the same as `main` of this repository and different from `moonrockz-design.zip` of `tools-v0.1.4`. `moonrockz/eventing-scala` uses the released zip. Neither repository can see which copy it has. `mission-control-tools openspec check` in a `moonrockz-design` repository fails with `Default schema must be html-design`, and `openspec setup` fails for the same reason.

The first consumer, `moonrockz/eventing-scala` (Scala 3, sbt, no MoonBit), needs a released binary that installs and checks these files. This change makes one install engine for each bundle, so that the `mission-control` skill of `add-consumer-skill` (#142) and the language-neutral skills of wave B (#146) are only new content.

## What Changes

- One install engine for each managed bundle. The engine plans an install from a bundle, the previous lock and the files on disk. It refuses a local edit and a symlink before it writes a file, writes the lock last, and checks the files byte for byte. The `html-design` commands use the same engine, with the same messages and the same lock.
- `moonrockz-design` becomes a managed bundle, with the same bytes as `openspec/schemas/moonrockz-design/` and `moonrockz-design.zip`:
  - `openspec install [--schema html-design|moonrockz-design]` installs the schema that the option, the lock or `openspec/config.yaml` names.
  - `openspec check [--bundle] [--json]` and `openspec setup` work for the schema that the lock names.
  - The OpenSpec lock keeps format 2. Its `extension` field names the schema. A lock of `html-design` does not change.
- A new factory bundle, with `mission-control-tools factory install [--agents LIST]` and `factory check [--bundle] [--json]`:
  - The lock `.config/factory.lock.json` (factory lock format 1) records the tool, the version, the bundle, the selected agent tools and the SHA-256 of each managed file.
  - `--agents` selects the wrappers for Claude Code, Codex, Cursor, GitHub Copilot, Gemini CLI, Grok Build, OpenCode, Antigravity and Muse.
  - `install` and `check` are bundle verbs of the `factory` group. They take no change identifier and no ledger storage option, so they stay apart from the ledger subcommands.
- A difference of only line endings (CRLF in place of LF) gets its own problem code and message, `line-endings`, for each bundle. Managed files stay LF on each system.
- Each path of a bundle and each key of a lock is a parsed managed path, and install and check refuse a symbolic link before each read, write and delete. A lock key outside the repository makes the lock unsupported.
- A check with a newer or older tool version than the lock reports one `tool-version` line and the local edits, and not one line for each file that the other version adds.
- `version --json` adds `"bundles"`, the list of bundles in the binary. The field `"bundle": "html-design"` stays.
- The release check compares `moonrockz-design.zip` with the `moonrockz-design` bundle in the binary.

## Out of scope

- The content of the factory bundle. `add-consumer-skill` adds the `mission-control` skill in wave A. Wave B (#146) adds the language-neutral skills, the language profiles and the `SOFTWARE_FACTORY.md` skeleton.
- A change from one OpenSpec schema to the other in one install. Install refuses it in this change.
- The use of a managed bundle by Mission Control itself. Mission Control keeps its own `openspec/schemas/moonrockz-design/` as the source and keeps `mise run openspec:setup`.
- `factory converge` (#145, change `add-factory-converge`).
- A change of the existing `html-design` messages, lock or managed file set.

## Capabilities

### New Capabilities

- `tools/managed-bundles`: The install engine that each bundle uses: the lock record, the refusal of local edits and symlinks, the byte comparison and the line-ending rule, the retirement of files that leave a bundle, and the order of the writes.
- `tools/factory-bundle`: The `factory install` and `factory check` commands, the factory lock, the selection of agent tools, and the problems and messages of the factory bundle.

### Modified Capabilities

- `tools/openspec-commands`: `openspec install`, `check` and `setup` work for the schema that the lock names, and `install` takes `--schema`. The JSON version report lists the bundles.
- `openspec-extensions`: The lock names the installed schema, and `moonrockz-design` is a managed schema with its own file set.
- `tools/factory-commands`: The `factory` group has bundle verbs next to the ledger subcommands.
- `tools/distribution`: The release check compares the Markdown schema archive with the bundle in the binary.

## Tracking

- Campaign: #149, wave A, CI-optimized campaign flow. Working branch `campaign/consumer-factory-a/bundle-install`.
- Issues: #143 (factory install and check), #144 (`moonrockz-design` install, lock, check and setup).
- `add-consumer-skill` (#142) depends on this change.

## Impact

Published modules:

- `moonrockz/openspec-ext`: a new pure package `moonrockz/openspec-ext/bundle` with the engine, and an internal package with the embedded `moonrockz-design` files (from `openspec/schemas/moonrockz-design/`). The root package gets the OpenSpec lock codec for two schemas. The existing public API of the root package and of `host` stays and uses the engine, with additions only: a `LineEndings` variant of `Problem`, and `LineEndings` and `CannotInspect` variants of `InstallError` (design PKG-1). A new variant breaks an exhaustive `match` of a user of the module.

Not published (released as binaries):

- `moonrockz/mission-control-tools` (`apps/tools`): the `--schema` option, the factory bundle verbs, the factory lock, a typed command table for the help text, and `version --json`. The tools version changes to 0.3.0 in the release of wave A.

Other files: `scripts/dist.mbtx`, `scripts/smoke-tools.mbtx`, `scripts/versions.mbtx`, `scripts/test-scripts.mbtx`, `.config/mise/config.toml` (generation and freshness tasks), `.github/workflows/release-tools.yml`, `.gitattributes`, `tests/openspec-ext-fixtures/`, new fixtures and acceptance tests under `tests/`, `apps/tools/README.md` and `apps/tools/CHANGELOG.md`.
