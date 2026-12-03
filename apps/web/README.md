# mission-control-web

The Mission Control web UI, for a browser and for the window of the desktop app. It is a [Rabbita](https://github.com/moonbit-community/rabbita) page with the components of [rui](https://github.com/moonbit-community/rui). It shows the projects, adds and removes them, and stops Mission Control.

```shell
moon test apps/web --target js
moon build apps/web --target js --release
```

This package is JavaScript only. The build makes one script, `_build/js/release/build/moonrockz/mission-control-web/mission-control-web.js`.

## The page

The server of Mission Control gives the page. The script needs:

- an element with the ID `app`, where it mounts;
- `data-surface="desktop"` on the `html` element in a window of the desktop app, and no such attribute in a browser;
- the view key in `localStorage`, under `mission-control-view-key`. Without a valid key the page says how to open Mission Control again;
- `/hub` and `/session` on the origin of the page.

The theme is the one of the operating system. The address of the page has the open project, for example `#/projects/3`, so a reload and the buttons of the browser keep it.

## Files

- `main.mbt` reads the page and mounts the UI.
- `model.mbt` has the state and its rules. `step` is pure: it gives the next state and the effects. `update` makes Rabbita commands of the effects.
- `view.mbt` has the screen, the colors and the subscriptions. `app(connection, surface~)` is the UI.
- `connection.mbt` has the connection to the server.

Each control sends a message (`Msg`), so a different control can do the same action.

## Connection

`connection.mbt` gives the UI a Proton client over the SignalR hub of the server, and the loop that connects again. No other file of the UI names SignalR.

- `Connection::to_hub(url, key, session)` makes the connection. `check_session(url, key)` is the request for the session.
- `ViewKey(text)` parses the key that the server gave the view. Each request sends it. A page with no key uses `Connection::without_key()`, whose state is `Restarted` from the start.
- `client` calls the server and gets its events. A subscription continues on each new connection.
- `run` tries at once, after 1, 2 and 5 seconds, and then each 5 seconds. A try has 10 seconds to open a connection. A connection that was open for less than 5 seconds counts as a failed try. `run` ends when the server refuses the session (`Restarted`) or after `stopped` (`Stopped`).
- The console of the browser gets the cause of each failure, without the key.
