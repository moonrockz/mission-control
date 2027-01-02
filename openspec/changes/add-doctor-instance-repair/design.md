# Design

## Context

See [proposal.md](proposal.md) for the need and [the suite requirement](https://github.com/moonrockz/mission-control-suite/blob/main/kb/requirements/instance-recovery.md) for the outcomes that all implementations share. This design was first written on 2026-12-10 against release 0.13 and was compared with `main` at `96538e51` on 2027-01-02.

The code has these facts that shape the design:

- **One instance, one version.** Instances can run different versions at the same time on purpose (`openspec/specs/app/instances/spec.md`).
- **A different version is permitted.** A command uses a server of a different version, prints both versions, and does not stop the server (`Server of another version` in `openspec/specs/app/server/spec.md`). Only an explicit request can stop it.
- **Discovery exists.** `pkgs/server/find.mbt` finds `Answers`, `Silent` and `NewerFormat`, and changes no file.
- **A version does not identify a build.** `Version` has only `major`, `minor` and `patch`. Two insiders builds can have the same version and a different commit. `FastBuildIdentity` in `pkgs/contracts/fast_build.mbt` has the channel, the number and the commit, but the server does not report it.
- **A stop interrupts work.** `AgentService::shutdown` in `pkgs/server/agents.mbt` cancels each active turn at once and then waits for 5 seconds at most. `active_turns` also holds the turns of the setup and of an issue, which the list of agent sessions does not show. An open call gets 5 seconds, but some calls need more. A call that starts an agent session first waits for the probe of the provider, and only then adds the turn to `active_turns`. The status reply has the number of views and no active work.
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

The example for all decisions: a user upgrades from `0.21.0` to `0.22.0`. The `0.21.0` server of `stable` still runs and reports its active work. The server has an open browser view, but no agent turn. The command `mission-control web .` gets a reply that it cannot read.

### SRV-1. The server reports who it is and if it works

`Site::status` in `pkgs/server/control.mbt` gets three optional fields:

```json
{
  "app": "mission-control",
  "implementation": "moonbit",
  "version": "0.21.0",
  "build": { "tag": "insiders-4", "commit": "<40 hexadecimal digits>" },
  "active_work": { "turns": 1, "calls": 0 }
}
```

`build` is `"stable"` for a stable build. `turns` is the size of `active_turns`, and `calls` is `Site.calls`. An open view and an open stream are not calls, thus an open browser tab does not make the server busy.

A reader keeps three facts apart: a stable build, a fast-track build and a build that is not reported. An absent `implementation` means `moonbit`, because each release before this change is the MoonBit server. An absent `active_work` means unknown, and not 0.

`ServeOptions` has only the version now. It gets the `BuildIdentity`, which has the version also. The callers in `apps/cli` and `apps/desktop-host` give `BuildIdentity::current()`, and a test gives its own value.

**Alternatives:**

- *Read the list of agent sessions.* Rejected: the list does not have the turns of the setup and of an issue.
- *Put the facts in `server.json`.* Rejected: active work changes all the time, and a new format stops older commands.

### SRV-2. A stop that is safe is one step in the server

`POST /control/stop-if-idle` is idle when `active_turns` is empty and `Site.calls` is 0. Then it calls `stop.request()`. There is no wait between the test and the request, and `Site::call` examines `stop.requested` before it counts a call, also without a wait. Thus no call can start between the two. A turn that is starting is inside a call, so the test sees it. When the server is not idle, it replies with 409 and the two quantities.

The command sends this request only to a server that reports `active_work`. When only calls run, the command tries again for 2 seconds at most, because a view can make short calls. It does not wait for a turn.

It is a new path, because a control request must have no body, and an older server would ignore a query of `/control/stop` and stop. An older server replies 404 to the new path and continues.

**Alternatives:**

- *Read the status and then use `/control/stop`.* Rejected: work can start between the two requests.
- *Test only `active_turns`.* Rejected: the review of this change showed that a stop then loses a session whose provider probe still runs.
- *Wait for the end of the turns.* Rejected: a turn can take a long time, and `doctor` must end.

### SRV-3. The comparison of two builds is a pure function

`pkgs/server/core` gets `BuildOrder`: `Same`, `Older`, `Newer`, `Unordered` and `OtherImplementation(String)`. The rules, in this order:

1. A different implementation gives `OtherImplementation`.
2. Two fast-track builds of one channel give `Older` or `Newer` when the version and the number do not disagree, and `Unordered` when they disagree.
3. In all other cases, a different version gives `Older` or `Newer`.
4. Two stable builds with the same version, or two equal fast-track builds, give `Same`.
5. All other cases give `Unordered`. Examples are a build that is not reported, and a stable build and a fast-track build with the same version.

Rule 2 is necessary for `dev`. A `dev` build keeps the version of its branch, thus a later build can have a lower version. `Version` has an order already.

### SRV-4. Diagnosis and repair plan

`pkgs/server/core` gets an immutable `InstanceSnapshot` with the state of the lock, the server, `server.json`, the abandoned files and `projects.toml`. Pure functions give the two checks and a `RepairPlan`:

| Server | Turns | Plan |
| --- | --- | --- |
| `Older` | 0 | Idle stop, then cleanup |
| `Older` | 1 or more | Refuse: work runs |
| `Older` | Unknown | Refuse: work is unknown |
| `Same` | Any | Nothing |
| `Newer`, `Unordered`, `OtherImplementation` | Any | Refuse: not known to be older |
| `Silent`, newer format | - | Refuse: manual steps |
| No server | - | Cleanup when a file is abandoned |

Each refusal has a type, and the text comes from the type. The plain check uses the same plan for its next step, so it never recommends a repair that refuses.

Without a lock, `server.json` has one of four meanings:

| Content | Meaning | Cleanup |
| --- | --- | --- |
| `Running` | The server was killed | Remove |
| Damaged | No program can use it | Remove |
| `Failed` | The last start failed; `instance.server` shows the reason | Keep |
| Newer format | A newer version wrote it; the next start replaces it | Keep |

`pkgs/server` gets two functions:

- `inspect_instance` only reads. It makes no folder. When `server.lock` is absent, no server runs.
- `clean_instance_files` tries an exclusive lock without a wait. With the lock, it calls `remove_left_files` and removes `server.json` by the table above. Without the lock, it removes nothing and returns `LockHeld`. It makes the lock file only when the folder has a file to remove and no lock file.

The server removes its own record when it ends. The cleanup after an idle stop then finds only what stays. It does not run when the server did not end.

**Alternative:** *See a free lock and then delete.* Rejected: a server can start between the two steps.

### DOC-1. One selected instance

`DoctorRequest` gets `instance : @app.InstanceName?` beside `mode` and `format`. `parse_doctor` uses `parse_instance`, and `doctor_run` uses `Selection::of`, as `stop` and `status` do. Each text with a command includes `selection.option`.

**Alternative:** *Examine all instances.* Rejected: a neighbor with a different version is not a problem, and `--fix` could stop it.

### DOC-2. A different version is a warning

`instance.server` gives `warn` for a server of a different version or build. The design of 2026-12-10 gave `fail`. `app/server` permits this condition, and most commands work, thus `doctor` must not exit with 1 for it. `fail` stays for a silent server and for a newer record format, because no command can use them.

### DOC-3. One report for all repairs

`doctor --fix` repairs the instance first and the repository after that. The one check `repair/auto-fix` lists the actions of the two repairs. It is `fail` only when a repository repair was refused, as now. It is `warn` when an instance repair was refused or not completed. The checks `instance.server` and `instance.files` show the condition after the repair. `FixForce` gives the same `RepairPlan` as `FixSafe`.

### DSK-1. Read-only check of the desktop app

A new function in `apps/cli/archives` uses the order of `desktop_candidates`, because `mission-control desktop` also opens the app of the channel. It reads `mission-control-app.json` with `AppRecord::parse`, and it does not call `Site::put_back()`. The result is `NotInstalled`, `Installed(BuildIdentity)`, `UnknownBuild`, `Interrupted` or `Selected`, which is for `MISSION_CONTROL_DESKTOP`. `Interrupted` means that there is no program and that the folder of the old app exists. The comparison of the builds is `SRV-3`.

### LCH-1. The error gives the next step

Two failures have the same cause: the server does not know the request, and the command cannot read the reply. Today the first one comes as `NotReachable` from `call_failure` in `apps/cli/shell/launcher.mbt`, and the second one from `Host::call` in `apps/cli/command/launch.mbt`. `LaunchFailure` gets one case for the two, and one function makes its text from the name of the request, the `ServerInfo` and the instance option. `link`, `code` and the tool commands use the same function, in place of `older_server_tool_guidance`.

`ServerInfo` gets the build and the active work, which the discovery already reads from the status. Thus the function needs no further request, and it recommends `doctor --fix` only to a server that can accept the idle stop. For an older server with a running turn or without `active_work`, it recommends `mission-control stop` and says that a stop ends running agent work.

A control of the version before each request is rejected: many requests work between versions.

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
    Stop -->|409 after 2 seconds, or a turn runs| Report
    Lock -->|Lock held| Report
    Lock -->|Lock taken| Remove["Remove abandoned runtime files"]
    Remove --> Report["Inspect again and write the checks"]
```

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| **The first upgrade gets no automatic stop.** Each server that is released today does not report active work, thus `--fix` refuses to stop it. | The error and the plain check recommend `mission-control stop` at once, with a warning. The cost is accepted, because the alternative can interrupt agent work without a warning. |
| The fake `Launcher` and the numbers of checks in `doctor_test.mbt` change. | Give the new trait methods in the fake, and change the numbers together with the new tests. |
| A file on Windows stays in use for a moment after a stop. | Use `remove_made`, which tries again. |
| A cleanup on Windows can wait 1 second for each file in use, and a start waits 1 second for the lock. A start at the same time can fail. | The user starts the repair, and the message of the failed start says that the instance is in use. Task 4.3 tests the cleanup on Windows. |
| The suite requirement changes before this change is complete. | The proposal maps each `recovery-*` ID. Compare the map again before the archive. |

## Migration Plan

No data changes. A newer command and an older server work as before, except that `--fix` refuses the stop. An older command ignores the new fields. To roll back, revert the code.
