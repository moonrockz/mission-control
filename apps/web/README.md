# mission-control-web

The Mission Control web UI, for a browser and for the window of the desktop app. It is a [Rabbita](https://github.com/moonbit-community/rabbita) page with the components of [rui](https://github.com/moonbit-community/rui). It shows the projects, adds and removes them, and stops Mission Control. The [guide for users](../../docs/guides/web-ui.md) says how to open it and how to add a project.

```shell
moon test apps/web --target js
moon build apps/web --target js --release
```

This package is JavaScript only. The build makes one script, `_build/js/release/build/moonrockz/mission-control-web/mission-control-web.js`.

## The bundle

The server has a small form of this script in `pkgs/server/ui/bundle.mbt`. After each change of this package, run:

```shell
mise run web:bundle
```

Commit the file with the change. `mise run validate` makes the script again and fails when the file is old.

## The page

The server of Mission Control gives the page. The script needs:

- an element with the ID `app`, where it mounts;
- the name of the instance in `data-instance` on the `html` element. A view that cannot connect needs it for the command that opens Mission Control again;
- `data-surface="desktop"` on the `html` element in a window of the desktop app, and no such attribute in a browser;
- the view key in `localStorage`, under `mission-control-view-key`. Without a valid key the page says how to open Mission Control again;
- `/hub` and `/session` on the origin of the page.

The script keeps the state of the primary sidebar in `localStorage`, under `mission-control-primary-sidebar`, as `shown` or `hidden`. It also keeps the color scheme (`mission-control-color-scheme`: `moonrockz`, `minimal`, or `warm-editorial`) and appearance (`mission-control-appearance`: `system`, `light`, or `dark`). Without a stored choice, or with unknown text, the page defaults to a shown primary sidebar, `Moonrockz`, and `System`. Each page reads stored values at startup.

The address of the page has the open project and active workspace URN, for example
`#/projects/urn:mc:proj:payments-a1b2c3d4` or
`#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:payments-billing-7c1f8a2b`,
so a reload and the buttons of the browser keep it.

## Adaptive Shell, Live Workspaces, and Mockup Preview

Opening a live project loads its peer workspaces via `list_workspaces` (and subscribes to
`workspaces_changed`). Multi-workspace projects expand peer workspace rows in the primary
sidebar, show the active workspace in the top-bar Workspace Pill, and expose peer
workspaces in the command palette; single-workspace projects collapse to one row.
Repositories with zero workspaces (`Empty`) or an unavailable store (`Unavailable`) show
guided states in the main area instead of perspective tabs while keeping Settings
accessible.

Populated workspaces enter the unified adaptive shell with three activity perspectives
(`Plan`, `Build`, and `Review`), Back and Forward navigation history (`Alt+Left` /
`Alt+Right`), and a full-page Settings overlay with workflow presets and Workflow Studio.

Later changes (`workspace-sources`, `canonical-intent`, `rdf-core`, `data-dictionary`,
and `scorecards-and-sdlc`) add live source mounts and workflow RPCs. Until then,
workflow, intent, scorecard, reading packet, and Workflow Studio data come from the pure
fixture module `mockup.mbt`. The status bar shows a `Mockup` chip while preview data is
active.

## Files

- `main.mbt` reads the page and mounts the UI.
- `shell_types.mbt` defines immutable shell domain types (`Perspective`, `PlanView`, `ReadMode`, `ColorScheme`, `Appearance`, `SettingsTab`, `NavHistory`) and storage parsers.
- `mockup.mbt` holds the isolated local preview fixtures and state transitions per open project.
- `model.mbt` has the state and its rules. `step` is pure: it gives the next state and the effects. `update` makes Rabbita commands of the effects.
- `actions.mbt` has the operations of the user: open a project, add, remove, switch perspectives, navigate back/forward, open settings, hide or show the primary sidebar, and stop. `actions(model)` gives the ones of a view, and `finds` is the search for them.
- `palette.mbt` has the command palette.
- `shortcuts.mbt` has the shortcuts of the page (`Ctrl/Cmd+K`, `Ctrl/Cmd+B`, `Alt+Left`/`Alt+Right`, `1`/`2`/`3`, `Escape`).
- `view.mbt` has the screen, the theme tokens, the status bar (including the `Mockup` chip), and the subscriptions.
- `view_shell.mbt` renders the unified top bar, `Plan`, `Build`, and `Review` perspectives, and the floating gate inspector.
- `view_settings.mbt` renders the full-page Settings overlay, Workflow Studio preview, and Appearance controls.
- `connection.mbt` has the connection to the server.

A control and an entry of the palette for the same operation send the same message, `ActionChosen(action)`. `Action::enabled` says if the operation is possible now. The controls show it, and `step` ignores an operation that is not possible. To add an operation, add a case to `Action`.

## Command palette

Ctrl+K or Ctrl+Shift+P opens the palette, and on macOS Cmd+K or Cmd+Shift+P. The button `Find…` in the primary sidebar opens it also. Firefox keeps Ctrl+Shift+P for itself. The palette finds each action that has all typed words in its title, its search words or its path, in any order.

The palette is a combobox with a list. The focus stays in the search field, and the selected action is in the model (`Palette(query~, selected~)`) as an `ActionId`. The selection stays with its action when the projects or the connection change. If its action goes away, the first result is selected. Enter does nothing when the page still shows the actions before such a change, so it never runs an action that the user did not see.

## Connection

`connection.mbt` gives the UI a Proton client over the SignalR hub of the server, and the loop that connects again. No other file of the UI names SignalR.

The button `Browse…` of the dialog that adds a project is only in a window of the desktop app. It calls `app.choose_folder` with `@proton_client.desktop`, which is the bridge of the window and not the server.

- `Connection::to_hub(url, key, session)` makes the connection. `check_session(url, key)` is the request for the session.
- `ViewKey(text)` parses the key that the server gave the view. Each request sends it. A page with no key uses `Connection::without_key()`, whose state is `Restarted` from the start.
- `client` calls the server and gets its events. A subscription continues on each new connection.
- `run` tries at once, after 1, 2 and 5 seconds, and then each 5 seconds. A try has 10 seconds to open a connection. A connection that was open for less than 5 seconds counts as a failed try. `run` ends when the server refuses the session (`Restarted`) or after `stopped` (`Stopped`).
- The console of the browser gets the cause of each failure, without the key.
