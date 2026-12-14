# Factory language profile: moonbit

Language and toolchain rules for MoonBit repositories using `mise` and `moon`. Core factory skills under `.agents/skills/` name commands by role and resolve them through this file and any repository-specific `.agents/factory/local.md`.

## Command roles

| Role | Command | Notes |
| --- | --- | --- |
| `format` | `mise run format` | Formats all MoonBit packages and `.mbtx` files (`moon fmt`). |
| `format-check` | `mise exec -- moon fmt --check` | Verifies formatting without writing. |
| `type-check` | `mise exec -- moon check <pkg> --deny-warn --target <target>` | Compiles a package with warnings denied on one target. |
| `lint` | `mise run lint` | Runs format check, `moon check --deny-warn`, and repository linters. |
| `validate` | `mise run validate` | Runs workspace, manifest, generated-file, and spec validators. |
| `unit-tests` | `mise exec -- moon test <pkg> --target <target>` | Runs all unit and white-box tests in one exact package (`mise run test` sweeps the workspace across all four targets). |
| `filtered-tests` | `mise exec -- moon test <pkg> --target <target> -f "*<pattern>*"` | Filters tests by glob (`*` and `?`); use `--outline` to list test names or `<pkg/file_test.mbt> -i <index>` for one test. |
| `property-laws` | `for target in wasm wasm-gc js native; do mise exec -- moon test tests/<area>-laws --target "$target"; done` | Runs QuickCheck law packages across all supported targets. |
| `acceptance-tests` | `mise exec -- moon test tests/<area>-acceptance --target <js\|native\|wasm>` | Runs in-process Gherkin (`moonrockz/moonspec`) acceptance suites. |
| `build` | `mise run build` | Builds workspace packages (`mise exec -- moon build <pkg> --target <target>` for one package). |
| `full-check` | `mise run check` | Full local verification for an explicit request or uncertain scope (`lint`, `validate`, `test`, extra repository suites, and `build`). |
| `wave-gate` | `mise run lint && mise run validate && mise run test` | Default wave checks when the repository has no local mapping. Preserve the configured push hook. |
| `clean-build` | `mise exec -- moon clean && mise run build` | Removes `_build` artifacts and rebuilds cleanly. |
| `contracts-and-proofs` | `mise exec -- moon check <pkg> --target <target> --deny-warn --warn-list '+68'` and `mise exec -- moon prove <pkg>` | Checks `declare` interfaces (warning 68 `declaration_unimplemented`) and discharges `proof_enabled` obligations. |

## Targets and build rules

- **Four targets:** Multi-target library packages must build and test on `wasm`, `wasm-gc`, `js`, and `native`.
- **Target restrictions:** When a package intentionally restricts targets, declare `supported_targets` in `moon.pkg` with a comment explaining why. Use `options(targets: ...)` or `#cfg` for per-target source files.
- **Warnings denied:** Every touched package must pass `moon check --deny-warn`. Never add a `warnings` override in `moon.pkg` without a comment stating the reason and the condition to remove it, and keep overrides as narrow as possible.
- **Exact package paths:** `moon test <path>` tests only the package at that exact path, **not** its sub-packages. Pass each touched sub-package explicitly (for example, `mise exec -- moon test pkgs/core pkgs/codec --target js`), or run `mise run test` to discover packages recursively from `moon.work`.
- **Single-target inner loop (`Rapid Prototyping`):** Use `--target js` for pure library cores, contracts, and JS/web packages; use `--target native` for server, CLI, desktop, and native process or filesystem slices. Defer secondary targets until graduation.
- **Declared contracts (`declare`):** Run `mise exec -- moon check <pkg> --target <target> --deny-warn --warn-list '+68'`. Warning 68 is `declaration_unimplemented`; explicitly enabling it prevents a manifest suppression from hiding a missing implementation. See [MoonBit declarations](https://docs.moonbitlang.com/en/stable/language/fundamentals.html#functions).
- **Formal proofs (`moon prove`):** Enable proofs per package with `proof_enabled = true` in `moon.pkg`, write program contracts with `proof_require` and `proof_ensure` in `.mbt`, and put logical predicates and lemmas in `.mbtp`. Run `mise exec -- moon prove <pkg>` and inspect the goal report (never rely on exit status alone). Record the MoonBit, Why3, and solver versions, configuration, and any proof preludes or overrides. The verifier uses unbounded integers, package-targeted proofs assume their dependencies, and `proof_axiomatized` items are trusted rather than proved; keep runtime boundary, overflow, integration, and target-specific tests. See [MoonBit verification](https://docs.moonbitlang.com/en/stable/language/verification.html).

## Suites and test invariants

- **Unit and white-box tests:** Keep focused unit and regression tests beside each production package (`*_test.mbt` for black-box public API tests; `*_wbtest.mbt` only when white-box coverage of internal transitions is needed). Test every smart-constructor rule on both sides of every limit.
- **Assertions:** Use `moonrockz/expect`. Group related independent assertions with `expect_all` and `s.expect` so one failure does not hide others, keeping prerequisite assertions outside `expect_all`.
- **Property-based laws:** Place algebraic, domain, codec, and parser laws under `tests/<area>-laws/` using `moonrockz/expect`'s `for_all` and MoonBit QuickCheck. Generate valid domain inputs by construction, supply shrinkers that preserve validity, and set explicit seeds, case counts, and size limits so failures reproduce across all four targets.
- **Gherkin acceptance tests:** Write `.feature` scenarios with `moonrockz/moonspec` step definitions under `tests/<area>-acceptance/`. Exercise public APIs only and keep all mutable scenario state inside each `World`.
- **Zero-test guard:** Verify that filtered test runs actually execute tests (inspect `--outline` if a filter matches zero tests). Zero executed tests is never passing evidence.
- **Standalone task scripts:** Package-wide `moon test` excludes standalone `.mbtx` scripts. Test one script on the `wasm` backend with `mise exec -- moon test scripts/<name>.mbtx`, or run the repository's script-test task when `.agents/factory/local.md` defines one.

## File kinds and formatting

- **Source and manifest files:** `.mbt` production and test files, `.mbtp` proof predicate files, `.mbtx` standalone task scripts, `moon.pkg` package manifests, and `moon.mod` / `moon.work` module manifests.
- **Task scripts (`.mbtx`):** Write repository automation in MoonBit as standalone `.mbtx` files under `scripts/` (or under `checks/` for factory checks where permitted), never in bash or PowerShell. Run via `moonx scripts/<name>.mbtx` and declare tasks in `.config/mise/config.toml`.
  - Put `import { ... }` in frontmatter between `----` lines at the top of the file, with the doc comment after frontmatter (prevents `unfenced_import` warnings under `--deny-warn`).
  - Pin every import version and omit any shebang line.
  - Parse CLI arguments once into domain types (`@env.args()` puts the script at index 0) and exit with `1` (failure) or `2` (usage error) through the script's shared `ExitCode` block.
- **Formatting before commit:** Run `mise run format` before committing MoonBit code. Never bypass `moon fmt --check` or commit unformatted `.mbt` or `.mbtx` files.

## Language review checklist

Check these MoonBit-specific items alongside the language-neutral checklist in `.agents/skills/code-review/SKILL.md`:

- **Custom constructors and visibility:** APIs we own use MoonBit custom constructors (`fn T::T(...) -> T raise SomeError`) rather than `::new`. No `pub(all)` struct or public tuple struct exposes fields that let a caller break a domain invariant.
- **Typed errors:** Parse and domain errors use typed `suberror` values. Never match on error message text, and never call `abort` or `panic` for a fault that caller or external input can trigger.
- **Open-closed traits:** Extensible axes use `pub(open) trait` rather than closed matches over hardcoded lists.
- **Immutability:** Public domain values do not leak mutable `Array` or `Map` aliases; use `ReadOnlyArray`, immutable views, or defensive copies.
- **Targets and warnings:** Libraries build and test on `wasm`, `wasm-gc`, `js`, and `native` unless `moon.pkg` documents a target restriction. Per-target code uses `options(targets: ...)` or `#cfg`. Every `warnings` override in `moon.pkg` states its reason and removal condition.
- **Task scripts (`.mbtx`):** No new bash or PowerShell automation; fenced `import { ... }`, pinned versions, no shebang, typed argument parsing, shared `ExitCode`, and shared script helper blocks.
- **Cross-platform MoonBit rules:** Pass the platform as a value (never read `@async.platform` or process environment variables in core domain code); use typed path types instead of raw strings or hardcoded separators; use `remove_tree` instead of `@fs.rmdir(recursive=true)` on Git or read-only trees; pass isolated Git settings to external Git calls; verify new or changed tool pins cover Linux x64, macOS ARM64, Windows x64, and Windows ARM64.
