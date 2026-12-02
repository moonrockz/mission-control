# mission-control

The Mission Control command.

```shell
mission-control version
mission-control help
mission-control config show
```

Commands are a noun and a verb, such as `mission-control kb validate`.
`mission-control kb` lists the commands of the `kb` noun. Every command accepts
`--format text` (the default) or `--format jsonl`, which writes one JSON record
on each line of standard output; see [the record schemas](schemas/README.md).
Messages for people go to standard error.

The command reads its settings from YAML configuration files, such as
`.config/mission-control/config.yaml` in a repository, and from the root
`index.md` of each bundle. See [Configuration](settings/README.mbt.md).

The command exits with 0 for success, 1 for a failure and 2 for a usage error,
such as an unknown command.

Install a native binary from a GitHub release:

```shell
mise use -g github:moonrockz/mission-control
```

Run the published module without a native install:

```shell
moonx moonrockz/mission-control-cli@latest version
```
