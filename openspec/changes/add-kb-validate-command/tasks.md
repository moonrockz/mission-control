# Tasks

Beads epic: `moonbase-3ok`. Each group names its issue.

## 1. Dependency spike: moon-lander configuration and OKF stores in the CLI

Beads: `moonbase-3ok.1`

- [x] 1.1 Check that mooncakes.io has `moonrockz/moon-lander-config@0.11.0`, add it and `moonrockz/okf` to `apps/cli/moon.mod`, check that the CLI builds with the OKF file store (`moonrockz/okf/fs`) and the moon-lander YAML parser, and limit the executable to `native` and `wasm`; verify with `moon check --deny-warn` and a build on `wasm` and `native` (design: CFG-1, TGT-1).
- [x] 1.2 Record the resolved versions of `moonbit-community/yaml` and `moonbitlang/async`, and add a comment in `apps/cli/moon.pkg` for each target limit; verify with `mise run validate` and `mise run lint`. If the versions conflict, stop and ask for a moon-lander release before group 7.

## 2. Command tree in the contracts

Beads: `moonbase-3ok.2`

- [x] 2.1 Replace the flat `Command` enum in `pkgs/contracts` with `Command`, `KbCommand`, `RulesCommand`, `ProfilesCommand` and `ConfigCommand`, with a parser for the leading words, `path()`, `proton_id()` and `description()`; verify with unit tests beside the package for each command path, the unknown noun, the unknown verb, a noun without a verb and the unchanged ID `mission-control.version` (spec: contracts/commands; design: CMD-1).
- [x] 2.2 Update the help text in `apps/cli` to list the nouns, and update the matches in `apps/web` and `apps/desktop`; verify with `moon test` for the three modules and an updated `the usage lists every command` test.
- [x] 2.3 Update `pkgs/contracts/README.md` and `pkg.generated.mbti`, and add the breaking change note for the changelog; verify with `mise run lint`.

## 3. JSONL line model and record versions

Beads: `moonbase-3ok.3`

- [x] 3.1 Add the `apps/cli/output` package with `RecordVersion` (wrapping `@contracts.Version`), its compatibility function, `Record`, `Line` with its own `ToJson` and `FromJson`, the reserved keys and `LineError`; verify with unit tests for each `LineError` case and for the key order `v` then the record key (spec: cli/jsonl-output; design: OUT-1).
- [x] 3.2 Add property laws in `tests/cli-laws/` for the compatibility rule (reflexive, same compatibility line accepted, different line refused, 0.x minor change refused) and for the round trip `Line` to JSON and back, with explicit seeds, case counts and validity-preserving shrinkers; add `tests/cli-laws` to the tests module; verify with `moon test -p moonrockz/mission-control-tests/cli-laws`.
- [x] 3.3 Add the JSON Schemas `apps/cli/schemas/<type>/0.1.json` for the seven record types with `x-since` on each field, and a law in `tests/cli-laws/` that checks each generated record against the schema of its type (and refuses a field that the schema does not declare); verify with `moon test tests/cli-laws` on `js` and `native`.

## 4. Related documents and report restriction in moonrockz/okf

Beads: `moonbase-3ok.4`

- [x] 4.1 Add the broken-target map to `Graph::build`, `Graph::broken_links_to(path)` and `Graph::related(start, depth, direction)` with `RelatedDepth` and `Direction`, treating index and log documents as leaves; verify with unit tests in `pkgs/okf/` for both directions, depth, cycles, hubs, cross-bundle links and deleted targets (spec: okf/relationships; design: VAL-3).
- [x] 4.2 Add `Report::restrict(subjects)` and the finding subject `PackSubject` with its sort position; verify with unit tests in `pkgs/okf/` (spec: okf/validation; design: VAL-1).
- [x] 4.3 Add Gherkin scenarios to `tests/okf-acceptance/features/relationships.feature` and `validation.feature`, and laws in `tests/okf-laws/` (the result contains the start set, grows with depth, `out` and `in` are subsets of `both`); verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance -p moonrockz/mission-control-tests/okf-laws`.
- [x] 4.4 Document the new graph and report functions in `pkgs/okf/README.md`; verify that the snippets match `pkgs/okf/pkg.generated.mbti`.

## 5. Rule pack format in moonrockz/okf/packs

Beads: `moonbase-3ok.5`

- [x] 5.1 Add the `pkgs/okf/packs` package (`moonrockz/okf/packs`) with `RulePack` parsing, `PackError` with line numbers, rule names, severities, `Selector`, `Check` and test cases; verify with unit tests for each rule of the format on both sides of its limit (spec: okf/rule-packs; design: PACK-1, PACK-2).
- [x] 5.2 Implement the five checks and `RulePack::profile()`, so that `validate` runs a pack as a profile with its vocabulary; verify with unit tests for each check and for the vocabulary key.
- [x] 5.3 Add the `rule-pack-invalid` finding for a pack that does not parse, and the comparison of expected and actual findings for test cases; verify with unit tests.
- [x] 5.4 Add Gherkin scenarios in `tests/okf-acceptance/features/rule-packs.feature` for each requirement of okf/rule-packs except the layer requirements; verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance`.
- [x] 5.5 Write `pkgs/okf/packs/README.mbt.md` with the pack format and one checked example; verify with `moon test -p moonrockz/okf/packs` on all four targets.

## 6. Rule layer merge

Beads: `moonbase-3ok.6`

- [x] 6.1 Add `LayerOrigin`, `Layer` and `RulePlan::merge` to `moonrockz/okf/packs`, with replacement, overridable rules, `rule-override-refused` and `rule-disabled`, and the protection of the two policy rules; verify with unit tests for each row of the layer table in the design (spec: okf/rule-packs, cli/configuration; design: PACK-3).
- [x] 6.2 Add laws in `tests/okf-laws/`: without overridable rules, no effective severity is lower than the policy root severity; a rule of the policy root stays active or is replaced; merge is deterministic; an empty layer changes nothing; verify with `moon test -p moonrockz/mission-control-tests/okf-laws`.
- [x] 6.3 Add Gherkin scenarios in `tests/okf-acceptance/features/rule-layers.feature`; verify with `moon test -p moonrockz/mission-control-tests/okf-acceptance`.

## 7. Arguments and configuration in the CLI

Beads: `moonbase-3ok.7`

- [x] 7.1 Add the option parser and `ValidateRequest` and the requests of the other commands, with `RelatedDepth`, `Direction`, `RuleSource`, `OutputFormat` and `UsageError`; verify with unit tests for each option, each usage error and the exit code 2 (spec: cli/kb-validate, cli/jsonl-output; design: CMD-2).
- [x] 7.2 Load configuration with moon-lander conventions for `mission-control`, answer its file requests with the OKF file store, decode the `kb` section into `KbSettings`, and report unknown keys as findings; verify with unit tests on an in-memory file tree for each project location and the local override (spec: cli/configuration; design: CFG-1).
- [x] 7.3 Read the `x-mission-control` key of the root `index.md` as the bundle layer, with pack paths from the bundle root; verify with unit tests (design: CFG-2).
- [x] 7.4 Add `mission-control config show` with text and `setting` records; verify with a test that checks the origin of a setting.
- [x] 7.5 Document the configuration files, the `kb` keys and the bundle key in `apps/cli/settings/README.mbt.md` (linked from `apps/cli/README.md`); verify that each example in it runs as a checked test.

## 8. The kb validate command

Beads: `moonbase-3ok.8`

- [x] 8.1 Change `run` so that it returns the lines to write and an `ExitCode`, and add the shell that writes records to standard output and messages to standard error; verify with the existing CLI tests and new tests for the `error` record (spec: cli/jsonl-output, cli/exit-codes; design: OUT-2).
- [x] 8.2 Implement `kb validate`: resolve targets to bundles, apply `--select`, read `--stdin`, merge the layers for each bundle, run `validate` one time for each distinct plan, expand `--related` and restrict the report; verify with unit tests on an in-memory store (spec: cli/kb-validate; design: VAL-1, VAL-2, TGT-1).
- [x] 8.3 Add `tests/cli-acceptance/` with Gherkin features for each requirement of cli/kb-validate, cli/configuration, cli/jsonl-output and the cli/exit-codes delta, run against the CLI core with an in-memory file tree; add it to the tests module; verify with `moon test -p moonrockz/mission-control-tests/cli-acceptance`.
- [x] 8.4 Add the `kb validate` section to `apps/cli/README.md` and a guide at `docs/guides/validate-knowledge.md` with the decision record example and a jq pipeline; verify that `mise run build:site` builds the guide.

## 9. The kb rules and kb profiles commands

Beads: `moonbase-3ok.9`

- [x] 9.1 Implement `kb rules list` and `kb rules show` from the merged `RulePlan`, with text and `rule` records; verify with unit tests for the source, the layer and the replaced rule (spec: cli/kb-rules).
- [x] 9.2 Implement `kb rules check` and `kb rules test`, with fixtures read through the file store and `test` records; verify with unit tests for a passing, a missing and an unexpected finding.
- [x] 9.3 Implement `kb profiles list` and `kb profiles show` with `profile` records; verify with a test that lists `openspec`.
- [x] 9.4 Add Gherkin features for each requirement of cli/kb-rules to `tests/cli-acceptance/`, and document the commands in `apps/cli/README.md`; verify with `moon test -p moonrockz/mission-control-tests/cli-acceptance`.

## 10. Integration checks

Beads: `moonbase-3ok.10`

- [ ] 10.1 Run `mise run format`, `mise run check` and `openspec validate --all --strict`; verify that all pass with no warnings.
- [ ] 10.2 Run the native CLI on `openspec/` with `--use openspec --format jsonl`, pipe the findings through `jq` back into `kb validate --stdin --related`, and verify that each output line parses against its schema.

## Workflow follow-up

- Run the `code-review` skill against the completed diff before you open a pull request.
- Archive the change with `openspec-archive-change` after the implementation and the review are complete.
