---
name: mission-control
description: Use when you work in a repository that uses Mission Control for commands, factory flow, ledger, and OpenSpec setup.
---

# Mission Control

This skill is the entry guide for an AI agent in a consumer repository that uses Mission Control. It lists the commands, managed files, OpenSpec setup, factory flow links, and ledger workflow. It points to source files instead of copying their rules.

## Read first

Read the `AGENTS.md` file of this repository first, then read this skill.

The repository's own `AGENTS.md` and local rule files always have priority over this skill. Put every local rule of this repository in a local file, not in a managed file, because `mission-control-tools factory install` refuses a local edit of a managed file.

## Release

This skill is from `mission-control-tools` 0.2.0.

Verify the installed binary and managed bundle files with these commands:

```shell
mission-control-tools version
mission-control-tools factory check --bundle
```

If the main `mission-control` CLI in this repository is a different version, run `mission-control --help` to see its exact commands.

## Commands

Run `mission-control-tools help`, `mission-control-tools factory help`, or `mission-control --help` for full options and usage.

| Command | When to use it |
| --- | --- |
| `mission-control-tools help` | List the top-level commands of `mission-control-tools`. |
| `mission-control-tools version` | Print the installed tools version (add `--json` for machine output). |
| `mission-control-tools openspec help` | List the OpenSpec bundle subcommands. |
| `mission-control-tools openspec check --bundle` | Check the installed OpenSpec schema and lock against this binary without writing. |
| `mission-control-tools openspec install --schema <schema>` | Install or update `moonrockz-design` or `html-design` and write its lock. Omit `--schema` to keep the locked schema. |
| `mission-control-tools openspec setup` | Check the OpenSpec snapshot and regenerate the core OpenSpec agent skills. |
| `mission-control-tools factory help` | List the factory bundle, ledger, and check subcommands. |
| `mission-control-tools factory install --agents <list>` | Install or update the factory skills and wrappers (`all` or comma-separated agent ids). |
| `mission-control-tools factory check --bundle` | Check the installed factory skills and lock against this binary without writing. |
| `mission-control-tools factory converge` | Report Git delivery convergence facts for the current branch (add `--json` for machine output). |
| `mission-control-tools factory open <change-id>` | Open a factory ledger stream for a change. |
| `mission-control-tools factory record-review <change-id>` | Record a review and its findings for a change. |
| `mission-control-tools factory record-evidence <change-id>` | Record verification evidence for a check or finding. |
| `mission-control-tools factory close-finding <change-id>` | Close a finding against fresh passing evidence. |
| `mission-control-tools factory brief <change-id>` | Print a compact resume brief for a change (add `--json` for machine output). |
| `mission-control-tools factory summary <change-id>` | Print a Markdown summary of a change for a pull request. |
| `mission-control-tools factory sync` | Synchronize the orphan `factory-ledger` branch with a remote. |
| `mission-control-tools factory close <change-id>` | Close a change ledger stream as merged or abandoned. |
| `mission-control --help` | List the commands of the main `mission-control` CLI. |
| `mission-control kb validate` | Validate knowledge bundles, document sets, or a single document. |

## Managed files

`mission-control-tools` manages two sets of files in a consumer repository and records their SHA-256 digests in two lock files:

- **Factory skills:** `.agents/skills/mission-control/` and the wrapper folders for the selected agent tools (`.claude/skills/mission-control/`, `.cursor/skills/mission-control/`, `.github/skills/mission-control/`, `.gemini/skills/mission-control/`, `.grok/skills/mission-control/`, `.opencode/skills/mission-control/`), locked in `.config/factory.lock.json`.
- **OpenSpec schema:** `openspec/schemas/<schema>/`, locked in `openspec/extensions.lock.json`.

> **Do not edit managed files:** Put local rules in your own repository files. Both `mission-control-tools factory install` and `mission-control-tools openspec install` stop before writing if a managed file has local edits.

`mission-control-tools` compares managed files byte for byte. Add these `.gitattributes` lines for your selected agent tools and schema so Windows checkouts keep LF line endings:

```text
.agents/skills/mission-control/** text eol=lf
.claude/skills/mission-control/** text eol=lf
.cursor/skills/mission-control/** text eol=lf
.github/skills/mission-control/** text eol=lf
.gemini/skills/mission-control/** text eol=lf
.grok/skills/mission-control/** text eol=lf
.opencode/skills/mission-control/** text eol=lf
openspec/schemas/moonrockz-design/** text eol=lf
openspec/schemas/html-design/** text eol=lf
```

## OpenSpec setup

`openspec/config.yaml` selects the active schema, and `openspec/schemas/<schema>/` holds its artifact definitions and templates.

1. Run `mission-control-tools openspec check --bundle` to verify that the installed schema and `openspec/extensions.lock.json` match the pinned tools binary.
2. After a tools version bump, run `mission-control-tools openspec install` to update the managed schema files and lock.
3. Run `mission-control-tools openspec setup` to check the snapshot and regenerate the core OpenSpec agent skills.

## Factory flow

The factory flow defines the stages of a change, the delivery checkpoints, and the standard and campaign delivery flows. Read this repository's `SOFTWARE_FACTORY.md` when present. Otherwise read Mission Control's `SOFTWARE_FACTORY.md` for this release: [Stages of a change](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/SOFTWARE_FACTORY.md#stages-of-a-change) and [Delivery flows](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/SOFTWARE_FACTORY.md#delivery-flows).

Its rules about MoonBit commands apply only to Mission Control; follow the commands of your own `AGENTS.md`. Use `mission-control-tools factory converge` to inspect branch convergence from Git.

## Factory ledger

Use the factory ledger to keep durable state across sessions. Open a stream with `mission-control-tools factory open <change-id>` and record reviews and verification evidence as work progresses. Run `mission-control-tools factory brief <change-id>` to resume work cleanly.

Run `mission-control-tools factory help` for subcommand usage, and read the [Factory situation ledger guide](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/docs/guides/factory-ledger.md) for the full workflow and storage modes.

## Where each rule lives

| Kind of rule | File |
| --- | --- |
| Repository rules, local commands, and overrides | `AGENTS.md` (and local `SOFTWARE_FACTORY.md`, if present) |
| Installed factory skills and agent selection | `.config/factory.lock.json` |
| Installed OpenSpec schema pin and digests | `openspec/extensions.lock.json` |
| OpenSpec schema selection and templates | `openspec/config.yaml` and `openspec/schemas/<schema>/` |
| Stages of a change, checkpoints, and delivery flows | [SOFTWARE_FACTORY.md](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/SOFTWARE_FACTORY.md) |
| Factory situation ledger workflow and storage modes | [docs/guides/factory-ledger.md](https://github.com/moonrockz/mission-control/blob/tools-v0.2.0/docs/guides/factory-ledger.md) |
| Full CLI options and help text | `mission-control-tools help`, `mission-control-tools factory help`, `mission-control --help` |
