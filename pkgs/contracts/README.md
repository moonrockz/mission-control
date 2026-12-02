# moonrockz/mission-control-contracts

Shared commands for the Mission Control CLI, the Rabbita web UI and the Proton desktop shell.

```shell
moon add moonrockz/mission-control-contracts
```

`version()` gives the workspace version as a `Version` value (three integer
parts; `Version::Version(text)` raises `VersionError` for any other text).
Commands form a tree. `help` and `version` are single words. The other
commands are a noun and a verb:

| Path | Value |
| --- | --- |
| `kb validate` | `Kb(Validate)` |
| `kb rules list`, `show`, `check`, `test` | `Kb(Rules(List))`, ... |
| `kb profiles list`, `show` | `Kb(Profiles(List))`, ... |
| `config show` | `Config(Show)` |

`Command::Command(path)` reads a path such as `kb validate`, or an alias such as
`--version`. `Command::parse(args)` reads the command at the start of the
arguments and returns it with the arguments that follow it. Both raise
`CommandError::UnknownCommand` with the words that were read (`kb nope`), or
`CommandError::MissingVerb` with the `Noun` when the words stop after a noun
(`kb`).

Each command gives its path (`path()` and `path_text()`), its noun (`noun()`),
its Proton command ID (`proton_id()`: the path joined with `.`, such as
`mission-control.version` or `mission-control.kb.validate`) and its help line
(`description()`). `commands` lists every command and `nouns` lists the
top-level nouns, in help order. `Noun::commands()` lists the commands of one
noun.
