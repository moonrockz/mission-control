# Test Catalog and Commands

This reference catalogs Mission Control's test suites, package target rules, git hooks, and exact commands verified against `.config/mise/config.toml`, `scripts/*.mbtx`, `lefthook.yml`, `tests/README.md`, and `tests/*/moon.pkg`.

## Important `moon test` behavior

- `moon test <path>` runs tests only for the package at that exact path, **not** its sub-packages. Pass multiple paths to test multiple sub-packages (`mise exec -- moon test apps/web/state apps/web/chrome --target js`), or use `mise run test` to discover packages recursively from `moon.work`.
- Package-wide `moon test` excludes standalone `.mbtx` scripts. Test one script with `mise exec -- moon test scripts/<name>.mbtx`, or test all scripts with `mise run test:scripts`.
- `mise run test` excludes `tests/launch-acceptance` because it requires built release CLI binaries; run it with `mise run test:launch`.
- `mise run test` excludes `tests/extension-kits-acceptance` because it requires the example modules of the guest kits, which the tools of TypeScript and Scala build; run it with `mise run test:extension-kits`.
- `mise run test` excludes `tests/tutorials-acceptance` because it runs the release build of the `mission-control` command and the tools of the kit tutorials; run it with `mise run test:tutorials`.

## Workspace test suite catalog

### Gherkin acceptance suites (`moonrockz/moonspec`)

| Package | Scope | `supported_targets` | Primary runner |
| --- | --- | --- | --- |
| `tests/cli-acceptance` | `mission-control kb validate`, `kb rules`, config, JSONL output (in-memory FS) | `js+native` | `mise run test` / `moon test` |
| `tests/ears-acceptance` | All six EARS patterns, malformed sentences, Markdown extraction, spans | `js+native` | `mise run test` / `moon test` |
| `tests/extension-kits-acceptance` | The example extension of the guest kits (`kits/examples/release-notes`) in each language, through the real extension host: shared cases, the readers of Mission Control, two call orders | `native` | `mise run test:extension-kits` |
| `tests/tutorials-acceptance` | The tutorial suite: its fixture tutorials, and each chain of `docs/tutorials/` with the real `mission-control` command, in a new empty folder with no setting of the machine | `native` | `mise run test:tutorials` |
| `tests/launch-acceptance` | Real `mission-control web`, `status`, `stop`, `serve`, `project` processes | `native` | `mise run test:launch` |
| `tests/mdc-acceptance` | MDC frontmatter, Markdown parsing, traversal, cursors, reducers, traits | `js+native` | `mise run test` / `moon test` |
| `tests/okf-acceptance` | OKF documents, links, indexes, validation, rule layers, Rego rules, golden/morphir checks | `js+native` | `mise run test` / `moon test` |
| `tests/okf-openspec-acceptance` | Validates this repository's real `openspec/` tree with the OpenSpec profile | `js+native` | `mise run validate:openspec`, `mise run test` |
| `tests/openspec-ext-acceptance` | Portable `html-design` OpenSpec extension installation and checks | `wasm+native` | `mise run test` / `moon test` |
| `tests/tools-bundle-acceptance` | Install, check and setup of the `html-design` and `moonrockz-design` schema bundles through the host of `moonrockz/openspec-ext`, in temporary folders | `wasm+native` | `mise run test` / `moon test` |
| `tests/rego-acceptance` | Rego v1 syntax, engine, stdlib, OPA `v1.23.0` syntax and eval compliance corpus | `js+native` | `mise run test` / `moon test` |
| `tests/rego-wasm-acceptance` | Prepared Rego policies, host built-ins, step budgets, OPA Wasm ABI | `js+native` | `mise run test` / `moon test` |
| `tests/runs-acceptance` | Derivation of `list_runs` on real Git repositories, read-only, reply time with 60 branches | `native+wasm` | `mise run test` / `moon test` |
| `tests/workspace-acceptance` | Workspace lifecycle, Git worktrees, and workspace operations | `native+wasm` | `mise run test` / `moon test` |

### Property-based law suites (`moonrockz/expect` `for_all` + QuickCheck)

| Package | Scope | `supported_targets` | Primary runner |
| --- | --- | --- | --- |
| `tests/cli-laws` | JSONL record contract, version compatibility, schema matching | `js+native` | `mise run test` / `moon test` |
| `tests/ears-laws` | Clause preservation, canonical rendering, text/Markdown span agreement | All 4 (`wasm`, `wasm-gc`, `js`, `native`) | `mise run test` / `moon test` |
| `tests/intent-laws` | Intent domain model invariants | All 4 | `mise run test` / `moon test` |
| `tests/launch-laws` | Project list invariants across Windows, macOS, and Linux paths | All 4 | `mise run test` / `moon test` |
| `tests/mdc-laws` | Frontmatter, exports, walk/visitor/fold/reduce, cursors, trait laws | All 4 | `mise run test` / `moon test` |
| `tests/numerics-laws` | Exact `Decimal` ring axioms, total order, text/plain/JSON round-trips, `round`/`trunc`/`div_round`, generator/shrinker | All 4 | `mise run test` / `moon test` |
| `tests/okf-laws` | Frontmatter, concept IDs, backlinks, edits, indexes, walks, rule layer merges | All 4 | `mise run test` / `moon test` |
| `tests/rdf-laws` | RDF model and codec invariants | All 4 | `mise run test` / `moon test` |
| `tests/rego-laws` | CST round-trip, AST lowering, cursors, exact Decimal, Value ordering, stdlib, RE2 | All 4 | `mise run test` / `moon test` |
| `tests/rego-wasm-laws` | OPA Wasm ABI and linear memory host invariants | All 4 | `mise run test` / `moon test` |
| `tests/runs-laws` | Health and kind of a run, size after delivery, archive and moved files, `list_runs` and `list_profiles` JSON round trips, order of runs | All 4 | `mise run test` / `moon test` |
| `tests/tools-bundle-laws` | The install engine of managed bundles: install, check, refusals, line endings, managed paths, check levels across versions, and agreement of html-design with tools 0.2.0 | All 4 | `mise run test` / `moon test` |
| `tests/web-laws` | `AccessibleLabel`, `Icon`, `Rgb`/WCAG AA contrast, `Route`, `NavHistory`, `BrandConfig`, zoom, `LocalLaunchUrl`, `ReconnectDraft` | `js` | `mise run test` / `moon test` |
| `tests/workspace-laws` | Workspace domain and transition invariants | All 4 | `mise run test` / `moon test` |

### Browser, SDK, fixture, and auxiliary suites

| Path | Scope | Runner |
| --- | --- | --- |
| `tests/okf-browser` | OPFS browser store conformance (Chromium, WebKit, Firefox) | `mise run test:browser` |
| `tests/launch-browser` | Real server + web UI E2E checks (Chromium, WebKit, Firefox; no traces/videos/screenshots) | `mise run test:browser` |
| `tests/rego-wasm-sdk/browser` | Rego policy modules with OPA npm SDK in Chromium, WebKit, Firefox | `mise run test:browser` |
| `tests/rego-wasm-sdk` | Rego policy modules in OPA npm (Node) and Java SDKs vs. `opa build` | `mise run test:rego-wasm` |
| `kits/typescript`, `kits/scala` | Unit tests of the guest kits of the extension contract (`tsc --noEmit` and `bun test`; `scala-cli test` with Scala.js on Node.js), which read each conformance fixture of `kits/contract/v1` | `mise run test:extension-kits` |
| `tests/cli-downloads` | CLI download and release artifact helpers (`native+wasm`) | `mise run test` / `moon test` |
| `tests/openspec-ext-fixtures` | Consumer repository fixture for `apps/openspec-ext` | `mise run openspec:check` |
| `scripts/*.mbtx` | Task script unit tests and `scripts/features/*.feature` (wasm backend) | `mise run test:scripts` |
| `apps/site` | Docs site packages, Shiki highlight step, and `_site/` browser smoke test | `mise run test:site` |

Helper packages (not standalone test suites): `tests/launch-program` (`native+wasm`), `tests/rego-wasm-host` (all 4), `tests/rego-wasm-program` (`js+native`).

## Fast inner-loop commands (`Rapid Prototyping` mode)

Use these commands only after the user explicitly opts into `Rapid Prototyping` mode:

```shell
# Type-check one package with warnings denied on one target
mise exec -- moon check <pkg> --deny-warn --target <js|native>

# Run all tests in one exact package on one target
mise exec -- moon test <pkg> --target <js|native>

# Run tests matching a glob pattern ('*' and '?') in one package
mise exec -- moon test <pkg> --target <js|native> -f "*<pattern>*"

# List test names and indices without running them
mise exec -- moon test <pkg> --target <js|native> --outline

# Run a single test (or index range like 0-2) in one file
mise exec -- moon test <pkg/file_test.mbt> --target <js|native> -i 0

# Run tests for multiple touched sub-packages together
mise exec -- moon test apps/web/state apps/web/chrome --target js

# Test one standalone .mbtx task script (wasm backend)
mise exec -- moon test scripts/<name>.mbtx

# Run launch acceptance on native CLI build only (defers wasm build)
mise run test:launch -- native

# Run Rego WASM checks on Node SDK only (defers Java SDK)
mise run test:rego-wasm -- node

# Run a single-browser Chromium spec filter against tests/launch-browser
mise run web:bundle
mise exec -- moon build apps/cli/native --target native --release
NODE_PATH="$(mise where npm:@playwright/test)/lib/node_modules" \
MISSION_CONTROL_TEST_CLI="$(pwd)/_build/native/release/build/moonrockz/mission-control-cli/native/native.exe" \
mise exec -- playwright test -c tests/launch-browser/playwright.config.cjs --project=chromium -g "<pattern>"
```

## Capability-focused commands (`Focused` mode)

Use these commands after the user explicitly opts into `Focused` mode for a selected capability set (full unit, boundary, multi-target law, and in-process acceptance rigor for that capability without full integration or E2E):

```shell
# Verify a multi-target library capability (example: OKF + EARS)
# `moon test <path>` tests only the package at that path. Add each touched OKF sub-package, such as pkgs/okf/openspec.
for target in wasm wasm-gc js native; do
  mise exec -- moon check pkgs/ears pkgs/okf --deny-warn --target "$target"
  mise exec -- moon test pkgs/ears pkgs/okf tests/ears-laws tests/okf-laws --target "$target"
done
for target in js native; do
  mise exec -- moon test tests/ears-acceptance tests/okf-acceptance --target "$target"
done

# Verify the web UI state, theme, assets, and views capability (without Playwright E2E)
mise exec -- moon check apps/web apps/web/theme apps/web/assets apps/web/ui apps/web/diagrams apps/web/state apps/web/chrome apps/web/plan apps/web/build apps/web/review apps/web/knowledge apps/web/settings --deny-warn --target js
mise exec -- moon test apps/web/theme apps/web/assets apps/web/state tests/web-laws --target js
mise run validate:web-assets

# Verify workspace & server core capability (without real-process launch or browser E2E)
for target in wasm wasm-gc js native; do
  mise exec -- moon test pkgs/contracts/app pkgs/server/core tests/workspace-laws tests/launch-laws --target "$target"
done
mise exec -- moon test tests/workspace-acceptance --target native

# Verify CLI command parsing & JSONL contract capability (without real-process launch E2E)
for target in js native; do
  mise exec -- moon test apps/cli/command apps/cli/request apps/cli/output tests/cli-laws tests/cli-acceptance --target "$target"
done

# Verify OpenSpec changes for the selected capability (when specs changed)
mise run validate:openspec
```

## Strict mode and CI parity commands

Use these commands for default `Strict` verification, pre-push checks, and graduation from `Focused` or `Rapid Prototyping`:

```shell
# Refresh embedded web SVG/CSS assets and server UI bundle (when apps/web or its deps changed)
mise run web:assets
mise run web:bundle

# Format all MoonBit code
mise run format

# Lint YAML and MoonBit (format check + moon check --deny-warn across workspace and apps/desktop-host)
mise run lint

# Validate workspace packages, versions, web assets, web bundle, OpenSpec, and openspec-ext fixture
mise run validate

# Run OpenSpec validation and repo OpenSpec acceptance tests only
mise run validate:openspec

# Run workspace MoonBit tests across all 4 targets (wasm, wasm-gc, js, native)
# Optional target subset: mise run test -- js native
mise run test

# Run real CLI launch scenarios for both native and wasm builds
mise run test:launch

# Run all 3 Playwright browser suites across Chromium, WebKit, and Firefox
# Fresh machine: mise run test:browser -- --install
mise run test:browser

# Run Rego policy modules in OPA npm and Java SDKs vs. opa build
mise run test:rego-wasm

# Test the guest kits (TypeScript, Scala), build their example extension and run each module through the host
# Build the modules only: mise run extension:kits
mise run test:extension-kits

# Run each tutorial chain of docs/tutorials with the release build of the command and the tools of the kit tutorials
mise run test:tutorials

# Query pinned OPA v1.23.0 oracle (version | parse <file> | verify-negative [dir] | verify-corpus [dir])
mise run rego:oracle -- version

# Run all task script tests and ExitCode consistency checks
mise run test:scripts

# Run native tests using Zig as the C compiler
mise run test:native-zig

# Run docs site tests and browser smoke test
mise run test:site

# Full local CI gate: lint, validate, test, test:launch, test:rego-wasm, test:extension-kits, test:tutorials, build
mise run check
```

## Git hooks (`lefthook.yml`)

Install once with `mise run hooks:install`:

- **`pre-commit`:** `moon fmt --check` and `moon check --deny-warn`
- **`pre-push`:** `mise run lint`, `mise run validate`, and `mise run test`
