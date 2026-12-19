---
title: Product layout
summary: Module responsibilities, target constraints, ports, workspace boundaries, and local trial rules for Mission Control.
order: 7
---
# Product layout

This guide describes the modules of the Mission Control monorepo, their target
constraints, their pure-core and boundary splits, and their workspace and trial
rules. For the top-level directory overview, see `README.md`.

## Packages (`pkgs/`)

### `pkgs/contracts` (`moonrockz/mission-control-contracts`)

Holds the commands the CLI, the web UI and the desktop shell share. `version()`
gives the workspace version as a `Version` value.

### `pkgs/server` (`moonrockz/mission-control-server`)

The server process, with the functions that find, start, call and stop it.

- The root package is boundary code and builds on `native` and `wasm`.
- Its pure package `core` builds on all four targets. It defines instance
  folders, ports, folder paths, the project list, login, workspace keys,
  worker protocol frames and cache invalidation rules.
- All analysis goes through `AnalysisExecutor`. The factory check
  `checks/baseline/analysis-boundary/` enforces this boundary. For process
  workers, the server checks each new worker's protocol version and
  refreshes cached results when a workspace changes owners.
- The ports are `3090` (`stable`), `3091` (`insiders`), `3092` (`nightly`) and
  `3093` (`dev`); each other instance gets a free port.
- A build from the repository uses `stable`, which can be the server of the
  user. For a trial, set `MISSION_CONTROL_HOME` to a temporary folder, use
  `--port 0` and `--no-open`, and stop the server after it.
- See [Web UI and projects](web-ui.md).

The host selects how `serve` runs workspace analysis.

| Server options | Where work runs |
| --- | --- |
| No `worker_starter` | In the server process, with cooperative pauses between documents. |
| Starter with default policy | Moon-Lander starts one worker on demand. A second can serve another workspace under sustained load. |
| Starter with a host budget of one | The pool stays within one worker even during a burst. |
| Starter with `worker_pool_size` | The pool uses a fixed size and assigns each workspace by hash modulo size. |

### `pkgs/mdc` (`moonrockz/mdc`)

Adds YAML frontmatter to cmark documents and exposes immutable cursors,
visitors, folds and bottom-up reduction for downstream format modules such as
OKF.

### `pkgs/ears` (`moonrockz/ears`)

Parses immutable EARS requirements and extracts specifications from plain text,
Markdown and existing MDC documents, retaining diagnostics and source origins.

### `pkgs/intent` (`moonrockz/intent`)

Pure four-target canonical intent and reading packet domain model unifying
changes, requirement deltas, task progress, diagnostics, and open `IntentAdapter`
composition across SDD adapters.

### `pkgs/rdf` (`moonrockz/rdf`)

Pure four-target RDF 1.1 dataset, SKOS/SHACL projection, and Turtle/JSON-LD
codecs powering the live Data Dictionary.

### `pkgs/resource` (`moonrockz/resource`)

Pure four-target resources with an identifier that does not come from a path:
the binding log and the repair of a binding after a move, comments as W3C Web
Annotations, threads, text range anchoring, and comment stores. The package
`text` has no dependency, so the web UI can use `anchor`. The package
`extension` is the contract of a call of an extension, which is a WebAssembly
module from a different programming language: the names, the call port, the
call errors, the encoding, and the request and the reply for an outline. It
runs no module. `kits/contract/` has the conformance fixtures of that contract.
The package also has the contract of an extension host: the limits of a call,
the digest of a module and the trait `ExtensionHost`.

### `pkgs/resource-extism` (`moonrockz/resource-extism`)

The extension host for the native target. It implements `ExtensionHost` with
`moonrockz/extism`, whose engine is C code, so it is a separate module and
has `supported_targets = "native"`. A module of an extension gets the bytes of
a request and gives the bytes of a reply: no file, no environment, no network,
a fixed clock and fixed random bytes. Each call has a limit for memory, for
instructions and for time, and a call port has a limit for its total time.
Only a native-only package can import this module. The pure code calls the
contract, and its tests use a test double on the four targets. The suite
`tests/resource-extism-acceptance` runs the real engine with the guests of
`tests/extension-guests`. The guide [Extensions](extensions.md) is for a
person who declares an extension.

`kits/typescript` and `kits/scala` are the guest kits of the contract: source
files in the language of a team, and no MoonBit module. The suite
`tests/extension-kits-acceptance` runs the modules of their example extension,
`kits/examples/release-notes`, through this host. `mise run
test:extension-kits` builds the modules and runs the suite, because the build
needs the tools of each language.

### `pkgs/numerics` (`moonrockz/numerics`)

Pure four-target exact arbitrary-precision decimal arithmetic (`Decimal`,
`DecimalError`), with canonical text, plain notation, rounding and division to
decimal places, JSON string codecs, and QuickCheck generators. It has no
dependency outside the MoonBit core library.

### `pkgs/agents` (`moonrockz/mission-control-agents`)

Event-sourced AI agent enlistment runtime and local CLI provider integration.

- Pure four-target packages (`core`, `model_policy`, `runtime`, `dialects/claude`,
  `dialects/codex`) own session/turn state machines, typestate transitions,
  five-level monotonic model selection policies (YAML + strict OPA Rego escape
  hatch, trusted `ModelCatalog`, `ApprovedModelSelection`, fail-closed
  `BlockedActionItem`, and five-level `ModelAuditRecord`), bounded streaming
  JSONL dialect parsing, and `moon-lander` actor/mediator dispatch with zero
  I/O.
- Native/wasm boundary packages (`providers/common`, `providers/claude`,
  `providers/codex`) probe and supervise local CLI providers with fail-closed
  mutation ceilings, allowlisted child environments, and cross-platform
  process-tree teardown.
- Property-based laws live in `tests/agents-laws/` and
  `tests/model-policy-laws/`; Gherkin acceptance scenarios live in
  `tests/agents-acceptance/` and `tests/model-policy-acceptance/`.

### `pkgs/rego` (`moonrockz/rego`)

The Rego v1 policy engine, without I/O.

- Its packages `pattern` (shared bounded linear-time glob and RE2 NFA engine),
  `policy` (a policy with entrypoints, host builtins, `strict_builtin_errors`,
  and `evaluate_counted`), `abi` (the OPA Wasm ABI 1.3), and `bundle` (makes a
  `policy.wasm`) build on four targets.
- `wasm` is the engine module of a `policy.wasm`. It builds on `wasm-gc` only
  and has no rules of its own.
- `mise run rego:engine` builds it and completes it with Binaryen, as
  `_build/rego-engine/rego-engine.wasm`. Only this task and the ones that use
  the engine install Binaryen.
- When you change the payload format, change `payload_version` and the name of
  the marker export in `wasm` and in `scripts/rego-engine.mbtx` together.

### `pkgs/factory` (`moonrockz/mission-control-factory`)

Pure four-target event-sourced domain model for the factory situation and
verification ledger, built on `moonrockz/eventing`.

- Contains smart-constructed identifiers, change and situation decider logic,
  evidence freshness evaluation, review-cap enforcement, loop-breaker
  escalation, versioned JSON codecs with upcasting, order-preserving stream
  merging, and resume brief / PR summary / factory health projections.
- Performs no I/O and builds on all four targets; property-based laws live in
  `tests/factory-laws/` and acceptance scenarios live in
  `tests/factory-acceptance/`.
- The release publishes this dependency before the server. The server and
  tools share the local [factory ledger](factory-ledger.md) reader in
  `pkgs/server/factory_reader/`.

### `pkgs/okf` (`moonrockz/okf`)

Reads, queries and edits OKF v0.3 bundles (with v0.2 compatibility)
on top of `moonrockz/mdc`.

### `pkgs/knowledge` (`moonrockz/mission-control-knowledge`)

Profiles, rules, resource views, scoring and workflow packs use OKF values.

- Storage, index and search providers are
  async traits in `moonrockz/mission-control-knowledge/provider`, with in-memory, file system (`fs`,
  native and wasm), Node.js (`fs/node`), browser (`fs/browser`) and IndexedDB
  (`idb`) stores.
- Producer conventions go in profiles; `moonrockz/mission-control-knowledge/openspec` is the shipped
  OpenSpec profile.
- The morphir profile exists only in `tests/okf-acceptance`.

## Tests (`tests/`)

### `tests` (`moonrockz/mission-control-tests`)

Contains acceptance suites and property laws. It is a workspace member and is
excluded from both publish lists.

## Applications (`apps/`)

### `apps/cli` (`moonrockz/mission-control-cli`)

The `mission-control` command.

- `preferred_target` is `wasm`, so `moonx` runs it.
- It has an entry package for each form. The root package `apps/cli` is the wasm
  form. `apps/cli/native` is the native form, which the release binaries are: only
  a package for the native target can import the extension host
  (`moonrockz/resource-extism`), whose engine is C code. The two packages only
  call `run` of the library package `apps/cli/shell`, which has the shell of the
  command and its tests.
- Its packages `command`, `request` and `output` are pure: `command` gets the
  server and the desktop app through the trait `Launcher`.
- The module imports `apps/desktop` for the arguments of the app, and it does
  not import Proton.
- Its package `downloads` makes each connection for a download, with the proxy
  and the certificates of the user.
- Write to standard output and standard error with
  `moonbitlang/core/async/stdio`, because the log uses it too, and
  `moonbitlang/async/stdio` has another lock.
- Its package `archives` installs the desktop app from the archives of a release
  (`ArchiveProvider`). It is boundary code, and the rules are in `apps/desktop`.
  The name of the package has no `install`, `setup` or `update`, because Windows
  asks for administrator rights for a test program with such a name.

### `apps/web` (`moonrockz/mission-control-web`)

The Rabbita web UI module.

- It is JavaScript only (`supported_targets = "js"` in `moon.mod` and in every
  sub-package `moon.pkg`) and mounts into the element `app`.
- Pure domain, asset, and view sub-packages (`theme`, `assets`, `diagrams`,
  `ui`, `reconnect`, `state`, `agents`, `plan`, `build`, `review`, `knowledge`,
  `settings`, `chrome`) contain zero `extern "js"` bindings.
- Imperative boundaries live exclusively in `connection` (sole owner of
  SignalR, Proton, and HTTP) and `browser` (DOM, `localStorage`, focus,
  clipboard, drag splitters, shortcuts, CodeMirror host, file picker, and token
  redemption).
- The root package (`apps/web`) is a thin executable shell wiring `main.mbt`
  and `app.mbt`; property-based domain laws live in `tests/web-laws/`.
- The server embeds its minified script in `pkgs/server/ui/bundle.mbt`
  (`mise run web:bundle`). See [apps/web/AGENTS.md](../../apps/web/AGENTS.md).

### `apps/desktop` (`moonrockz/mission-control-desktop`)

Has the pure rules of the desktop app: the arguments, the file that names the
instance of an installed app, the identifier, the title, the list of a release,
and the traits `DesktopProvider` and `ReleaseSource`. It builds on four targets
and does not import Proton.

### `apps/desktop-host` (`moonrockz/mission-control-desktop-host`)

The desktop app: a Proton window on the server, which it starts with its own
executable and `serve`.

- It is not published and is not in the root `moon.work`, because a member with
  Proton makes each build need the CEF SDK. It has its own `moon.work`.
- `mise run format`, `mise run lint` and `mise run validate:versions` include
  it; `moon build`, `moon test` and `moon check` at the root do not.
- The type check needs no CEF SDK with `PROTON_CEF_SETUP_BOOTSTRAP=1`.
- `mise run desktop:package` builds the app and writes the files of a release.
- `mise run desktop:install` does the same and installs them with
  `mission-control desktop install --from`, for the instance `dev` or for
  another one with `-- --instance NAME`, in `desktop/<instance>` below the base
  folder (on macOS in `~/Applications`, with a link there).
  `mission-control desktop` starts it.
- On Linux, the task does not make a package of Proton: the apps share one
  engine in `desktop/_engine.<name>`, and Proton has an engine for x64 only.
- Put each rule that a test can check in `apps/desktop`.
- For a trial, use a temporary `MISSION_CONTROL_HOME` and also an instance with
  its own name, because the app has one window for each instance name. Start it
  from a terminal: the Explorer does not give it the variables of the terminal,
  so it would use the real base folder.
- See [apps/desktop-host/README.md](../../apps/desktop-host/README.md).

### `apps/tools` (`moonrockz/mission-control-tools`)

Standalone repository tooling CLI with its own version and release workflow
(`tools-vX.Y.Z`).

- Builds on `native` and `wasm` (`preferred_target` is `wasm`).
- Ships the `openspec` command group (`check`, `install`, `setup`) backed by
  `apps/openspec-ext`, and the `factory` situation ledger command group backed
  by `pkgs/factory` and `moonrockz/eventing-jsonl`.
- Keeps CLI parsing, environment filtering, and path containment rules in pure
  functions tested on both targets; Git worktree and JSONL file storage live in
  the native/wasm async host shell.
- See [apps/tools/README.md](../../apps/tools/README.md) and
  [Factory situation ledger](factory-ledger.md).

## Trial catalog and dictionary migration

Mission Control reads both canonical `ProductProfile` fields and trial `x-*`
aliases (`x-components`, `x-availability`, `x-source`, `x-risk-policy`,
`x-risk-classification`) without rewriting untouched files.

### Migrate trial catalog keys

1. Add the canonical key alongside its trial alias on a product, suite,
   component, or capability document:
   - `x-components` -> `components`
   - `x-availability` -> `availability`
   - `x-source` -> `source_paths` (never rename `x-source` to `sources`; OKF
     reserves `sources` for document provenance)
   - `x-risk-policy` -> `risk_policy`
   - `x-risk-classification` -> `risk_classification`
2. Run `mission-control kb validate --use product --strict` and
   `mission-control product list --format jsonl` to confirm zero warnings and an
   identical projection. When both keys appear on one document, the canonical
   key takes precedence.
3. Remove the old `x-*` alias after validation passes.
4. **Rollback:** Restore the `x-*` key (or run `git checkout` on the document).
   Untouched attributes and custom `x-*` keys stay byte-identical across edits.

### Migrate trial dictionary terms

If you use an earlier governance snapshot, [update the catalog and its mappings](domain-terms.md#upgrade-moonrockz-identifiers)
before checking for ambiguous terms.

1. Install the shared governance standards package for the first time with
   `mission-control-tools standards install --selection <standards-dir>` (or run
   `mission-control-tools standards install` with no flags to restore from an
   existing `.mission-control/standards.lock.json`). Same-label terms across
   local and standards graphs appear as non-fatal ambiguities in
   `mission-control dictionary show` without blocking `dictionary show`,
   `dictionary add`, or `dictionary format`.
2. Add `skos:exactMatch` on equivalent local concepts pointing to their
   `https://moonrockz.github.io/standards/governance#<slug>` IRIs, and add
   `owl:differentFrom` on intentionally distinct same-label terms (such as a
   local workflow role and a governance review role). Do not delete local
   concepts or change their IRIs.
3. Run `mission-control dictionary format` and then
   `mission-control dictionary show`, confirming that no `Ambiguity:` lines
   appear on standard error. Re-adding an existing concept preserves its
   `skos:exactMatch`, `owl:differentFrom`, and `dcterms:isReplacedBy` triples.
4. **Rollback:** Remove the `skos:exactMatch` or `owl:differentFrom` triples or
   restore the previous `.mission-control/standards.lock.json` and
   `.mission-control/dictionary/local.ttl`. Local concept IRIs stay intact.
