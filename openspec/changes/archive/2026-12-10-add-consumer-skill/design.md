# Design

## Context

See [proposal.md](proposal.md) for the reason.

- `add-tools-bundle-install` gives the factory bundle: canonical skill files from `apps/tools/factory_bundle/files/skills/<skill>/`, wrappers made from the canonical frontmatter (its decision FAC-2), the lock `.config/factory.lock.json`, `factory install` and `factory check`, and the typed command table in `apps/tools/commands` with the help rows, the positional arguments and the options of each command (its decision CLI-1). This change adds content and tests only.
- `moon test <path>` tests only the package at that path. The tests of this change are in `apps/tools/factory_bundle`, a sub-package of `apps/tools` with `supported_targets = "wasm+native"` (its decision PKG-1).
- The main CLI command table is `@contracts.commands` and `@contracts.nouns` in `moonrockz/mission-control-contracts` (`pkgs/contracts/contract.mbt`). `Command::parse` reads the longest command at the start of the words and returns the words that follow, and it parses `help`, `--help`, `-h` and `version`. `apps/tools` already imports that module.
- `scripts/versions.mbtx set-tools X.Y.Z` changes the tools version in `apps/tools/moon.mod`, `apps/tools/version.mbt` and the fixture locks, and `mise run validate:versions` checks the tools family. Its matcher `versions_after` finds only a version that ends with `"`, so the release line and the link tags of the skill need their own matcher.
- The consumer `moonrockz/eventing-scala` has a temporary `.agents/skills/mission-control/SKILL.md`. `factory install` refuses it as a local file (requirement "Refuse a local edit before a write" of `tools/managed-bundles`), so the consumer deletes it before the first install.
- The rules of the flows are in `SOFTWARE_FACTORY.md` of this repository. On `main` now, its headings include `Stages of a change` (with the delivery checkpoints), `Delivery flows`, `Standard flow`, `Campaign flow` and `Start of a campaign`. Its section "Changes to the factory" says: "This file points to the rule and does not copy it." A later change can rename a heading; this change does not assume one.

## Goals / Non-Goals

**Goals:**

- One skill that an agent in a repository of any language can follow, with no MoonBit toolchain.
- The skill stays true for its release, by tests that fail on a wrong command, a broken link or a MoonBit command.
- No copy of a rule that has a source of truth elsewhere.

**Non-Goals:**

- The language-neutral factory skills and profiles (wave B).
- A text that explains each command option. The skill names the command and tells the agent to run its help.

## Decisions

The journey: the Claude Code agent of `moonrockz/eventing-scala` starts a change. It reads `.claude/skills/mission-control/SKILL.md`, which sends it to `.agents/skills/mission-control/SKILL.md`. From there it learns to read `AGENTS.md`, to check the managed files, to open a ledger for the change, and where the rules of the flow are.

### SKL-1. One skill file with sections, and references only when it grows

The canonical skill is `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md`, installed as `.agents/skills/mission-control/SKILL.md`. Its sections, in this order:

| Section | Content | Source of truth that it points to |
| --- | --- | --- |
| Frontmatter | `name: mission-control`, a `description` that says "use when you work in a repository that uses Mission Control: commands, factory flow, ledger, OpenSpec setup" | none |
| Read first | The consumer's `AGENTS.md`, then this skill. The consumer's files win. | the consumer's `AGENTS.md` |
| Release | The line ``This skill is from `mission-control-tools` X.Y.Z.``, with the program name in a code span, and how to check: `mission-control-tools version`, `mission-control-tools factory check --bundle` | the factory lock |
| Commands | A table: command, when to use it. Only command paths, with a placeholder such as `<change-id>` for each positional argument and no options except `--bundle`, `--json`, `--schema` and `--agents` | `mission-control-tools help`, `mission-control --help` |
| Managed files | The managed folders, the two locks, "do not edit; put local rules in your own files", the `.gitattributes` lines | `.config/factory.lock.json`, `openspec/extensions.lock.json` |
| OpenSpec setup | The schema in `openspec/config.yaml`, `openspec install`, `openspec check --bundle`, `openspec setup` | the schema files in `openspec/schemas/<schema>/` |
| Factory flow | Two or three lines that say what the linked sections contain: the stages of a change and the delivery checkpoints, and the delivery flows. No rule of a stage, a checkpoint or a flow is copied. Then the links to the headings `Stages of a change` and `Delivery flows` | the consumer's `SOFTWARE_FACTORY.md` when it has one, else `SOFTWARE_FACTORY.md` of this repository at the release tag |
| Factory ledger | When to open a ledger, record evidence and read a brief; the link to the guide | `mission-control-tools factory help`, `docs/guides/factory-ledger.md` at the release tag |
| Where each rule lives | A table: kind of rule, file | the files above |

A second file under `references/` is allowed by the bundle, and each file gets the same tests. Wave A starts with `SKILL.md` only, because the skill is short.

Alternative: copy the flow rules into the skill, or a short form of them. Rejected: the issue forbids copies of rules with a source of truth, `SOFTWARE_FACTORY.md` says that it points to a rule and does not copy it, and a copy drifts from `SOFTWARE_FACTORY.md`. The link test catches a renamed heading.

### SKL-2. Links use the release tag

The rules of the flow and the ledger guide are files of this repository, not of the consumer. The skill links to them at the tag of its own release, for example `https://github.com/moonrockz/mission-control/blob/tools-v0.3.0/docs/guides/factory-ledger.md`. The text is then stable for the consumer until it moves its pin.

The version appears in the skill as literal text in two forms: the release line (``This skill is from `mission-control-tools` X.Y.Z.``) and the tag in each link (`/blob/tools-vX.Y.Z/`). `scripts/versions.mbtx` gets a matcher for each form, because `versions_after` finds only a version that ends with `"`. `set-tools` replaces both forms, and `mise run validate:versions` fails when a form differs from `apps/tools/moon.mod`. The source and the bundle then have the same bytes, with no step that changes text during the embed.

A `SOFTWARE_FACTORY.md` of this repository has rules that name MoonBit tasks. The skill says so in one sentence: "Its rules about MoonBit commands apply only to Mission Control; follow the commands of your own `AGENTS.md`." Wave B gives a skeleton for consumers and replaces this sentence.

### SKL-3. Three deterministic tests of the skill text

The tests are white-box tests of `apps/tools/factory_bundle`. They read the embedded bytes, so they test what the binary installs.

#### Command names

```mermaid
flowchart LR
  S["Skill text"] --> E["Extract each code span<br/>that starts with a program name"]
  E --> P["Command path:<br/>longest row of the table"]
  T1["Tools command table<br/>(apps/tools/commands)"] --> C{"Path in table?"}
  T2["Main CLI table<br/>(@contracts.commands, @contracts.nouns)"] --> C
  P --> C
  C -- "no" --> F["Fail: command and line"]
```

The extraction, in [Command names](#command-names):

- A candidate is an inline code span, or a line of a fenced code block, whose first word is `mission-control-tools` or `mission-control`. A candidate with only the program name (for example `` `mission-control-tools` `` in the release line) names no command and passes.
- For `mission-control-tools`, the command path is the longest sequence of the next words that is a row of `apps/tools/commands`. The rows include `help`, `openspec help` and `factory help`, and `--help` and `-h` are other names of the help rows. For `mission-control`, the command path is what `@contracts.Command::parse` reads; a noun alone (for example `mission-control kb`) is valid when it is in `@contracts.nouns`.
- When no row matches, the candidate fails with "unknown command" and the words.
- Each word after the path must be a known option (for `mission-control-tools`, listed in the row or in `@commands.help_aliases`), a placeholder (starts with `<` or `[`), or the value of the option before it. For `mission-control-tools`, a word is a value only when the table says that the option takes a value; for `mission-control`, which has no option table, any `-` option is allowed and the word after it is a value. Unknown `mission-control-tools` options fail with "unknown option", and each other bare word fails with "use a placeholder" and the word. So `mission-control-tools factory open <change-id>` passes, and `mission-control-tools factory open add-widget`, `mission-control-tools factory check --bogus` and `mission-control-tools openspec check consumer` fail.

The main CLI has its own releases. The test uses the table of the same commit, which is the nearest fact that this repository has. The skill tells the agent to run `mission-control --help` when its main CLI is a different version.

#### Links

Each Mission Control repository URL in prose (inline links, reference link definitions, autolinks, and bare URLs starting with `https://github.com/moonrockz/mission-control/`) must use `https://github.com/moonrockz/mission-control/blob/tools-v<version of apps/tools/moon.mod>/...`. The path after the ref must be a regular file of this repository. The test reads it through the path that `moon test` gives for the module root. When the URL has `#anchor`, the file must have a Markdown heading whose GitHub slug is the anchor. The slug rule matches GitHub (`github-slugger`): take the rendered heading text (stripping inline Markdown link URLs and code backticks), lowercase, keep letters (including non-ASCII letters), digits, `_`, `-`, and spaces, then replace each space with `-`.

#### No MoonBit

Matching is case-insensitive. No line of a skill file has the word `moonx` anywhere, has the word `moon` as a command (a code span or fenced line whose first word is `moon`, or a word `moon` followed by `build`, `test`, `check`, `fmt`, `run`, `update`, `add`, `info` or `install`), or has `.mbtx`. A word is a sequence of letters, digits, `-` and `_` with no such character before or after it, so `moonx` in prose fails and `moonrockz` passes. The word "MoonBit" in prose is allowed, because the sentence of SKL-2 names it.

### SKL-4. The order of the two changes on the integration branch

`add-tools-bundle-install` is the squash wave before this one. Its factory bundle has no skill until this change lands (its decision FAC-4). This change adds the skill files, the tests of SKL-3, and the real content to `tests/bundle-fixtures/factory/`. When `add-factory-converge` lands first, the skill can name `factory converge`; when it lands later, that change adds the line to the skill. The command-name test makes the order safe either way.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A link with an anchor breaks when a later change renames a heading of `SOFTWARE_FACTORY.md`. | The link test runs at each commit, so the change that renames the heading also fixes the link. |
| The main CLI of the consumer is a different version from the table that the test reads. | The skill names few main CLI commands and tells the agent to run `mission-control --help`. |
| The skill becomes a second copy of the rules. | SKL-1 gives each section a source of truth. The code review of the squash wave checks the text against it; the tests check commands, links and MoonBit names. |
| The extraction misses a command in prose without backticks. | The skill style rule: each command is in a code span. A test fails when a line has the word `mission-control-tools` outside a code span. The release line puts the name in a code span, so it passes. |

## Migration Plan

1. In `moonrockz/eventing-scala`, delete the temporary `.agents/skills/mission-control/SKILL.md`, pin the tools release of wave A, and run `mission-control-tools factory install --agents <list>`.
2. Add the `.gitattributes` lines from the skill, commit, and add `mission-control-tools factory check --bundle` to CI.
3. Rollback: delete the installed files and `.config/factory.lock.json`, or pin the earlier version and revert the commit.

## Open Questions

- The list of main CLI commands in the skill is a guess: `mission-control --help` and the commands of the knowledge bundle (`kb validate`). Exploration #148 can add more after wave C.
- The exact wording of the description in the frontmatter, which decides when an agent tool loads the skill. A first consumer test in `eventing-scala` can tune it without a change of the specs.
