# tooling/local-ci Specification

## Purpose

The local CI proxy runs the checks of CI on a local machine, natively or in a Linux container, and reports the commit, the platform, the architecture and the result of each step. An orchestrator uses its report as the gate and the record of a squash wave, which has no CI run.

Example: `mise run ci:local -- --linux` on a Windows ARM64 machine runs lint, validate and test natively, and then in a Linux container. The report names the commit, Windows with x64 programs on an arm64 machine, Linux in a container, and the result of each step in each run.

## Requirements

### Requirement: Levels of a local CI run
The local CI proxy SHALL accept the levels `wave`, `check` and `full`. WHEN the caller gives no level, the local CI proxy SHALL run the `wave` level.

#### Scenario: No level
- **WHEN** a user runs `mise run ci:local`
- **THEN** the proxy runs the `wave` level

#### Scenario: Unknown level
- **WHEN** a user runs `mise run ci:local -- --level nightly`
- **THEN** the proxy runs no step, writes the usage to standard error and exits with code 2

### Requirement: Usage errors of the local CI proxy
IF the caller gives an unknown option, an option more than one time, an option without its value, or `--linux-platform` without `--linux`, THEN the local CI proxy SHALL run no step, write the usage to standard error and exit with code 2.

#### Scenario: Two levels
- **WHEN** a user runs `mise run check -- --level full`, which gives `--level` two times
- **THEN** the proxy runs no step and exits with code 2

### Requirement: Tasks as the definition of a check
The local CI proxy SHALL run each step as a mise task, with `mise run <task>` and the arguments of the step. The local CI proxy SHALL NOT contain the commands of a check.

#### Scenario: Step with arguments
- **WHEN** the `full` level runs the step that builds the native target
- **THEN** the proxy runs `mise run build -- native --release`, and the report names that step

### Requirement: Wave level
WHEN the level is `wave`, the local CI proxy SHALL run `lint`, `validate` and `test`, in that order. The pre-push hook of `lefthook.yml` SHALL run `lint` and `validate`.

#### Scenario: Gate of a squash wave
- **WHEN** an orchestrator runs `mise run ci:local` on the integration branch
- **THEN** the proxy runs `mise run lint`, `mise run validate` and `mise run test`, and reports each result

#### Scenario: Push of a branch
- **WHEN** a user pushes a branch with the hooks installed
- **THEN** the pre-push hook runs `mise run lint` and `mise run validate`

### Requirement: Check level
WHEN the level is `check`, the local CI proxy SHALL run `lint`, `validate`, `test`, `test:launch`, `test:rego-wasm`, `test:extension-kits` and `build`, in that order. The mise task `check` SHALL run the local CI proxy at the `check` level.

#### Scenario: Strict gate
- **WHEN** a user runs `mise run check`
- **THEN** the proxy runs the seven steps of the `check` level and reports each result

### Requirement: Full level
WHEN the level is `full`, the local CI proxy SHALL run each step of the jobs that `ci-ok` in `.github/workflows/ci.yml` needs, and of the workflows that those jobs call, that the coverage table marks as a check.

#### Scenario: Jobs that run locally
- **WHEN** a user runs `mise run ci:local -- --level full`
- **THEN** the proxy runs the mise steps of the jobs `lint`, `build`, `build-portable`, `test`, `test-portable`, `test-scripts`, `test-browser` and `test-rego-wasm`, and the check steps of `smoke-tests` and `site`

#### Scenario: Full level has the check level
- **WHEN** the tests of the proxy compare the levels
- **THEN** each task of the `check` level is the task of a step of the `full` level

#### Scenario: Manual compiler diagnostic
- **WHEN** a user selects the wave, check or full level
- **THEN** the plan includes the normal native tests and omits `test:native-zig`
- **AND** the user can still request the alternate compiler explicitly with `mise run test:native-zig`

### Requirement: Steps that the full level does not run
WHEN a full level run ends, the report SHALL name each step of a `ci-ok` job that the full level does not run, with its job and the reason. The report SHALL NOT state that a passed full level is equal to a passed CI run.

#### Scenario: Release binaries
- **WHEN** a full level run ends
- **THEN** the report names the build step of `binaries` and the steps of `cross-build` as not run, with the reason, and states that `ci-ok` stays the gate of a merge

#### Scenario: Steps of the Pages build
- **WHEN** a full level run ends
- **THEN** the report names `assemble:site` and the second `check:site` of `site-build.yml` as not run, because `ci.yml` calls that workflow with `pages: false`

### Requirement: Coverage of the jobs of ci-ok
IF a step of a job that `ci-ok` needs, or of a workflow that such a job calls, has no entry in the coverage table, or an entry names a step that does not exist, THEN the tests of the local CI proxy SHALL fail and name the job and the step.

#### Scenario: New job in CI
- **WHEN** a contributor adds the job `test-docs` to `ci.yml` and to the `needs` of `ci-ok`, and does not add its steps to the coverage table
- **THEN** `mise run test:scripts` fails and names `test-docs` and each of its steps

#### Scenario: Entry for a removed step
- **WHEN** a contributor removes a step from a workflow and not from the coverage table
- **THEN** `mise run test:scripts` fails and names the entry

### Requirement: Each command of a check step
IF a step that the coverage table marks as a check has a command line that is not a setup command and is not the command of one of its mise steps, THEN the tests of the local CI proxy SHALL fail and name the line. The tests SHALL read each line of a multi-line `run` value.

#### Scenario: Multi-line run
- **WHEN** a fixture workflow has a step with the run value `mise trust` and `mise run test:extension-kits` on two lines, and the table marks the step as a check with the mise step `test:extension-kits`
- **THEN** the coverage test passes for that step

#### Scenario: Command that is not a mise task
- **WHEN** a fixture workflow adds the line `echo ready` to a step that the table marks as a check
- **THEN** the coverage test fails and names `echo ready`

#### Scenario: Script of a mise task
- **WHEN** a step runs `moonx scripts/test-launch.mbtx native`, and the task `test:launch` runs `moonx scripts/test-launch.mbtx`
- **THEN** the coverage test accepts the line as the mise step `test:launch -- native`

### Requirement: Run of all steps
WHEN a step fails, the local CI proxy SHALL run the next step of the level. WHEN the caller gives `--fail-fast` and a step fails, the local CI proxy SHALL stop the run and report each remaining step as not run.

#### Scenario: Lint fails
- **WHEN** `lint` fails in a `wave` level run without `--fail-fast`
- **THEN** the proxy also runs `validate` and `test`, and the report has the three results

#### Scenario: Lint fails with fail-fast
- **WHEN** `lint` fails in a `wave` level run with `--fail-fast`
- **THEN** the proxy does not run `validate` and `test`, and the report shows them as not run

### Requirement: Exit code of a passed run
WHEN each step of each run that completed passed, and no container run failed in its setup, the local CI proxy SHALL exit with code 0.

#### Scenario: Native run passes and Linux run is unavailable
- **WHEN** each step of the native run passes and the Linux run is unavailable
- **THEN** the proxy exits with code 0, and the report shows the Linux run as unavailable

### Requirement: Exit code of a failed run
WHEN a step failed or did not run, or a container run started and could not run the level, the local CI proxy SHALL exit with code 1.

#### Scenario: Linux step fails
- **WHEN** each step of the native run passes and `test` fails in the Linux container
- **THEN** the proxy exits with code 1

#### Scenario: Image build fails
- **WHEN** the container runtime is available and the build of the image fails
- **THEN** the report shows the Linux run as failed in its setup with the exit code of Docker Compose, and the proxy exits with code 1

### Requirement: Content of the report
WHEN a run ends, the local CI proxy SHALL report the commit of `HEAD`, whether the working tree has local changes, and the level. For each run, the report SHALL give the place (native or container), the operating system, the architecture of the programs, the architecture of the machine, and each step with its result and its duration.

#### Scenario: x64 programs on an ARM64 machine
- **WHEN** the proxy runs on Windows on ARM64, and the MoonBit toolchain runs as x64
- **THEN** the report gives Windows, the program architecture x64 and the machine architecture arm64

#### Scenario: Native run on Linux
- **WHEN** the proxy runs natively on Linux on an arm64 machine
- **THEN** the report gives the program architecture and the machine architecture from `uname -m`

#### Scenario: Unknown architecture
- **WHEN** the proxy cannot find the architecture of the machine
- **THEN** the report gives an unknown architecture and the run continues

#### Scenario: Local changes
- **WHEN** the working tree has a change that is not in a commit
- **THEN** the report states that the native run tested the working tree with local changes, and not only the commit

### Requirement: Report file
WHEN the caller gives `--report <path>`, the local CI proxy SHALL also write the report to that file as one JSON document with a format version. The JSON form SHALL encode a union case with a payload as an object with the case name as its one key, and a case without a payload as the case name in a string.

#### Scenario: Report for the record of a squash wave
- **WHEN** an orchestrator runs `mise run ci:local -- --report _build/ci-local/wave.json`
- **THEN** the file has the format version, the commit, the level and each run with its steps, where a passed step has the result `"Passed"` and a failed step has `{"Failed": {"exit_code": 1}}`

### Requirement: Git environment of the proxy
WHEN the local CI proxy starts Git or a step, the local CI proxy SHALL remove each variable that `git rev-parse --local-env-vars` names from the environment of that program.

#### Scenario: Run from a pre-push hook
- **WHEN** Git runs the pre-push hook with `GIT_DIR` in the environment
- **THEN** the steps of the proxy get no `GIT_DIR`, and a test that makes its own repository works on that repository

### Requirement: Console windows of child programs
WHEN the local CI proxy starts a program and collects its output, the local CI proxy SHALL start that program without a console window.

#### Scenario: Probe on Windows
- **WHEN** the proxy runs `docker version` to probe the runtime on Windows
- **THEN** no console window opens

### Requirement: Linux run in a container
WHEN the caller gives `--linux`, the local CI proxy SHALL run the same level, with the same `--fail-fast` choice, in a Linux container from the Docker Compose file of the repository, after the native run. The Linux run SHALL test the commit of `HEAD` in a clone inside the container, and SHALL NOT use the files of the working tree.

#### Scenario: Linux run of a squash wave
- **WHEN** the orchestrator runs `mise run ci:local -- --linux` on Windows with a container runtime
- **THEN** the report has a native run on Windows and a container run on Linux, for the same commit

#### Scenario: Local changes and the Linux run
- **WHEN** the working tree has local changes and the caller gives `--linux`
- **THEN** the report states that the Linux run tested only the commit of `HEAD`

### Requirement: Unavailable container runtime
IF the caller gives `--linux` and the `docker` command, Docker Compose or a Linux engine with at least 4 processors is not available, THEN the local CI proxy SHALL report the Linux run as unavailable with the reason, and SHALL NOT change the result of the native run.

#### Scenario: No docker command
- **WHEN** the `docker` command cannot start and the caller gives `--linux`
- **THEN** the report shows the Linux run as unavailable with the reason that `docker` is not on the path, and the exit code comes from the native run

#### Scenario: Engine does not answer
- **WHEN** the `docker` command starts but its engine does not answer
- **THEN** the report shows the Linux run as unavailable and gives the message of the engine

#### Scenario: Engine with 2 processors
- **WHEN** `docker info` gives a Linux engine with 2 processors and the caller gives `--linux`
- **THEN** the report shows the Linux run as unavailable with the reason that the engine has 2 processors and the container needs 4, and the exit code comes from the native run

### Requirement: Time limit of a runtime probe
IF a probe of the container runtime does not end in 60 seconds, THEN the local CI proxy SHALL stop the probe and report the Linux run as unavailable with the reason that the probe did not end.

#### Scenario: Probe that hangs
- **WHEN** a probe program does not end in its time limit
- **THEN** the proxy stops it, reports the Linux run as unavailable and continues

### Requirement: Platform of the container
WHEN the caller gives `--linux-platform linux/amd64` or `--linux-platform linux/arm64`, the local CI proxy SHALL run the container on that platform. The report SHALL give the architecture that the container reports and the architecture of the host machine.

#### Scenario: x64 container on an ARM64 machine
- **WHEN** the caller gives `--linux --linux-platform linux/amd64` on an ARM64 machine
- **THEN** the report gives the program architecture x64 and the machine architecture arm64 for the Linux run

#### Scenario: Unknown platform
- **WHEN** the caller gives `--linux --linux-platform linux/riscv64`
- **THEN** the proxy runs no step and exits with code 2

### Requirement: Toolchain of the container
The image of the Linux container SHALL install mise at the version that the CI setup action installs, with `MISE_LOCKFILE=0`, and the tools that `.config/mise/config.toml` pins, with the tools of the tasks. IF the mise version of the image and of the CI setup action differ, THEN the tests of the local CI proxy SHALL fail.

#### Scenario: New mise version in CI
- **WHEN** a contributor changes `MISE_VERSION` in `.github/actions/setup/action.yml` and not in the Dockerfile
- **THEN** `mise run test:scripts` fails and names the two versions

### Requirement: Processes of the container as on a runner
The Linux container SHALL run the level as a user that is not `root`, on 4 processors, with an init process that collects each process whose parent ended, as a GitHub Linux runner does. IF the Dockerfile runs the container as `root`, or the Compose file gives no init process or not the 4 processors, THEN the tests of the local CI proxy SHALL fail.

#### Scenario: File that the user cannot read
- **WHEN** a test makes a fixture file with mode `000` and reads it in the Linux container
- **THEN** the read fails, as on a GitHub Linux runner

#### Scenario: Helper process after its parent
- **WHEN** a test ends a process whose helper process outlives it, and then checks that the helper ended
- **THEN** the helper is not left as a zombie, and the check sees its end

#### Scenario: Processors of the container
- **WHEN** a step runs `nproc` in the Linux container on a host with more than 4 processors
- **THEN** it gets 4, as on a GitHub Linux runner

### Requirement: Names of machines and tools
The local CI proxy, its container files and its report SHALL NOT name a machine of a user. The local CI proxy SHALL NOT start Dagger.

#### Scenario: Report of a run
- **WHEN** a user runs the proxy on a machine with a host name
- **THEN** the report gives the operating system and the architecture, and not the host name

#### Scenario: Programs of the proxy
- **WHEN** the tests of the proxy list the programs that it can start
- **THEN** the list has `mise`, `git`, `docker`, `uname` and `sysctl`, and not `dagger`

### Requirement: Steps of a split job
WHERE a job that `ci-ok` needs has parts, the local CI proxy SHALL run the step of each part at the level `full`.

#### Scenario: Browser parts
- **WHEN** a user runs `mise run ci:local -- --level full`
- **THEN** the proxy runs the browser checks one time for each of Chromium, WebKit and Firefox

#### Scenario: New part in the workflow
- **WHEN** a change adds a part to the workflow and not to the coverage table
- **THEN** the coverage test of the proxy fails and names the step
