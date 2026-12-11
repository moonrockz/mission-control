# Proposal

## Why

In the CI-optimized campaign flow, a squash wave gets no pull request and no CI run. The orchestrator gates each squash wave with a local run of the CI checks. At this time the orchestrator must know which mise tasks to run, must run them one by one, and must write the record by hand. The orchestrator also has no Linux run when it works on Windows or macOS, and no record of the platform and the architecture of a run.

Example: an orchestrator on Windows ARM64 integrates the squash wave of `add-kits`. It types `mise run ci:local` and gets one report: the commit, Windows, x64 programs on an arm64 machine, and the result of lint, validate and test. It puts the report in the body of the squash commit and in the comment on the issue of the campaign. With `--linux` it also gets the result of the same steps in a Linux container, or the reason why no container runtime is available.

## What Changes

- Add the mise task `ci:local`, written as the MoonBit task script `scripts/ci-local.mbtx`. It runs mise tasks and does not contain the commands of a check. It has three levels:
  - `wave`: lint, validate and test, as the pre-push hook. This is the default.
  - `check`: the tasks of `mise run check`, the `Strict` gate.
  - `full`: the mise steps of the jobs that `ci-ok` needs, from a coverage table that accounts for each step of each of these jobs and of the workflows that they call. The report names each step that the level does not run, with the reason, and does not claim that the result is equal to CI. The full level is optional evidence, not a gate.
- `mise run check` runs the script at the `check` level, and the pre-push hook of `lefthook.yml` runs it at the `wave` level. `scripts/check.mbtx` goes away, so each list of steps has one definition.
- Each level runs all its steps after a failure, unless the caller gives `--fail-fast`.
- The script removes the variables of `git rev-parse --local-env-vars`, such as `GIT_DIR`, from the environment of Git and of each step, so that it works the same in a Git hook.
- The script writes a report: the commit, whether the working tree has local changes, the level, and for each run the platform, the architecture of the programs, the architecture of the machine, and each step with its result. `--report <path>` also writes the report as a JSON file.
- Add a Linux run in a container: a Dockerfile and a Docker Compose file under `.config/ci-local/`. The image does the steps of the CI setup action, with mise at the same version. `--linux` runs the same level in the container, on a new clone of the commit of `HEAD`. `--linux-platform linux/amd64` or `linux/arm64` selects the platform of the container.
- When no container runtime is available, the report says that the Linux run is unavailable and gives the reason. The result of the native run does not change.
- Add the `linux-arm64` build of MoonBit to the pin in `.config/mise/config.toml`, so that the container can install the toolchain on an ARM64 machine.
- A test of the script reads the workflows of `ci-ok` and fails when a step has no entry in the coverage table, or when a check step has a command that the table does not know.
- Update `SOFTWARE_FACTORY.md` ("Execution environments"), `AGENTS.md` and the test director skill to name `mise run ci:local`.

Out of scope:

- A change of the `Strict` gate. It stays `mise run check`.
- Dagger. It helps only when GitHub CI also runs through it.
- Changes to `.github/workflows/`. CI does not run the proxy.
- Runs on other machines of the user, such as macOS. They stay optional steps from `.github/workflows/smoke-tests.yml`. The repository names no machine.
- A record in the situation ledger. The record of a squash wave is the squash commit body and a comment on the issue of the campaign. The ledger summary is for one change and keeps one latest result for each check name, so it cannot describe several runs on several platforms.
- Caches between container runs.
- A container runtime on the machine of a user. The script finds one; it does not install one.

## Capabilities

### New Capabilities

- `tooling/local-ci`: the local run of the CI checks. It covers the levels, the report, the coverage of the jobs that `ci-ok` needs, and the run in a Linux container. It is a new capability and not a part of `tooling/software-factory`, because `tooling/software-factory` states what the guide tells an agent, and this capability states the behavior of a tool. `tooling/ci` states the behavior of the GitHub workflows, which this change does not touch.

### Modified Capabilities

- `tooling/software-factory`: the guide names `mise run ci:local` in "Execution environments" and for the gate of a squash wave, and states that the full level is optional evidence.

## Tracking

Campaign `delivery-visibility`, tracking issue https://github.com/moonrockz/mission-control/issues/141. Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here.

## Impact

- Scripts: new `scripts/ci-local.mbtx` and `scripts/features/ci_local.feature`; `scripts/check.mbtx` is removed.
- Configuration: `.config/mise/config.toml` (task `ci:local`, task `check`, MoonBit pin for `linux-arm64`), `lefthook.yml` (pre-push), new `.config/ci-local/Dockerfile`, `.config/ci-local/Dockerfile.dockerignore` and `.config/ci-local/compose.yaml`.
- Guidance: `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills/test-director/references/`.
- Requirements: new `openspec/specs/tooling/local-ci/spec.md`; `openspec/specs/tooling/software-factory/spec.md`.
- Behavior of `mise run check` and of the pre-push hook: they run each step after a failure and print the report. Their tasks do not change.
- Published modules: none.
- CI: the change edits scripts and configuration, so its squash wave goes into the full CI run of the final pull request.
