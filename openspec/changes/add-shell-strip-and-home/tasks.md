# Tasks

Beads epic: `moonbase-0p0`. The groups are in the order of their dependencies. Groups 1 to 5 give the runs and the profiles without a UI, except the account item. Groups 6 to 8 give the strip and Home on top of them. Group 9 parks the runs of merged and idle branches. Group 10 is the integration. Each group lands its own tests and documents.

## 1. Rules of a run (pure core)

Beads: `moonbase-0p0.1`.

- [x] 1.1 Add the package `pkgs/server/runs` with no I/O: the parse of `git log --no-merges --no-renames --numstat` output, the kind of a file with `openspec/changes/archive/` as delivery, the size and the size after the last delivery commit (design RUN-1). Verify with unit tests that use the cases of `checks/drafts/delivery-convergence/fixtures/convergence.feature`, and with the scenario "Archive of a change".
- [x] 1.2 Add the count of tasks (with 0 of 0 for a missing `tasks.md`), the kind of a run with its first-match order, the name of a run, and the health with its named thresholds, `Stuck` only with at least one task and `Drifting` only with the pull request state `Known` (spec `app/runs`, "Tasks of a run" to "Idle health"). Verify with one unit test for each scenario of those requirements.
- [x] 1.3 Add the package `tests/runs-laws` in the `tests` module, with no change to `moon.work`: exactly one health and one kind for each run, the size after delivery is never more than the whole size, a move of a file of code counts as delivery, and an archive folder is never a change folder. Verify with `mise exec -- moon test tests/runs-laws` and `mise run validate:packages`.

## 2. Contract of `list_runs`

Beads: `moonbase-0p0.2`.

- [x] 2.1 Add the reply types of design RUN-5 and `Run::compare` in `pkgs/contracts/app/runs.mbt` with JSON codecs, and the command `list_runs` in `pkgs/contracts/app/commands.mbt` and in `server_commands`. Verify with the round-trip scenario of the spec `contracts/commands` as a law in `tests/runs-laws`, and with laws that `Run::compare` is a total order and puts `Off plan` first.
- [x] 2.2 Add the noun `run` and the verb `list` (Proton ID `mission-control.run.list`) to `pkgs/contracts/contract.mbt`. Verify with the scenarios of "Command tree" in the unit tests of the contract words.

## 3. Derivation on the server

Beads: `moonbase-0p0.3`.

- [x] 3.1 Change `RealMachine::run` in `pkgs/server/machine.mbt`: an empty standard input, `GH_PROMPT_DISABLED=1` and `GIT_TERMINAL_PROMPT=0`, `no_console_window=true`, and `gh` allowed only with `pr list` or `auth status` without `--show-token` (design RUN-3, ACC-1). Verify with unit tests that `gh pr merge`, `gh api`, `gh auth token`, `gh auth status --show-token` and an unknown tool are refused, and that `gh pr list` and `gh auth status` are accepted.
- [x] 3.2 Add the plans of phase 1 and phase 2 as lists of independent `@core.Inquiry` values, with the commands of design RUN-2 and RUN-4 (`symbolic-ref --short refs/remotes/origin/HEAD`, `reflog --date=unix --format=%gd`, `ls-tree -d --name-only <base> openspec/changes/`, object IDs and `--` in phase 2, the fixed `-c` settings), the reads for the changes with no branch, and the fold of the answers into `ProjectRuns`. Treat `merge-base` exit 1 as an orphan branch and a missing `tasks.md` as 0 of 0 tasks. Verify with fake-machine tests for each scenario of "Base reference", "Branch runs", "Change runs", "Tasks of a run" and "Unavailable repository".
- [x] 3.3 Add the handler of `list_runs` to the `operations` table, with an async task group of at most 8 tools at a time. Verify with the order test in `pkgs/server/operations_wbtest.mbt` and a fake-machine test that counts the tools that run at the same time.
- [x] 3.4 Add the port `GitHubSource` of design GH-1 and its adapter `GhCliSource` with the `gh` calls of design RUN-3 and `isCrossRepository`, the list of open pull requests of the project, the filter of merges to the 24 hours before the request, and the cache of 60 s for each project, including a failure. Verify with tests of the rules on a fake `GitHubSource` for each scenario of "Pull requests of a run", "Open pull requests of a project", "Cache of pull requests" and "Recent merges", and with fake-machine tests of the parse of the JSON of `gh`.
- [x] 3.5 Add the package `tests/runs-acceptance` in the `tests` module with Gherkin scenarios that make a real Git repository in a temporary folder, with the settings of the machine turned off: a branch with requirements after delivery, an orphan branch, a local branch and its remote copy, a change on the base with no branch, a change with no `tasks.md`, an archive of a change, a base whose reference changed after its tip commit, `log.showSignature=true` in the repository settings, a folder that is not a repository, and no change to the references after a call. Verify with `mise exec -- moon test tests/runs-acceptance --target native`.
- [ ] 3.6 Measure the reply time on a fixture repository with 60 branches in the acceptance suite, and record the time in issue #114. Verify that the time is below 2 s on Linux in CI.

## 4. Profiles (placeholder account)

Beads: `moonbase-0p0.4`.

- [x] 4.1 Add `Profile`, its source and the command `list_profiles` to `pkgs/contracts/app/`, and to `server_commands`. Verify with the round-trip scenario of "Profiles command" as a law in `tests/runs-laws`.
- [x] 4.2 Add the trait `ProfileSource` and its three sources in the server core, with the `GitHub` source on the port `GitHubSource` (design GH-1), the parse of the JSON of `gh auth status` in `GhCliSource` that reads only `login` and `state`, the default rule, and the handler with a cache of 5 minutes (design ACC-1). Verify with fake-machine tests for each scenario of "Profile sources", "No secrets in profiles" and "Default profile", including a reply of `gh` with an extra field `token` that the reply does not contain.

## 5. `run list` in the CLI

Beads: `moonbase-0p0.5`.

- [x] 5.1 Wire `run list [<project>]` through `apps/cli/request` and `apps/cli/command`, with the usage text and the text table (design CLI-1). Verify with tests in `tests/cli-acceptance` for each scenario of the spec `cli/run`.
- [x] 5.2 Add the `DeliveryRun` record with the key `delivery.run` to `apps/cli/output/record.mbt`, and the schema `apps/cli/schemas/delivery.run/0.1.json`. Verify with the scenarios of "Delivery run record type", the test "no record type uses a reserved key" in `apps/cli/output/output_test.mbt`, and the schema tests of the CLI.
- [x] 5.3 Document `mission-control run list` in the section "Use projects from a terminal" of `docs/guides/web-ui.md`, and verify that the example in the text runs as written on this repository.

## 6. Strip on top of the perspectives

Beads: `moonbase-0p0.6`.

- [x] 6.1 Add `StripItem`, the field `strip`, the message that selects an item with or without an open project, the last Delivery view, and the helper `Model::with_perspective` that `SetPerspective` and the eight other steps of design UI-1 call. Verify with tests in `apps/web/state` for each scenario of "Strip items open views", one test for each of the nine steps, and a law in `tests/web-laws` that the strip item of a perspective maps back to that perspective.
- [x] 6.2 Add the SVG icons of design UI-5 to `apps/web/assets/svg/icons/` and to `@assets.Icon`, and run `mise run web:assets`. Verify with `mise run validate:web-assets`.
- [x] 6.3 Render the strip in `apps/web/chrome` with `Settings` at its bottom, remove the four-tab switch and the `Settings` control of the top bar, and show the `Build`/`Review` switch only in Delivery. Verify with the chrome tests, the accessibility scenarios of "Left strip of icons", and the scenario of "Non-overlapping top-bar workspace switcher" at 320 px and 1440 px.
- [x] 6.4 Replace the keys `1` to `4` with `1` to `7` in `state/shortcuts.mbt`, limit the arrow keys of the switch to `Build` and `Review`, label the tab panel by an element that exists, and add one palette action for each strip item (design UI-3). Verify with the shortcut tests and the scenarios "Perspective keyboard shortcuts" and "Arrow keys stay in Delivery".
- [x] 6.5 Add `HomeRoute` (`#/home`), the field `open_place`, `strip` in `NavTarget`, and the changes of `apply_history` and `HashChanged` of design UI-3. Verify with tests for "Navigate back to Home" and "Home keeps the open project", and a law in `tests/web-laws` that each route survives a round trip through its hash.
- [x] 6.6 Update the browser checks of `mise run test:browser` that use the perspective tabs, the `Settings` control of the top bar or the keys `1` to `4`. Verify with `mise run test:browser`.
- [x] 6.7 Render the account item at the bottom of the strip, its menu, and the choice kept in browser storage (design ACC-2). Verify with state and view tests for each scenario of "Account item" and "Choice of the active profile", and a test that a comment keeps its author after a change of profile.

## 7. List column for each strip item

Beads: `moonbase-0p0.7`.

- [x] 7.1 Choose the content of the primary sidebar from `model.strip` (design UI-2), with the placeholders for Products, Agents and Process, and keep Ctrl+B, the width and the small-window sheet for each list column. Verify with the scenarios of `app/ui` "Primary sidebar" and "Hide the primary sidebar".
- [x] 7.2 Show the runs of the open project in the list column of Delivery, open the peer workspace of a run's branch, and show the numbers of a run that has no workspace. Verify with tests for each scenario of "Delivery lists the runs".

## 8. Home on Today

Beads: `moonbase-0p0.8`.

- [x] 8.1 Add the `list_runs` call to `apps/web/connection`, the runs of each project to the model, and the timer subscription of design UI-4 that exists only while Home is visible. Verify with state tests for "Refresh of Home": one call for each project when Home opens, none while Home is hidden, and no second call while one waits.
- [x] 8.2 Render the Today view: the four numbers from the runs and the open pull requests of each project, the table "Work in flight" in the order of `Run::compare`, the panels "Action items" and "Recent", the time of the reply and the age of the base. Verify with view tests for each scenario of the spec `app/home`.
- [x] 8.3 Render the list column of Home with `Today` and the persona views that show `No view yet`. Verify with the scenario "Persona view".
- [x] 8.4 Describe the strip, Home, the new keys and the move of `Settings` in `docs/guides/web-ui.md`. Verify that each control that the text names is in the page.

## 9. Parked runs

Design RUN-6. No beads issue yet.

- [x] 9.1 Add `ParkedReason`, `ParkedSubject`, `ParkedRun` with `ParkedRun::compare` and the field `parked` of `RunsReport` to `pkgs/contracts/app/runs.mbt`, with JSON codecs, and refuse the reason `Merged` while the pull request state is `Unknown`. Verify with contract unit tests, the scenario "Runs reply with parked runs" as a round-trip law and a law that `ParkedRun::compare` is a total order with the newest first in `tests/runs-laws`.
- [x] 9.2 Change the port `GitHubSource` to read the 100 newest merged pull requests with their head branch and `isCrossRepository` in one `gh` call, and keep the 24-hour filter of the recent merges on that list. Verify with tests of "Merged pull requests of a project" and "Recent merges" on a fake source, and with a fake-machine test of the parse of the JSON of `gh`.
- [x] 9.3 Add the pure rule of a parked branch to `pkgs/server/runs`, split the candidates into active and parked branches before phase 2, read only `git merge-base` for a parked branch, and move a change on the base with the health `Idle` to the parked runs. Verify with unit tests for each scenario of "Parked runs", a fake-machine test that counts the reads for "Count of the reads", a law in `tests/runs-laws` that a branch is never both a run and a parked run, and a scenario in `tests/runs-acceptance` with a squash-merged branch on a fake GitHub source.
- [ ] 9.4 Show the parked runs in one folder row at the end of the table `Work in flight` and of the list column of Delivery, with the choice kept in browser storage, and count only the active runs in the four numbers. Verify with state and view tests for each scenario of "Folder of parked runs", "Four numbers" and "Parked runs in Delivery".
- [x] 9.5 Add the column `PARKED` to the text of `run list`, and the record `delivery.parked_run` with the schema `apps/cli/schemas/delivery.parked_run/0.1.json`. Verify with tests in `tests/cli-acceptance` for "Parked run", "JSONL parked record" and "Parked run record", and the schema tests of the CLI.
- [ ] 9.6 Describe the folder of parked runs and the column `PARKED` in `docs/guides/web-ui.md`, measure `run list` on this repository before and after, and record both times in design RUN-6. Verify that the example of the text runs as written on this repository.

## 10. Integration

Beads: `moonbase-0p0.9`.

- [x] 10.1 Run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt`. Verify with `mise run validate:web-bundle`.
- [ ] 10.2 Add a step to `.github/workflows/smoke-tests.yml` that runs the suite `tests/runs-acceptance`, which lists the runs of a repository with 60 branches and prints the time, on Linux, Windows and macOS. Verify the step in the `smoke-tests` job of the pull request.
- [ ] 10.3 Run the trial of `docs/guides/web-ui.md` on this repository: open Home, select an off-plan run, open Delivery, and compare Home with `mission-control run list`. Put two screenshots on an evidence branch and link them in the pull request.
- [ ] 10.4 Pass the `Strict` gate of `.agents/skills/test-director/SKILL.md`, which includes `mise run check`, before the pull request opens.

## Workflow follow-up

- Update decision 0025 in the product bundle: the server does not fetch (design RUN-4). Update decision 0020: the account item is a placeholder of profiles, and the status of the server stays in the status bar.
- Follow-up issue #125: the account concept.
- Follow-up issue #126: the adapter `GitHubApiSource` for the GitHub API, with a token store.
- Follow `AGENTS.md` for the code review, the pull request, the archive of the change and the release.
- After the next release, change `checks/drafts/delivery-convergence/check.mbtx` to import `moonrockz/mission-control-server/runs`, which also makes it count archive lines as delivery.
