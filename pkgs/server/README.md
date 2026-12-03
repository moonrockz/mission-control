# moonrockz/mission-control-server

The Mission Control server. Each running copy of Mission Control is an
instance. This module holds the rules that every part of Mission Control
shares: where an instance keeps its files, which port it uses, and how a
folder path is read and compared.

```shell
moon add moonrockz/mission-control-server
```

## `moonrockz/mission-control-server/core`

The package is pure. It does no I/O, and it builds on `wasm`, `wasm-gc`, `js`
and `native`. The caller reads the environment and gives it to the package as a
`Map[String, String]`.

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
  (`C:\a`, `C:/a`), `\?\` paths and UNC paths, and writes the drive letter in
  upper case. `FolderPath::resolve(text, base)` reads a relative path from a
  base folder. `same_folder` and `contains` compare paths. Windows ignores the
  case of letters. Linux and macOS compare the exact text.
