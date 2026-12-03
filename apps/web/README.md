# mission-control-web

The Mission Control web UI. It is a [Rabbita](https://github.com/moonbit-community/rabbita) page. The page reads `version()` from `moonrockz/mission-control-contracts` and mounts into an element whose id is `app`.

```shell
moon build apps/web --target js
moon run apps/web --target js
```

`moon run` needs a page with `<div id="app"></div>`. Rabbita's dev server is [Warren](https://github.com/moonbit-community/warren). This package is JavaScript only.

## Connection

`connection.mbt` gives the UI a Proton client over the SignalR hub of the server, and the loop that connects again. No other file of the UI names SignalR.

- `Connection::to_hub(url, key, session)` makes the connection. `check_session(url, key)` is the request for the session.
- `ViewKey(text)` parses the key that the server gave the view. Each request sends it. A page with no key uses `Connection::without_key()`, whose state is `Restarted` from the start.
- `client` calls the server and gets its events. A subscription continues on each new connection.
- `run` tries at once, after 1, 2 and 5 seconds, and then each 5 seconds. A try has 10 seconds to open a connection. A connection that was open for less than 5 seconds counts as a failed try. `run` ends when the server refuses the session (`Restarted`) or after `stopped` (`Stopped`).
- The console of the browser gets the cause of each failure, without the key.
