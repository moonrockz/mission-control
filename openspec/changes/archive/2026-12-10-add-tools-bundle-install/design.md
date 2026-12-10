# Design

## Context

See [proposal.md](proposal.md) for the reason. This section gives only the facts of the code that set the approach.

- `apps/openspec-ext` (published as `moonrockz/openspec-ext`) has the `html-design` bundle and its rules. The root package is pure: the closed enum `BundleFile`, the lock parser `parse_lock` (format 1 and format 2), `lock_text`, `can_replace`, `retirement` and `check_snapshot`. The package `host` does the I/O: `check`, `install` (symlink guard, preflight of each file, writes, retired files, lock through `.next` and a rename) and `setup`.
- `apps/tools` (`moonrockz/mission-control-tools`, released as binaries, not published to mooncakes.io) parses the command line in `cli.mbt` and `factory_cli.mbt`, and calls `@host`. The problem prefix of the `openspec` group is `openspec-ext: `. The prefix of the `factory` group is `mission-control-tools factory: `.
- Each check of `html-design` hard-codes the schema name: `schema_is_html_design`, `configure`, `initial_config`, the success lines and the `version --json` value.
- `openspec/schemas/moonrockz-design/` has seven files. `scripts/dist.mbtx` packs the same seven files into `moonrockz-design.zip`. No code reads them as a bundle.
- The `factory` group has 15 ledger subcommands. Each takes `--repo`, the storage options and, for most, a positional change identifier.
- `scripts/smoke-tools.mbtx` runs the released binary on Linux, macOS and Windows in an isolated Git environment. The binary inherits the full `PATH` of the runner, so `moon` can be on it; `PATH=/usr/bin` occurs only in a unit test of the script. The script runs with `moonx`. The branch `ci/tools-release-smoke` changes `release-tools.yml` so that each smoke runner has MoonBit for the script: the setup action on Linux x64, `hustcer/setup-moonbit` on the other runners, and the darwin-x64 binary in Rosetta 2 on an arm64 runner.
- The root package of `moonrockz/openspec-ext` has the public enum `Problem` and the host package has the public error `InstallError`. A new variant of either changes the public API.
- `moon test <path>` tests only the package at that path, not its sub-packages (`scripts/test.mbtx`). `apps/tools` is an executable package of a module with `supported_targets = "wasm+native"`, and `tests/moon.mod` does not import `moonrockz/mission-control-tools`, which has its own version family.
- Agent skill wrappers in this repository are small files that point to `.agents/skills/<skill>/SKILL.md` (for example `.claude/skills/code-review/SKILL.md`). Codex, Antigravity and Muse read `.agents/skills/` directly (AGENTS.md, agent tables).

## Goals / Non-Goals

**Goals:**

- One engine for three bundles: `html-design`, `moonrockz-design` and `factory`.
- No change of an `html-design` message, file set or lock field in a case that the existing tests cover. The existing acceptance suite `tests/openspec-ext-acceptance` passes without an edit of its feature files. The new `html-design` results are only for new cases: a CRLF-only difference, a link or an unreadable path in a check, and a lock key that is not a managed path.
- A factory bundle that can get more skills, files and selection keys in a later release without a new lock format.
- Deterministic proof: laws and acceptance tests, not review rounds.

**Non-Goals:**

- The skill text. `add-consumer-skill` writes it.
- A merge of local edits. Install refuses; the user decides.
- A managed `.gitattributes`. The consumer owns that file.

## Decisions

The decisions follow one journey: the agent of `moonrockz/eventing-scala` adopts the released files.

1. It pins `mission-control-tools` 0.3.0 with mise.
2. It runs `mission-control-tools openspec install --schema moonrockz-design`. The repository has the files of `moonrockz-design.zip` of `tools-v0.1.4` and no lock.
3. It runs `mission-control-tools factory install --agents claude,codex`, then `factory check --bundle` in CI.
4. Later it moves the pin to 0.4.0, and `check --bundle` tells it to run install again.

#### Flow of an install

```mermaid
flowchart LR
  B["Bundle in the binary<br/>(files for the selection)"] --> P["plan_install<br/>(pure)"]
  L["Previous lock<br/>(parsed at the boundary)"] --> P
  D["Files on disk<br/>(read by the host)"] --> P
  P -- "Refusal" --> R["Message, exit 1,<br/>no write"]
  P -- "Plan" --> H["Host: writes, deletes,<br/>lock last"]
```

### ENG-1. One pure engine in `moonrockz/openspec-ext/bundle`

The engine is a new pure package `moonrockz/openspec-ext/bundle`. Its types:

| Type | Meaning |
| --- | --- |
| `BundleName` | A parsed name: `html-design`, `moonrockz-design` or `factory`. |
| `ManagedPath` | A repository-relative path with `/` between its segments. The custom constructor refuses an empty text, an empty segment (so also a `/` at the start or at the end), a segment `.` or `..`, Windows-illegal, control, bidi control, or line/paragraph separator characters (`<`, `>`, `:`, `"`, `|`, `?`, `*`, `\`, C0 `U+0000..=U+001F`, DEL `U+007F`, C1 `U+0080..=U+009F`, bidi controls `U+061C`, `U+200E`, `U+200F`, `U+202A..=U+202E`, `U+2066..=U+2069`, and separators `U+2028`, `U+2029`), segments ending with a space or a dot, Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`..`COM9`, `COM¹`..`COM³`, `LPT1`..`LPT9`, `LPT¹`..`LPT³`, bare or before the first `.`), any `.git*` segment (case-insensitive) other than `.github`, and any NTFS 8.3 short-name alias `git~<digits>` (case-insensitive, bare or before the first `.`). Each path of a bundle and each key of `files` in a lock is parsed into it once, at the boundary. |
| `ManagedFile` | A `ManagedPath` and its bytes. |
| `Bundle` | The name, the managed files of one selection in the order of the bundle (ENG-4), and the set of known paths: each path that the bundle manages for any selection in this release or managed in an earlier release. |
| `LockLayout` | Data: the lock path, the format number, the name key (`extension` or `bundle`), whether the lock has a `selection` object, the required selection keys (`agents` for the factory layout), and the file set of a snapshot check (`FixedSet` for the OpenSpec layout, `LockedFiles` for the factory layout, CHK-1). It has no message text. |
| `Selection` | Ordered key-to-values map with unique keys enforced at construction (`SelectionError::DuplicateKey`). |
| `LockTarget` | Validated `(LockLayout, Bundle, Selection)` triple that enforces layout/bundle name agreement and layout selection rules (`TargetError`), including that every written key and value is known to the layout, so `lock_text` cannot emit a lock that `read_lock` or a same-version bundle check rejects. |
| `BundleLock` | A parsed lock: the bundle name, the `Tool`, the selection (with each key and agent id that this version does not know kept as unknown) and the digests by `ManagedPath`. |
| `InstallPlan` | The files to write, the files to delete and the lock text. |
| `Refusal` | A closed union: `LocalEdit`, `LineEndings`, `EditedRetired`, `UnknownLockedPath`, `UnsupportedLock`, `UnknownSelection` (a key or an agent id), `SchemaChange`, `FirstInstallNeedsAgents`. |
| `Problem` | A closed union of check problems with structured data: a `code`, an optional `ManagedPath` and the values of the message. It has no text. Each caller formats the text: the root package of `openspec-ext` for the OpenSpec bundles (`Extension drift:`, `Unsupported extension lock`, `openspec install`), and `apps/tools` for the factory bundle (`Drift:`, `Unsupported factory lock`, `factory install`). So the engine has no factory text. |

`plan_install(target, tool, previous, current)` takes the validated `LockTarget`, the tool, the parsed previous lock and a function that gives the bytes of a path (`None` for no file). It returns `InstallPlan` or `Refusal`. `check(layout, bundle, expected, lock, file, level)` returns the problems in report order (CHK-1). Both read no file. `check_reads` derives its read list from the same lock decision as `check`, so an unsupported lock (including an unknown selection key or unknown agent at the same tool version) reads no locked file.

A lock key that does not parse into `ManagedPath` makes the whole lock unsupported: `UnsupportedLock` in an install and the `unsupported-lock` problem in a check. The engine then asks for no file at that key. The refusals that come from the lock (`UnsupportedLock`, `UnknownSelection`) come before each refusal that comes from a file.

The `host` package gets one generic `install_bundle` and one generic `check_bundle`. The existing `install`, `check` and `setup` call them for `html-design`. The public API changes are in PKG-1.

Alternatives:

- A new engine in `apps/tools`, with `openspec-ext` unchanged. Rejected: then two implementations of the same rules stay, and they can drift.
- A new published module. Rejected: it adds a module to the two publish lists for no user gain.

### ENG-2. The known paths decide a retirement

A lock is input from the repository, so the engine never deletes a path only because a lock names it. Install deletes a file only when all three are true: the previous lock records it, the bundle knows the path (`Bundle.known`), and the file has the recorded digest. A retired path with no file is a no-op, as `retirement` gives `Absent` today, so an interrupted install and a file that the user removed by hand do not stop the next install. A path in the lock that the bundle does not know gives the `UnknownLockedPath` refusal. The `html-design` retired files (`scripts/openspec-ext.mbtx` and its feature) are known paths of `html-design`, so the existing retirement stays the same.

For the factory bundle, the known paths are the canonical files and the wrappers of each agent tool for each skill of this release, plus a list `retired` of paths that an earlier release managed. A law checks that the paths of each earlier release's lock fixture are a subset of the known paths of this release.

### ENG-3. The order of the writes and the path guard

The host applies a plan in the order of `host.install` today: create directories one segment at a time (`recursive=false`, inspecting each segment, requiring existing segments to be directories, and re-checking on creation races), write each file whose bytes differ atomically through a fresh prefixed sibling temporary file (`.mc-tmp-<attempt>-<leaf>`, `CreateNew`), `file.sync()`, and `@fs.rename(..., replace=true)`, write the config when it changes (OpenSpec bundles only: updating an existing regular file in place with `TruncateExisting` to preserve POSIX mode bits, or creating a missing file atomically), delete retired files, then write the lock through `<lock>.next` (`CreateNew`), `file.sync()`, and an atomic rename. A failed write re-guards its temporary path before removing it (so cleanup never follows a symlinked parent) and leaves the managed file and previous lock intact, so a second run succeeds without `LocalEdit`.

The guard is one host function for install and check, using platform-aware path joins (`\` on Windows and for extended-length `\\?\...` roots; `/` on POSIX). It inspects each directory and the leaf of a path without following a link, runs in preflight for early diagnostics, and runs again directly before every directory segment creation, read, sibling temp-file creation, destination rename, delete, and lock commit. Reads open the file with `@fs.open(..., mode=ReadOnly)` after guarding and close the handle via `defer`; because `@fs.open` follows symbolic links (`moonbitlang/async/fs` exposes no `O_NOFOLLOW`), the pre-open `guard_path` is the symlink check. The guard fails closed: only `ENOENT` means that a part does not exist; each other error stops the command with `Cannot inspect <path>: <reason>`. A retired path that the previous lock does not record is not inspected and not read, so a linked `scripts/` folder of a consumer does not stop an install that retires nothing (the existing acceptance test of that case stays). In a check, a link gives `Refusing symlink path: <path>` and exit code 1, and the JSON report has one problem with the code `error`.

### ENG-4. The order of the files

The files of a bundle have one order, the order of the bundle. The lock text writes the files in that order, and a check reports the problems of the managed files in that order. Each new bundle (`moonrockz-design`, `factory`) is sorted by path. `html-design` keeps the order of `files()` in tools 0.2.0 (`schema.yaml`, `templates/proposal.md`, `templates/spec.md`, `templates/design.html`, `templates/tasks.md`, `NOTICE`, `LICENSE`), so its lock differs from a 0.2.0 lock only in `version`, and its messages come in the same order. A law checks that the order of each new bundle is sorted, and a golden test fixes the `html-design` order.

### CHK-1. The check levels across tool versions

The check has three cases that depend on the tool version of the lock. A consumer pins one version, but CI and a developer can run a different one for some time.

| Case | Snapshot check (`check`) | Bundle check (`check --bundle`) |
| --- | --- | --- |
| The lock records this tool and version | Each path that the lock records, with its digest. The OpenSpec layout also checks its fixed file set; the factory layout does not. | The snapshot problems, the file set of the bundle for the recorded selection, and bundle drift. A selection key or agent id that this version does not know gives `unsupported-lock`, with no file-set comparison. |
| The lock records a later version, for example a 0.3.0 binary on a 0.4.0 lock with the selection key `profile` | As above. The factory layout accepts each unknown key, agent id and path. | `tool-version` first, then only the snapshot problems. |
| The lock records an earlier version, for example a 0.4.0 binary, whose bundle has more skills, on a 0.3.0 lock | As above. The new skills of 0.4.0 give no problem. | `tool-version` first, then only the snapshot problems. |

So a moved pin gives one line that says what to do, plus the local edits, and never one line for each new file. For `html-design` this is the behavior of `check_snapshot` today: after `ToolVersion` it checks the fixed file set and the digests, with no bundle drift. The OpenSpec layout keeps the fixed file set at the snapshot level, because its acceptance suite requires `Unexpected extension file set` there.

### LOCK-1. The OpenSpec lock keeps format 2, and `extension` names the schema

Format 2 already records each value that the engine needs: the tool, the version, the bundle name (`extension`) and the digests. So the OpenSpec lock gets no new format. The parser accepts `"extension": "html-design"` and `"extension": "moonrockz-design"` in format 2. Format 1 stays valid only with `html-design`, because only the old script wrote it.

Example after step 2 of the journey:

```json
{
  "format": 2,
  "extension": "moonrockz-design",
  "tool": "moonrockz/mission-control-tools",
  "version": "0.3.0",
  "files": {
    "openspec/schemas/moonrockz-design/LICENSE": "…",
    "openspec/schemas/moonrockz-design/NOTICE": "…",
    "openspec/schemas/moonrockz-design/schema.yaml": "…",
    "openspec/schemas/moonrockz-design/templates/design.md": "…",
    "openspec/schemas/moonrockz-design/templates/proposal.md": "…",
    "openspec/schemas/moonrockz-design/templates/spec.md": "…",
    "openspec/schemas/moonrockz-design/templates/tasks.md": "…"
  }
}
```

The `html-design` lock keeps the key order of `lock_text` today: the files in bundle order, not sorted. A golden test compares the lock text of 0.3.0 with the lock in `tests/openspec-ext-fixtures/` with only the version changed. New bundles sort the files by path.

The new code parses each key of `files` into `ManagedPath`. A key of an existing `html-design` lock that does not parse, such as `../x`, now gives `Unsupported extension lock` in place of `Unexpected extension file set`. No lock that a tool wrote has such a key.

Compatibility: a tools binary of version 0.2.0 or earlier reads a `moonrockz-design` lock as `Unsupported extension lock`. That is correct: it has no such bundle. The consumer uses one pinned version.

Alternative: format 3 with a general `bundle` key for each lock. Rejected: it changes each existing `html-design` lock for no gain.

### LOCK-2. The factory lock is a separate file with its own format

The factory bundle writes `.config/factory.lock.json`. The folder `.config/` already has the factory file `.config/factory-owners.json` of the ledger, and consumers that use mise have `.config/mise/`. Example after step 3:

```json
{
  "format": 1,
  "bundle": "factory",
  "tool": "moonrockz/mission-control-tools",
  "version": "0.3.0",
  "selection": { "agents": ["claude", "codex"] },
  "files": {
    ".agents/skills/mission-control/SKILL.md": "…",
    ".claude/skills/mission-control/SKILL.md": "…"
  }
}
```

The content can grow without a new format:

- A new skill or a new file is a new path in `files`.
- A new choice, for example the language profile of wave B, is a new key in `selection` (inside the current format: format 1 for factory, format 2 for OpenSpec). A new agent tool is a new id in `agents`. A snapshot check reads only `files`, so it accepts a selection key or agent id that it does not know. An install refuses such a selection key or id (`UnknownSelection`), because it cannot keep a choice that it does not understand. CHK-1 gives the bundle check.
- A new top-level lock field requires a new format number. `parse_lock` rejects any unknown top-level key (`UnknownTopLevelField`) as an unsupported lock before reading or writing any file, so an older binary never silently drops a top-level field from a newer release.

Alternative: one lock for each bundle in `openspec/extensions.lock.json`. Rejected: the factory files are not OpenSpec files, and two tools would then write one file.

### OSP-1. The schema comes from the option, the lock or the config

`openspec install` selects the schema in this order: `--schema`, the lock, `openspec/config.yaml` when it names a bundled schema, `html-design`. The last step keeps the behavior of a repository whose config selects `spec-driven`: install selects `html-design`, as before. `check` and `setup` use the lock; without a lock, or with a lock that does not parse, they use the config when it names a bundled schema, else `html-design`. A check with an unreadable lock still reports `Unsupported extension lock`. So a `moonrockz-design` repository without a lock gets `Missing file: openspec/extensions.lock.json`, not `Default schema must be html-design`.

`configure` and `initial_config` take the schema name. The messages that named `html-design` take the schema name; for `html-design` the text is the same.

A change from one schema to the other is refused (`SchemaChange`). Existing changes record their schema in `.openspec.yaml`, so a deletion of the old schema files would break them. The message tells the user how to do it by hand.

### OSP-2. The binary embeds the source schema

`mise run tools:bundles` writes `apps/openspec-ext/internal/moonrockz_design/content.generated.mbt` from the seven files of `openspec/schemas/moonrockz-design/` with `moonbit-community/embed`, as `mise run web:assets` does for the web UI. The embed tool writes public structs and a public value (for example `pub struct MoonrockzDesignFixture` and `pub let moonrockz_design`). An internal package keeps them out of the public API of `moonrockz/openspec-ext` (PKG-1). The script has the shared header block of `scripts/web-assets.mbtx`, so the generated file is the same on each system. `mise run validate:tools-bundles` fails when the generated file is old, and `mise run validate` runs it. `scripts/dist.mbtx` still packs the zip from the same source files. The release workflow extracts the zip and runs `mission-control-tools openspec check --bundle` on it after an install, so the zip, the source and the binary have the same bytes.

### FAC-1. `install` and `check` are bundle verbs of the `factory` group

The issue proposed these names, and the owner approved the wave plan with them. They are kept, and kept apart from the ledger subcommands so:

| Property | Bundle verbs (`install`, `check`) | Ledger subcommands (`open`, `brief`, …) |
| --- | --- | --- |
| Acts on | Files of the factory bundle | Events of one change |
| Positional argument | None (exit 2) | The change identifier |
| Repository | `--repo <path>` | `--repo <path>` |
| Storage options | Refused (exit 2) | `--storage`, `--branch`, `--store-path` |
| Opens the ledger store | Never | Yes |
| Help section | "Factory bundle" | "Factory ledger" |

The subcommand is always the first word after `factory`, so a change named `install` stays valid in `factory open install`. `factory converge` of `add-factory-converge` is a third kind: it reads both. That change decides its own section.

Alternative: `mission-control-tools bundle install factory`. Rejected: it moves the factory parts away from the group that the consumer already uses, and the owner approved the names.

### FAC-2. Wrappers come from the canonical skill

Each skill has its canonical files under `.agents/skills/<skill>/`. The binary makes the wrapper of each agent tool from the `name` and `description` of the canonical `SKILL.md` frontmatter and one fixed body:

```markdown
---
name: mission-control
description: <the description of the canonical skill>
---

# Mission Control

Read `.agents/skills/mission-control/SKILL.md` and follow it. That file is the single
source for every agent tool; do not change or copy its rules here.
```

The agent ids are the ids that `openspec setup` already passes to `openspec init` (`claude`, `codex`, `cursor`, `github-copilot`, `gemini`, `grok`, `opencode`), plus `antigravity` and `muse`. Codex, Antigravity and Muse get no wrapper; a selection of them is recorded in the lock and writes no extra file. The wrapper paths are in the factory-bundle spec. Agent definitions such as `.claude/agents/<name>.md` are not in wave A; wave B adds them as a new kind of item with its own paths.

### FAC-3. The first install needs `--agents`

The issue asks that a consumer installs only the wrappers that it uses. A default of all nine tools writes six folders that a consumer may not want, and a default of none hides the choice. So the first install fails with exit 1 and a message that gives two examples. A later install without `--agents` uses the selection of the lock. This is a guess about what consumers want; see Open questions.

The parser of `--agents` refuses with exit code 2 an empty value, an empty item (`claude,`), a duplicate id (`claude,claude`) and `all` with a different item (`all,claude`), with `invalid agent list '<value>'`. It records the ids in the order of the table of the factory-bundle spec, whatever the order of the list, so that the lock text is a function of the set of ids.

### FAC-4. Content lives next to the binary that ships it

The factory content of wave A is the `mission-control` skill of `add-consumer-skill`. Its source is `apps/tools/factory_bundle/files/skills/<skill>/…`, which maps to `.agents/skills/<skill>/…` in the consumer. `mise run tools:bundles` embeds it into `apps/tools/factory_bundle/content.generated.mbt`. The source is not under `.agents/` of this repository, so the agents of Mission Control do not load a consumer skill.

Until `add-consumer-skill` lands on the integration branch, the factory bundle of the binary has no skill, and `factory install` writes only the lock. Git keeps no empty folder, so `apps/tools/factory_bundle/files/` has a `.gitkeep` file until then. `mise run tools:bundles` embeds no file whose name starts with `.`, and a test checks that no path of the factory bundle has a segment that starts with `.git`. The engine tests use a test bundle with an `example` skill, so this change does not wait for the content.

### EOL-1. LF bytes on each system, and a clear line-ending problem

The managed files are compared byte for byte. Each bundle file in the binary has LF line endings (a law checks that no file has `\r`), and the host writes the bytes as they are on each system. When Git converts a managed file to CRLF on Windows, the bytes change. The engine then compares the bytes with each CRLF replaced by LF. When that gives the reference, it reports `line-endings` with the `.gitattributes` line to add, in place of `drift`, and install refuses with the same text in place of the local-edit message. The reference of a check is the recorded digest. The reference of an install is the new bundle content or the recorded digest, so a CRLF hand copy of the zip with no lock also gets the line-endings message. The text names no lock: `Line endings: <path> has CRLF in place of LF. Add "<path> text eol=lf" to .gitattributes and check the file out again.`

The consumer adds the lines in `.gitattributes` before it commits the files, for example:

```gitattributes
openspec/schemas/moonrockz-design/** text eol=lf
.agents/skills/mission-control/** text eol=lf
.claude/skills/mission-control/** text eol=lf
```

`apps/tools/README.md` and the `mission-control` skill give these lines. For `html-design` this changes only the message of a CRLF-only difference, which no test covers today.

Alternative: normalize line endings before the comparison. Rejected: then a file with CRLF passes the check but has a different digest from the lock, and the lock is no longer the record of the bytes.

### CLI-1. One typed command table for the help and the skill test

`usage()` in `cli.mbt` is a list of strings today. A new pure package `moonrockz/mission-control-tools/commands` gets a table: one row for each command path (`help`, `version`, `openspec help`, `openspec check`, `openspec install`, `openspec setup`, `factory help`, `factory install`, `factory check`, and each ledger subcommand), with its positional arguments, its options, whether each option takes a value, and one description. `--help` and `-h` are other names of the `help` rows, as `cli.mbt` parses them today. `usage()` and the factory help come from the table. A test parses each path of the table and gets no `UnknownCommand`, and a test parses each other name of a help row. `add-consumer-skill` uses the same table to check the command names in the skill, with the longest path of the table that the words start with.

### PKG-1. Packages, public API and test places

| Package | Targets | Tests |
| --- | --- | --- |
| `apps/openspec-ext/bundle` (new, pure) | all four | white-box tests; `tests/tools-bundle-laws` |
| `apps/openspec-ext/internal/moonrockz_design` (new, generated) | all four | through the root package |
| `apps/tools/commands` (new, pure) | `supported_targets = "wasm+native"` in its `moon.pkg` | white-box tests |
| `apps/tools/factory_bundle` (new) | `supported_targets = "wasm+native"` in its `moon.pkg` | white-box tests, and the scenarios of the delta `tools/factory-bundle` |

The scenarios of the delta `tools/factory-bundle` are tests of `apps/tools` and `apps/tools/factory_bundle`, one test for each scenario with the name of the scenario, in temporary directories. They are not in `tests/`, because `tests/moon.mod` does not import `moonrockz/mission-control-tools`, and `scripts/versions.mbtx` keeps the tools family apart from the imports of the main family. `tests/tools-bundle-acceptance` has the Gherkin scenarios of `moonrockz-design` and of the engine with a test factory layout that it builds from `openspec-ext/bundle`. Each command that runs tests names each package, because `moon test <path>` does not test sub-packages; `.github/workflows/release-tools.yml` names the new packages in its test step.

The public API of `moonrockz/openspec-ext` changes only by addition (matched against `pkg.generated.mbti` via `moon info`):

- New package `moonrockz/openspec-ext/bundle` (pure install engine, layouts, `ManagedPath`, `Selection`, `LockTarget`, `plan_install`, `check`, `check_reads`, `lock_refusal`, `lock_text`, `read_lock`, `parse_lock`).
- Root package `moonrockz/openspec-ext`:
  - Additive variant `Problem::LineEndings(BundleFile)`.
  - Multi-schema types: `SchemaName` (`HtmlDesign`, `MoonrockzDesign`, `parse`, `text`) and `SchemaProblem` (`Found(@bundle.Problem)`, `MissingConfig`, `WrongSchema(SchemaName)`, `code`, `message`, `path`).
  - Multi-schema functions: `schema_bundle`, `schema_config`, `configure_schema`, `checked_schema`, `installed_schema`, `check_schema`, `schema_refusal_message`, `line_endings_message(@bundle.ManagedPath)`, `lock_error_of(@bundle.LockError)`.
- Host package `moonrockz/openspec-ext/host`:
  - Additive variants of `InstallError`: `LineEndings(BundleFile)`, `CannotInspect(String)`, `Refused(@bundle.Refusal, @bundle.Tool)`, `SchemaCheckFailed(Array[@extension.SchemaProblem])`.
  - Generic host functions and types: `install_bundle`, `Choice`, `check_bundle`, `BundleReport` (`root`, `problems`).
  - Multi-schema host functions and types: `install_schema`, `check_schema`, `SchemaReport` (`root`, `schema`, `problems`), `setup_schema`, `setup_schema_with`.

A new variant of `Problem` or `InstallError` breaks an exhaustive `match` of a user of the module, so the highlights of the next release of the main family name it. `moon info` shows the exact diff in `pkg.generated.mbti`, and the review of the integration pull request reads that diff.

### REL-1. Versions, line endings and generated files

- `scripts/versions.mbtx` adds the two new fixture locks (`tests/bundle-fixtures/moonrockz-design/openspec/extensions.lock.json` and `tests/bundle-fixtures/factory/.config/factory.lock.json`) to `tools_version_files`. Its test "set-tools to a new version keeps the tools tests green" also copies these fixtures, runs `moon test` on `apps/tools`, `apps/tools/commands` and `apps/tools/factory_bundle`, and checks that `check-tools` passes in the copy.
- `.gitattributes` gets `text eol=lf` for `openspec/schemas/moonrockz-design/**`, `apps/tools/factory_bundle/files/**`, `tests/bundle-fixtures/**`, and `text eol=lf linguist-generated -whitespace` for each generated file of `mise run tools:bundles`. `moonbit-community/embed` writes `#|` lines, which cannot hold `\r`.
- `scripts/test-scripts.mbtx` lists each script that runs `moonbit-community/embed`; the new script `tools-bundles.mbtx` goes into that list with the shared header block.

### REL-2. The release checks of the archive and the smoke run

The release workflow resolves the path of the binary to an absolute path before it changes to the directory of the extracted archive. It then installs `moonrockz-design` there and runs `openspec check --bundle`, and it compares the list of files in `moonrockz-design.zip` with the seven keys of the lock that the install wrote. An extra file fails the step and is named.

The smoke checks of this change extend `scripts/smoke-tools.mbtx` and run as the branch `ci/tools-release-smoke` runs that script on each runner. They need no other MoonBit install. The script makes the `PATH` of the binary from the `PATH` of the runner: it removes each directory that has `moon`, `moon.exe`, `moonx` or `moonx.exe`, and keeps the order of the others. On Windows it reads the variable whatever the case of its name and splits it at `;`; on Linux and macOS it splits it at `:`. A pure function of the script does this, with unit tests for each system, so no test needs `PATH=/usr/bin`.

### TST-1. Proof by tests and laws

| Proof | Where | What it shows |
| --- | --- | --- |
| Existing acceptance suite, no edit of its features | `tests/openspec-ext-acceptance` | `html-design` behavior and messages are the same |
| Golden lock text | `apps/openspec-ext` tests | `html-design` lock bytes are the same except the version |
| Engine laws | `tests/tools-bundle-laws` | install then check gives no problem; install is idempotent; a refusal writes nothing; no path outside `known` is deleted; lock text is a function of the tool and the selection; the order of each new bundle is sorted by path; for a file with at least one LF, its CRLF form gives `line-endings`; a one-byte replacement that does not make a CRLF-only difference gives `drift`; no bundle file of the binary has `\r`; each path of each bundle is a `ManagedPath`; `ManagedPath` refuses each generated text with a forbidden form |
| Cross-version laws | `tests/tools-bundle-laws` | CHK-1 with a generated pair of releases (a grown bundle and an added selection key and agent id): the snapshot check of either version on the lock of the other gives no problem; the bundle check gives exactly `tool-version` plus the problems of the local edits |
| Differential law | `tests/tools-bundle-laws` | for generated `html-design` states with edits of more than one file, deleted files, edited lock entries and both check levels, the engine gives the same messages in the same order as a reference copy of the `check_snapshot` of tools 0.2.0, kept as a pure test oracle; states with a CRLF-only difference are not generated |
| Acceptance scenarios (Gherkin) | `tests/tools-bundle-acceptance` | the scenarios of `moonrockz-design` and the engine with a test factory layout, in temporary directories |
| Factory scenarios | `apps/tools`, `apps/tools/factory_bundle` tests | each scenario of the delta `tools/factory-bundle`: parsing, exit codes, help sections, messages, JSON reports |
| Path guard | `apps/openspec-ext/host` and `apps/tools` tests | install and check refuse a link before a read, and a failed inspection stops the command |
| Installed fixtures | `tests/bundle-fixtures/moonrockz-design`, `tests/bundle-fixtures/factory` | `mise run openspec:check` and `mise run factory:bundle:check` compare the binary with an installed copy |
| Release smoke | `scripts/smoke-tools.mbtx` | the real binary on Linux, macOS and Windows, with a `PATH` that has no MoonBit command (REL-2) |

### TST-2. Compiler contracts and formal proofs

Per `CODING_STANDARDS.md` §5:

- `declare`: Not used. `moon info` generates `pkg.generated.mbti` for `apps/openspec-ext`, `bundle`, `host`, `apps/tools`, `commands`, and `factory_bundle`; `moon check --deny-warn`, `moon info` diffs during review, and `mise run validate` provide the checked guarantees, so separate `declare` stubs would only duplicate `.mbti`.
- `moon prove`: Not used for this change. The core invariants (`ManagedPath` segment validation, `LockTarget` write-then-parse round-trip, retirement bounds, cross-version check levels, and 0.2.0 differential equivalence) operate over `String`, `Bytes`, `Json`, and SHA-256 digests, which cannot be discharged by the current verifier without axiomatizing string, JSON, and hash codecs. Smart constructors (`ManagedPath`, `Selection`, `LockTarget`), deterministic QuickCheck laws across all four targets (`tests/tools-bundle-laws`), and Gherkin acceptance tests (`tests/tools-bundle-acceptance`) carry those obligations directly.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The rewrite of `openspec-ext` on the engine changes `html-design` behavior. | The existing acceptance suite and the golden lock test run unchanged. A differential law compares the engine with a reference copy of the 0.2.0 `check_snapshot` on generated multi-file states (TST-1). |
| A consumer edits a managed skill and loses the edit at the next install. | Install refuses each local edit before any write. The skill tells the agent to put local rules in the consumer's own files. |
| A hand-made or newer lock makes install delete a consumer file. | ENG-2: only known paths with the recorded digest are deleted. |
| Windows checkouts with `core.autocrlf=true` fail the check. | EOL-1: a distinct message with the exact `.gitattributes` line. |
| The factory bundle of wave A is small, and wave B changes its shape. | LOCK-2 keeps the format open for new files and selection keys, and a law with lock fixtures of each release protects the retirement. |
| `moonrockz/openspec-ext` now contains a factory lock layout. | `LockLayout` is data, and `Problem` has no text; the factory content, its defaults and its messages stay in `apps/tools`. |
| A crafted lock reads or deletes a file outside the repository. | `ManagedPath` parses each lock key, and the guard fails closed before each read, write and delete (ENG-1, ENG-3). |
| Kernel-level TOCTOU symlink race during file open. | `moonbitlang/async/fs` does not expose `O_NOFOLLOW` on `open()`, so kernel-level TOCTOU immunity is bounded by the runtime. The host closes every userspace gap by re-running the symlink guard directly before each read, segment `mkdir(recursive=false)`, sibling temp file creation (`CreateNew`), temp-file cleanup, destination rename, delete, and lock commit; the pre-open guard is the symlink check for reads because `@fs.open` follows symlinks. |
| Power loss or crash during atomic file or lock replacement. | `write_atomic_guarded` calls `file.sync()` before closing and renaming the sibling temporary file for both managed files and locks, so file data is flushed to storage before the rename becomes visible. Parent directory sync remains OS-dependent because `moonbitlang/async/fs` does not expose directory `fsync`. |
| Replacing an existing consumer-owned file (`choice.writes`, such as `openspec/config.yaml`) via temp+rename resets custom POSIX permissions (such as `0600`) to `0644`, because `moonbitlang/async/fs` does not expose `stat.st_mode`. | For `choice.writes`, when the destination already exists as a non-directory file after guarding, the host updates it in place (`WriteOnly`, `TruncateExisting`) so existing POSIX permissions stay intact, and uses atomic sibling-temp creation when the file is missing. Because `moonbitlang/async/fs` has no `O_NOFOLLOW`, a leaf swapped for a symlink between guard and open (or a pre-existing hard link or FIFO) shares the same kernel-level TOCTOU window accepted above. Managed files (`plan.writes()`) and lock files keep atomic sibling-temp-plus-rename writes so an interrupted write never triggers `LocalEdit` or corrupts a lock. |
| A new tool version breaks the check of each consumer on the old version. | CHK-1: a moved pin gives one `tool-version` line, and cross-version laws cover it. |

## Migration Plan

1. `html-design` consumers: no action. The next install rewrites the lock with the new version only.
2. `moonrockz-design` consumers with a hand copy (`eventing`, `eventing-scala`): pin 0.3.0, run `openspec install --schema moonrockz-design`, and commit the lock. A copy with the bytes of the 0.3.0 bundle installs with no change. An edited copy, such as the one in `eventing`, is refused; move it aside, install, and compare.
3. Factory parts: run `factory install --agents <list>`, add the `.gitattributes` lines, commit, and add `factory check --bundle` to CI. A temporary local `.agents/skills/mission-control/SKILL.md`, such as the one in `eventing-scala`, is refused as a local file; delete it first.
4. Rollback: pin the earlier tools version and revert the commit with the lock. An earlier version reports a `moonrockz-design` lock as unsupported, and the release zip still works without the tool.

## Open Questions

- FAC-3 is a guess, and the draft stays: the first install fails and asks for a selection. The owner can change the default to `all` without a change of the lock or the specs of the check; only the "First install without a selection" scenario changes.
- Guess: the visibility of an internal package of MoonBit keeps the generated `moonrockz-design` package out of the API that a user of `moonrockz/openspec-ext` can import. Task 3.1 checks it, and gives the fallback.
- The fixtures for `mise run` in this repository (`tests/bundle-fixtures/…`) are a guess at a name. The existing `tests/openspec-ext-fixtures` stays where it is.
- Whether `factory check` without `--bundle` is enough for a pre-commit hook in a consumer. The skill recommends `--bundle` for CI, as the README does for `openspec check`.
