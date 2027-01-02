# Tasks

The adversarial review of this change is complete (2027-01-02), and its findings are in the design. Create a beads issue for each group when its work starts.

## 1. Server identity, active work and idle stop (`pkgs/server`)

- [ ] 1.1 Add `BuildOrder` to `pkgs/server/core` per `SRV-3`. Verify the laws in `tests/server-laws/`: `Older` from A to B is `Newer` from B to A, `Same`, `Unordered` and `OtherImplementation` stay in their case in the two directions, and a build that is not reported never gives `Same`. Include the `dev` builds whose version and number disagree.
- [ ] 1.2 Add `implementation`, `build` and `active_work` to the status reply per `SRV-1`, give the `BuildIdentity` to `ServeOptions`, and read a reply without the new fields. Verify with server tests for an idle server with an open view, a running agent turn, a turn of the setup, a turn of an issue, a running call, a reply of release 0.20, and the new reply with the reader of release 0.20.
- [ ] 1.3 Add `/control/stop-if-idle` per `SRV-2`. Verify with server tests for an idle server, a running turn, a session whose provider probe still runs, a slow call without an agent, a call after the accepted stop and a request without the secret.

## 2. Diagnosis and cleanup (`pkgs/server`)

- [ ] 2.1 Add `InstanceSnapshot`, the two check results and `RepairPlan` per `SRV-4`. Verify the laws in `tests/server-laws/`: no plan stops a server that is not `Older` with 0 turns, no plan names user data, and a check recommends `--fix` only when the plan has an action. Include a folder with two problems and an unlocked record of each kind.
- [ ] 2.2 Add `inspect_instance`. Verify that the bytes, the names and the times of all files stay the same for an absent, a clean, an abandoned, a damaged, a locked and an unreadable folder.
- [ ] 2.3 Add `clean_instance_files`. Verify the cleanup, the held lock, the failed record and the newer record that stay, and the second run.

## 3. Command and desktop check (`apps/cli`)

- [ ] 3.1 Parse `doctor --instance` and change the help text. Verify correct and incorrect names in `apps/cli/request`.
- [ ] 3.2 Add the read-only desktop check per `DSK-1`. Verify the absent app, the same build, the older and the newer app, two builds of one version, the app of the channel, the unreadable record, the selected app and an interrupted installation that stays the same.
- [ ] 3.3 Add the new methods to `Launcher` and `MachineLauncher`, and connect the checks and the repairs to `doctor_run` per `DOC-1` to `DOC-3`. Verify text, JSONL and exit codes for each row of the plan table, with and without `--force`, and for an absent base folder, a short call that ends, and a server that does not end.
- [ ] 3.4 Give the next step in the error per `LCH-1`. Verify an unknown request, an incorrect request, an unreadable reply, `link`, `code` and a tool command, each for an older server that is idle, that runs a turn and that has no `active_work`, a newer server and the same version, with the instance option.

## 4. Acceptance and documentation

- [ ] 4.1 Add Gherkin scenarios to `tests/cli-acceptance/` and `tests/launch-acceptance/` for cases 1 to 8 of the [suite checks](https://github.com/moonrockz/mission-control-suite/blob/main/kb/requirements/instance-recovery-tests.md). Name the `recovery-*` ID in each scenario. Verify with `moon test tests/cli-acceptance` and `mise run test:launch`.
- [ ] 4.2 Describe the recovery after an upgrade in `docs/guides/instances.md`, the option in `docs/guides/project-commands.md` and the desktop check in `docs/guides/desktop.md`. Verify the commands against `mission-control doctor --help`.
- [ ] 4.3 Run the checks for the changed scope and the jobs that `SOFTWARE_FACTORY.md` selects, with `ci:windows` and `ci:macos`, because the lock and the files are different on each system.
