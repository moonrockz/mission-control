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

## Check a change for duplicate code

Run `mission-control dry < snapshot.json` to compare selected source
revisions. Use `--format jsonl` to get a versioned `dry.report` record
with the evidence for each finding. See [Assess source reuse](../../docs/guides/source-reuse.md)
for a MoonBit and Scala trial and the limits of the built-in scanners.

## Evaluate and replay delivery decisions

```shell
mission-control decision evaluate --workspace my-service --format jsonl > decision.jsonl
mission-control decision evaluate --workspace my-service --item billing-fee --format jsonl
mission-control decision replay --format jsonl < decision.jsonl
mission-control decision evaluate --stdin --policy custom.rego --format jsonl < input.json
```

`decision evaluate` evaluates the six mandatory Rego gates and advisory DRY
signals through `package mc.decisions`. `decision replay` deterministically
verifies one or more recorded `decision.replay` JSONL lines and exits `1` on
`PolicyVersionMismatch`, `InputDigestMismatch`, or `VerdictDrift`. Exit `0`
means replay verified (not that `allow` is `true`); read `allow` in CI gates.
See [Evaluate and replay delivery decisions](../../docs/guides/capabilities-and-policy.md#evaluate-and-replay-delivery-decisions).

## Trace discoveries and Ready intent handoffs

```shell
mission-control ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Field engineers lose signal underground"
mission-control ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Ready for delivery"
mission-control ledger handoff offline-search --revision 1 --producer pm:alex --rationale "Offer revision 1 for delivery"
mission-control ledger show offline-search --format jsonl
mission-control ledger list --format jsonl
mission-control ledger effort camp-offline --effort-kind campaign --title "Offline Search Campaign" --producer pm:alex --rationale "Group delivery work"
mission-control ledger link l-run1-pr --from run:run-1 --to pr:github.com/acme/search-lib#12 --relation produces-artifact --producer ci:github --source github.com --rationale "Link PR #12"
mission-control ledger unlink l-run1-pr --producer pm:alex --rationale "Preserve removal history"
mission-control ledger observe --observation release --release release:github.com/acme/search-cli@v1.4.0 --delivered discovery:offline-search@r3 --producer release:bot --source github.com --rationale "Record release"
mission-control ledger correct obs-1 --resolution disputed --authoritative-fact obs-0 --producer forge:github --rationale "Forge shows Open"
mission-control ledger links --format jsonl
mission-control ledger check
mission-control ledger repair preview
mission-control ledger repair confirm --digest sha256:...
mission-control ledger repair undo rep-...
```

`ledger` records private outside-Git discoveries, revisions, deferrals,
withdrawals, verified Ready intent handoffs, effort groups, relationship links,
delivery/release observations, and corrections without requiring a branch or
live run, and queries them in text or versioned `workflow.ledger_discovery` and
`workflow.ledger_links` JSONL with source freshness and no implicit publication.
`ledger check` shows each damaged record and lists previous repairs and their
saved copy folders without changing any file. `ledger repair preview`,
`confirm`, and `undo` plan, apply (bound to the preview digest), and roll back
private ledger repairs. See
[Trace an idea in the workflow ledger](../../docs/guides/workflow-ledger.md).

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

[Project commands](../../docs/guides/project-commands.md) explains the arguments
and output. [Web UI and projects](../../docs/guides/web-ui.md) covers links,
instances, ports and files.

## Validate knowledge bundles

```shell
mission-control kb help                                  # subcommands in this group (or `help kb`)
mission-control kb validate .                            # OKF bundles and automatic `openspec/` discovery
mission-control kb validate docs                         # every bundle under docs
mission-control kb validate docs/decisions/0001.md       # one document
mission-control kb validate 0001.md --related            # and its linked documents
mission-control kb validate docs --use openspec --use rules/decisions.yaml
mission-control kb validate docs --format jsonl | jq -c 'select(.finding)'
```

Every command group supports `<group> help`, `<group> --help` (`-h`), and
`help <group>` (exit 0 on standard output), while `help <command>` prints one
command's usage. When a target is at, directly above, or inside an `openspec/`
tree containing `specs/`, `changes/`, or `config.yaml`, `kb validate` discovers
it and activates the built-in `openspec` profile automatically.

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

## Record and audit domain terms

```shell
mission-control dictionary show                        # the terms of the workspace
mission-control dictionary show "workflow state"       # one term, by a label or by its IRI
mission-control dictionary add "Stage" --definition "A place where a work item is." --alt "workflow state"
mission-control dictionary alias Stage "workflow node" # one more non-preferred label
mission-control dictionary deprecate "Spec Delta" --replaced-by "Requirements specification"
mission-control dictionary audit docs/guides           # the lines that use a label that is not preferred
mission-control dictionary format                      # write each dictionary file in the canonical form
mission-control dictionary format --check              # change no file, and name each file that is not in that form
```

The `dictionary` commands read and write the Turtle files of
`.mission-control/dictionary` in the workspace root. The workspace root is the
working directory, or the folder of `--root FOLDER`. The commands do not search
the folders above it. They start no server and connect to no server, and they
run on Linux, macOS and Windows.

| Command | What it does |
| --- | --- |
| `show [TERM]` | Lists the terms, or shows each term that `TERM` matches with its labels, its definition, its source and its Turtle text. `--intrinsic` adds the built-in terms. |
| `add LABEL --definition TEXT` | Adds a concept to `local.ttl`, or to the file of `--file PATH`. `--alt LABEL` adds a non-preferred label, and `--iri IRI` gives the IRI. With `--root`, it makes the dictionary folder of a new workspace. |
| `alias TERM LABEL` | Adds a non-preferred label to a term. |
| `deprecate TERM` | Marks a term as deprecated. `--replaced-by OTHER` names its replacement. |
| `audit PATH...` | Reads each Markdown file of the paths and reports each line with a non-preferred label or the label of a deprecated term. A relative path is from the workspace root. |
| `format [FILE...]` | Writes the files in the canonical form, without their comments. `--check` changes no file. |

| Exit code | The `dictionary` commands |
| --- | --- |
| 0 | The command did its work, and an audit that read one or more files has no finding. |
| 1 | An audit has a finding or read no Markdown file, `format --check` named a file, a dictionary file has a problem, or the command refused a change. |
| 2 | A usage error, which includes a path that does not exist or is outside the workspace root, and a workspace root with no dictionary folder. |

See [Record and audit domain terms](../../docs/guides/domain-terms.md).

## Exit codes and systems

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
