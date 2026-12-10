# Tasks

Tracking: https://github.com/moonrockz/mission-control/issues/141. Each group names its beads issue when the work starts. The orchestrator ticks the tasks after the `Strict` gate of the integration branch (change `add-ci-optimized-campaign-flow`, GATE-2).

## 1. Native run, levels and report

- [ ] 1.1 Add `scripts/ci-local.mbtx` with the parse of the arguments into a `Request` (`--level`, `--fail-fast`, `--report <path>`, `--linux`, `--linux-platform`, `--in-container`), the `ExitCode` block, and usage errors with exit code 2 for an unknown option, a duplicate option, a missing value and `--linux-platform` without `--linux`. Verify with the usage scenarios of `scripts/features/ci_local.feature` in `mise run test:scripts`.
- [ ] 1.2 Add the `wave` and `check` levels (LVL-1) and the native run of each step with `mise run`, with the run of all steps and `--fail-fast` (RUN-1). Verify with scenarios for a failed first step with and without `--fail-fast`, with a fake step runner.
- [ ] 1.3 Add the pure exit code function of RUN-1 and the architecture function of ARCH-1, with a scenario for each case of the tables, including native Linux. Verify in `mise run test:scripts` that `AMD64` with `ARMv8 (64-bit) ...` gives `X64` on `Arm64`, and that an unknown value gives `Unknown`.
- [ ] 1.4 Add the environment function of ENV-1, which removes the names of `git rev-parse --local-env-vars`, and use it for each Git call and each step, with `no_console_window=true` on each call whose output the script collects. Verify with a scenario that gives `GIT_DIR` to the function, and with `lefthook run pre-push`.
- [ ] 1.5 Add the text report and the JSON report DTO with `"format": 1`, its decoder, and the union rule of CODING_STANDARDS.md (REP-1). Verify with a scenario that compares the JSON of a fixed run with an expected document, a round trip scenario, and a scenario that the report of a real platform probe does not contain the output of `hostname`.
- [ ] 1.6 Declare `[tasks."ci:local"]` in `.config/mise/config.toml`, change `[tasks.check]` to `moonx scripts/ci-local.mbtx --level check`, change the pre-push hook of `lefthook.yml` to `mise run ci:local -- --level wave`, and remove `scripts/check.mbtx`. Verify that `mise run ci:local` runs the three steps and prints the report on Windows.

## 2. Full level and its coverage of CI

- [ ] 2.1 Check each plain `moon test` step of `.github/workflows/smoke-tests.yml` against the packages that `scripts/test.mbtx` tests for its target. Verify that each package is in that list; the design records the result (Context).
- [ ] 2.2 Add the coverage table of COV-1 with the `full` level, its not-run steps and their reasons, and the closing line of the text report. Verify with a scenario that the full level has each task of the `check` level, and that the report of a full level names the steps of `binaries`, `cross-build`, `check-desktop` and the Pages steps of `site`.
- [ ] 2.3 Add the coverage function of COV-2. Verify that it gives no fault on the real workflows, and with fixture scenarios for a multi-line `run`, a line that is not a mise task, a step without an entry, an entry without a step and the `moonx` form of a task.
- [ ] 2.4 Do not run the full level as a part of a gate. Run `mise run ci:local -- --level full` on Windows one time as evidence, and record the report in the issue of the campaign. Verify that each step has a result, and file a beads issue for each failure that is a fault of the system.

## 3. Linux container

- [ ] 3.1 Add the `linux-arm64` URL of MoonBit to the pin in `.config/mise/config.toml` (CONT-2). Verify that the URL answers with HTTP 200 and that `mise run validate` passes.
- [ ] 3.2 Add `.config/ci-local/Dockerfile`, `.config/ci-local/Dockerfile.dockerignore` and `.config/ci-local/compose.yaml` (CONT-1, CONT-2), and the scenario that compares `ARG MISE_VERSION` with `MISE_VERSION` of `.github/actions/setup/action.yml`. Verify with `mise run lint` (YAML) and `mise run test:scripts`.
- [ ] 3.3 Add the runtime probe with its time limit and the cases of the reason (PROBE-1), and the closed enum of the programs that the script can start. Verify with scenarios for each reason with fixed probe results, a real probe of a program that does not exist (`NoDockerCommand`), a real probe of `node` that does not end in 2 seconds (`ProbeTimedOut`, in less than 20 seconds), the list of programs without `dagger`, and `mise run ci:local -- --linux` on Windows without Docker: the report gives the reason and the exit code comes from the native run.
- [ ] 3.4 Add the host part of the Linux run (`docker compose run`, the report folder, the environment values, `DOCKER_DEFAULT_PLATFORM`) and the `--in-container` mode (clone, checkout, `mise trust`, the inner run with `--fail-fast` when given). Verify with scenarios for the arguments and the environment of `docker compose`, the commands of the clone, and the decode of a container report into a container run with the machine architecture of the host.
- [ ] 3.5 Run `mise run ci:local -- --linux` with Docker, once with the default platform and once with `--linux-platform linux/amd64`, and record the two reports in the issue of the campaign. Verify that each report has the container architecture, the machine architecture and a result for each step. Evidence so far: Docker Desktop 29.10.1 (Linux arm64 engine) on the Windows arm64 machine of the author, default platform, `--level wave`: the container run of commit `565e244c` passed lint, validate and test on wasm, wasm-gc, js and native. Still not verified: the run with `--linux-platform linux/amd64`, and a run on a Linux or macOS host, where the rights of the report folder are a guess (CONT-1).
- [ ] 3.6 Make the processes of the container as on a runner (requirement "Processes of the container as on a runner", CONT-1, CONT-4, PROBE-1): the user `runner` (UID 1001) with an init process (`init: true`) on 4 processors (`cpuset: "0-3"`), the global Git configuration with `safe.directory` of the container mode, the rights of the report folders, and the reason `TooFewProcessors`. Verify with the scenarios of the user of a Dockerfile, the service of the Compose file, the reason for 2 processors and the rights of the report folders in `mise run test:scripts`, and with a container run of `mise run ci:local -- --linux --level wave` in which the start tests of the server, the cancellation tests of the agent providers and the fixture test of an unreadable file pass.

## 4. Guidance

- [ ] 4.1 Update "Execution environments" of `SOFTWARE_FACTORY.md` with `mise run ci:local`, its levels, `--linux`, the gate of a squash wave with its report in the record, and the full level as optional evidence (GUIDE-1). Verify that `mise run validate` passes and that the text agrees with the requirements of `tooling/software-factory` in this change.
- [ ] 4.2 Update "Pre-push checks" of `AGENTS.md`, section 6 of `.agents/skills/test-director/references/non-negotiables.md` (the pre-push hook runs `mise run ci:local -- --level wave`) and the command catalog of `.agents/skills/test-director/references/` with `mise run ci:local`. Verify that `mise run validate` passes.
- [ ] 4.3 When the section of the CI-optimized campaign flow from the change `add-ci-optimized-campaign-flow` is on the integration branch, name `mise run ci:local` in its gate of a squash wave. Verify by reading that the gate names the command and the record of the report.

## Workflow follow-up

- Follow AGENTS.md and the CI-optimized campaign flow for the code review of the squash wave, its gate and its record.
- Archive the change in the archive wave of the campaign.
