# Proposal

## Why

An agent in a consumer repository has no single skill that tells it how to use Mission Control. It must find the commands, the factory flow, the factory ledger, the OpenSpec setup and the place of each rule in many files of this repository. `SOFTWARE_FACTORY.md` and `AGENTS.md` of this repository are written for Mission Control itself and name MoonBit tasks that a consumer does not have.

So each consumer writes its own copy by hand. `moonrockz/eventing-scala` (Scala 3, sbt, no MoonBit) has a temporary `.agents/skills/mission-control/SKILL.md` today. No command shows when that copy is old, and no test shows that the commands it names exist.

`add-tools-bundle-install` gives the factory bundle, `factory install` and `factory check`. This change adds the first content of that bundle.

## What Changes

- A `mission-control` skill for consumer repositories, in the factory bundle of `mission-control-tools`. `factory install` writes it to `.agents/skills/mission-control/` and writes a wrapper for each selected agent tool. `factory check` finds a local edit and a version mismatch.
- The skill tells an agent:
  - which `mission-control-tools` and `mission-control` commands exist and when to use each one;
  - where the factory flow is: links to the stages of a change, the delivery checkpoints and the delivery flows in `SOFTWARE_FACTORY.md`, with no copy of their rules;
  - the factory ledger and where its guide is;
  - the OpenSpec setup: the schema, the lock, `openspec install`, `openspec check` and `openspec setup`;
  - where each rule lives, with the consumer's own files first.
- The skill points to commands and to files. It does not copy a rule that has a source of truth in a different file. Each link to this repository uses the tag of the same tools release.
- The skill names no MoonBit command and no `.mbtx` file, so it works in a repository with no MoonBit toolchain.
- Deterministic checks in this repository:
  - each command that the skill names exists in the command table of the same commit, and each argument of an example is a placeholder;
  - each link of the skill to this repository resolves to a file, and to a heading when it has an anchor;
  - the skill names no `moon` command, no `moonx` and no `.mbtx` file;
  - the version text in the skill is the tools version.

## Out of scope

- The language-neutral skills `adversarial-review`, `code-review`, `delivery-manager` and `test-director`, the language profiles and the `SOFTWARE_FACTORY.md` skeleton. Wave B (#146) adds them to the factory bundle.
- Agent definitions such as `.claude/agents/<name>.md`. Wave B adds them.
- A change of the rules of the factory flow. The skill only points to them.
- A rewrite of the consumer's `AGENTS.md`. The skill tells the agent to read it first.
- `factory converge` (#145). The skill names it only if `add-factory-converge` adds it to the command table before this change lands; the command-name test enforces this.

## Capabilities

### New Capabilities

- `tools/consumer-skill`: The released `mission-control` skill for consumer repositories: its place in the factory bundle, its topics, its links, and the checks that keep it true for its release.

### Modified Capabilities

None. The factory bundle and its commands are new in `add-tools-bundle-install`, which is not archived yet; this change adds content to it and states the content rules in its own capability.

## Tracking

- Campaign: #149, wave A, CI-optimized campaign flow. Working branch `campaign/consumer-factory-a/bundle-install`.
- Issue: #142 (gap 0, the highest priority of the campaign).
- Depends on `add-tools-bundle-install` (#143, #144).
- First consumer: `moonrockz/eventing-scala`.

## Impact

Published modules: none. `moonrockz/mission-control-contracts` is read by a test and does not change.

Not published (released as binaries):

- `moonrockz/mission-control-tools` (`apps/tools`): the skill source under `apps/tools/factory_bundle/files/skills/mission-control/`, its embedded content, and the tests of the skill.

Other files: `scripts/versions.mbtx` (the version text in the skill), `scripts/smoke-tools.mbtx`, `tests/bundle-fixtures/factory/`, `apps/tools/README.md` and `apps/tools/CHANGELOG.md`.
