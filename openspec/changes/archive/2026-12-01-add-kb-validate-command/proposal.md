# Proposal

## Why

The `mission-control` command can only print its help and its version. The `moonrockz/okf` library can validate OKF bundles, but a user must write MoonBit code to call it, and must compile code to add a rule. Teams need a command that checks a bundle, a set of related documents or one document. They also need to add their own rules as data, as OpenSpec lets a project set its own rules in configuration.

For example, a team keeps decision records in a bundle. Each decision must have an `owner`. Today the team can only check this with a custom MoonBit profile. After this change, the team writes the rule in a YAML rule pack and runs:

```console
mission-control kb validate docs/decisions/0001.md --related --format jsonl
```

Other tools can read the JSONL output, so the check fits in a shell pipeline or a CI job.

Mission Control will host more domains than knowledge bundles. This change sets the command grammar (`mission-control <noun> <verb>`) and the JSONL output contract that all later commands use.

## What Changes

- **Noun and verb commands.** The command gets the `kb` noun with the verbs `validate`, `rules list`, `rules show`, `rules check`, `rules test`, `profiles list` and `profiles show`, and a top-level `config show` command. `help` and `version` stay.
- **BREAKING (API):** In `moonrockz/mission-control-contracts`, the `Command` enum becomes a tree of command values, one level for each noun. Code that matches on `Command` must handle the new cases. The Proton ID of a command follows its path, for example `mission-control.kb.validate`. The ID `mission-control.version` does not change.
- **`kb validate`.** The command loads the bundles that hold the targets, runs every active rule over the whole bundle, and reports only the findings for the target documents. A target is a directory, a Markdown file, a `--select` filter or a list on standard input (`--stdin`). `--related[=DEPTH]` with `--direction both|out|in` adds the documents that are linked to the targets. `--strict` makes warnings fail.
- **Rule packs.** A rule pack is a YAML file that defines rules as data: required fields, allowed values, required links, unique values and required sections. A pack selects documents with the same filters as `--select`. A pack can add frontmatter keys to the vocabulary and can carry test cases. `--use NAME|PATH` turns on a built-in profile (such as `openspec`) or a rule pack.
- **Configuration.** The command finds its configuration files with the moon-lander configuration conventions: system, user and project files (for example `.config/mission-control/config.yaml`), local overrides and environment variables. A bundle can also carry its own rules with the `x-mission-control` key in the frontmatter of its root `index.md`.
- **Stricter-only layers.** A bundle or a command-line flag can add rules, raise a severity and replace a rule. It can turn off a rule or lower a severity only when the configuration marks the rule as overridable. The command reports each refused change as a finding.
- **JSONL output.** All commands accept `--format text|jsonl`. In JSONL mode, each line is one JSON object with a semantic version `v` and one key that names the record type, for example `{"v":"0.1.0","finding":{...}}`. Each record type has its own version and starts at `0.1.0`. Records go to standard output. Messages for people go to standard error.
- **Library additions in `moonrockz/okf`.** A new package parses rule packs into profiles and merges rule layers. The graph gets a related-documents walk and a lookup for broken links by target path. A report can be restricted to a set of documents.

### Out of Scope

- External command rules (rules that run another program and talk JSONL). The next change adds them.
- WASM plugin rules.
- A configuration file in each bundle directory (moon-lander member files). This change reads bundle rules only from the root `index.md` frontmatter.
- `--standalone`: a check of one file without its bundle.
- Pattern (regular expression) rules in rule packs.
- A filter on link kinds for `--related`. Profile relations do not have names yet.
- Following supersession chains that use register record IDs instead of paths.
- `kb` commands in the web UI and the desktop shell. They get the new command values but do not expose them.
- `kb query`, `kb search`, `kb show`, `kb graph` and `kb edit`.
- Record version `1.0.0` for any record type.

## Capabilities

### New Capabilities

- `cli/kb-validate`: The `kb validate` command: targets, `--select`, `--stdin`, `--related`, `--direction`, `--use`, `--strict`, and which findings it reports.
- `cli/kb-rules`: The `kb rules` and `kb profiles` commands, which list, show, check and test rules, rule packs and profiles.
- `cli/configuration`: How the command finds and merges its configuration files, reads bundle rules from `index.md`, applies the stricter-only layer policy, and shows the merged configuration with `config show`.
- `cli/jsonl-output`: The `--format` option, the JSONL line shape, record versions and their compatibility, reserved keys, the record types, and the split between standard output and standard error.
- `okf/rule-packs`: The rule pack format, how the library turns a pack into a profile, the rule kinds, and the merge of rule layers.

### Modified Capabilities

- `contracts/commands`: Commands become noun and verb paths, and the Proton ID follows the path.
- `cli/exit-codes`: The exit codes cover a failed validation, a failed rule test and a tool error.
- `okf/relationships`: Adds the related-documents walk and the lookup for broken links by target path.
- `okf/validation`: Adds a report restricted to a set of documents, and a rule pack as the subject of a finding.

## Tracking

Beads epic `moonbase-3ok`, with one child issue for each task group (`moonbase-3ok.1` to `moonbase-3ok.10`). tasks.md names the issue of each group.

## Impact

- **Affected published modules:**
  - `moonrockz/mission-control-contracts`: breaking change to the `Command` enum.
  - `moonrockz/mission-control-cli`: new commands, options, configuration loading and output formats.
  - `moonrockz/okf`: a new rule pack package, graph additions and report restriction. `FindingSubject` gets the new case `PackSubject`, so code that matches every case of it must handle the new case.
  - `moonrockz/mission-control-web` and `moonrockz/mission-control-desktop`: they match on the new command values. Their behavior does not change.
- **Unchanged published modules:** `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/openspec-ext`, and the separately released `moonrockz/mission-control-tools`.
- **New dependency:** `moonrockz/moon-lander-config` in `apps/cli`. The CLI also imports the OKF store packages (`moonrockz/okf/fs` and `moonrockz/okf/fs/node`).
- **Tests:** new acceptance suites under `tests/` for the CLI and for rule packs, and property laws for the layer merge and the record versions.
