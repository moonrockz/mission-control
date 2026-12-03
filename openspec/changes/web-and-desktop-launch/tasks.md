# Tasks

Groups 3 and 4 depend only on group 2, so two people or agents can do them at the same time. After group 5, the change can be released without the desktop app.

## 1. Trial: the server survives its terminal

- [x] 1.1 Run the background start trial with MoonBit, native and wasm, on Linux and macOS runners in a branch that is not merged. Verify that the server process answers after the shell and the pseudo-terminal of its starter end. Write the result and the start method into `design.md` (risk 1).

## 2. App contract (`pkgs/contracts`)

- [x] 2.1 Add `Channel` to `moonrockz/mission-control-contracts`, and the package `app` with the instance name, the project, the server commands, the events and the window command. Verify with unit tests for each name rule, JSON round trips of each request, reply and payload, and `moon test pkgs/contracts` on four targets.
- [x] 2.2 Move `apps/desktop` to `proton_contract` 0.11.1 and update the README files of both modules. Verify with `mise run validate` and `moon test apps/desktop`.

## 3. Server (`pkgs/server`)

- [x] 3.1 Create the module `moonrockz/mission-control-server` with the pure package `core`: the instance folders, the ports and the folder paths for Windows, macOS and Linux. Add it to `moon.work`, both publish lists and the documentation. Verify with unit tests on four targets, `mise run validate` and `mise run test:scripts`.
- [x] 3.2 Add the project list, its file format and the project argument to `core`. Verify with unit tests and with property laws in `tests/launch-laws` for unique folders, stable IDs and file round trips.
- [x] 3.3 Add the secret, the links, the sessions and the site check to `core`. Verify with unit tests on each side of the 10 minute limit, for another instance, another host and another origin.
- [x] 3.4 Add the server: the files, the lock, the table of operations, the pages, the control requests and the hub. Verify with tests on native and wasm that use a real port and a temporary home.
- [x] 3.5 Add the functions that find, start, call and stop a server. Verify with tests for a server that runs, a start that fails, a port in use and a stop.

## 4. UI (`apps/web`)

- [x] 4.1 Add the connection: Proton's client over the hub, the reconnect loop and the session check. Verify with unit tests for the delays and the state changes, and with a Node.js test that stops and starts a server.
- [x] 4.2 Replace the counter with the project sidebar, the main area, the dialog that adds a project, the status bar and the stop control. Verify with unit tests of the model against a client in memory.
- [x] 4.3 Add the action list, the command palette and its shortcuts. Verify with unit tests for the actions of each state and for the search, and with a check that each button uses the action list.
- [x] 4.4 Add `mise run web:bundle` and its check in `mise run validate`, and make the release script write the bundle. Verify that the Windows bundle and the Linux bundle are equal, and that `mise run validate` fails after a change to `apps/web` without a new bundle.

## 5. CLI without the desktop app (`apps/cli`)

- [x] 5.1 Add `web`, `status`, `stop` and `serve`, with the record types, the schemas and the help. Keep the Windows check for `kb` and `config` only. Verify with unit tests against a launcher in memory on four targets, and run `mission-control web` by hand on Windows.
- [x] 5.2 Add `project add`, `project remove`, `project list` and `project show`, with the record types `project` and `project.removed`. Verify with unit tests for an ID, a path, a name, an ambiguous name and no match.
- [x] 5.3 Add `tests/launch-acceptance` with the scenarios of `app/instances`, `app/server`, `app/access`, `app/projects`, `cli/launch` and `cli/project`, and `mise run test:launch`. Verify that it passes with the native CLI and the wasm CLI.
- [x] 5.4 Add CI jobs that run `mise run test:launch` on Linux, Windows and macOS, and add them to `ci-ok`. Verify that all three jobs pass on the pull request.
- [x] 5.5 Add a browser test that opens a link, adds a project, uses the palette, and sees `Reconnecting…` after a stop. Verify with `mise run test:browser`.
- [x] 5.6 Update `README.md`, `AGENTS.md`, `apps/cli/README.md` and the code review skill for the new commands, modules and I/O boundary. Verify that each documented command runs as written.
- [x] 5.7 Add the control, the palette action and the shortcut that hide and show the primary sidebar. Verify with unit tests and `mise run test:browser`.

## 6. Desktop app (`apps/desktop`, `apps/desktop-host`)

- [x] 6.1 Add the arguments, the instance file and the application identifier to `apps/desktop`. Verify with unit tests on four targets.
- [x] 6.2 Add `apps/desktop-host` with the window, the server start, the single window rule and the folder dialog. Add it to the version script, the format check and a CI type check, with one named exception in `validate-packages`. Verify with `mise run validate`, `mise run lint` and the CI job.
- [x] 6.3 Add the `Browse…` control to the UI and write the bundle again. Verify with a unit test for each kind of view.
- [x] 6.4 Add `mise run desktop:install` and `mission-control desktop`. Verify with unit tests for the search order and for an app that is missing.
- [x] 6.5 Check the app by hand on Windows: a double-click shows no console window, a second start raises the window and opens the folder, the server continues after the window closes, and a browser stays connected while the window moves. Record the results in the pull request.
- [x] 6.6 Give the pages and the desktop app the Mission Control icon. Verify with a unit test for each page, and with a look at the window of the installed app on Windows.
- [ ] 6.7 Try the app by hand on macOS and Linux, and fix what does not work: the connection of a hidden window, the keyboard on Linux, and the icon of each system. Record the results in the pull request.

## Workflow follow-up

- Run the `code-review` skill on the complete change before the last merge.
- Archive the change with the `openspec-archive-change` skill after the last merge.
