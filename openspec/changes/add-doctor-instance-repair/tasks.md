# Tasks

Do an adversarial review of this change before task 1.1. Create a beads issue for each group when its work starts.

## 1. Server identity, active work and idle stop (`pkgs/contracts`, `pkgs/server`)

- [ ] 1.1 Give `Version` an order and add `BuildOrder` to `pkgs/server/core` per `SRV-3`. Verify the order laws in `tests/server-laws/`: the comparison of A with B is the opposite of B with A, and a different implementation never gives `Older`.
- [ ] 1.2 Add `implementation`, `build` and `active_work` to the status reply per `SRV-1`, and read a reply without them. Verify with server tests for an idle server, a running agent turn, a turn of the setup, a turn of an issue and a reply of release 0.20.
- [ ] 1.3 Add `/control/stop-if-idle` per `SRV-2`. Verify with server tests for an idle server, a busy server, a turn that starts after the accepted stop and a request without the secret.

## 2. Diagnosis and cleanup (`pkgs/server`)

- [ ] 2.1 Add `InstanceSnapshot`, the two check results and `RepairPlan` per `SRV-4`. Verify the laws in `tests/server-laws/`: no plan stops a server that is not `Older` with the active work 0, and no plan names user data.
- [ ] 2.2 Add `inspect_instance`. Verify that the bytes, the names and the times of all files stay the same for an absent, a clean, an abandoned, a damaged and a locked folder.
- [ ] 2.3 Add `clean_instance_files`. Verify the cleanup, the held lock, the newer record format and the second run.

## 3. Command and desktop check (`apps/cli`)

- [ ] 3.1 Parse `doctor --instance` and change the help text. Verify correct and incorrect names in `apps/cli/request`.
- [ ] 3.2 Add the read-only desktop check per `DSK-1`. Verify the absent app, the same version, the different version, the unreadable record, the selected app and an interrupted installation that stays the same.
- [ ] 3.3 Add the new methods to `Launcher` and `MachineLauncher`, and connect the checks and the repairs to `doctor_run` per `DOC-1` to `DOC-3`. Verify text, JSONL and exit codes for each row of the plan table, with and without `--force`.
- [ ] 3.4 Give the next step in the error of `Host::call` per `LCH-1`. Verify the older, the newer and the same version, and the instance option.

## 4. Acceptance and documentation

- [ ] 4.1 Add Gherkin scenarios to `tests/cli-acceptance/` and `tests/launch-acceptance/` for cases 1 to 8 of the [suite checks](https://github.com/moonrockz/mission-control-suite/blob/main/kb/requirements/instance-recovery-tests.md). Name the `recovery-*` ID in each scenario. Verify with `moon test tests/cli-acceptance` and `mise run test:launch`.
- [ ] 4.2 Describe the recovery after an upgrade in `docs/guides/instances.md`, the option in `docs/guides/project-commands.md` and the desktop check in `docs/guides/desktop.md`. Verify the commands against `mission-control doctor --help`.
- [ ] 4.3 Run the checks for the changed scope and the jobs that `SOFTWARE_FACTORY.md` selects, with `ci:windows` and `ci:macos`, because the lock and the files are different on each system.
