# mission-control-web

The Mission Control web UI. It is a [Rabbita](https://github.com/moonbit-community/rabbita) page. The page reads `version()` from `moonrockz/mission-control-contracts` and mounts into an element whose id is `app`.

```shell
moon build apps/web --target js
moon run apps/web --target js
```

`moon run` needs a page with `<div id="app"></div>`. Rabbita's dev server is [Warren](https://github.com/moonbit-community/warren). This package is JavaScript only.

## Connection

`connection.mbt` gives the UI a Proton client over the SignalR hub of the server, and the loop that connects again. No other file of the UI names SignalR.

- `Connection::to_hub(url, session)` makes the connection. `check_session(url)` is the request for the session.
- `client` calls the server and gets its events. A subscription continues on each new connection.
- `run` tries at once, after 1, 2 and 5 seconds, and then each 5 seconds. It ends when the server refuses the session (`Restarted`) or after `stopped` (`Stopped`).
