# Design

## Context

See [proposal.md](proposal.md) for the need and [the suite requirement](https://github.com/moonrockz/mission-control-suite/blob/main/kb/requirements/instance-recovery.md) for the outcomes that all implementations share. This design was first written on 2026-12-10 against release 0.13 and was compared with `main` at `96538e51` on 2027-01-02.

The code has these facts that shape the design:

- **One instance, one version.** Instances can run different versions at the same time on purpose (`openspec/specs/app/instances/spec.md`).
- **A different version is permitted.** A command uses a server of a different version, prints both versions, and does not stop the server (`Server of another version` in `openspec/specs/app/server/spec.md`). Only an explicit request can stop it.
- **Discovery exists.** `pkgs/server/find.mbt` finds `Answers`, `Silent` and `NewerFormat`, and changes no file.
- **A version does not identify a build.** `Version` has only `major`, `minor` and `patch`, and has no order. Two insiders builds can have the same version and a different commit. `FastBuildIdentity` in `pkgs/contracts/fast_build.mbt` has the channel, the number and the commit, but the server does not report it.
- **A stop cancels agent work.** `AgentService::shutdown` in `pkgs/server/agents.mbt` cancels each active turn at once and then waits for 5 seconds at most. `active_turns` also holds the turns of the setup and of an issue, which the list of agent sessions does not show. The status reply has the number of views and no active work.
- **The lock guards the files.** `remove_left_files` in `pkgs/server/files.mbt` removes the numbered `.new-` files and the `mcp-*.json` files. Its caller must hold `server.lock`.
- **Repair exists for the repository.** `doctor --fix [--force]` repairs the factory bundle, the OpenSpec schema and `.gitattributes`, and writes the check `repair/auto-fix` (`apps/cli/command/doctor.mbt`).
- **The desktop provider writes.** `ArchiveProvider::installed` calls `Site::put_back()`, which can change the installation. A read-only check must not use it.

## Goals / Non-Goals

**Goals:**

- Give the decision to pure functions, and give the file system and HTTP to a thin shell.
- Change nothing without `--fix`.
- Never lose agent work or user data in a repair.
- Give the user the next step in the error that they see first.

**Non-Goals:**

- A repair in the web UI, a tool registry entry for `doctor`, or a signal to a process.
- A new format of `server.json` or of the doctor records.

## Decisions

The example for all decisions: a user upgrades from `0.21.0` to `0.22.0`. The `0.21.0` server of `stable` still runs and reports its active work. The command `mission-control web .` gets a reply that it cannot read.

### SRV-1. The server reports who it is and if it works

`Site::status` in `pkgs/server/control.mbt` gets three optional fields:

```json
{
  "app": "mission-control",
  "implementation": "moonbit",
  "version": "0.21.0",
  "build": { "tag": "insiders-4", "commit": "<40 hexadecimal digits>" },
  "active_work": 1
}
```

`build` is absent for a stable build. `active_work` is the size of `active_turns`. A reader treats an absent `implementation` as `moonbit`, because each release before this change is the MoonBit server. It treats an absent `active_work` as unknown, and not as 0.

**Alternatives:**

- *Read the list of agent sessions.* Rejected: the list does not have the turns of the setup and of an issue.
- *Put the facts in `server.json`.* Rejected: active work changes all the time, and a new format stops older commands.

### SRV-2. A stop that is safe is one step in the server

`POST /control/stop-if-idle` examines `active_turns`. When the map is empty, the server requests the stop and closes the agent service to new turns before the handler waits for anything. Otherwise it replies with 409 and the quantity of active work. The command sends this request only to a server that reports `active_work`. It is a new path, because a control request must have no body, and an older server would ignore a query of `/control/stop` and stop.

**Alternatives:**

- *Read the status and then use `/control/stop`.* Rejected: a turn can start between the two requests.
- *Wait for the end of the turns.* Rejected: a turn can take a long time, and `doctor` must end.

### SRV-3. The comparison of two builds is a pure function

`pkgs/server/core` gets `BuildOrder`: `Same`, `Older`, `Newer`, `Unordered` and `OtherImplementation(String)`. The rules, in this order:

1. A different implementation gives `OtherImplementation`.
2. A different version gives `Older` or `Newer`.
3. No build on the two sides, or equal builds, give `Same`.
4. Two builds of one channel with different numbers give `Older` or `Newer`.
5. All other cases give `Unordered`.

`Version` gets an order in `pkgs/contracts`. Rule 2 comes before the builds, because the version of a fast-track build is the version of the next release.

A server of a release before this change reports no build. A stable command and such a server with the same version give `Same`. A fast-track command gives `Unordered`, which is honest: the builds can be different.

### SRV-4. Diagnosis and repair plan

`pkgs/server/core` gets an immutable `InstanceSnapshot` with the state of the lock, the server, `server.json`, the abandoned files and `projects.toml`. Pure functions give the two checks and a `RepairPlan`:

| Server | Active work | Plan |
| --- | --- | --- |
| `Older` | 0 | Idle stop, then cleanup |
| `Older` | 1 or more | Refuse: work runs |
| `Older` | Unknown | Refuse: work is unknown |
| `Same` | Any | Nothing |
| `Newer`, `Unordered`, `OtherImplementation` | Any | Refuse: not known to be older |
| `Silent`, newer format | - | Refuse: manual steps |
| No server | - | Cleanup when a file is abandoned |

Each refusal has a type, and the text comes from the type. `pkgs/server` gets two functions:

- `inspect_instance` only reads. It makes no folder. When `server.lock` is absent, no server runs.
- `clean_instance_files` opens the `server.lock` that exists and tries an exclusive lock without a wait. With the lock, it calls `remove_left_files` and removes `server.json`, except one with a newer format. Without the lock, it removes nothing and returns `LockHeld`. When the folder or the lock file is absent, it makes the lock file only if there is a file to remove.

The stop of an idle server and the removal of its files use the path that exists: the server removes its own record when it ends. The cleanup then finds only what stays.

**Alternative:** *See a free lock and then delete.* Rejected: a server can start between the two steps.

### DOC-1. One selected instance

`DoctorRequest` gets `instance : @app.InstanceName?` beside `mode` and `format`. `parse_doctor` uses `parse_instance`, and `doctor_run` uses `Selection::of`, as `stop` and `status` do. Each text with a command includes `selection.option`.

**Alternative:** *Examine all instances.* Rejected: a neighbor with a different version is not a problem, and `--fix` could stop it.

### DOC-2. A different version is a warning

`instance.server` gives `warn` for a server of a different version or build. The design of 2026-12-10 gave `fail`. `app/server` permits this condition, and most commands work, thus `doctor` must not exit with 1 for it. `fail` stays for a silent server and for a newer record format, because no command can use them.

### DOC-3. One report for all repairs

`doctor --fix` repairs the instance first and the repository after that. The one check `repair/auto-fix` lists the actions of the two repairs. It is `fail` only when a repository repair was refused, as now. It is `warn` when an instance repair was refused or not completed. The checks `instance.server` and `instance.files` show the condition after the repair. `FixForce` gives the same `RepairPlan` as `FixSafe`.

### DSK-1. Read-only check of the desktop app

A new function in `apps/cli/archives` uses `InstallPlace` to look for the program, and reads `mission-control-app.json` with `AppRecord::parse`. It does not call `Site::put_back()`. The result is `NotInstalled`, `Installed(Version)`, `UnknownVersion` or `Selected`, which is for `MISSION_CONTROL_DESKTOP`.

### LCH-1. The error gives the next step

`Host::call` in `apps/cli/command/launch.mbt` has the `ServerInfo` and the name of the request. When it cannot read a reply, it compares the versions and adds the next step. It makes no further request, because the connection can be the problem. A control of the version before each request is rejected: many requests work between versions.

In the example the user sees both versions and `mission-control doctor --fix`. The server is idle, thus `--fix` stops it. Then `mission-control web .` starts the `0.22.0` server.

## Flow

```mermaid
flowchart TD
    Start["doctor --fix, selected instance"] --> Inspect["Inspect, read-only"]
    Inspect --> Plan{"RepairPlan"}
    Plan -->|Idle stop| Stop["POST /control/stop-if-idle"]
    Plan -->|Cleanup| Lock["Try the exclusive lock"]
    Plan -->|Refuse or nothing| Report
    Stop -->|Accepted and ended| Lock
    Stop -->|409, work runs| Report
    Lock -->|Lock held| Report
    Lock -->|Lock taken| Remove["Remove abandoned runtime files"]
    Remove --> Report["Inspect again and write the checks"]
```

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| **The first upgrade gets no automatic stop.** Each server that is released today does not report active work, thus `--fix` refuses to stop it. | The result names `mission-control stop`, which is one command. The cost is accepted, because the alternative can cancel agent work without a warning. |
| The fake `Launcher` and the numbers of checks in `doctor_test.mbt` change. | Give the new trait methods in the fake, and change the numbers together with the new tests. |
| A file on Windows stays in use for a moment after a stop. | Use `remove_made`, which tries again. |
| A turn starts through an open call after the accepted stop. | SRV-2 closes the agent service in the same step. A test starts a turn in an open call. |
| The suite requirement changes before this change is complete. | The proposal maps each `recovery-*` ID. Compare the map again before the archive. |

## Migration Plan

No data changes. A newer command and an older server work as before, except that `--fix` refuses the stop. An older command ignores the new fields. To roll back, revert the code.
