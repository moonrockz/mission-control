# Tasks

The groups are in the order of their dependencies. Groups 1 to 4 give the runs without a UI. Groups 5 to 8 give the strip and Home on top of them. Each group lands its own tests and documents.

## 1. Rules of a run (pure core)

- [ ] 1.1 Add the package `pkgs/server/runs` with no I/O: the parse of `git log --no-merges --no-renames --numstat` output, the kind of a file, the size and the size after the last delivery commit (design RUN-1). Verify with unit tests that use the cases of `checks/drafts/delivery-convergence/fixtures/convergence.feature`.
- [ ] 1.2 Add the count of tasks, the kind of a run, the name of a run, the health with its named thresholds, and the order of the rows (spec `app/runs`, "Kind of a run" to "Idle health"). Verify with one unit test for each scenario of those requirements.
- [ ] 1.3 Add the module `tests/runs-laws` to `moon.work` with laws: exactly one health for each run, the order of the rows is a total order, the size after delivery is never more than the whole size, and a move of a file of code counts as delivery. Verify with `mise exec -- moon test tests/runs-laws`.

## 2. Contract of `list_runs`

- [ ] 2.1 Add the reply types of design RUN-5 in `pkgs/contracts/app/runs.mbt` with JSON codecs, and the command `list_runs` in `pkgs/contracts/app/commands.mbt` and in `server_commands`. Verify with the round-trip scenario of the spec `contracts/commands` as a law in `tests/runs-laws`.
- [ ] 2.2 Add the CLI words `run list` to the contract (`pkgs/contracts/contract.mbt`). Verify with the unit tests of the contract words.

## 3. Derivation on the server

- [ ] 3.1 Add `gh` to `allowed_tools` in `pkgs/server/machine.mbt`, and check whether `@process.collect_output` can set `GH_PROMPT_DISABLED=1` (design RUN-3). Record the answer in issue #114. Verify with a unit test that a tool outside the list is still refused.
- [ ] 3.2 Add the plans of phase 1 and phase 2 as lists of independent `@core.Inquiry` values, the base rule of RUN-4, and the fold of the answers into `ProjectRuns` (design RUN-2). Verify with fake-machine tests for each scenario of "Base reference", "Branch runs", "Change runs" and "Unavailable repository".
- [ ] 3.3 Add the handler of `list_runs` to the `operations` table, with an async task group of at most 8 tools at a time. Verify with the order test in `pkgs/server/operations_wbtest.mbt` and a fake-machine test that counts the tools that run at the same time.
- [ ] 3.4 Add the cache of the `gh` result for 60 s for each project, including a failure, and the recent merges (spec "Pull requests of a run", "Cache of pull requests", "Recent merges"). Verify with fake-machine tests: two requests in 10 s run `gh` one time and Git two times, and a missing `gh` gives `Unknown`.
- [ ] 3.5 Add the module `tests/runs-acceptance` to `moon.work` with Gherkin scenarios that make a real Git repository in a temporary folder, with the settings of the machine turned off: a branch with requirements after delivery, an orphan branch, a local branch and its remote copy, a change on the base with no branch, a folder that is not a repository, and no change to the references after a call. Verify with `mise exec -- moon test tests/runs-acceptance --target native`.
- [ ] 3.6 Measure the reply time on a fixture repository with 60 branches in the acceptance suite, and record the time in issue #114. Verify that the time is below 2 s on Linux in CI.

## 4. `run list` in the CLI

- [ ] 4.1 Wire `run list [<project>]` through `apps/cli/request` and `apps/cli/command`, with the usage text and the text table (design CLI-1). Verify with tests in `tests/cli-acceptance` for each scenario of the spec `cli/run`.
- [ ] 4.2 Add the `run` record to `apps/cli/output/record.mbt` and the schema `apps/cli/schemas/run/0.1.json`. Verify with the JSONL scenario of `cli/jsonl-output` "Run record type" and the schema tests of the CLI.
- [ ] 4.3 Document `mission-control run list` in `docs/guides/web-ui.md` next to the `workspace` commands, and verify that the example in the text runs as written on this repository.

## 5. Strip on top of the perspectives

- [ ] 5.1 Add `StripItem`, the field `strip`, the message that selects an item, the last Delivery view, and the update of `strip` in `SetPerspective` to `apps/web/state` (design UI-1). Verify with tests in `apps/web/state` for each scenario of "Strip items open views", and a law in `tests/web-laws` that the strip item of a perspective maps back to that perspective.
- [ ] 5.2 Add the SVG icons of design UI-5 to `apps/web/assets/svg/icons/` and to `@assets.Icon`, and run `mise run web:assets`. Verify with `mise run validate:web-assets`.
- [ ] 5.3 Render the strip in `apps/web/chrome`, remove the four-tab switch, and show the `Build`/`Review` switch only in Delivery. Verify with the chrome tests and the accessibility scenarios of "Left strip of icons".
- [ ] 5.4 Replace the keys `1` to `4` with `1` to `7` in `state/shortcuts.mbt`, and add one palette action for each strip item (design UI-3). Verify with the shortcut tests and the scenario "Perspective keyboard shortcuts".
- [ ] 5.5 Add `strip` to `NavTarget` and the route `#/home` to `parse_route` and `Route::to_hash`. Verify with the history tests for "Navigate back to Home" and a law in `tests/web-laws` that each route survives a round trip through its hash.
- [ ] 5.6 Update the browser checks of `mise run test:browser` that use the perspective tabs or the keys `1` to `4`. Verify with `mise run test:browser`.

## 6. List column for each strip item

- [ ] 6.1 Choose the content of the primary sidebar from `model.strip` (design UI-2), with the placeholders for Products, Agents and Process, and keep Ctrl+B, the width and the small-window sheet for each list column. Verify with the scenarios of `app/ui` "Primary sidebar" and "Hide the primary sidebar".
- [ ] 6.2 Show the runs of the open project in the list column of Delivery, open the peer workspace of a run's branch, and show the numbers of a run that has no workspace. Verify with tests for each scenario of "Delivery lists the runs".

## 7. Home on Today

- [ ] 7.1 Add the `list_runs` call to `apps/web/connection`, the runs of each project to the model, and the timer subscription of design UI-4 that exists only while Home is visible. Verify with state tests for "Refresh of Home": one call for each project when Home opens, none while Home is hidden, and no second call while one waits.
- [ ] 7.2 Render the Today view: the four numbers, the table "Work in flight", the panels "Action items" and "Recent", the time of the reply and the age of the base. Verify with view tests for each scenario of the spec `app/home`.
- [ ] 7.3 Render the list column of Home with `Today` and the persona views that show `No view yet`. Verify with the scenario "Persona view".
- [ ] 7.4 Describe the strip, Home and the new keys in `docs/guides/web-ui.md`. Verify that each control that the text names is in the page.

## 8. Integration

- [ ] 8.1 Run `mise run web:bundle` and commit `pkgs/server/ui/bundle.mbt`. Verify with `mise run validate:web-bundle`.
- [ ] 8.2 Run the trial of `docs/guides/web-ui.md` on this repository: open Home, select an off-plan run, open Delivery, and compare Home with `mission-control run list`. Put two screenshots on an evidence branch and link them in the pull request.
- [ ] 8.3 Pass the `Strict` gate of `.agents/skills/test-director/SKILL.md`, which includes `mise run check`, before the pull request opens.

## Workflow follow-up

- Run one adversarial review of this change before task 1.1 starts, as `AGENTS.md` requires.
- Update decision 0025 in the product bundle: the server does not fetch (design RUN-4).
- Follow `AGENTS.md` for the code review, the pull request, the archive of the change and the release.
- After the next release, change `checks/drafts/delivery-convergence/check.mbtx` to import `moonrockz/mission-control-server/runs`.
