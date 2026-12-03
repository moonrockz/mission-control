# Proposal

## Why

Mission Control has no app that a person can open. The web page is a counter demo, and the desktop module has only a command contract. People need one tool that lists and opens the projects on their machine, in a desktop window or in a browser. Some people prefer the browser, and some people are not allowed to install or run a desktop app. Long work will run in Mission Control later, so its server must continue when the window or the tab closes.

```console
$ mission-control web
Mission Control 0.5.0 is running.
  http://127.0.0.1:3090/?access_token=Vq3…
Opened your browser. To stop Mission Control: mission-control stop
```

## What Changes

- Add the CLI commands `web`, `desktop`, `status`, `stop` and `serve`. They work on Windows, Linux and macOS.
- Add the CLI commands `project add`, `project remove`, `project list` and `project show`. They do the same operations as the UI, through the same server.
- Give the CLI one way to call each app command that the UI can call, so that a later server operation is available to both without a new protocol.
- Add one background server for each instance. The commands find the server or start it. The server continues after the window, the tab and the terminal close.
- Add instances, such as `stable`, `insiders`, `nightly` and `dev`. Each instance has its own server, port, login, projects, log and window data, so that the distribution channels run independently.
- Add projects. A user adds a folder, opens it and removes it from the list. Each change shows at once in all views.
- Replace the counter demo with the Mission Control UI: a project sidebar on the left, the open project, and the state of the connection. The browser and the desktop window show the same UI.
- Add a command palette to the UI. It finds and runs each action of the UI from the keyboard.
- Add a login. The server accepts only a view that has a link from the CLI or the desktop app, and it refuses requests from other sites.
- Add a desktop app that opens the UI in a Proton window, and a mise task that builds and installs it from the repository.
- Put the UI bundle in the server package, and make `mise run validate` fail when the bundle is out of date.
- Run the launch scenarios in CI on Linux, Windows and macOS.

### Out of scope

- Agents, terminals, worktrees and other work in a project.
- CLI commands that control a view, for example one that selects a project in an open browser tab. `web <folder>` and `desktop <folder>` open a project.
- The release process for the insiders channel and the nightly channel. This change makes the instances independent only.
- Desktop downloads, installers, code signing and updates.
- Access from another machine, TLS, user accounts, a start at sign-in and a tray icon.
- A sidebar that the user can move, and shortcuts that the user can change.
- Windows support for the `kb` commands and the `config` command.

## Capabilities

### New Capabilities

- `app/instances`: the names, the folders, the ports and the separation of the copies of Mission Control.
- `app/server`: the life of the background server: start, one server for each instance, version differences and stop.
- `app/access`: the login, the link, the control requests and the refusal of other sites.
- `app/projects`: the project list, its rules and its live changes.
- `app/ui`: the screen that the browser and the desktop window share, and its connection.
- `app/command-palette`: the search field that finds and runs the actions of the UI.
- `app/desktop`: the desktop app, its window and its installation from the repository.
- `cli/launch`: the commands `web`, `desktop`, `status`, `stop` and `serve`, with their options and their output.
- `cli/project`: the commands that add, remove, list and show projects.

### Modified Capabilities

- `contracts/commands`: the command tree gets the five launch commands and the noun `project`, and the contracts give the channel of the build and the shared app commands.
- `cli/jsonl-output`: the list of record types gets `web.ready`, `desktop.started`, `server.status`, `server.stopped`, `project` and `project.removed`.
- `tooling/release`: the version check also covers the desktop app, which is not a workspace member, and a check compares the UI bundle with a new build.

## Tracking

This repository has no issue database at this time. `tasks.md` has the work. Each task group gets an issue ID when a database exists.

## Impact

- Published modules:
  - `moonrockz/mission-control-contracts` gets the package `app` and a dependency on `moonbit-community/proton_contract`. The enum `Command` gets new cases. **BREAKING** for a consumer that matches all cases of `Command`.
  - `moonrockz/mission-control-server` is new, for `native` and `wasm`.
  - `moonrockz/mission-control-cli` gets the commands and a dependency on the server.
  - `moonrockz/mission-control-web` gets the new UI. **BREAKING**: the counter demo is removed.
  - `moonrockz/mission-control-desktop` is now a library with the rules of the desktop app. **BREAKING**: its executable, `document`, `version_command` and `version_reply` are removed.
- `apps/desktop-host` is new and not published. It has its own `moon.work`, because the Proton window needs the CEF SDK.
- New dependencies: `moonrockz/signalr` 0.15.0, `moonbit-community/proton` with `proton_client` and `proton_rabbita` 0.11.1, `moonbit-community/rui` 0.5.3 and `bobzhang/open_in_browser` 0.1.3.
- Scripts and CI: the publish lists, the version script, the package check, a UI bundle task, and launch jobs on three systems.
- Documentation: `README.md`, `AGENTS.md`, and the README of each changed module.
