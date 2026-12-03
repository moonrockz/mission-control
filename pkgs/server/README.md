# moonrockz/mission-control-server

The Mission Control server. Each running copy of Mission Control is an
instance. This module holds the rules that every part of Mission Control
shares: where an instance keeps its files, which port it uses, which projects it
lists, who can use its server, and how another program finds the server.

```shell
moon add moonrockz/mission-control-server
```

## `moonrockz/mission-control-server`

The root package is the server process. It keeps the files of an instance and has
one table of commands. Each command has a name from
`moonrockz/mission-control-contracts/app`, reads JSON and gives JSON. The package
builds on `native` and `wasm` only, because it uses `moonbitlang/async/fs`.

The only public name is `Refusal`, the error of a command that the server does
not do. Its text is for people, such as `/code/notes.txt is not a folder`. Show it
as it is.

## `moonrockz/mission-control-server/core`

This package is pure. It does no I/O, and it builds on `wasm`, `wasm-gc`, `js`
and `native`. The caller reads the environment, the clock, the files and the
random bytes, and gives them to the package.

### Folders and ports

- `BaseFolder::of_env(platform, env)` finds the base folder. `MISSION_CONTROL_HOME`
  wins over all other variables. Then Windows uses `LOCALAPPDATA`, macOS uses
  `HOME`, and Linux uses `XDG_DATA_HOME` or `HOME`. A variable with an empty
  value counts as not set. A relative `XDG_DATA_HOME` is ignored. Another
  variable that holds a path that is not absolute
  raises `NotAbsolute`. A missing variable raises `MissingVariable`.
- `BaseFolder::instance(name)` gives the `InstanceFolder`. Its files are
  `server.lock`, `server.json`, `server.log` and `projects.json`.
- `Port::Port(value)` accepts 1 to 65535. `PortChoice::for_command(name)` gives
  the fixed port of `stable` (3090), `insiders` (3091), `nightly` (3092) and
  `dev` (3093), and `Free` for each other name. `PortChoice::for_desktop(name)`
  gives `Preferred` in place of `Fixed`.
- `FolderPath::FolderPath(text, platform)` parses an absolute path and removes
  `.`, `..` and repeated or trailing separators. On Windows it reads drive paths
  (`C:\a`, `C:/a`), `\\?\` paths and UNC paths, and writes the drive letter in
  upper case. `FolderPath::resolve(text, base)` reads a relative path from a
  base folder. `same_folder` and `contains` compare paths. Windows ignores the
  case of letters. Linux and macOS compare the exact text.

### Project list

- `ProjectList` holds the folders that the user added, in that order. A folder is
  in the list one time. `add`, `open` and `remove` give a new list and do not
  change the old one. The list does not use the ID of a removed project again.
- `describe` gives the projects for the UI. A project shows the name of its parent
  folder while another project has the same name.
- `ProjectRef::ProjectRef(text, current)` reads what a person types: an ID
  (`3`), a path (`./docs`) or a name (`docs`). `find` gives the one project that
  matches, or raises `NoMatch` or `Ambiguous`.
- `nearest_project` gives the deepest project that contains a folder.
  `last_opened` gives the project that the user opened last.
- `to_file_text` and `of_file_text` write and read `projects.json`. A file that
  this version cannot read raises `Damaged` or `NewerFormat`.

### Login rules

- `Secret::of_bytes(bytes)` makes a secret from 32 random bytes or more. Its debug
  text is always `<secret>`. Only `to_text` gives the text.
- `Links` holds the links that the server gave. A link works for 10 minutes, and
  it can work more than one time. `redeem` gives the kind of view and the project
  of the link.
- `Sessions` holds two secrets for each session: a cookie value and a view key. A
  browser sends the cookie to each port of the machine, so another local server
  can read it. The browser keeps the view key for the origin of the server only.
- `Sessions::find` needs only the cookie. Use it for the static page and its
  script, and for nothing else. `Sessions::find_view` needs the cookie and the
  view key of one session. Use it for the hub and for the session check.
- `CookieName` contains the instance name and the port, such as `mc_stable_3090`.
  `set_cookie` gives the header value for the cookie. Do not put the view key in
  a cookie.
- `site_decision(port, host~, origin~)` checks the `Host` and the `Origin` of a
  request. The host must be `127.0.0.1:<port>`. The origin must be absent or
  `http://127.0.0.1:<port>`.

### Server record

- `ServerRecord` is the content of `server.json`. `Running` has the port, the
  version and the secret of the server. `Failed` has the time and the reason why
  the server did not start.
- `to_text` and `of_text` write and read the file. The text of `Running` contains
  the secret, so write it only to the private file of the instance.
- `of_text` raises `Damaged` or `NewerFormat`. These errors never contain a text
  from the file, because that text can be the secret.
- `server.json` and `projects.json` have the same rule for the format number. It
  is a JSON number, and a whole number of 1 or more. A number above 1 raises
  `NewerFormat`. A number above 2147483647 has the value 2147483647 in the error.
