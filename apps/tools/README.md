# mission-control-tools

`mission-control-tools` is a command-line tool for repositories that use Mission Control's shared
conventions. The first command group is `openspec`. It installs and checks a shared OpenSpec schema,
`moonrockz-design` (Markdown designs) or `html-design` (HTML designs), and it generates the agent
skills. It replaces the copy of `scripts/openspec-ext.mbtx`
that each consumer kept. You pin a released binary, so a MoonBit toolchain change in your repository
cannot break these commands.

The tools CLI has its own version and its own releases (`tools-vX.Y.Z`). They are separate from the
main `mission-control` CLI.

## Install with mise

Each release lists the exact entry in its release notes. For version 0.2.0:

```toml
[tool_alias]
mission-control-tools = "github:moonrockz/mission-control"

[tools.mission-control-tools]
version = "0.2.0"
version_prefix = "tools-v"

[tools.mission-control-tools.platforms]
linux-x64 = { asset_pattern = "mission-control-tools-linux-x64.tar.gz" }
linux-arm64 = { asset_pattern = "mission-control-tools-linux-arm64.tar.gz" }
macos-arm64 = { asset_pattern = "mission-control-tools-darwin-arm64.tar.gz" }
macos-x64 = { asset_pattern = "mission-control-tools-darwin-x64.tar.gz" }
windows-x64 = { asset_pattern = "mission-control-tools-windows-x64.zip" }
# No Windows arm64 build; Windows on Arm runs the x64 build under emulation.
windows-arm64 = { asset_pattern = "mission-control-tools-windows-x64.zip" }
```

- The alias is necessary when the main `mission-control` CLI also comes from
  `github:moonrockz/mission-control`, for example from a global `mise use -g`. mise allows only one entry
  for each backend key. Without the alias, the tools entry hides the main CLI in your repository:
  `mission-control is not provided by the active github:moonrockz/mission-control@0.2.0`.
- `version_prefix` makes mise read only the `tools-v` releases.
- mise checks each download against its GitHub asset digest (SHA-256) and against its GitHub artifact
  attestation. Enable `mise.lock` to keep the digest of each platform in your repository.
- Renovate does not read aliases, so you move this version yourself.

If nobody uses the main CLI in your repository, you can use the plain key. Renovate's mise manager can
bump it: it reads the `github` backend and turns `version_prefix` into `extractVersion`. The asset
patterns have no version, so a bump changes only `version`.

```toml
[tools."github:moonrockz/mission-control"]
version = "0.2.0"
version_prefix = "tools-v"

[tools."github:moonrockz/mission-control".platforms]
# The same six asset patterns as above.
```

### Verify a download

The release workflow attests each archive and `checksums.txt` with GitHub build provenance:

```shell
gh attestation verify mission-control-tools-linux-x64.tar.gz \
  --repo moonrockz/mission-control \
  --signer-workflow moonrockz/mission-control/.github/workflows/release-tools.yml \
  --source-ref refs/heads/main
sha256sum -c checksums.txt
```

`--source-ref refs/heads/main` accepts only an archive that the workflow built from main. A dry run from
another branch also attests its archives, and this option rejects them.

The executable is at the root of each archive.

## Commands

```text
mission-control-tools version [--json]
mission-control-tools openspec check [--bundle] [--json] [REPOSITORY]
mission-control-tools openspec install [--schema SCHEMA] [REPOSITORY]
mission-control-tools openspec setup [REPOSITORY]
mission-control-tools factory install [--agents LIST] [--profile PROFILE] [--repo PATH]
mission-control-tools factory check [--bundle] [--json] [--repo PATH]
mission-control-tools factory <subcommand> [OPTIONS] [CHANGE]
mission-control-tools factory converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]
mission-control-tools factory help
mission-control-tools standards inspect DIR
mission-control-tools standards install [--selection DIR] [REPOSITORY]
mission-control-tools standards update --selection DIR [REPOSITORY]
mission-control-tools standards check [REPOSITORY]
mission-control-tools port status [--repo PATH] [--manifest PATH] [--json]
mission-control-tools port check --source PATH [--compare REV] [--repo PATH] [--manifest PATH] [--json]
mission-control-tools port help
```

`REPOSITORY` is the repository root. The default is the current directory. Options and the path can come
in any order after the command.

### Share standards between projects

Use this when two teams want the same definitions in different repositories.
Check that `mission-control-tools help` lists `standards`. Older releases such as
the installation example above predate these commands.

1. Get the [standards folder](../../standards/) from a trusted revision that
   includes `moonrockz/governance@2.0.0`. Put it beside your project. From the
   project root, inspect the governance bundle.

   ```shell
   mission-control-tools standards inspect ../standards/governance
   ```

   Check the revision, exports and SHA-256 against the selection your team
   reviewed. The digest detects changed bytes. It cannot identify the publisher.

2. Install the selection and check the result.

   ```shell
   mission-control-tools standards install --selection ../standards
   mission-control-tools standards check
   ```

   Both commands list `moonrockz/governance@2.0.0` and its digest. Commit
   `.mission-control/standards.lock.json`, `.mission-control/standards/.gitattributes`
   and the digest folders named by the lock. Leave `.writer` and staging folders
   out of Git. The attributes preserve the original line endings.

3. In a fresh checkout, run the following commands. The publisher can be offline.

   ```shell
   mission-control-tools standards install
   mission-control-tools standards check
   ```

   With an existing lock, `install` verifies the snapshots and creates the local
   dictionary folder if it is missing. It ignores any new selection. The
   [dictionary guide](../../docs/guides/domain-terms.md#use-a-shared-vocabulary)
   shows how to read a term and add your own. The factory lock stays unchanged.

**To update**, review the new selection, then run
`mission-control-tools standards update --selection ../standards`. The command
checks every dependency before it replaces the lock. Restore the previous lock
and its snapshots from Git to roll back. If a check reports a changed file,
save any edits elsewhere before you restore the reviewed copy.

**To publish a local bundle**, copy the example. Set the exact
`publisher/name@major.minor.patch` in `standards.json`. List every dependency
by exact release and each file under `exports` by relative path and kind. The
supported kinds are `Vocabulary`, `Rules`, `Rubric`, `Workflow`, `Rego`,
`Provider`, `Skill` and `Documentation`. Installation never runs these files.
Use regular files and visible, portable names. Give changed bytes a new version.
Run `inspect` again, then have the consumer review `selection.json`. It lists
the releases to install under `roots` and an approved directory and SHA-256
under `sources` for each release, including dependencies. Each directory is
relative to the folder that holds `selection.json`.

**For a packaged release**, keep the bundle SHA-256 from `standards inspect`
in the same field. Use selection format 2 and add `source` to every entry.
The source identifies the approved Git commit or the SHA-256 of the entire
download. Repacking a file can change the download checksum even when the
bundle digest stays the same. Check both values with the publisher. A
directory entry in a mixed selection uses `"source": "Directory"`.
Existing directory selections can keep format 1.

**Prepare each archive** with one visible folder for the bundle. Keep
`standards.json` and its exports together there. Put metadata such as
`package.json` outside that folder. Use regular files and directories
throughout the archive. ZIP and JAR files can use stored or deflated entries.
For tar.gz and npm, use regular ustar records. Extended headers, links,
duplicate paths and names that differ only by case are refused. Keep the
package at or below 16 MiB, with at most 1,024 entries and 32 MiB after
decompression. The selected bundle still has a 16 MiB limit, with up to 256
files of at most 1 MiB each.

#### Install from a Git repository

To use the governance vocabulary in another project, create a folder called
`../approved` next to that project. Save this as `../approved/selection.json`
after reviewing the [pinned files](https://github.com/moonrockz/mission-control/tree/3995fcf714abedf97320c4a89f2c3d3bf4e7134b/standards/governance).

```json
{
  "format": 2,
  "roots": ["moonrockz/governance@2.0.0"],
  "sources": [{
    "id": "moonrockz/governance@2.0.0",
    "directory": "standards/governance",
    "sha256": "c31b11ca767e47f85a9b1373500c9fa915b52c9498c96b82c4e54072635d710e",
    "source": {
      "Git": {
        "location": "https://github.com/moonrockz/mission-control.git",
        "commit": "3995fcf714abedf97320c4a89f2c3d3bf4e7134b"
      }
    }
  }]
}
```

Run these commands in the project with Git on your search path.

```sh
mission-control-tools standards install --selection ../approved
mission-control-tools standards check
```

Look for the commit, folder and bundle digest in the output. You can also
use a repository under `../approved` with a relative `location`. Git reads
the committed files. To check a tag, add `"tag": "v1"` beside the full
commit for that tag. If the tag moves, the next update fails.

#### Switch to a packaged copy

Copy [rules.jar](../../tests/tools-bundle-acceptance/fixtures/rules.jar)
into `../approved`. Keep the same bundle digest. Change `directory` to
`META-INF/standards/governance` and replace the value of `source` with
this object.

```json
{
  "Maven": {
    "location": "rules.jar",
    "sha256": "ae159c1258f1b777047c46afd074a243b9d1c762924b16fcb2bdac073e735263"
  }
}
```

```sh
mission-control-tools standards update --selection ../approved
mission-control-tools standards check
```

The report now names the JAR and its checksum. The final digest stays the
same. Use the same steps with the other [sample packages](../../tests/tools-bundle-acceptance/fixtures/).
Replace `Maven` with the source name and use the matching file and checksum.

| Source | Location | Directory | Package SHA-256 |
| --- | --- | --- | --- |
| `Zip` | `rules.zip` | `governance` | `bc01ace0890391c8779803cad3fbfe8d2f6311e98855c0972a8e65d546a55c32` |
| `TarGz` | `rules.tar.gz` | `governance` | `c9597a6003f611d5e9806c12b8fa9f518987e357ad8fde4ec5695ddd3c0677f3` |
| `Npm` | `governance-2.0.0.tgz` | `package/governance` | `6cfb358f1a9768967fbdbb6ee028eb46d1d53629ae2deb8acb91908354cd881c` |

For a public download, put curl on your search path and use the exact
HTTPS file address. For `GitHub`, use a ZIP or tar.gz release asset at
`https://github.com/OWNER/REPO/releases/download/TAG/FILE`. Substitute
the publisher's actual values. Omit credentials, queries and fragments.
The installer reads package data directly. No registry lookup, Java or
npm installation is required. A repeat install or check works offline.

### `factory` command group

The `factory` group has two kinds of subcommands. `install` and `check` are bundle verbs: they act on
the files of the factory bundle (see [Install the factory skills](#install-the-factory-skills)). The
other subcommands are ledger subcommands: they act on the events of one change.

| Property | Bundle verbs (`install`, `check`) | Ledger subcommands (`open`, `brief`, …) |
| --- | --- | --- |
| Acts on | Files of the factory bundle | Events of one change |
| Positional argument | None (exit 2) | The change identifier |
| Repository | `--repo <path>` | `--repo <path>` |
| Storage options | Refused (exit 2) | `--storage`, `--branch`, `--store-path` |
| Opens the ledger store | Never | Yes |

The subcommand is always the first word after `factory`, so `factory open install` opens the ledger
of a change with the name `install`. `mission-control-tools factory help` lists the two kinds in two
sections.

The ledger subcommands manage the event-sourced situation and verification ledger. By default
(`--storage branch`), each change uses a per-change `SingleLog` JSONL log
(`changes/<change-id>/events.jsonl`) anchored in an orphan `factory-ledger` worktree once per clone
under `git-common-dir` without modifying any working branch `HEAD` or running repository product hooks.
`--storage journal` (native binaries only; `wasm` builds fail closed with `AdapterUnavailable`) writes
quarterly `factory/<YYYY>-q<1..4>` streams to the consolidated `__mission-control__` orphan branch via
`moonrockz/eventing-git@0.6.1` under the non-governance quota without creating a worktree.
`--storage local` (default `.dev/factory`) and `--storage in-tree` (default `.factory`) support
offline/fork and tracked-directory layouts.

Subcommands: `open`, `close`, `record-review`, `authorize-review`, `close-finding`, `record-evidence`,
`open-situation`, `record-attempt`, `escalate-situation`, `resolve-situation`, `record-exception`,
`invalidate-exception`, `can-attempt`, `brief`, `summary`, `health`, `sync`, and `migrate`. Run
`mission-control-tools factory help` for full usage, or read the
[Factory situation ledger guide](../../docs/guides/factory-ledger.md) and
[Consolidated state store guide](../../docs/guides/state-store.md) for a complete walkthrough.

```shell
# Open a change ledger and record fresh evidence
mission-control-tools factory open add-widget --base-branch main --require-check test
mission-control-tools factory record-evidence add-widget \
  --evidence-id ev-1 --check test --kind structural --revision abc1234 --outcome passed --command "moon test"

# Inspect status or synchronize the orphan branch with origin
mission-control-tools factory brief add-widget --json
mission-control-tools factory sync --remote origin

# Use consolidated __mission-control__ journal storage (native binary, zero worktree)
mission-control-tools factory health --storage journal --json
mission-control-tools factory sync --storage journal --json

# Verify and migrate legacy factory-ledger streams onto __mission-control__ (idempotent, non-destructive)
mission-control-tools factory migrate --from-branch factory-ledger --to-branch __mission-control__ --json
```

Common storage options accepted by all `factory` subcommands except `converge`:

- `--repo <path>` — Target repository root (defaults to the current directory).
- `--storage branch|journal|local|in-tree` — Storage layout (default `branch`).
- `--branch <name>` — Orphan branch name in `branch` mode (default `factory-ledger`) or `journal` mode (default `__mission-control__`).
- `--store-path <path>` — Store directory override in `local` or `in-tree` mode.
- `--json` — Machine-readable JSON output on read commands, `sync`, and `migrate`.

To restrict owner authorizations (`authorize-review`, `resolve-situation --waived-by`,
`record-exception`, and `invalidate-exception --reason revoked`), add
`.config/factory-owners.json` with `{"owners": ["alice", "bob"]}` to the repository root.

### `factory converge`

`factory converge` tells you, from the facts of Git, if the work of a branch moves toward delivery or
stays in requirements. The `delivery-manager` agent reads its report at each delivery checkpoint (see
`.agents/skills/delivery-manager/SKILL.md`).

```shell
mission-control-tools factory converge --base origin/main
mission-control-tools factory converge --base origin/main --json
```

In Mission Control, which runs the tools from source, use `mise run factory -- converge --base origin/main`.

It reads the Git repository of the current folder and nothing else. It does not use the ledger, the
`factory-ledger` branch or `.config/factory-owners.json`, and it takes no storage option. It starts no
program other than `git`, so it needs no MoonBit toolchain.

| Option | Default | Meaning |
| --- | --- | --- |
| `--base <ref>` | `origin/main` | The base reference. Fetch it first: an old base counts the commits that the branch merged from it |
| `--max-lines <n>` | `2000` | The line budget: requirement lines after the last delivery commit |
| `--max-commits <n>` | `5` | The commit budget: commits after the last delivery commit |
| `--json` | Off | One JSON line in place of the text report |

Each option can come one time. A budget is a whole number above zero.

The command reads each commit that is not a merge commit, from the merge base of `HEAD` and the base to
`HEAD`. A file under `openspec/changes/` is a requirement file. Each other file is a delivery file. A
delivery commit adds or removes a line of a delivery file, or changes a binary delivery file or a
submodule. Line counts are the lines that the commits add.

The text report, for a branch with two requirement commits:

```text
factory converge: base origin/campaign/x/integration
commits: 2
requirement lines: 1540
delivery lines: 0
commits after the last delivery commit: 2
requirement lines after the last delivery commit: 1540
tasks of add-codec: 2 ticked, 6 open
```

The `tasks of` lines give the ticked and open tasks of the `tasks.md` file at `HEAD` of each change that
the branch changes, in the order of their names. Each exceeded budget is one line on standard error:

```text
mission-control-tools factory: line budget exceeded: 3698 requirement lines after the last delivery commit, budget 2000
mission-control-tools factory: commit budget exceeded: 6 commits after the last delivery commit, budget 5
```

With `--json`, standard output is one line with one JSON object, and standard error has no budget line:

```json
{"tool":"mission-control-tools","version":"0.3.0","command":"factory converge","base":"origin/campaign/x/integration","ok":false,"commits":2,"requirement_lines":1540,"delivery_lines":0,"commits_after_last_delivery":2,"requirement_lines_after_last_delivery":1540,"tasks":[{"change":"add-codec","ticked":2,"open":6}],"budgets":{"lines":1000,"commits":5},"exceeded":[{"LineBudget":{"lines":1540,"budget":1000}}]}
```

| Key | JSON type | Value |
| --- | --- | --- |
| `tool` | string | `mission-control-tools` |
| `version` | string | The version of the binary |
| `command` | string | `factory converge` |
| `base` | string | The base reference of the run |
| `ok` | boolean | `true` only when `exceeded` is empty |
| `commits` | whole number | The commits after the merge base |
| `requirement_lines` | whole number | The lines added to requirement files |
| `delivery_lines` | whole number | The lines added to delivery files |
| `commits_after_last_delivery` | whole number | The commits after the last delivery commit |
| `requirement_lines_after_last_delivery` | whole number | The requirement lines after the last delivery commit |
| `tasks` | array of `{"change", "ticked", "open"}` | One object for each changed change with a `tasks.md` file, in the order of the names; `[]` when none |
| `budgets` | object `{"lines", "commits"}` | The budgets of the run |
| `exceeded` | array | The exceeded budgets, `LineBudget` before `CommitBudget`; `[]` when the run is in budget |

The keys come in the order of the table. An exceeded budget is an object with its name as its one key:
`{"LineBudget":{"lines":1540,"budget":1000}}` or `{"CommitBudget":{"commits":6,"budget":5}}`. A later
version can add a key. A release that removes or renames a key, or changes its type, is a breaking change
in the changelog.

Exit codes: 0 when the branch is in budget, 1 when a budget is exceeded or Git fails, and 2 for a usage
error, before Git starts. A Git error, such as an unknown base or a branch without a merge base, prints
the error of Git on standard error and nothing on standard output, also with `--json`.

The settings of Git do not change the report: the command gives Git the options that fix its output,
turns off the attribute file of the user (`core.attributesFile`) and of the system, and reads `tasks.md`
from the commit. The attribute files of the repository stay in effect: a committed `.gitattributes` and
`.git/info/attributes`. A `*.md binary` line there makes the requirement files binary, so the report
counts 0 requirement lines for them.

| Command | What it does | Writes files |
|---------|--------------|--------------|
| `openspec check` | Compares each managed file with its digest in `openspec/extensions.lock.json`, and checks that `openspec/config.yaml` selects the schema of the lock. The result does not depend on the tool version. This is what `scripts/openspec-ext.mbtx check` did. | No |
| `openspec check --bundle` | Does the snapshot check, then checks that the lock records this tool and version, and that each managed file is the file in this binary. Use it in `openspec:check`, so that a version bump without `install` fails. | No |
| `openspec install` | Installs or updates the schema, the templates, `LICENSE` and `NOTICE`, selects the schema in the config, and writes the lock. `--schema html-design` or `--schema moonrockz-design` selects the schema; see [Schema of an install](#schema-of-an-install). It refuses a local edit before it writes anything. It deletes the retired script copy when it is not edited. | Yes |
| `openspec setup` | Does the snapshot check, requires OpenSpec 1.14.3, 1.16.x, 2.2.x or 2.3.x, and runs `openspec init` for the core profile with a temporary configuration directory. For OpenSpec 2 it adds `--scope project`, so the skills stay in the repository. Your global OpenSpec settings do not change. It does not install. | Agent skills |

Exit codes: 0 for success, 1 for a failure and 2 for a usage error. A usage error, such as
`unknown schema 'spec-driven'`, stops before any file is read.

### `port` command group

The `port` group tracks cross-language port campaigns through a committed **port manifest** at
`openspec/port.yaml` (`format: 1`). It validates the **source pin**, **capability parity** map, and
target `openspec/specs/<target>/spec.md` files, reports parity counts in text or `--json`, and detects
upstream **source drift** under `openspec/specs/` without requiring MoonBit or network access.

```shell
mission-control-tools port status
mission-control-tools port status --json
mission-control-tools port check --source .dev/ref/eventing
mission-control-tools port check --source .dev/ref/eventing --compare origin/main --json
```

#### Port manifest schema (`openspec/port.yaml`)

```yaml
format: 1
source:
  repository: https://github.com/moonrockz/eventing
  tag: v0.5.0
  commit: 1b9a565a75929469951b1a0e41ad7e5273023b37
capabilities:
  - source: event-primitives
    target: event-primitives
    status: ported
    wave: A
    modules:
      - eventing-core
    note: Mapped to eventing-core.
  - source: storage/jsonl
    target: storage/jsonl
    status: partial
    wave: B
    modules:
      - eventing-store
      - eventing-jsonl
    note: Compaction pending.
  - source: sqlite-event-store
    status: not-started
  - source: moonbit-native-ffi
    status: out-of-scope
    note: MoonBit-only native binding.
```

Schema rules (`format: 1`):

- `format` must be integer `1`.
- `source` requires `repository` (non-empty single-line string) and `commit` (40- or 64-character
  lowercase hexadecimal SHA; branch names and short SHAs are rejected). `tag` is optional.
- Every string field (`repository`, `tag`, `commit`, `source`, `target`, `status`, `note`, `wave`,
  and each `modules` item) must be a YAML string scalar; quote numeric or boolean-like values such as
  `tag: "1.0"`.
- `capabilities` entries must have unique `source` capability paths under `openspec/specs/` (flat or
  nested such as `storage/jsonl`). Multiple `source` capabilities may map to the same `target`
  capability (many-to-one consolidation).
- Allowed `status` values:
  - `not-started` — `target` optional, `note` optional
  - `in-progress` — `target` optional, `note` optional
  - `ported` — `target` required (`openspec/specs/<target>/spec.md` must exist as a regular non-symlink file), `note` optional
  - `partial` — `target` required (`openspec/specs/<target>/spec.md` must exist as a regular non-symlink file), non-empty `note` required
  - `out-of-scope` — `target` optional, non-empty `note` required
- Optional `wave` (non-empty single-line string) and `modules` (non-empty list of non-empty strings)
  keep `openspec/port.yaml` as the single source of truth so `PORTING.md` does not duplicate a second
  hand-maintained capability table.
- Unknown keys at the top level, under `source`, or in any capability entry fail with exit code `1`.

#### Subcommands and options

| Command | Options | Behavior |
| --- | --- | --- |
| `port help` | none | Print usage for `port status` and `port check` and exit `0`. |
| `port status` | `[--repo PATH] [--manifest PATH] [--json]` | Offline check: parse the manifest, verify `openspec/specs/<target>/spec.md` for every `ported` and `partial` entry, and print parity counts. Needs no source clone. |
| `port check` | `--source PATH [--compare REV] [--repo PATH] [--manifest PATH] [--json]` | Run all `port status` checks, verify `--source PATH` is a Git repository root containing `source.commit`, require every pinned source capability to be mapped (and no unknown source capability listed), and optionally detect source drift between `source.commit` and `REV`. |

Pass an upstream branch ref such as `--compare origin/main` (after fetching), not a pin-checked-out
`HEAD`. When `--compare` resolves to `source.commit` itself, `port check` exits `0` and prints a note
reminding you that the compared commit equals the source pin. When `--compare` resolves to a commit
older than or unrelated to `source.commit`, `port check` fails with exit code `1`.

#### JSON output and exit codes

With `--json`, `port status` and `port check` print one compact JSON line with keys in fixed order:
`tool`, `version`, `command` (`"port status"` or `"port check"`), `repository`, `manifest`, `ok`,
`source` (`{"repository", "tag", "commit"}`), `compare` (`{"ref", "commit", "equals_pin"}` or `null`),
`counts` (`{"total", "ported", "partial", "in_progress", "not_started", "out_of_scope"}`),
`capabilities` (sorted by `source`), `drift` (sorted by `capability`, each `{"capability", "change"}`
with `"added"`, `"modified"`, or `"deleted"`), and `problems` (sorted by `code` then `capability`).
The exact problem codes are `missing-target-spec`, `source-drift`, `unknown-source-capability`, and
`unmapped-source-capability`.

Exit codes:

- `0` when all checks pass (and zero drift when `--compare` is given).
- `1` when a target spec is missing, a source capability is unmapped or unknown, source drift is
  detected, or an I/O, YAML schema, symlink, or Git error occurs. When an I/O, schema, symlink, or
  Git error prevents building a report, `--json` writes nothing to standard output and prints
  `mission-control-tools port: <error>` to standard error.
- `2` for a usage error before any file or Git read (missing `--source` on `port check`, `--compare`
  starting with `-`, escaping `--manifest`, unknown/repeated/missing options, or extra arguments).

`port check` resolves `git` from absolute `PATH` directories only, strips repository-local `GIT_*`
environment variables (such as caller `GIT_DIR`), sets `GIT_ATTR_NOSYSTEM=1` and
`GIT_CONFIG_NOSYSTEM=1`, passes `--no-replace-objects` and deterministic `-c` overrides with `-z`,
refuses symbolic links on the manifest and target specs, and never runs network commands.

#### CI dual-checkout drift detection

In CI, check out the upstream source repository with `fetch-depth: 0` alongside your port repository
and compare against `origin/main`:

```yaml
- uses: actions/checkout@v4
- uses: actions/checkout@v4
  with:
    repository: moonrockz/eventing
    path: .dev/ref/eventing
    fetch-depth: 0
- run: mission-control-tools port check --source .dev/ref/eventing --compare origin/main
```

### Schema of an install

`openspec install` selects the first schema of this list:

1. The schema of `--schema`.
2. The schema that `openspec/extensions.lock.json` names.
3. The schema that `openspec/config.yaml` selects, when it is `html-design` or `moonrockz-design`.
4. `html-design`.

So an update needs no option: `openspec install` keeps the installed schema. When the lock names one
schema and `--schema` names the other, the install stops before it writes a file:

```text
openspec-ext: Lock records html-design; this install selects moonrockz-design. Remove openspec/extensions.lock.json and the files of html-design first to change the schema.
```

`openspec check` and `openspec setup` check the schema that the lock names. When there is no lock, or
the lock is not a supported lock, they check the schema that the config selects when it is
`html-design` or `moonrockz-design`, and else `html-design`.

### Messages

Success lines are `<schema> snapshot: OK` (check and setup) and
`<schema>: OK (mission-control-tools X.Y.Z)` (install), for example `moonrockz-design snapshot: OK`.
Each problem is one line on standard error, after `openspec-ext: `. The texts of `html-design` are
the texts of the old script:

```text
openspec-ext: Unsupported extension lock
openspec-ext: Unexpected extension file set
openspec-ext: Missing digest: <path>
openspec-ext: Extension drift: <path>
openspec-ext: Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.
openspec-ext: Default schema must be <schema>
openspec-ext: Missing file: <path>
openspec-ext: Extension lock format 1 is from the bundled script. Run mission-control-tools openspec install.
openspec-ext: Extension lock records mission-control-tools 0.1.0; this is mission-control-tools 0.2.0. Run mission-control-tools openspec install.
openspec-ext: Bundle drift: <path> differs from mission-control-tools 0.2.0
openspec-ext: Refusing symlink path: <path>
openspec-ext: Cannot inspect <path>: <reason>
```

An install stops before it writes a file when one of these is true. The message tells you what to do:

```text
openspec-ext: Local or unmanaged file: <path>. Review and move it aside before installing.
openspec-ext: Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.
openspec-ext: Edited retired file: <path>. Review it and remove it before installing.
openspec-ext: Lock records <path>, which mission-control-tools X.Y.Z does not manage. Restore the lock from version control or use the tool version that the lock records.
openspec-ext: Unsupported extension lock (<reason>); restore it from version control
openspec-ext: Refusing symlink destination: <path>
openspec-ext: Cannot inspect <path>: <reason>
```

A path in a symlink or cannot-inspect message is the full path. A lock key that is not a path in the
repository, such as `../secret.txt`, makes the lock unsupported. The tools CLI then reads and writes no
file at that key.

The script printed the same texts inside `Failure(<file>:<line> FAILED: …)`. The binary prints the text
only, and it reports every problem, not only the first.

With `--json`, `check` prints one JSON object on standard output, and the exit code is the same:

```json
{"tool":"mission-control-tools","version":"0.1.0","command":"openspec check","level":"bundle","repository":"/work/repo","ok":false,"problems":[{"code":"drift","path":"openspec/schemas/html-design/templates/design.html","message":"Extension drift: openspec/schemas/html-design/templates/design.html"}]}
```

The problem codes are `missing-file`, `unsupported-lock`, `legacy-lock`, `file-set`, `missing-digest`,
`drift`, `line-endings`, `schema`, `tool-version` and `bundle-drift`. `version --json` prints the names of
the bundles in the binary in `"bundles"`. `"bundle"` stays `html-design` for the readers of version
0.2.0:

```json
{"tool":"mission-control-tools","version":"0.3.0","bundle":"html-design","bundles":["html-design","moonrockz-design","factory"]}
```

## The lock

`openspec/extensions.lock.json` has format 2. It records the installed schema in `extension`, the tool
and the tool version that wrote it, and the SHA-256 of each of the seven managed files. This is the
lock of `html-design`:

```json
{
  "format": 2,
  "extension": "html-design",
  "tool": "moonrockz/mission-control-tools",
  "version": "0.1.0",
  "files": {
    "openspec/schemas/html-design/schema.yaml": "…",
    "openspec/schemas/html-design/templates/proposal.md": "…",
    "openspec/schemas/html-design/templates/spec.md": "…",
    "openspec/schemas/html-design/templates/design.html": "…",
    "openspec/schemas/html-design/templates/tasks.md": "…",
    "openspec/schemas/html-design/NOTICE": "…",
    "openspec/schemas/html-design/LICENSE": "…"
  }
}
```

The lock of `moonrockz-design` has `"extension": "moonrockz-design"` and the seven files under
`openspec/schemas/moonrockz-design/`, sorted by path. The files of `html-design` keep the order of
version 0.2.0, so that an update changes only the version in its lock.

The managed files stay in your repository, because OpenSpec reads them. The version in the lock and the
version in your mise entry are the same after `install`; `check --bundle` fails when they differ.

The managed files are compared byte for byte. On Windows, keep LF line endings for them, with the line
of your schema in `.gitattributes`:

```text
openspec/schemas/moonrockz-design/** text eol=lf
openspec/schemas/html-design/** text eol=lf
```

When a managed file has CRLF line endings and is otherwise correct, `check` reports `line-endings` in
place of `drift`, and `install` stops with the same text.

## Migrate from scripts/openspec-ext.mbtx

Do these steps in one pull request.

1. Add the mise entry above to `.config/mise/config.toml`. Run `mise install`, then
   `mission-control-tools version`.
2. Run `mission-control-tools openspec install`. It keeps the schema files, writes the format 2 lock, and
   deletes `scripts/openspec-ext.mbtx` and `scripts/features/openspec_ext.feature` when they have the
   digests of your old lock. If you edited the script, install stops with
   `Edited retired file: scripts/openspec-ext.mbtx. Review it and remove it before installing.` and
   changes nothing. Move your change into your own task, delete the file and run install again.
3. Point the OpenSpec tasks at the binary, and remove the script test task:

   ```toml
   [tasks."openspec:check"]
   description = "Check the shared OpenSpec workflow"
   run = "mission-control-tools openspec check --bundle"

   [tasks."openspec:setup"]
   description = "Set up the shared OpenSpec workflow"
   run = "mission-control-tools openspec setup"

   [tasks."openspec:validate"]
   description = "Validate the shared OpenSpec workflow"
   run = ["openspec schema validate html-design", "openspec validate --all --strict"]

   [tasks."openspec:verify"]
   description = "Verify the shared OpenSpec workflow"
   run = ["mise run openspec:check", "mise run openspec:validate"]
   ```

   Delete `openspec:test` and the `moon update` step that ran only for the script. Remove the script from
   any task that runs the tests of `scripts/*.mbtx`, and remove `moonrockz/moonspec` and
   `moonrockz/expect` if only the script used them. Remove `scripts/openspec-ext.mbtx` and
   `scripts/features/openspec_ext.feature` from CI path filters, and change documentation that tells
   readers to run the script or `moon run apps/openspec-ext/cmd`.
4. Run `mise run openspec:verify`. Commit the mise file, the lock and the two deletions.

To roll back, revert the pull request. The old lock and the script come back with it.

## Install the Markdown schema

Mission Control uses the `moonrockz-design` schema. Its designs are Markdown files. In the root of your
repository, after you add the mise entry above:

```shell
mission-control-tools openspec install --schema moonrockz-design
mission-control-tools openspec check --bundle
openspec schema validate moonrockz-design
```

The install writes the seven schema files, selects `schema: moonrockz-design` in `openspec/config.yaml`
and keeps your other project settings, and writes the lock. Add
`openspec/schemas/moonrockz-design/** text eol=lf` to `.gitattributes`, and use
`mission-control-tools openspec check --bundle` in your `openspec:check` task. Later updates need no
option: change the version in your mise entry and run `mission-control-tools openspec install`.

Use OpenSpec 2.3.0 for the same setup as Mission Control. Existing changes keep the schema recorded in
their `.openspec.yaml` files.

If you already extracted `moonrockz-design.zip` of the same tools version, the install keeps those
files, because they have the bytes of the bundle, and writes the lock. If you edited a file of the copy,
the install stops with the local-file message and writes nothing.

### Without the tools CLI

The download works with the OpenSpec CLI alone, but nothing then checks the files for drift.

1. Download `moonrockz-design.zip` from the [tools release](https://github.com/moonrockz/mission-control/releases/tag/tools-v0.2.0).
2. Extract it into `openspec/schemas/` in your repository. The resulting file is `openspec/schemas/moonrockz-design/schema.yaml`.
3. Set `schema: moonrockz-design` in `openspec/config.yaml`. Keep your other project settings.
4. Run `openspec schema validate moonrockz-design`. New changes use the Markdown design template.

## Install the factory skills

The factory bundle ships the thirteen portable skills of the Mission Control software factory:

- `mission-control` — consumer entry skill (commands, managed files, OpenSpec setup, factory flow links, ledger, domain dictionary).
- `test-director` — verification modes (`Strict`, `Focused`, `Rapid Prototyping`), non-negotiable invariants, graduation checklists, and contract/proof discipline.
- `code-review` — language-neutral DMMF, purity, immutability, testing, cross-platform, scarce-runner, and domain-term review checklist.
- `adversarial-review` — independent evidence-based review method for proposals, formats, security boundaries, and platform claims.
- `performance-auditor` — measurement-first bottleneck hunting, tuning, and graded (`0–100`, `A`–`F`) performance health auditing.
- `performance-reviewer` — independent, read-only performance review weighing performance needs against module/project design principles by degrees (`0–100`, `A`–`F`).
- `ui-ux-auditor` and `ui-ux-reviewer` check how people read and operate the interface.
- `product-auditor` and `product-reviewer` follow the person from the original need to the delivered result.
- `continuous-improvement` connects feedback, owner decisions, handoffs and individual return checks.
- `delivery-manager` — checkpoint-driven delivery convergence method using `mission-control-tools factory converge`.
- `domain-language` — project data dictionary workflow using `mission-control dictionary` (`mission-control >= 0.15.0`).

The twelve shared method skills name commands only by **role** (such as `format`, `type-check`, `unit-tests`, `full-check`) and contain no MoonBit commands. A **language profile** installed at `.agents/factory/profile.md` maps each role to concrete commands and language review rules, and an optional consumer-owned `.agents/factory/local.md` holds repository-specific test catalogs, benchmark harnesses, extra CI gates, and local overrides. `factory install` also installs `.agents/factory/SOFTWARE_FACTORY.template.md`, a managed starter skeleton you can copy to your own unlocked `SOFTWARE_FACTORY.md`.

Each skill has its canonical files under `.agents/skills/<skill>/`. Each agent tool that does not read `.agents/skills/` also gets a short wrapper that points to the canonical `SKILL.md`. In the root of your repository:

```shell
mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo
mission-control-tools factory check --bundle
```

`--agents` takes agent ids joined with commas, or `all`:

| Agent id | Agent tool | Wrapper of the skill `<skill>` |
| --- | --- | --- |
| `claude` | Claude Code | `.claude/skills/<skill>/SKILL.md` |
| `codex` | Codex | none: Codex reads `.agents/skills/` |
| `cursor` | Cursor | `.cursor/skills/<skill>/SKILL.md` |
| `github-copilot` | GitHub Copilot | `.github/skills/<skill>/SKILL.md` |
| `gemini` | Gemini CLI | `.gemini/skills/<skill>/SKILL.md` |
| `grok` | Grok Build | `.grok/skills/<skill>/SKILL.md` |
| `opencode` | OpenCode | `.opencode/skills/<skill>/SKILL.md` |
| `antigravity` | Antigravity | none: Antigravity reads `.agents/skills/` |
| `muse` | Muse | none: Muse reads `.agents/skills/` |

`--profile` selects the language profile:

| Profile id | Installed `.agents/factory/profile.md` | Use it for |
| --- | --- | --- |
| `moonbit` | Managed MoonBit + `mise` profile (`wasm`, `wasm-gc`, `js`, `native`, `.mbtx`, `declare`/`moon prove`) | MoonBit repositories |
| `scala3-sbt-kyo` | Managed Scala 3 + sbt 2 + `kyo-test` + `scalafmt` + Kyo profile (JVM, Scala.js, Scala Native) | Scala 3 / Kyo repositories |
| `custom` | None (omitted and unlocked; you author and own `.agents/factory/profile.md`) | Any other language or custom toolchain |

The first install needs both `--agents` and `--profile`. Without `--agents`, the install stops with
`The first factory install needs --agents, for example --agents claude,codex or --agents all.` Without
`--profile` (on a fresh install or when upgrading a `0.3.0` lock that has no `"profile"` key), the install
stops with `Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom.`
A later install without `--agents` or `--profile` keeps the selection recorded in the lock, so a routine
update is `mission-control-tools factory install` after you bump the version in your mise entry. An install
with a smaller `--agents` selection deletes the unedited wrappers of dropped agent tools. An unknown agent
id (`unknown agent '<id>'`), malformed agent list (`invalid agent list '<value>'`), unknown profile id
(`unknown profile '<id>'`), or `--profile` passed to `factory check` (`unknown option '--profile'`) stops
with exit code 2 before reading any file.

### Custom profile format (`--profile custom`)

When you select `--profile custom`, author your own `.agents/factory/profile.md` (unlocked by the bundle)
using the six-section contract expected by the core skills:

1. `# Factory language profile: <id>`
2. `## Command roles` — Markdown table mapping all 14 standard roles (`format`, `format-check`, `type-check`, `lint`, `validate`, `unit-tests`, `filtered-tests`, `property-laws`, `acceptance-tests`, `build`, `full-check`, `wave-gate`, `clean-build`, `contracts-and-proofs`) to concrete commands or `n/a`.
3. `## Targets and build rules` — supported targets, warning flags, and target-restriction rules.
4. `## Suites and test invariants` — test framework, zero-test failure rules, property-based laws, and isolation rules.
5. `## File kinds and formatting` — source/build file kinds and pre-commit formatting rules.
6. `## Language review checklist` — language-specific additions to `.agents/skills/code-review/SKILL.md`.

### Switching between named profiles and `custom`

- **Named profile to `custom` (unedited `profile.md`):** Run `mission-control-tools factory install --profile custom`. The install deletes `.agents/factory/profile.md`, removes it from `.config/factory.lock.json`, and records `"profile": ["custom"]`. You can then write your own `.agents/factory/profile.md`.
- **Named profile to `custom` (locally edited `profile.md`):** `factory install --profile custom` refuses with `Edited retired file: .agents/factory/profile.md`. Move `.agents/factory/profile.md` aside, run `mission-control-tools factory install --profile custom`, and then move your edited file back to `.agents/factory/profile.md`.
- **`custom` back to a named profile:** If you created a consumer-written `.agents/factory/profile.md`, move it aside first (otherwise `factory install` refuses it as a local unmanaged file), then run `mission-control-tools factory install --profile <id>`.

### Line endings (`.gitattributes`)

Add the line-ending rules for `.agents/skills/**`, `.agents/factory/**`, and your selected agent wrapper folders to `.gitattributes` before committing the managed files:

```text
.agents/skills/** text eol=lf
.agents/factory/** text eol=lf
.claude/skills/** text eol=lf
.cursor/skills/** text eol=lf
.github/skills/** text eol=lf
.gemini/skills/** text eol=lf
.grok/skills/** text eol=lf
.opencode/skills/** text eol=lf
```

### Migrate from hand copies or upgrade from `0.3.0`

**Adopting in a repository with hand-copied skills (no factory lock yet):**

1. Move repository-specific module lists, task commands, and CI overrides into `AGENTS.md` and optional `.agents/factory/local.md`.
2. Remove the hand-copied skills under `.agents/skills/` (`mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, `continuous-improvement`) AND remove any per-tool symlinks (for example, `.claude/skills/<skill>`) so the symlink guard does not refuse the install.
3. Pin `mission-control-tools` in `.config/mise/config.toml` (and main `mission-control >= 0.15.0` if adopting `mission-control dictionary`), then run `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo`.
4. Add the `.gitattributes` lines above, commit the managed files and `.config/factory.lock.json`, and add `mission-control-tools factory check --bundle` to CI.

**Upgrading an existing `0.3.0` factory lock:**

1. Bump `mission-control-tools` in `.config/mise/config.toml` and run `mise install`.
2. If the repository also keeps hand-copied skills (`test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, `continuous-improvement`) next to the `0.3.0` lock, move any local rules into `.agents/factory/local.md` and remove those hand copies and any per-tool symlinks first (otherwise `factory install` stops with a local-file or symlink refusal before writing).
3. Run `mission-control-tools factory install --profile <id>` once (for example, `--profile scala3-sbt-kyo`, `--profile moonbit`, or `--profile custom`). Your recorded `--agents` list is preserved automatically, all thirteen skills plus `.agents/factory/SOFTWARE_FACTORY.template.md` (and `.agents/factory/profile.md` for named profiles) are installed, and `.config/factory.lock.json` records `"profile": ["<id>"]`.
4. Run `mission-control-tools factory check --bundle`.

To roll back, remove the installed files and `.config/factory.lock.json`, or revert the pull request.

### The factory lock

`factory install` writes `.config/factory.lock.json`. It records the tool, the version, the selection
(`"agents"` and one-element `"profile"` list), and the SHA-256 of each managed file:

```json
{
  "format": 1,
  "bundle": "factory",
  "tool": "moonrockz/mission-control-tools",
  "version": "0.4.0",
  "selection": {
    "agents": ["claude", "codex"],
    "profile": ["scala3-sbt-kyo"]
  },
  "files": {
    ".agents/factory/SOFTWARE_FACTORY.template.md": "…",
    ".agents/factory/profile.md": "…",
    ".agents/skills/adversarial-review/SKILL.md": "…",
    ".agents/skills/code-review/SKILL.md": "…",
    ".agents/skills/delivery-manager/SKILL.md": "…",
    ".agents/skills/domain-language/SKILL.md": "…",
    ".agents/skills/mission-control/SKILL.md": "…",
    ".agents/skills/test-director/SKILL.md": "…",
    ".claude/skills/mission-control/SKILL.md": "…"
  }
}
```

The agent ids are recorded in table order regardless of `--agents` order. A later release can add
a skill, a file, an agent id, a profile id, or a selection key without a new format. An install stops
when the lock has a selection key, agent id, or profile id that the binary does not know, before it reads
a managed file:

```text
mission-control-tools factory: Factory lock selects tier, which mission-control-tools 0.4.0 does not know. Use the tool version that the lock records.
mission-control-tools factory: Factory lock selects agent zed, which mission-control-tools 0.4.0 does not know. Use the tool version that the lock records.
mission-control-tools factory: Factory lock selects profile rust-cargo, which mission-control-tools 0.4.0 does not know. Use the tool version that the lock records.
```

The install has the safety rules of `openspec install`: it refuses a local edit, a CRLF copy, an
edited retired file, a symbolic link and a path that it cannot inspect before it writes a file, and it
writes the lock last.

### Factory check levels

`factory check` compares each file that the lock records, in path order, with its digest. It does not
compare the file set, the selection or the bytes with the binary, so it passes for a lock of an older
or a newer tool version when nothing is edited. Success is `factory snapshot: OK`.

`factory check --bundle` also compares the tool version of the lock with the binary:

- When they are the same, it also reports a file set that is different from the bundle for the
  recorded selection, and a file that differs from the bundle in the binary. A selection key, agent id,
  or profile id that the binary does not know — or a same-version lock that omits `"profile"` or records
  zero or multiple values in `"profile"` — reports `Unsupported factory lock` without reading managed files.
- When they are different (for example, checking a `0.3.0` lock without `"profile"` with a `0.4.0` binary),
  it reports the tool-version line first and then only the problems of the snapshot check. Run
  `mission-control-tools factory install` (passing `--profile <id>` on a `0.3.0` -> `0.4.0` upgrade) to
  update the files to your version.

Each problem is one line on standard error, after `mission-control-tools factory: `, in the order
lock, then files by path:

```text
mission-control-tools factory: Missing file: <path>
mission-control-tools factory: Unsupported factory lock
mission-control-tools factory: Unexpected factory file set
mission-control-tools factory: Drift: <path>
mission-control-tools factory: Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.
mission-control-tools factory: Factory lock records mission-control-tools 0.3.0; this is mission-control-tools 0.4.0. Run mission-control-tools factory install.
mission-control-tools factory: Bundle drift: <path> differs from mission-control-tools 0.3.0
```

With `--json`, `factory check` prints one JSON object with `"command": "factory check"`, the level,
the repository, `ok` and the problems. The codes are `missing-file`, `unsupported-lock`, `file-set`,
`drift`, `line-endings`, `tool-version`, `bundle-drift` and `error`. `error` is a repository that the
check cannot read.

## For maintainers

The source is `apps/tools` (this module) and `apps/openspec-ext` (the bundle and the host I/O). From a
Mission Control checkout:

```shell
mise run openspec:check                    # checks the installed copies in tests/openspec-ext-fixtures and tests/bundle-fixtures
mise run factory:bundle:check              # checks the installed copy in tests/bundle-fixtures/factory
moon test apps/tools apps/tools/commands apps/tools/factory_bundle apps/openspec-ext apps/openspec-ext/bundle apps/openspec-ext/host tests/openspec-ext-acceptance tests/tools-bundle-acceptance tests/tools-bundle-laws --target native
```

The version is in `apps/tools/moon.mod`. It is not the workspace version. `mise run validate:versions`
checks both families. `moonx scripts/versions.mbtx set-tools X.Y.Z` changes the tools family only: the
module, the version text in `version.mbt` and its test, the release line and link tags of
`apps/openspec-ext/factory_bundle/files/skills/mission-control/SKILL.md`, and the locks in
`tests/openspec-ext-fixtures/` and `tests/bundle-fixtures/`.

To release:

1. On a branch, run `moonx scripts/versions.mbtx set-tools X.Y.Z`, `mise run tools:bundles`,
   `mise run openspec:install` and `mise run factory:bundle:install`.
2. In `apps/tools/CHANGELOG.md`, rename `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD` with a few sentences
   of highlights.
3. Before the first merge of a workflow change, or whenever you want proof, run
   `gh workflow run release-tools.yml -f dry_run=true` on main. It builds, attests and smoke checks all five
   platforms and creates no tag.
4. Open the pull request. The merge changes `apps/tools/moon.mod` or `apps/tools/CHANGELOG.md` on main, so
   `.github/workflows/release-tools.yml` runs. It releases when the section exists and the release
   `tools-vX.Y.Z` is not complete. It never marks the release as latest.
5. Run `mise run release:tools-status`.

After a transient failure, use "Re-run failed jobs". The release step uploads only the missing assets.
