# Proposal

## Why

The delivery-convergence check runs only with `moonx` and the MoonBit toolchain. A consumer repository in a different language cannot run it, so its agents have no facts for the delivery checkpoints of the `delivery-manager` method. The first such consumer is `moonrockz/eventing-scala` (Scala 3 and sbt). It pins the `mission-control-tools` binary with mise, and it does not install MoonBit.

Example: an agent in `eventing-scala` reaches the checkpoint "before a pull request opens". The skill tells it to run `mise exec -- moonx checks/drafts/delivery-convergence/check.mbtx --base origin/main`. That repository has no `moonx` and no `checks/` folder, so the agent cannot get the report.

## What Changes

- Add the subcommand `mission-control-tools factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]` to the tools binary. It gives the report, the budgets, the exit codes (0, 1, 2) and the behavior of the current check.
- Add a JSON form of the report (`--json`): one compact JSON line on standard output, with the facts, the budgets and each exceeded budget in the wrapper form of `CODING_STANDARDS.md`.
- Move the one implementation of the check into a library package of the tools module, `apps/tools/converge`, with the Git reader in `apps/tools/converge/git`. The two packages build on wasm and native, as the tools module does. The binary runs `factory converge` before the setup of the ledger commands, so the ledger settings of a repository do not stop it.
- Move the scenarios of `checks/drafts/delivery-convergence/fixtures/convergence.feature` and the Git tests of `check.mbtx` into the new acceptance suite `tests/factory-converge-acceptance/`. They test the code that the binary runs.
- Change `checks/drafts/delivery-convergence/check.mbtx` into a thin caller of `moon run -q apps/tools -- factory converge`, with the same arguments. The draft keeps its place in the factory check lifecycle, and the repository keeps one implementation.
- Add a real-binary smoke check of `factory converge` to `scripts/smoke-tools.mbtx`. It runs the release binary in a temporary repository with a `PATH` that has only `git`, on Linux, macOS and Windows. It builds on the change of the smoke job in the branch `ci/tools-release-smoke`.
- Add the new packages and the new suite to the `validate` job of `release-tools.yml`, and add the import of `moonrockz/mission-control-tools` in `tests/moon.mod` to the tools version family of `scripts/versions.mbtx`.
- Change `.agents/skills/delivery-manager/SKILL.md` to run `mission-control-tools factory converge --base <base>`, name the minimum tools version, and give the source form for Mission Control.
- Document the subcommand, its output and its JSON form in `apps/tools/README.md`, and add the highlights to `apps/tools/CHANGELOG.md`.

Out of scope:

- A different rule for requirement files. A requirement file stays a file under `openspec/changes/`. A consumer with a different layout of requirements is a later option.
- New budgets. The budgets stay estimates (2,000 lines, 5 commits) until a later change sets them from the records of the trials.
- The promotion of the draft check to `checks/baseline/`.
- A read of the situation ledger or of GitHub by `factory converge`. The command reads Git only.
- A change to the other `factory` subcommands or to the ledger store.
- A tools release. A later release pull request releases the new version of the binary.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/delivery-convergence`: The `mission-control-tools factory converge` command gives the report, the budgets, the usage errors and the read errors, in place of the `.mbtx` check. The delivery manager runs that command. New requirements add the JSON form of the report and a run without the MoonBit toolchain.
- `tools/factory-commands`: The `factory` group gets the `converge` subcommand, which reads only Git and does not touch the ledger store, and the smoke check of the release runs it.

## Tracking

- Issue: [#145](https://github.com/moonrockz/mission-control/issues/145).
- Campaign: [#149](https://github.com/moonrockz/mission-control/issues/149), squash wave A, CI-optimized campaign flow.
- Working branch: `campaign/consumer-factory-a/factory-converge`, from `campaign/consumer-factory-a/integration`.

## Impact

- Published modules on mooncakes.io: none. `apps/tools` (`moonrockz/mission-control-tools`) has its own releases as native binaries, and the `tests` module is not published.
- Released binary: `mission-control-tools` gets the `factory converge` subcommand in its next minor version.
- Code: new packages `apps/tools/converge` and `apps/tools/converge/git`; `apps/tools/cli.mbt` (command value and usage), `apps/tools/main.mbt` and the execution of the command; new suite `tests/factory-converge-acceptance/`; `tests/moon.mod` imports `moonrockz/mission-control-tools`.
- Scripts and checks: `checks/drafts/delivery-convergence/` (`check.mbtx`, `README.md`, `fixtures/`), `scripts/test-scripts.mbtx` (the lists of copies of the folder-tree removal and of the folders of a `PATH`), `scripts/smoke-tools.mbtx` and `scripts/versions.mbtx`.
- Workflows: the `validate` job of `.github/workflows/release-tools.yml`.
- Guidance: `.agents/skills/delivery-manager/SKILL.md`, `.agents/skills/delivery-manager/references/signals.md`, `SOFTWARE_FACTORY.md` (table of parts), `AGENTS.md` (delivery manager section), `apps/tools/README.md` and `apps/tools/CHANGELOG.md`.
- The change adds code outside `openspec/`, so the final pull request of the campaign runs full CI.
