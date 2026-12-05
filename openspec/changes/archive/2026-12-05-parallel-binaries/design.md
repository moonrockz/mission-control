# Design

## Context

See [proposal.md - Why](proposal.md#why) for the motivation. The requirements are in [specs/tooling/release/spec.md](specs/tooling/release/spec.md).

These facts are observed:

- MoonBit writes one C file of 86 MB for the native command. One compiler process compiles it, and it uses about one processor and 4 to 7 GB of memory.
- A Linux machine of GitHub has 4 processors and 16 GB of memory.
- The builds share no result. zig-cross writes each build to its own folder in `_build/cross`.
- The two full CI runs on `main` before this change[^runs] took 20.2 and 23.6 minutes. `Test native (zig)` took 7.6 minutes, and it is the longest job after `Cross-build release outputs`. In the run of `a7f9136`, many jobs started up to 6 minutes after `lint`, because no machine was free.

I measured the five Linux builds on one machine of GitHub[^trial]. The times are without the setup of the machine:

| Builds at the same time on one machine | Time | Peak memory |
| --- | --- | --- |
| 1, as now | 14.5 min | 7.2 GB |
| 2 | 12.0 min | 10.5 GB |
| 3 | 9.4 min | 15.4 GB |
| 5 | stopped after 18 min | not measured |

One build alone takes 2.6 to 3.4 minutes.

This is an assumption: the free plan of GitHub runs at most 20 jobs of the organization at the same time. A full CI run has 20 jobs after `lint`, and the Release dry run adds more. The waiting times above agree with this limit.

## Goals / Non-Goals

**Goals:**

- `Cross-build release outputs` is no longer the last job of a full run.
- CI, a release and a person build each binary with the same script step.

**Non-Goals:**

- A faster compiler, or a cache of the compiled C code. The C file is different after most changes of the code.

## Decisions

The worked example is a pull request that changes `apps/cli`. It follows the binary of `darwin-x64` from the start of CI to `ci-ok`, and the binary of `windows-x64`, which takes the longest. [Jobs of a full run](#jobs-of-a-full-run) shows the jobs.

#### Jobs of a full run

```mermaid
flowchart LR
    L[lint] --> A[binary linux-x64]
    L --> B[binary linux-x64-musl]
    L --> C[binary linux-arm64]
    L --> D[binary darwin-arm64]
    L --> E[binary darwin-x64]
    L --> W[binary windows-x64, on Windows]
    A & B & C & D & E & W --> P[cross-build: wasm files, archives, checksums]
    L --> T[the other build and test jobs]
    P & T --> O[ci-ok]
```

After `lint`, six binary jobs start with the other jobs. Each binary job uploads one program. `cross-build` waits for the six programs, builds the two wasm files and writes `dist/`. `ci-ok` waits for `cross-build` and the other jobs, as now.

### PAR-1. One machine for each binary

The binary of `darwin-x64` gets its own Linux machine and is ready about 3.5 minutes after `lint`, with the setup. In the old sequence it was the fifth build and was ready after about 15 minutes.

The measurement decides this. Three builds on one machine save 5 minutes, but they use almost all of its memory, and a larger C file would stop them. One machine for each binary is the fastest, and its memory use is the same as the use of today's build.

The `darwin` binaries are built on Linux with zig, as now, so no job here needs a macOS machine. The binary of `windows-x64` is built on Windows, as now. It took about 2 minutes, so it is no longer the job that the others wait for.

The alternative was two or three builds on each of two machines. It saves fewer jobs than it costs in time and in the risk of too little memory.

### PAR-2. The script builds one binary

`scripts/dist.mbtx` gets the step `build-binary TARGET`, with the optional product `tools`. The binary job of the example runs `moonx scripts/dist.mbtx build-binary darwin-x64`. The script parses the target once into `DistTarget`, and a pure function selects the build:

| Target | Build |
| --- | --- |
| `linux-x64` of the CLI | `mise run build:glibc` |
| `linux-x64-musl` of the CLI, `linux-x64` of the tools | zig-cross for `linux-x64` |
| `linux-arm64`, `darwin-arm64`, `darwin-x64` | zig-cross for the target |
| `windows-x64` | the native build, on a Windows host only |
| `windows-arm64` | a usage error: its archive has the program of `windows-x64` |
| a target that the product does not have | a usage error |

The script copies the program to `_build/binaries/<target>/<exe>.exe`, for example `_build/binaries/darwin-x64/mission-control-cli.exe`. The name of the program has the product in it, so the CLI and the tools do not overwrite each other.

The build of `windows-x64` on another host fails with the reason, and the build of another target on a Windows host fails too. zig-cross is not tested on Windows, and the native build of Windows needs the Windows host. The plan of the build is a value, so scenarios test each row of the table without a build.

A second new step, `build-wasm`, builds `mission-control.wasm` and the engine module. The tools have no wasm files, so `build-wasm tools` is a usage error. `pack` reads the programs from `_build/binaries/`. Before it writes a file, it checks that each target has its program, and it names each target that has none.

`build` stays the step of a person. It runs `build-binary` for each target that the host can build, and then `build-wasm`. `mise run build:release` on a Mac or on Linux thus builds the same files as before, and `mise run build:windows` runs `build-binary windows-x64`.

The alternative was a step for each kind of build, such as `build-cross TARGET` and `build-glibc`. Then each workflow must know which build each target needs, and the table above would be in three files.

### PAR-3. One reusable workflow

`.github/workflows/binaries.yml` has a matrix with the six targets that have their own build. Each job runs `build-binary` and uploads `_build/binaries/` as the artifact `binary-<target>`. The input `retention-days` is 7 for CI and 30 for a release, as now.

`ci.yml` and `release.yml` call it as the job `binaries`. It replaces `build-windows` in both. The jobs `cross-build` and `build` download each artifact `binary-*` into `_build/binaries/`, run `build-wasm` and `pack`, and keep their names. So the jobs after them do not change.

In the example, the job of `darwin-x64` fails after a network error. A person uses "Re-run failed jobs". GitHub runs the job of `darwin-x64`, then `cross-build` and the jobs after it. The other five artifacts stay, and `pack` uses them again.

An artifact loses the execute permission of a program. `pack` reads the bytes and writes the mode in each archive, as it does now.

The alternative was the same jobs in both files. The two copies of the setup of Windows already disagree with the copy in `release-tools.yml`, which sets up MSVC.

### PAR-4. Fewer small jobs

`Build (wasm)`, `Build (wasm-gc)` and `Build (js)` take about 20 seconds each, and most of it is the setup. They become one job, `Build (portable)`. `Test (wasm)`, `Test (wasm-gc)` and `Test (js)` took 29 to 69 seconds each, and they become `Test (portable)`. The targets run one after the other with the same commands, and the log names each. `Build (native)` and `Test (native)` stay alone, because each takes about 2 to 4 minutes.

The number of CI jobs grows by 5 for the binaries and falls by 4 here. The other way to free machines was a larger plan of GitHub, which is not our decision.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| More jobs wait for a machine when several runs are active. | PAR-4 removes four jobs. Record the waiting times of the first runs in the pull request. |
| The total machine time grows by the setup of five more machines, about 4 minutes. | Accepted for a result that comes about 12 minutes earlier. |
| A binary is missing in the pack job. | `pack` fails before it writes a file and names the target. A scenario checks this. |
| `moonx` runs the script on Windows without the setup of MSVC. | The desktop job already runs a script with `moonx` on Windows. If the build fails, add the MSVC step that `release-tools.yml` has. |
| A program is different from the one that the old sequence makes. | Compare the SHA-256 of each program from the old and the new build of the same code. |

## Migration Plan

Merge this change. Its pull request changes `release.yml` and `scripts/dist.mbtx`, so the Release dry run tests the new jobs, and the smoke tests run each program. A dry run of `release-tools.yml` on the branch tests the tools. To go back, revert the commit.

## Open Questions

A pull request that changes the code of the command builds the same binaries two times: in CI, and in the Release dry run. To build one time only, CI could call the dry run, and `ci-ok` could need its smoke tests for Linux and Windows. That changes which failures stop a merge, so it is a separate decision after this change. It does not change the specs or the tasks here.

[^runs]: CI runs 47455115569 (`a7f9136`) and 47476609744 (`649d4c7`), on 2026-12-05 (UTC).
[^trial]: Trial runs on a temporary branch on 2026-12-05 (UTC). The last one is run 47453516391. The branch is deleted.
