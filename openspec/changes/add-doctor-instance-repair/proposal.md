# Proposal

## Why

A user upgrades the `mission-control` command while a server of an earlier release still runs. Then a command such as `mission-control web .` can fail with `The server gave a reply to add_project that this version does not know.` When the older server does not have a request at all, the message is `The server does not have this command.` The two messages give no cause and no next step. `mission-control doctor` checks the configuration, the agent providers and the repository setup, but it does not look at the server or at the files of the instance. The user must find the instance folder, the server and the old files without help.

This need is not special to the MoonBit implementation. The Mission Control Suite states it for each implementation in [Recover when a running Mission Control gets in the way](https://github.com/moonrockz/mission-control-suite/blob/main/kb/requirements/instance-recovery.md) (`recovery-1` to `recovery-5`). This change is the MoonBit part of that requirement.

## What Changes

- Add `--instance <name>` to `mission-control doctor`. The checks and the repairs act on one selected instance only.
- Add three checks of the selected instance to `mission-control doctor`:
  - `instance.server` compares the implementation, the version and the build of the server with those of the command, and finds a server that is silent or that has a newer record format.
  - `instance.files` finds abandoned runtime files and a `projects.toml` that cannot be read.
  - `desktop.version` compares the build of the desktop app that `mission-control desktop` opens with the build of the command.
- Extend `mission-control doctor --fix` with two offline repairs of the selected instance: stop an older server that is idle, and remove abandoned runtime files while the command holds the lock of the instance. `--force` does not extend these repairs.
- Add the implementation, the build and the active work to the reply of `/control/status`, and add a control request that stops the server only when it is idle.
- Name both versions and the next step in the error of a command when the server does not know the request, or when the command cannot read the reply.

## Suite requirements

| Suite requirement | In this change |
| --- | --- |
| `recovery-1` Diagnose without changing anything | `instance.server`, `instance.files` and `desktop.version`, all read-only |
| `recovery-2` Identify what is running | The status reply and the comparison of builds |
| `recovery-3` Explain a mismatch where it is met | The error of an unknown request or reply |
| `recovery-4` Repair only what is safe | `doctor --fix` and the idle stop |
| `recovery-5` Keep instances and authority separate | `--instance`, and no wider effect of `--force` |

The coverage of the interfaces is partial. The web UI can show and stop an instance on the Activity page, but it has no diagnosis and no repair, and `doctor` has no entry in the tool registry. The command must work without the server, thus it comes first.

## Out of Scope

- A diagnosis or a repair in the web UI or in the desktop app, and a tool registry entry for `doctor`.
- A stop of a server that is newer, that has an unknown order, that has active work, that does not report its active work, or that belongs to a different implementation.
- A download, or a run of `mission-control desktop update`.
- A change, a reset or a deletion of `projects.toml`, `setup.json`, the log, credentials or other user data.
- A process ID in `server.json`, or a signal of the operating system to a silent server.
- A check or a repair of all instances in one command.
- The Scala and Blood implementations. They have no server that continues after its command.

## Domain concepts

This change adds no domain concept and no dictionary term. It uses the instance, the server, the build identity and the doctor check that exist. A workspace cannot extend these checks in RDF, because they are about the installation and not about the workspace.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli/doctor`: the option `--instance`, the three instance checks and the offline repairs of `--fix`.
- `cli/launch`: the error of an unknown request or reply.
- `app/server`: the identity and the active work in the status reply, the stop of an idle server, and the exception for an explicit stop in `Server of another version`.

## Tracking

There is no beads issue. Create one for each task group when the implementation starts.

## Impact

- Published modules:
  - `moonrockz/mission-control-server` (`pkgs/server`, `pkgs/server/core`): the comparison of builds, the diagnosis, the repair plan, the read-only inspection, the cleanup under the lock, the status reply and the idle stop.
  - `moonrockz/mission-control-cli` (`apps/cli`): the parser, the `Launcher` trait, the checks, the repairs and the error text.
- Formats: `server.json` stays at format 2. The records `doctor.check` and `doctor.summary` stay at `v: 0.1.0`. The reply of `/control/status` gets new optional fields, which older commands ignore.
- Documentation: `docs/guides/instances.md`, `docs/guides/project-commands.md` and `docs/guides/desktop.md`.
