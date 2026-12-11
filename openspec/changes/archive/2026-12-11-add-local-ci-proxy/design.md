# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts shape the design. Each was checked on 2026-12-10.

- `scripts/check.mbtx` runs `lint`, `validate`, `test`, `test:launch`, `test:rego-wasm`, `test:extension-kits` and `build` with `mise run`, and stops at the first failure. Only `[tasks.check]` in `.config/mise/config.toml` refers to the script.
- The pre-push hook of `lefthook.yml` has three commands: `mise run lint`, `mise run validate` and `mise run test`.
- `ci-ok` in `.github/workflows/ci.yml` needs 13 jobs: `lint`, `build`, `build-portable`, `test`, `test-portable`, `binaries`, `cross-build`, `test-native-zig`, `test-scripts`, `test-browser`, `test-rego-wasm`, `smoke-tests` and `site`. Three of them call a different workflow: `binaries.yml`, `smoke-tests.yml` (jobs `test-launch`, `test-extension-kits` and `check-desktop`) and `site-build.yml`. `mise run check` covers only a part of these jobs.
- `ci.yml` calls `site-build.yml` with `pages: false`. So the steps `assemble:site`, the second `check:site` and the upload of Pages do not run in `ci-ok`.
- `smoke-tests.yml` has plain `moon test <package>` steps. Each of these packages is in the package list of `scripts/test.mbtx` for its target (`apps/cli/archives`, `pkgs/server`, `tests/resource-acceptance` and `tests/runs-acceptance` for native and wasm; `tests/resource-extism-acceptance` for native). The job `check-desktop` checks the C files of `apps/desktop-host` with `clang -fsyntax-only` and runs `moon check` in `apps/desktop-host`, which has its own `moon.work`. No mise task does these two checks.
- `scripts/ci-scope.mbtx` reads the workflows with `moonbit-community/yaml@0.0.10`. `scripts/test.mbtx` removes the names of `git rev-parse --local-env-vars` from the environment of its tests, because a Git hook exports `GIT_DIR`.
- The task scripts are tested on the wasm backend (`scripts/test-scripts.mbtx`), where `moonbitlang/async@0.22.10` starts processes. `@process.collect_output` and `@process.run` take `no_console_window`, and `@async.with_timeout_opt` stops a task after a time limit.
- `.github/actions/setup/action.yml` installs mise `v2026.12.0` with `MISE_LOCKFILE=0`, runs `mise trust`, `mise install` (with `--include-task-tools` when asked) and `mise reshim`, completes the MoonBit toolchain with the official `unix.sh` installer, and runs `moon update`. It gives mise the GitHub token of the job.
- The tools of `test:rego-wasm` and `test:extension-kits`, such as Java and `scala-cli`, are task tools in `.config/mise/config.toml`.
- The MoonBit pin in `.config/mise/config.toml` has no `linux-arm64` URL. The release has `moonbit-linux-aarch64.tar.gz` for the pinned version (HTTP 200).
- On the Windows ARM64 machine of the author, an x64 MoonBit process sees `PROCESSOR_ARCHITECTURE=AMD64`, and `PROCESSOR_IDENTIFIER` starts with `ARMv8 (64-bit)`.
- At the start of this change the same machine had no `docker` and no `podman` on the path, and no Docker Desktop. Later the owner installed Docker Desktop 29.10.1 with a Linux arm64 engine (12 processors). `mise run ci:local -- --linux --level wave` then ran on it: the container run of commit `565e244c` passed lint, validate and test on wasm, wasm-gc, js and native. A Scoop shim of `dagger` exists, and `dagger version` did not end in 120 seconds.

## Goals / Non-Goals

**Goals:**

- One command for the gate of a squash wave, with one report that an orchestrator can paste into a commit body and an issue comment.
- One definition of each check (its mise task) and one definition of each list of steps (the levels in the script).
- An account of each step of each job of `ci-ok`: run by the full level, setup, or not run with a reason.
- A Linux run from Windows or macOS, with an honest record of the architecture.

**Non-Goals:**

- A replacement for CI or for `ci-ok`.
- A change of the `Strict` gate. It stays `mise run check`.
- A record in the situation ledger. The record of a squash wave is the squash commit body and a comment on the issue of the campaign (change `add-ci-optimized-campaign-flow`, REC-1).
- Parallel runs of steps. The steps share `_build/` and the machine.
- Caches between container runs. Each Linux run starts from a new clone.

## Decisions

The worked example is the squash wave of `add-kits` in the campaign `extensions`. The orchestrator runs on Windows ARM64, where MoonBit runs as x64. It runs:

```text
mise run ci:local -- --linux --report _build/ci-local/add-kits.json
```

The [flow of a run](#flow-of-a-run) diagram shows the order.

#### Flow of a run

```mermaid
flowchart TD
  A["Parse arguments into a Request"] --> B["Remove the Git local variables from the environment"]
  B --> C["Read the commit and the state of the working tree"]
  C --> D["Native run: mise run each step of the level"]
  D --> E{"--linux?"}
  E -- no --> R["Write the report"]
  E -- yes --> F["Probe docker, Docker Compose and the engine"]
  F -- unavailable --> U["Linux run: Unavailable(reason)"] --> R
  F -- available --> G["docker compose run: clone HEAD, mise run ci:local inside"]
  G -- "report file" --> H["Linux run: Completed"] --> R
  G -- "no report file" --> S["Linux run: SetupFailed(exit code)"] --> R
  R --> X["Exit 0 or 1"]
```

### LVL-1. Three levels in one script

The script `scripts/ci-local.mbtx` holds the levels. A step is a mise task and its arguments.

| Level | Steps | User |
| --- | --- | --- |
| `wave` (default) | `lint`, `validate`, `test` | The pre-push hook, the gate of a squash wave |
| `check` | `lint`, `validate`, `test`, `test:launch`, `test:rego-wasm`, `test:extension-kits`, `build` | `mise run check`, the `Strict` gate |
| `full` | The check steps of the coverage table (COV-1) | Optional evidence before a pull request |

`[tasks.check]` changes to `run = "moonx scripts/ci-local.mbtx --level check"`, and `scripts/check.mbtx` goes away. The pre-push hook changes to one command, `mise run ci:local -- --level wave`. So each list has one definition, and each check stays a mise task.

The script runs each step with `mise run <task> [-- <args>]` and passes standard output and standard error through, so the step keeps the console of the script and opens no new window. A call whose output the script collects (Git, the probes, `uname`, `sysctl`) has `no_console_window=true`.

Alternative: keep `scripts/check.mbtx` and copy its list into the new script. Two lists then drift. Alternative: let the levels run `mise run check`. Then the report has one result for seven tasks.

The change of `mise run check` has a cost: it no longer stops at the first failure (RUN-1), and it prints the report. Its tasks do not change, so the requirement "Single full local gate" of `tooling/change-verification` stays true.

### COV-1. Coverage table of the jobs of ci-ok

The coverage table is in the script. It has one entry for each step of each job that `ci-ok` needs. For a job that calls a workflow with `uses: ./.github/workflows/<file>`, the entries are for each step of each job of that file. A key is the workflow file, the job and the name of the step. Each entry has one use:

- `Check(steps)`: the full level runs these mise steps.
- `Setup`: the step installs or prepares tools, such as `actions/checkout`, `./.github/actions/setup` or `moon update`. A local machine or the image has done that work.
- `NotRun(reason)`: the full level does not run the step, and the report names it with the reason.

The full level is the list of each `Check` step in the order of the table. The table:

| Workflow, job | Check steps | Not run, with the reason |
| --- | --- | --- |
| `ci.yml`, `lint` | `lint`, `validate` | — |
| `ci.yml`, `build` | `build -- native --release` | — |
| `ci.yml`, `build-portable` | `build -- wasm --release`, `build -- wasm-gc --release`, `build -- js --release` | — |
| `ci.yml`, `test` | `test -- native` | — |
| `ci.yml`, `test-portable` | `test -- wasm`, `test -- wasm-gc`, `test -- js` | — |
| `binaries.yml`, `binary` | — | The build of each release binary: six targets, each about 3 minutes and most of the memory of one compiler process, and `windows-x64` only on Windows. Run `mise run build:binary -- <target>` by hand. |
| `ci.yml`, `cross-build` | — | The steps pack the outputs of `binaries`, which the full level does not build. |
| `ci.yml`, `test-native-zig` | `test:native-zig` | — |
| `ci.yml`, `test-scripts` | `test:scripts` | — |
| `ci.yml`, `test-browser` | `test:browser -- --install` | — |
| `ci.yml`, `test-rego-wasm` | `test:rego-wasm` | — |
| `smoke-tests.yml`, `test-launch` | `test:launch -- native`, `test:launch -- wasm` | Each plain `moon test <package>` step: the step is not a mise task, and `test -- native` or `test -- wasm` of the full level tests the same package on this platform. CI runs the job on Linux and on Windows. |
| `smoke-tests.yml`, `test-extension-kits` | `test:extension-kits` | — |
| `smoke-tests.yml`, `check-desktop` | — | The `clang -fsyntax-only` check of the C files and `moon check` of `apps/desktop-host`, which has its own `moon.work`. No mise task does these checks. |
| `site-build.yml`, `build` | `build:site -- --main --tree next`, `check:site -- --tree next`, `test:site -- --tree next` | `assemble:site`, the second `check:site` and the upload: they run only with `pages: true`, and `ci.yml` gives `pages: false`. |

The steps keep the arguments of CI, so a failure in the report has the same command as the failure in CI. The full level has each task of the `check` level: `build` and `test` come as one step for each target.

The script does not read the workflows at run time. A run then needs no YAML parse, and a broken workflow does not stop a local gate. The coverage test keeps the table equal to CI.

The text report of the full level ends with the steps that it did not run, with the job and the reason, and the line `ci-ok stays the gate of a merge.`

### COV-2. Coverage test

The coverage test is a pure function from the workflows, the `run` values of the mise tasks and the table, to a list of faults. `scripts/features/ci_local.feature` runs it on the real files and on fixture workflows.

1. It reads the `needs` of `ci-ok` in `ci.yml`. For each job, it takes the job, or each job of the workflow that the job calls.
2. For each step, it finds the entry with the same workflow, job and step name. A step without an entry is a fault, with the job and the step. An entry without a step is a fault too.
3. For a `Setup` or `Check` entry of a step with `run`, it reads each line of the `run` value. It joins a line that ends with `\` to the next line, and drops blank lines and comments. Each line must be one of:
   - a setup command: `mise trust` or `moon update`;
   - `mise run <task>` or `mise run <task> -- <args>` of a step of the entry;
   - the `run` value of the task in `.config/mise/config.toml`, followed by the arguments of a step of the entry. Example: `moonx scripts/test-launch.mbtx native` is the step `test:launch -- native`, because the task `test:launch` runs `moonx scripts/test-launch.mbtx`.

   Each other line is a fault that names the line. Each step of a `Check` entry must match a line, so the table cannot claim a step that the workflow does not run.
4. A step with `uses` must have a `Setup` or `NotRun` entry.
5. A job without a list of steps is a fault: a job of `ci-ok` that calls an outside workflow, and a job of a called workflow that calls a workflow with `uses:`. The test cannot read the steps of such a job.

Limits of the test:

- It does not read `if:`. A step or a job with `if: false`, or with a condition that is never true on CI, still needs an entry, and the table can claim a check that CI skips.
- It reads only the commands of `run:`. A command that starts other commands, such as a `docker compose` file or a script that runs more tasks, is one line to the test. The test does not see the commands that it starts.
5. A `NotRun` entry needs no line match. Its reason is the account.

The test reads the `run` values from `.config/mise/config.toml` with a small reader of the task headers, and reads the workflows with `moonbit-community/yaml@0.0.10`, as `scripts/ci-scope.mbtx` does. `mise run test:scripts`, and so the CI job `test-scripts`, runs it, so a pull request that adds a job or a step to `ci-ok` fails until the table has it.

Fixture scenarios test a multi-line `run`, a step with a command that is not a mise task, a step without an entry, an entry without a step, and the `moonx` form of a task.

The same feature file tests that `ARG MISE_VERSION` of the Dockerfile equals `MISE_VERSION` of `.github/actions/setup/action.yml` (CONT-2).

### RUN-1. Run of all steps, and the exit code

After a failed step, the script runs the next step, so one failure does not hide a second one (CODING_STANDARDS.md, section 6). `--fail-fast` stops after the first failure, and the report shows each remaining step as not run.

Each step result is one of `Passed`, `Failed(exit_code)` or `NotRun`. A run outcome is one of `Completed(platform, steps)`, `Unavailable(reason)` or `SetupFailed(exit_code)`. The exit code is a pure function of the run outcomes: 0 when each step of each `Completed` run passed and no run is `SetupFailed`, else 1. `Unavailable` does not change the exit code. A usage error exits with 2 before a step runs.

The arguments parse once into a `Request`. An unknown option, an option more than one time, an option without its value, and `--linux-platform` without `--linux` are usage errors. So `mise run check -- --level full` is a usage error, because the task already gives `--level check`.

### ENV-1. Git environment

A Git hook exports `GIT_DIR` and other variables that select a repository. The script asks `git rev-parse --local-env-vars` for these names, as `scripts/test.mbtx` does, and removes them from the environment that it gives to Git and to each step (`inherit_env=false`). So a step in the pre-push hook works as in a shell, and a test that makes its own repository works on that repository. The test of the hook path is `lefthook run pre-push`, and a scenario that gives `GIT_DIR` to the pure function that makes the environment.

### REP-1. Report

The text report goes to standard output after the last step. It has short lines, so that the orchestrator can paste it into the body of a squash commit and into the issue comment. For the worked example:

```text
ci:local wave  commit 3f9a1c2d4e5b  working tree clean
run native  Windows  programs x64  machine arm64  passed
  passed  mise run lint  38 s
  passed  mise run validate  92 s
  passed  mise run test  611 s
run container default platform  unavailable: docker is not on the path
result passed
```

`--report <path>` also writes the JSON form. The JSON form is a wire DTO, separate from the domain types of the run, with `"format": 1`. It follows the union rule of CODING_STANDARDS.md: a case with a payload is an object with the case name as its one key, and a case without a payload is the case name in a string.

```json
{
  "format": 1,
  "commit": "3f9a1c2d4e5b...",
  "local_changes": false,
  "level": "Wave",
  "runs": [
    {
      "place": "Native",
      "outcome": {"Completed": {
        "os": "Windows",
        "program_arch": "X64",
        "machine_arch": "Arm64",
        "steps": [
          {"task": "lint", "args": [], "result": "Passed", "seconds": 38},
          {"task": "test", "args": [], "result": {"Failed": {"exit_code": 1}}, "seconds": 611},
          {"task": "build", "args": [], "result": "NotRun", "seconds": 0}
        ]
      }}
    },
    {
      "place": {"Container": {"platform": "RuntimeDefault"}},
      "outcome": {"Unavailable": {"reason": "NoDockerCommand"}}
    }
  ],
  "not_run": [
    {"workflow": "ci.yml", "job": "cross-build", "step": "Build the wasm files", "reason": "..."}
  ]
}
```

The cases of the unions are: `place` is `Native` or `Container(platform)`, with `platform` one of `RuntimeDefault`, `LinuxAmd64` and `LinuxArm64`; `os` is `Windows`, `Linux` or `MacOS`; an architecture is `X64`, `Arm64` or `Unknown`; a reason is `NoDockerCommand`, `NoCompose`, `EngineNotAnswering(message)`, `NotLinuxEngine(os_type)`, `TooFewProcessors(processors)` (`{"TooFewProcessors": {"processors": 2}}`, or `{"TooFewProcessors": {}}` when `docker info` gave no number) or `ProbeTimedOut(probe)`. `not_run` is empty for the `wave` and `check` levels.

The commit comes from `git rev-parse HEAD`, and `local_changes` from `git status --porcelain`. The report has no host name and no user name. A decoder of the JSON form reads the report of the container (CONT-1), and a round trip test keeps the two directions equal.

### ARCH-1. Architecture of a run

A run has two architectures: the architecture of the programs and the architecture of the machine. They differ when a machine emulates the programs, as Windows ARM64 does for the x64 MoonBit toolchain. A pure function maps the probe values to the two architectures, with a scenario for each row:

| Platform | Program architecture | Machine architecture |
| --- | --- | --- |
| Windows | `PROCESSOR_ARCHITECTURE` (`AMD64` gives `X64`, `ARM64` gives `Arm64`) | The start of `PROCESSOR_IDENTIFIER` (`ARMv8` gives `Arm64`; `Intel64`, `AMD64` and `EM64T` give `X64`) |
| Linux, native | `uname -m` (`x86_64` gives `X64`; `aarch64` and `arm64` give `Arm64`) | `uname -m` |
| Linux, container | `uname -m` in the container | The machine architecture of the host part |
| macOS | `uname -m` | `sysctl -n hw.optional.arm64` (`1` gives `Arm64`, `0` gives `X64`) |

A value that the table does not know, or a probe that fails, gives `Unknown`, and the run continues.

### CONT-1. Linux container with Docker Compose

`.config/ci-local/` has three files:

- `Dockerfile`: `ubuntu:24.04` (the base that the owner confirmed for `ubuntu-latest`), the packages that the tasks need (Git, a C compiler, `curl`, `unzip`, `xz-utils`, `ca-certificates`), then the steps of the CI setup action (CONT-2), then the browsers of the pinned Playwright with their system libraries (`playwright install --with-deps`), then the user `runner` (UID 1001) with the folder of the installs, `/root`, as its home, and the copy of `scripts/ci-local.mbtx` to `/opt/ci-local/`. The container runs as `runner`, as a GitHub Linux runner does: `root` can read a file with mode `000`, so a test of an unreadable file passes on a runner and fails as `root`. The tools stay in `/root` because a new home needs a new install, and a last layer gives ownership to `runner` with `chown -R` (trading a 4.4 GB copy-up layer to keep the download layers cached; see CONT-4). The steps go in this order, slow downloads first, so that a new step at the end does not download again.
- `Dockerfile.dockerignore`: it lets only `.config/mise/config.toml` and `scripts/ci-local.mbtx` into the build context.
- `compose.yaml`: the service `ci-local`, with the repository root as the build context and the build secret `github_token` from the environment value `GITHUB_TOKEN`. It mounts the Git directory of the repository read-only at `/source.git`, and the report folder at `/report`. It has no named volume. It sets `init: true`, so an init process is PID 1 and collects each process whose parent ended, as on a runner. Without it such a process stays as a zombie, and a test that waits for the end of a helper process, or that checks that a helper process tree is gone, fails. It sets `cpuset: "0-3"`, the 4 processors of a GitHub Linux runner, so `nproc` and the runtimes see 4 processors. With the 12 processors of an arm64 host, a start test of the server on wasm missed its limit of 3 seconds in 3 of 6 runs, because its program got no processor time while many wasm programs started; with 4 processors it missed it in none of 6. The host needs at least 4 processors.

The host part of the script:

1. Finds the Git directory with `git rev-parse --path-format=absolute --git-common-dir`. In a worktree this is the `.git` folder of the main checkout, which has the objects of each worktree.
2. Makes the report folder `_build/ci-local/<time>/` as the user of the host. The container writes only `linux.json` in it. A pure function of the system of the host (the `os` of the platform probe, ARCH-1) gives the rights: on Linux and macOS, `_build/ci-local` gets mode `700`, so only the user of the host can open it, and the folder of the run gets mode `1777` (sticky bit) while the container runs, because a bind mount keeps the owner and the rights, and `runner` (UID 1001) in the container is not the user of the host. The container reaches the folder of the run through its mount, not through `_build/ci-local`. Once the container exits (including on error paths), the host tightens the folder back to `700` and removes it if empty, so no `1777` directory remains on disk. The file belongs to UID 1001, but the user of the host can delete it, because the folder belongs to that user. On a Linux host, `.git` must also be readable by UID 1001 (`runner`), so repositories created under `umask 0077` need `chmod a+rX` on `.git`. On Windows the script changes no rights: Docker Desktop gives the container each right on a bind mount, and the runs on this machine wrote their report. Verified on all three hosts at commit `5056d80a`: Windows 11 ARM64 (Docker Desktop 29.10.1), macOS 27.2.1 Apple Silicon (Docker 29.3.1, `_build/ci-local` and run folder tightened back to `0700`), and Linux x86_64 (`grogu`, UID 1000 ↔ container UID 1001, write/read and `0700` tightening succeeded).
3. Runs `docker compose -f .config/ci-local/compose.yaml run --rm --build ci-local` with `CI_LOCAL_GIT_DIR`, `CI_LOCAL_REPORT_DIR`, `CI_LOCAL_COMMIT`, `CI_LOCAL_LEVEL`, `CI_LOCAL_FAIL_FAST` and `GITHUB_TOKEN` (the value of the host, or empty). For `--linux-platform`, it also sets `DOCKER_DEFAULT_PLATFORM`.
4. Reads `linux.json` with the decoder of REP-1, and sets the machine architecture to the machine architecture of the host. When the file is not there, the run is `SetupFailed` with the exit code of Docker Compose.

In the container, the entry point is the same script, `moonx /opt/ci-local/ci-local.mbtx --in-container`. That mode reads the `CI_LOCAL_*` values and:

1. Clones `/source.git` into `/work` with `git clone --no-checkout --no-hardlinks /source.git /work`. A clone from a local path copies the object files, so a commit that no branch has is there too, and no fetch of a single commit is necessary.
2. Checks out `CI_LOCAL_COMMIT` with `git checkout --detach`, and runs `mise trust` in `/work`.
3. Runs `mise run ci:local -- --level <level> [--fail-fast] --report /report/linux.json` in `/work`, and exits with its exit code.

So the container runs the script of the commit under test, and the entry point is MoonBit, not a shell script. The clone is inside the container, because a worktree has a `.git` file with a path of the host, such as `C:/Users/...`, which Git in Linux cannot read. The clone also gives LF line ends, independent of `core.autocrlf` on the host. Each command in the container runs with `GIT_CONFIG_NOSYSTEM=1`. Only `git clone` gets `GIT_CONFIG_GLOBAL=$HOME/.ci-local.gitconfig`, a temporary file with only `safe.directory = /source.git`, because `/source.git` belongs to another user than `runner` and `git -c safe.directory=/source.git` is not enough (the `upload-pack` of a clone from a local path does not read it). The container mode deletes `$HOME/.ci-local.gitconfig` right after `git clone` finishes, and runs `git checkout`, `mise trust` and `mise run ci:local` with `GIT_CONFIG_GLOBAL=/dev/null`.

The Linux run tests the commit of `HEAD`. When the working tree has local changes, the report says that the Linux run did not test them.

Each run builds from a new clone: the container has no volume, and `--rm` removes it. This is slower than a run with caches, but it has no stale state and no volume names. The image layers stay, so the toolchain installs only when the pins change.

Alternatives:

- Mount the working tree. It tests local changes, but Git cannot read the worktree link, the host `_build/` has the outputs of a different system, and the line ends can differ.
- A persistent clone in a named volume for each platform, with `git fetch` of the commit. It is faster, but a fetch of a commit by its name needs `uploadpack.allowAnySHA1InWant` on the source, and the volume names need a sanitized platform name. The new clone needs neither.
- Dagger. The owner put it out of scope, because it helps only when GitHub CI also runs through it. The script never starts `dagger`; on this machine `dagger version` did not end in 120 seconds.

### CONT-2. Same toolchain as CI

The Dockerfile does the steps of `.github/actions/setup/action.yml` in the same order: install mise at `ARG MISE_VERSION=v2026.12.0` with `MISE_LOCKFILE=0`, `mise trust`, `mise install --include-task-tools`, `mise reshim`, the completion of the MoonBit toolchain with `unix.sh` for the pinned version, and `moon update`. The `mise install` step reads the optional build secret `github_token` and gives it to mise as `MISE_GITHUB_TOKEN` and `GITHUB_TOKEN`; an empty secret gives no token. The image reads the pins from `.config/mise/config.toml`, so it has no second list of tool versions. COV-2 tests that the two mise versions are equal.

The MoonBit pin gets a `linux-arm64` URL (`moonbit-linux-aarch64.tar.gz`). Without it, `mise install` cannot install MoonBit in an arm64 container. This follows the rule that a pin has a build for each system of a developer (CODING_STANDARDS.md, section 6).

### CONT-3. Platform and architecture of the container

CI runs on x64 Ubuntu. A container on an ARM64 machine is arm64 by default, so it can find faults that CI does not have, and miss faults that only x64 has. The report gives the program architecture that the container reports and the machine architecture of the host, so a reader sees an emulated run. `--linux-platform linux/amd64` runs an x64 container, which is nearer to CI. It needs the emulation of the container runtime and is slower. A missing emulation shows as `SetupFailed`.

### CONT-4. The user `runner` in the home of the installs

The steps of CONT-2 run as `root` and install the tools in `/root`. A last layer adds the user `runner` (UID 1001) with `/root` as its home, and gives it the files with `chown -R`. So a change of the user keeps each layer of the downloads in the build cache.

Cost: the layer of `chown -R` copies each file of `/root` and is 4.4 GB, and the image grows from 9.1 GB to 15.6 GB. The home `/root` of a normal user is also unusual.

Alternative: add `runner` first and run each install as `runner` in `/home/runner`. The image is smaller and the home is usual, but each layer of the downloads builds again once. On the machine of the author a download of the 2.7 GB of tools takes hours, so this change keeps the last layer. A later change can make the alternative on a machine with a fast network.

### PROBE-1. Container runtime probe

The probe has three steps, each with a time limit of 60 seconds (`@async.with_timeout_opt`):

1. `docker version --format {{.Client.Version}}`: the program does not start when `docker` is not on the path.
2. `docker compose version`: fails when Docker Compose v2 is not installed.
3. `docker info --format "{{.OSType}} {{.NCPU}}"`: fails when the engine does not answer, and must give `linux`, because a Windows container engine cannot run the image, and at least 4 processors, because the container gets the 4 processors of a runner (`cpuset: "0-3"`, CONT-1). With fewer processors, or no number, the reason is `TooFewProcessors`, so the report gives this reason and not the raw error of Docker at the start of the container.

Each failure is a case of the reason of REP-1. The script does not look for a runtime in WSL. A user with Docker in WSL makes `docker` available on the path, for example with Docker Desktop and its WSL integration.

The programs that the script can start are a closed enum: `mise`, `git`, `docker`, `uname` and `sysctl`. A scenario lists them, so a new program, such as `dagger`, needs a change of the enum and of the test.

The time limit has a real test: a probe of `node -e "setTimeout(() => {}, 60000)"` with a limit of 2 seconds ends as `ProbeTimedOut` in less than 20 seconds. The no-runtime path has a real test too: a probe of a program name that does not exist ends as `NoDockerCommand`.

### GUIDE-1. Guidance

- `SOFTWARE_FACTORY.md`, "Execution environments": `mise run ci:local`, its levels, `--linux`, `--linux-platform`, the rule that its run is evidence and does not replace CI, the gate of a squash wave with its report in the record, and the full level as optional evidence.
- `AGENTS.md`, "Pre-push checks": `mise run ci:local` and its levels.
- `.agents/skills/test-director/references/non-negotiables.md`: the pre-push hook runs `mise run ci:local -- --level wave`, which runs `lint`, `validate` and `test`. The command catalog of the test director names `mise run ci:local`.
- The section of the CI-optimized campaign flow comes from the change `add-ci-optimized-campaign-flow`. When that section is on the integration branch, its gate of a squash wave names `mise run ci:local`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Emulated `--linux-platform linux/amd64` on ARM64 depends on host runtime emulation. | Verified at `5056d80a` across all three hosts (#141): default-platform containers passed on Windows 11 ARM64 (`linux/arm64`), macOS Apple Silicon (`linux/arm64`, 3,335/3,335), and Linux x86_64 (`linux/x86_64`, 3,335/3,335, cross-UID `1000`↔`1001` permissions verified). Explicit `--linux-platform linux/amd64` ran on macOS Apple Silicon (`x64`/`arm64`, `lint` and `validate` passed, 3,197/3,199 wasm tests with 2 emulation-timing failures) and hit `SetupFailed` under QEMU on Windows ARM64 (`uv@0.13.10` `SIGSEGV`). |
| The container needs at least 4 processors (`cpuset: "0-3"`). | The probe reports `TooFewProcessors` on a smaller host (PROBE-1), and the native run alone gives the exit code. |
| The image is 6.5 GB larger than it needs to be (CONT-4). | A later change can install the tools as `runner` on a machine with a fast network. |
| `mise run check` and the pre-push hook now run each step after a failure, which takes longer when an early step fails. | `--fail-fast` gives the old behavior: `mise run check -- --fail-fast`. |
| An arm64 container has faults that CI does not have, for example a tool without an arm64 build. | The report gives the architecture. `--linux-platform linux/amd64` runs as CI does. |
| A full level on Windows runs steps that CI runs only on Linux, such as `test:browser`, and can fail for a fault of the system. | That is a real fault of the system or a gap of a skip rule (CODING_STANDARDS.md, section 6). The report gives the platform. The full level is evidence, not a gate. |
| The coverage table drifts from CI. | COV-2 fails in `test-scripts` when it drifts. |
| A local clone of a repository that uses `objects/info/alternates` with a path of the host fails in the container. | The run is `SetupFailed` with the message of Git. The repositories of this project do not use alternates. |
| A new clone for each run is slow: each Linux run builds the workspace from nothing. | The Linux run is optional. A later change can add caches when a run shows the need. |

## Migration Plan

1. Add the script, the task `ci:local` and the tests. Point `[tasks.check]` and the pre-push hook to the script, and remove `scripts/check.mbtx`.
2. Add the container files and the `linux-arm64` pin.
3. Update the guidance.

To roll back, revert the change. `mise run check` then runs `scripts/check.mbtx` again.

## Open Questions

- Should a later change add the steps of `check-desktop` and the plain `moon test` steps of `smoke-tests.yml` as mise tasks, so that the full level can run all of them?
