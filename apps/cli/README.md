# mission-control

The Mission Control command.

```shell
mission-control version
mission-control help
mission-control config show
```

Most commands are a noun and a verb, such as `mission-control kb validate`.
`mission-control kb` lists the commands of the `kb` noun. Every command accepts
`--format text` (the default) or `--format jsonl`, which writes one JSON record
on each line of standard output; see [the record schemas](schemas/README.md).
Messages for people go to standard error.

## Open Mission Control

```shell
mission-control web                  # start the server if it does not run, and open the browser
mission-control web .                # add the current folder as a project and open it
mission-control web --no-open        # only print the link, alone on standard output
mission-control status               # the instances that run
mission-control stop
mission-control serve                # run the server in this terminal, until Ctrl+C
```

The server continues in the background when the command and the terminal end.

`mission-control desktop [FOLDER]` opens the same page in the window of the desktop
app. `mission-control desktop install` downloads and installs the app, and
`mission-control desktop update` replaces it with the newest release.
[Desktop window](../../docs/guides/desktop.md) describes both, the settings for a proxy,
and which app the command starts.

The wasm build starts its server with `moonrun` or `moonx` from the `PATH`. Without
them, `mission-control serve` still works.

## Change the project list and inspect workspaces

```shell
mission-control project add ../docs --title "Docs"     # a complete path or a relative path
mission-control project list
mission-control project show docs                      # a URN, short ID, path, title or name; none: the current folder
mission-control project remove docs                    # keeps the files
mission-control workspace list                         # peer workspaces of the current project
mission-control workspace show payments/main           # details of one peer workspace
mission-control workspace sources                      # composed in-tree, mounted and bundle sources of the workspace
```

Each of these commands, also `list`, starts the server if it does not run.
`mission-control stop` ends it.

[Web UI and projects](../../docs/guides/web-ui.md) describes links, the arguments of
the project commands, instances, ports and files.

## Validate knowledge bundles

```shell
mission-control kb validate docs                       # every bundle under docs
mission-control kb validate docs/decisions/0001.md     # one document
mission-control kb validate 0001.md --related          # and its linked documents
mission-control kb validate docs --use openspec --use rules/decisions.yaml
mission-control kb validate docs --format jsonl | jq -c 'select(.finding)'
```

`kb validate` takes directories and Markdown files as targets, or JSONL records
and paths on standard input with `--stdin`. `--select KEY=VALUE` keeps the
documents that match (`type`, `status`, `tag`, `bundle` or a frontmatter key).
`--related[=DEPTH]` and `--direction both|out|in` add linked documents.
`--use NAME|PATH` turns on a built-in profile or a rule pack, `--severity
RULE=LEVEL` and `--skip RULE` change rules, and `--strict` makes warnings fail.
See [Validate knowledge bundles](../../docs/guides/validate-knowledge.md).

## Inspect rules and rule packs

```shell
mission-control kb rules list docs                     # the active rules, their sources and layers
mission-control kb rules show decision-needs-owner     # one rule and what the layers did to it
mission-control kb rules check rules/decisions.yaml    # check that packs parse (none: the configured packs)
mission-control kb rules test rules/decisions.yaml     # run the test cases of packs on their fixtures
mission-control kb profiles list                       # the built-in profiles
mission-control kb profiles show openspec
```

`kb rules list` and `kb rules show` take the same targets and options as `kb
validate`, so they show the rules that a run of `kb validate` would use. `kb
rules check` and `kb rules test` exit with 1 when a pack has a problem or a
test case fails.

The command reads its settings from TOML (preferred) or YAML configuration files,
such as `.config/mission-control/config.toml` in a repository, and from the root
`index.md` of each bundle. See [Configuration](settings/README.mbt.md).

The command exits with 0 for success, 1 for a failure and 2 for a usage error,
such as an unknown command. `--help` after any command prints its options.

Each command runs on Linux, macOS and Windows. On Windows, the `kb` commands read
a path with a drive, `\` or `/`; see
[On Windows](../../docs/guides/validate-knowledge.md#on-windows).

Install a native binary from a GitHub release:

```shell
mise use -g github:moonrockz/mission-control
```

Run the published module without a native install:

```shell
moonx moonrockz/mission-control-cli@latest version
```

## The two forms of the command

| Form | Entry package | Build |
| --- | --- | --- |
| wasm, which `moonx` runs | `apps/cli` | `moon build apps/cli --target wasm --release` |
| native, which a release binary is | `apps/cli/native` | `moon build apps/cli/native --target native --release` |

The two entry packages call `run` of the library package `apps/cli/shell`, which has the
shell of the command and its tests. The native form gives `run` the extension host of
`moonrockz/resource-extism`, so it can run the WebAssembly module of an extension. The
wasm form has no engine for that, and each extension is then unavailable with the reason
that the program has no extension host.
