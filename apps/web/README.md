# mission-control-web

The Mission Control web UI, for a browser and for the window of the desktop app. It is a [Rabbita](https://github.com/moonbit-community/rabbita) page with the components of [rui](https://github.com/moonbit-community/rui). It shows projects and peer workspaces, opens `Plan`, `Build`, `Review`, and `Knowledge` perspectives, edits settings, and stops Mission Control. The [guide for users](../../docs/guides/web-ui.md) explains how to open it and add a project.

```shell
moon test apps/web/* --target js
moon build apps/web --target js --release
```

This module is JavaScript only (`supported_targets = "js"` in `moon.mod` and in every sub-package `moon.pkg`). The release build writes one script, `_build/js/release/build/moonrockz/mission-control-web/mission-control-web.js`.

## Static assets

Previewable static text assets live beside their owning Layer 0 packages:

- SVG icons and brand artwork: `apps/web/assets/svg/` -> `apps/web/assets/svg.generated.mbt`
- Base page stylesheet: `apps/web/theme/styles/page.css` -> `apps/web/theme/page_css.generated.mbt`

Run `mise run web:assets` (uses `moonbit-community/embed@0.1.7`) after editing those source files. `mise run web:bundle` runs it automatically, and `mise run validate` checks that the generated files are up to date via `mise run validate:web-assets`.

## The bundle

The server embeds a minified form of this script in `pkgs/server/ui/bundle.mbt`. After each change to `apps/web` or any package it imports, run:

```shell
mise run web:bundle
```

Commit `pkgs/server/ui/bundle.mbt` with the change. `mise run validate` rebuilds the script and fails when the committed bundle is stale.

## Package architecture

`apps/web` follows a strict seven-layer acyclic dependency graph separating pure domain/view packages from imperative browser and SignalR boundaries (see [apps/web/AGENTS.md](AGENTS.md)):

| Layer | Package | Responsibility | Purity |
| --- | --- | --- | --- |
| 0 | `theme` | `ColorScheme`, `Appearance`, `Contrast`, `Rgb` smart constructor, WCAG AA contrast checks, CSS tokens, embedded base styles | Pure (zero `extern "js"`) |
| 0 | `assets` | Closed `Icon` / `IconSize` enums, `AccessibleLabel` smart constructor, embedded SVG icon and brand emblem catalog, decorative/labeled SVG icons, Moonrockz vector emblem, workflow SVG primitives | Pure (zero `extern "js"`) |
| 1 | `diagrams` | Fenced Mermaid / PlantUML / BPMN rendering (`moonrockz/diagrams*`), `ZoomPercent`, `DiagramZoom`, `DiagramOverlay`, `DiagramHost` callback record | Pure (zero `extern "js"`) |
| 1 | `reconnect` | `ReconnectMode`, `ReconnectState`, `LocalLaunchUrl`, `ReconnectDraft`, and callback-driven Reconnect dialog view | Pure (zero `extern "js"`) |
| 2 | `ui` | Syntax-highlighted `code_viewer`, `markdown_view` (composing `@diagrams`), workflow diagram panel, collapsible rails/splitters, badges, shortcut badges, brand emblem/header button | Pure (zero `extern "js"`) |
| 3 | `state` | `Model`, `Msg`, `Effect`, `ConnectionState`, `Route`, `Dialog`, `Action`, `actions`, pure Unicode `finds` (`moonbit-community/casefold`), shell types (`Perspective`, `NavHistory`, `BrandConfig`), `MockupWorkspace`, pure `step(Model, Msg) -> (Model, ReadOnlyArray[Effect])` | Pure (zero `extern "js"`, zero DOM/transport) |
| 4 | `plan` | Plan board, Intents and Specifications, plus the live Workflow diagrams in Process | Pure (zero `extern "js"`) |
| 4 | `build` | Live OpenSpec and mockup `Build` delivery pipeline perspective | Pure (zero `extern "js"`) |
| 4 | `reader` | Shared Reading layout, document navigation, typography and speech controls for Review and Knowledge Base | Pure (zero `extern "js"`) |
| 4 | `settings` | Full-page `Settings` overlay (Workflow presets, Workflow Studio host container, Appearance & Layout, Mounts) | Pure (zero `extern "js"`) |
| 4 | `chrome` | Top bar, workspace pill, primary sidebar, mobile sheet, command palette, Add Project / Confirm Stop / Reconnect dialogs, floating gate inspector, status bar, ended/stopped screens | Pure (zero `extern "js"`) |
| 4 | `home` | Home dashboard and Today panels | Pure (zero `extern "js"`) |
| 4 | `products` | Product and capability views | Pure (zero `extern "js"`) |
| 4 | `agents` | Agent Sessions drawer and session views | Pure (zero `extern "js"`) |
| 5 | `review` | Live OpenSpec and mockup `Review` reading packet (`Structured`, `Preview`, `Source`, Concept Peek) | Pure (zero `extern "js"`) |
| 5 | `knowledge` | Live and mockup `Knowledge` perspective (Data Dictionary, Prose Term Audit, Knowledge Base) | Pure (zero `extern "js"`) |
| 5 | `connection` | Sole owner of `@signalr`, `@proton_client`, `@proton_contract`, `@proton_rabbita`, and `@http`: `Connection`, `ViewKey`, `SessionCheck`, `retry_delay`, RPC dispatch, and server subscriptions | Imperative transport boundary |
| 5 | `browser` | Consolidates all browser `extern "js"` adapters: startup DOM attributes, `localStorage`, focus/scroll, clipboard, diagram pan/fullscreen/tab host, vertical splitter drag, keyboard shortcuts, CodeMirror Studio host, file picker, token redemption, navigation | Imperative browser boundary |
| 6 | `.` (root) | Thin executable entrypoint (`main.mbt`, `app.mbt`) wiring `state::step`, `connection`, `browser`, `chrome`, and perspective views | Executable shell |

## The page

The server of Mission Control serves the page. The script expects:

- an element with the ID `app`, where it mounts;
- the instance name in `data-instance` on the `html` element;
- `data-surface="desktop"` on the `html` element in a desktop window, and no such attribute in a browser;
- the view key in `localStorage`, under `mission-control-view-key`;
- `/hub` and `/session` on the origin of the page.

Persisted UI preferences (`mission-control-sidebar-presentation`, `mission-control-primary-sidebar`, `mission-control-sidebar-width`, `mission-control-secondary-sidebar`, `mission-control-secondary-sidebar-width`, `mission-control-companion-panel`, `mission-control-color-scheme`, `mission-control-appearance`, `mission-control-contrast`, `mission-control-word-wrap`, and `mission-control-brand`) are read once at startup in `main.mbt` and written via `@state.Effect` commands.

The URL hash fragment encodes the open project and active workspace URN, for example `#/projects/urn:mc:proj:payments-a1b2c3d4` or `#/projects/urn:mc:proj:payments-a1b2c3d4/workspaces/urn:mc:ws:payments-billing-7c1f8a2b`.

## Command palette

`Ctrl+K` or `Ctrl+Shift+P` (`Cmd+K` or `Cmd+Shift+P` on macOS) opens the command palette. Every control and palette entry for the same operation dispatches `ActionChosen(action)`. `Action::enabled` defines availability and `step` ignores disabled actions.

## Connection

`apps/web/connection` is the only package that imports SignalR or Proton. It provides `Connection::to_hub(url, key, session)`, `Connection::without_key()`, `ViewKey(text)`, `check_session(url, key)`, `start_server_call`, `ask_desktop_folder`, `run_connection_cmd`, and `server_subscriptions`. Reconnect backoff tries immediately, then after 1, 2, and 5 seconds, and every 5 seconds thereafter.
