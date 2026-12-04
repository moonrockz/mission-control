# Design

## Context

See [proposal.md](proposal.md) for the motivation. Today, `apps/web` is a Rabbita counter, `apps/desktop` has one Proton command and an HTML document, and `apps/cli` returns one list of lines when a command ends. No process stays alive.

These constraints shape the approach:

- The CLI is published as native binaries and as a wasm file for `moonx`. Both must start the server.
- Proton is native only, and its window needs the CEF browser engine, about 420 MB. The CLI cannot contain it.
- `proton_client` is JavaScript only. The hub client of `moonrockz/signalr` runs on native and JavaScript, not on wasm. The CLI needs another way to call the server.
- The `fallback` handler of the hub server gets the method, the path, the query and the headers of a request, and no body.

## Goals / Non-Goals

**Goals:** one owner of the state; one definition of each operation for the UI, the palette and the CLI; instances that share nothing; and a wire that one file on each side can replace.

**Non-Goals:** a protocol for other programs, a plugin system for the palette, and a server on a network address.

## Decisions

The example: Ana runs `mission-control web .` in `/code/docs`. Nothing runs yet. Later Ana opens the desktop window, adds a project from the terminal, and closes the window and the tab.

```mermaid
flowchart LR
  cli["CLI<br/>web, project add, stop"]
  app["Desktop app<br/>Proton, native"]
  subgraph server["Server of one instance"]
    control["/control, with the secret"]
    hub["/hub, with the session"]
    ops["One list of operations<br/>projects and login<br/>the embedded UI"]
    control --> ops
    hub --> ops
  end
  tab["Browser tab<br/>Rabbita UI"]
  win["Proton window<br/>the same Rabbita UI"]
  cli --> control
  app --> control
  tab <--> hub
  win <--> hub
  app -. "native bridge, for the folder dialog only" .- win
```

### SRV-1. One server for each instance, in the background

The command finds no running server, so it starts itself again with `serve` as a process without a window. The server takes an exclusive lock on `server.lock`, reads `projects.json`, binds `127.0.0.1:3090`, and writes `server.json`. The command reads that file until a status request succeeds, for a maximum of 10 seconds.

The lock decides who is the server, and the operating system releases it after a crash. A process ID in a file cannot do that. The lock on `server.log` decides who starts a server, so two commands start one process, and both find it. A server that a user starts with `serve` while another one runs does not get `server.lock` and ends.

A server that cannot start writes the reason to `server.json` in place of its address. The command then reports the reason at once, for example the port that another program uses, and does not wait 10 seconds.

Alternatives: a server in the desktop app, as in SeekMoon, ends with the window. In a trial, a window that the user moved also stopped a server in its process for 35 seconds. A server in the terminal, as in DeepSeek's harness, ends with the terminal.

### SRV-2. The folder of the instance holds everything

| File | Content |
| --- | --- |
| `server.lock` | Empty. The server holds the lock. |
| `server.json` | A format number, and then the port, the version and the secret of the server, or the reason why it did not start |
| `server.log` | The output of the background process. A new start replaces it. The command that starts a server holds a lock on it until the server answers or ends. |
| `projects.json` | A format number, the next ID, and for each project the ID, the path and two times |

A write goes to a new file that then replaces the old one, so a crash leaves a complete file. A stable build and a nightly build never read each other's files, so nightly can change a format. One shared folder with a lock for each channel would make that unsafe.

### CON-1. The contract is Proton's, and the hub is only the wire

The package `pkgs/contracts/app` defines each command and event with `proton_contract`, as SeekMoon and the Proton templates do. The UI calls them with `proton_rabbita`. One file in `apps/web` gives Proton's client a connection that uses the hub, and one file in `pkgs/server` maps hub calls to the operations. No other file names SignalR.

A hub method has the name of the Proton command (`app:` and the command name) and one JSON argument. I tried this: a command, an event and a typed failure passed between a JavaScript page and a wasm server.

The first version of this design started from the SignalR hub contract. Then each native feature of the window needs a second client with another shape, so the order is now the other way round.

### CON-2. One list of operations, with two ways in

The server has one table from a command name to a handler that reads JSON and gives JSON. The hub and the control request `POST /control/call?command=add_project&request={…}` both use this table. When Ana runs `mission-control project add ../site`, the CLI makes the path absolute and calls `add_project`, which is the call that the `Add project…` dialog makes. The server then sends `projects_changed` to each view.

A new operation needs one definition, one handler, and then a CLI verb and a UI action that use it. A separate REST path for each operation would give a second definition that can become different.

The request is a query value because the fallback handler has no body. A path fits. A large request, such as a prompt for an agent, does not fit, so that step must first add request bodies to moon-lander.

### ACC-1. A secret for programs, a link for views

The CLI reads the secret from `server.json` and sends it in the header `X-Mission-Control-Secret` of each control request. It asks for a link and gets `http://127.0.0.1:3090/?access_token=…`. The browser opens it. The server checks the token, makes a session, and gives a small page with the cookie `mc_stable_3090`. The script of that page puts the view key in `localStorage` and replaces the address with `/#/projects/1`.

The server runs for days, so a link works for 10 minutes only. A token for one use is stricter, but then the link in the terminal does not open a second browser. Cookies do not depend on the port, so the port and the instance are in the name of the cookie.

For the same reason, a cookie is not enough. If Ana opens a dev server on `127.0.0.1:5173`, the browser sends `mc_stable_3090` to it, and a program in a container could use it to control Mission Control. The storage of an origin includes the port, so the hub and `/session` need the cookie and the view key. The UI sends the key as the access token of the hub. With the cookie only, a program gets the static page of the UI and no data. The cookie stays, because a browser cannot add a key to the request for a page, and because a script cannot read an `HttpOnly` cookie. A key without a cookie would put all of the access in a value that a script can read.

Each request must have the `Host` `127.0.0.1:<port>`, which stops a name that points to the local machine. An `Origin` must be the origin of the server, which stops a WebSocket from another site, because browsers have no CORS check for a WebSocket.

### PRJ-1. The server owns the list, and the command selects the project

Ana gave a folder, so the CLI calls `add_project` and `open_project`, and asks for a link to that project. Without a folder, the CLI reads the list and selects the nearest project that contains the current folder, or the project with the latest open time. These rules are pure functions in `pkgs/server/core`, which the CLI and the desktop app both use.

The server makes a path canonical with the file system before it compares it. Windows paths compare without a difference between upper case and lower case. The open project is in the address of the page (`#/projects/1`), so each view has its own and a reload keeps it.

### UI-1. The page comes from the server, also for the window

Ana runs `mission-control desktop`. The app finds the running server, asks for a link with the kind `desktop`, and opens a Proton window on it. Proton gives its native bridge to the address with which a window opens. I tried this: one page called the hub and a native command. The page and the server always have the same version.

The window uses the bridge for one command, the folder dialog. Because the origin has native rights, the server must not give project files from it (`app/access`).

### UI-2. One list of actions for the buttons and the palette

The UI has one function that gives the actions for the current model: open each project, add, remove, hide or show the primary sidebar, and stop. A button and a palette entry for the same action send the same message. The palette has its own list in a `dialog` of `rui`, and the selected action is in the model. The `command_dialog` of `rui` keeps the selection inside, so a change of the projects or of the connection can move it, and Enter then runs an action that the user did not select. Its filter also finds only one connected text, and `project add` must find `Add project…`.

Ctrl+K is the shortcut that the UI shows. VS Code's Ctrl+Shift+P also works, but Firefox keeps it for a private window. A second mode with a `>` prefix, as in VS Code, has no use while the list is short.

The model has the state of the primary sidebar and the size of the window, and not the `sidebar_provider` of `rui`. The action names the new state, so a second click before the page changes does nothing.

### UI-3. The UI owns the reconnect loop

The hub client does not reconnect, and it does not repeat events. The UI keeps one client value for its whole life, connects again at once, after 1, 2 and 5 seconds and then each 5 seconds, and puts its event listeners on each new connection. The delays start again only after a connection was open for 5 seconds. If each opened connection reset them, a server that accepts and drops would get a request loop with no delay from each tab. After each connection it reads the instance and the projects again. After a failed try it requests `/session`. The status 403 means that the server started again, and the loop ends.

Only the stop from the UI sends the event `app_stopping`. After `mission-control stop`, the views reconnect, because a user often stops and starts to change the version.

### UI-4. The bundle is a committed source file

`mise run web:bundle` builds `apps/web` and writes `pkgs/server/ui/bundle.mbt`. A package from mooncakes.io must contain the bundle, and `moonx` installs only packages. `mise run validate` builds the UI again and compares. `bun build --minify` makes it smaller, from 2.6 MB to about 670 KB, because the MoonBit compiler writes long names. The bundle changes with each change of the UI. A download at the first start needs a network and a second trust decision.

### DSK-1. The desktop app is a separate module

`apps/desktop-host` has its own `moon.work`, because a workspace member with Proton makes each build need CEF. It contains the server package and starts its own executable with `serve`, so it works without the CLI. Its rules, such as the arguments and the file that names its instance, are in the published module `apps/desktop`, which CI tests on each target.

The Proton identifier is `dev.moonrockz.mission-control.<instance>`. Proton uses it for the rule of one app and for the browser data, so instances are separate there also. When a second app starts, it first asks the server to show the project in the open window, and then Proton ends it and raises the first window. If no desktop view is connected at that time, the server keeps the project for 1 minute and gives it to the first desktop view that connects. A start during the end of an earlier app tries again for 15 seconds, because Proton refuses it until that app is gone.

### CLI-1. The command package stays pure

`apps/cli/command` builds on four targets and gets its world from `Host`. The new commands get a `Launcher` trait there, with operations such as start, link, call and stop. The executable gives the real one, and tests give one in memory. `serve` does not end, so `Host` also gets a function that writes a line at once.

The check that refuses Windows moves from each command to the `kb` and `config` commands only.

## Tests

- The rules are pure and have unit tests beside them, on four targets. The project list has property laws in `tests/launch-laws`.
- `tests/launch-acceptance` runs the real CLI as a process, in a temporary home for each scenario, for the native CLI and the wasm CLI. CI runs it on Linux, Windows and macOS.
- A browser test opens a real link, uses the palette, and stops the server.
- CI type-checks the desktop app. The window is checked by hand, because CI has no CEF in this change.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A MoonBit server ends when its terminal closes on Linux or macOS | Tried on 2026-12-03 and settled. A process that `spawn_orphan` starts directly continues on Linux and macOS, for native and wasm, after the shell of the terminal ends. But the server is in the process group of the command, so a signal to the group ended it when the command was the first program of the terminal, as in `ssh -t host mission-control web`. So `/bin/sh` starts the server, ignores the signals of the terminal and then becomes the program. |
| The UI bundle is different on two machines, and the check fails without a change | The task builds it on Windows and Linux before it adds the check. |
| A process with the rights of the user reads the secret | Accepted. That process can also read the files of the user. |
| A local program sends a request with very large headers. The HTTP parser of `moonbitlang/async` has no limit for their size, and it reads them before the server can check a login. | Accepted. A request has 15 seconds to send its headers, and the server listens on `127.0.0.1` only. In a trial, the server continued after a request of 1 MB. A limit must come from the parser. |
| A `project list` in a script leaves a server in the background | Accepted. The server owns the list. The README says so, and `stop` ends it. |
| Proton has no Windows ARM or Linux ARM build | The x64 app runs under emulation on Windows ARM. On Linux ARM, `web` is the way in. |
| New cases in `Command` break a consumer that matches all cases | The version is below 1.0, and the changelog says so. |

## Migration Plan

The change adds commands and has no old data. It lands in this order, and each step leaves a product that can be released: the contract and the server, the UI and its bundle, then `web`, `status`, `stop`, `serve` and `project`, and then the desktop app with `desktop`. A release without the last step has no `desktop` command. To roll back, a user runs `mission-control stop` and installs the older version. The old version does not read the new folder.
