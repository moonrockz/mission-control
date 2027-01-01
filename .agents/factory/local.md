# Mission Control local factory rules

Repository-specific commands, workspace test suites, multi-suite gates, and review rules for Mission Control. Agents read this file alongside `.agents/factory/profile.md` and the shared core skills under `.agents/skills/`.

## Source-run CLI equivalents and local role overrides

When this file maps a command role or rule differently from `.agents/factory/profile.md`, this file wins. Mission Control builds `mission-control` (`apps/cli`) and `mission-control-tools` (`apps/tools`) from source rather than pinning released binaries, and maps the landing and wave checks below:

| Portable CLI command or role (in core skills / profile) | Mission Control local command |
| --- | --- |
| `wave-gate` role | Lint and validation from the push hook plus affected behavior on the integration branch. The wave proxy is optional. |
| Landing | `mise run verify:landing` before pushing for merge, `mise run verify:ready -- <PR>` for a draft. Follow [the evidence rules](../../SOFTWARE_FACTORY.md#verification-for-the-intended-outcome). |
| `mission-control-tools factory converge --base <base>` | `mise run factory -- converge --base <base>` |
| `mission-control dictionary <command>` | `moon run -q apps/cli -- dictionary <command>` |

Additional local notes for `domain-language` and `delivery-manager`:

- **Project data dictionary files:** `.mission-control/dictionary/` holds `delivery-model.ttl`, `artifact-kinds.ttl`, `software-factory.ttl`, and `local.ttl`. `dictionary add` creates a SKOS concept; a class or property in `delivery-model.ttl` needs a domain and range edited by hand, and a new kind in `artifact-kinds.ttl` also needs `delivery:ArtifactKind` added in the file after `dictionary add`. Run `moon run -q apps/cli -- dictionary format` after any hand edit. `mise run test` verifies dictionary loading, canonical formatting, and label rules.
- **Delivery convergence trial:** See `apps/tools/README.md` for `factory converge` definitions and `checks/drafts/delivery-convergence/README.md` for the trial check.
- **CI failure and retry metrics:** Run `mise run factory:metrics` (`--days <n>`, `--json`) to inspect `run_failures`, `retry_cost`, and `failed_jobs` (documented in `SOFTWARE_FACTORY.md#metrics`) when `delivery-manager` or `test-director` triages recurring CI retries, flakes, or runner starvation.

## Important `moon test` behavior in this workspace

- `moon test <path>` runs tests only for the package at that exact path, **not** its sub-packages. Pass multiple paths to test multiple sub-packages (`mise exec -- moon test apps/web/state apps/web/chrome --target js`), let the shell list them (`mise exec -- moon test apps/web/* --target js`; `/*` goes one folder deep, and `moon check` has the same rule), or use `mise run test` to discover packages recursively from `moon.work`.
- Package-wide `moon test` excludes standalone `.mbtx` scripts. Test one script with `mise exec -- moon test scripts/<name>.mbtx`, or test all scripts with `mise run test:scripts`.
- `mise run test` excludes `tests/launch-acceptance` because it requires built release CLI binaries; run it with `mise run test:launch`.
- `mise run test` excludes `tests/extension-kits-acceptance` because it requires the example modules of the guest kits, which the tools of TypeScript and Scala build; run it with `mise run test:extension-kits`.
- `mise run test` excludes `tests/tutorials-acceptance` because it runs the release build of the `mission-control` command and the tools of the kit tutorials; run it with `mise run test:tutorials`.

## Workspace test suite catalog

Verified against `.config/mise/config.toml`, `scripts/*.mbtx`, `lefthook.yml`, `tests/README.md`, and `tests/*/moon.pkg`.

### Gherkin acceptance suites (`moonrockz/moonspec`)

| Package | Scope | `supported_targets` | Primary runner |
| --- | --- | --- | --- |
| `tests/accounts-acceptance` | Upgrade of the private setup file to version 4 through a real server and its restarts: kept choices, links and credentials, interrupted writes, refused files, return to the earlier file | `native` | `mise run test` / `moon test` |
| `tests/cli-acceptance` | `mission-control kb validate`, `kb rules`, config, JSONL output (in-memory FS) | `js+native` | `mise run test` / `moon test` |
| `tests/ears-acceptance` | All six EARS patterns, malformed sentences, Markdown extraction, spans | `js+native` | `mise run test` / `moon test` |
| `tests/extension-kits-acceptance` | The example extension of the guest kits (`kits/examples/release-notes`) in each language, through the real extension host: shared cases, the readers of Mission Control, two call orders | `native` | `mise run test:extension-kits` |
| `tests/intent-sync-acceptance` | End-to-end OpenSpec & Superpowers adopt, materialize (`Ready` vs `Draft`), `openspec validate --strict`, OKF `x-intent-sync` round-trip, drift, and digest-bound reconcile | `native` | `mise run test` / `moon test` |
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
| `tests/tools-bundle-laws` | The install engine of managed bundles: install, check, refusals, line endings, managed paths, check levels across versions, single-valued selection rules, and agreement of html-design with tools 0.2.0 | All 4 | `mise run test` / `moon test` |
| `tests/web-laws` | `AccessibleLabel`, `Icon`, `Rgb`/WCAG AA contrast, `Route`, `NavHistory`, `BrandConfig`, zoom, `LocalLaunchUrl`, `ReconnectDraft` | `js` | `mise run test` / `moon test` |
| `tests/workspace-laws` | Workspace domain and transition invariants | All 4 | `mise run test` / `moon test` |

### Browser, SDK, fixture, and auxiliary suites

| Path | Scope | Runner |
| --- | --- | --- |
| `tests/okf-browser` | OPFS browser store conformance (Chromium, WebKit, Firefox) | `mise run test:browser` |
| `tests/launch-browser` | Real server + web UI E2E checks (Chromium, WebKit, Firefox; no traces/videos/screenshots) | `mise run test:browser` |
| `tests/rego-wasm-sdk/browser` | Rego policy modules with OPA npm SDK in Chromium, WebKit, Firefox | `mise run test:browser` |
| `tests/rego-wasm-sdk` | Rego policy modules in OPA npm (Node) and Java SDKs vs. `opa build` | `mise run test:rego-wasm` |
| `kits/typescript`, `kits/scala` | Unit tests of the guest kits of the extension contract (`tsc --noEmit` and `bun test`; `scala-cli test` with Scala.js on Node.js), reading each conformance fixture of `kits/contract/v1` | `mise run test:extension-kits` |
| `tests/cli-downloads` | CLI download and release artifact helpers (`native+wasm`) | `mise run test` / `moon test` |
| `tests/openspec-ext-fixtures` | Consumer repository fixture for `apps/openspec-ext` | `mise run openspec:check` |
| `tests/bundle-fixtures/factory` | Consumer repository fixture for the factory bundle (`--agents all --profile scala3-sbt-kyo`) | `mise run factory:bundle:check` |
| `scripts/*.mbtx` | Task script unit tests and `scripts/features/*.feature` (wasm backend) | `mise run test:scripts` |
| `checks/baseline/*` | Baseline factory checks (`agent-routing`, `analysis-boundary`, `ci-runner-budget`, `release-dependency-guards`, `release-environment`) and fixtures | `mise run validate:factory` |
| `apps/site` | Docs site packages, Shiki highlight step, and `_site/` browser smoke test | `mise run test:site` |

Helper packages (not standalone test suites): `tests/launch-program` (`native+wasm`), `tests/rego-wasm-host` (all 4), `tests/rego-wasm-program` (`js+native`).

## Multi-suite conditional gates and local commands

### Conditional `Strict` checks

For [local work with auto-mate](../../README.md#try-auto-mate-locally), use
`auto-mate run verify` for lint and validation together. Use `auto-mate run lint`
for lint alone or `auto-mate run web:bundle` for regeneration. Both bundle
routes include `web:assets`. Run one local route and keep the push hook and
CI unchanged. A standalone `auto-mate run lint:yaml` covers only YAML.

- **Generated web assets and bundle:** Run `mise run web:bundle` or the local auto-mate equivalent whenever `apps/web/`, a package it uses, or the MoonBit/Bun version changes.
- **CLI launch acceptance (`mise run test:launch`):** Builds `apps/cli/native` (`native`) and `apps/cli` (`wasm`) in release mode and executes all launch scenarios against both builds. Included in `mise run check`.
- **Browser scope and WebKit.** Follow [Browser checks](../../SOFTWARE_FACTORY.md#browser-checks) before asking another agent to run the suite. Use `mise run verify:browser` for the combined diff. For independent work, omit product browser tests. For relevant work with incompatible Linux libraries and a selected `test-browser` job, `mise run test:browser -- --defer-webkit` runs Chromium and Firefox locally. State which engines passed and which job still owes coverage. Full local verification uses `mise run test:browser` on a compatible host or the opt-in Docker image. Preserve all three engines at release.
- **Rego WASM SDK and OPA oracle (`mise run test:rego-wasm`):** Required whenever Rego compilation, VM evaluation, WASM engine/bundler output, or policy modules change. Included in `mise run check`. Use `mise run rego:oracle` (pinned OPA `v1.23.0`) when adding or auditing Rego v1 syntax, negative syntax fixtures, or compliance corpus cases.
- **Guest kits (`mise run test:extension-kits`):** Required whenever `kits/`, the extension contract or readers, the extension host, or `scripts/extension-kits.mbtx` change. Included in `mise run check`; `mise run extension:kits` only builds the modules.
- **Tutorials (`mise run test:tutorials`):** Required whenever `docs/tutorials/`, `tests/tutorials-support`, `tests/tutorials-acceptance`, `scripts/test-tutorials.mbtx`, a kit of `kits/`, or the output of a command that a tutorial runs change. For verified release preparation that changes only the two kit tag references in tutorials, the writer comparison and site checks cover those references. Other tutorial changes require the suite. It runs each chain of tutorials in a new empty folder and compares the output with the tutorial (see [Tutorials](../../docs/WRITING_FOR_THE_SITE.md#tutorials)). Included in `mise run check`.
- **Task scripts (`mise run test:scripts`):** Required whenever `scripts/*.mbtx` or `scripts/features/*.feature` change (tests scripts on `wasm` and verifies shared `ExitCode` and helper blocks).
- **Docs site (`mise run test:site`):** Required whenever `apps/site/` or docs site generation changes.
- **OpenSpec validation (`mise run validate:openspec`):** Included in `mise run validate`; runs `openspec validate --all --strict` and `moon test tests/okf-openspec-acceptance --deny-warn --target js`.
- **Factory checks (`checks/`):** Baseline validation (`mise run validate:factory`, included in `mise run validate`) checks formatting, tests, and repository behavior of `checks/baseline/*`. Trial a draft explicitly with `mise run checks -- draft <id>`. See [Factory check lifecycle](../../SOFTWARE_FACTORY.md#factory-check-lifecycle); a draft trial does not replace the `Strict` gate.
- **Local cross-platform checks (section 6 of `CODING_STANDARDS.md`):** CI runs `mise run test`, `mise run validate`, `mise run test:scripts`, `mise run test:browser`, and `mise run test:rego-wasm` only on Linux. Whenever a change touches the shell, a script, a generator, or a test harness, run the affected checks locally before pushing. Record which systems ran them and which selected CI jobs cover the rest. For scripts, run changed suites and shared helper tests locally. The `test-scripts` job covers the full collection.

### Fast inner-loop commands (`Rapid Prototyping`)

```shell
# Type-check and test one package on one target
mise exec -- moon check <pkg> --deny-warn --target <js|native>
mise exec -- moon test <pkg> --target <js|native>
mise exec -- moon test <pkg> --target <js|native> -f "*<pattern>*"
mise exec -- moon test <pkg> --target <js|native> --outline
mise exec -- moon test <pkg/file_test.mbt> --target <js|native> -i 0
mise exec -- moon test apps/web/state apps/web/chrome --target js
mise exec -- moon test scripts/<name>.mbtx

# Narrowed launch and Rego SDK loops
mise run test:launch -- native
mise run test:rego-wasm -- node

# Chromium-only UI prototyping against tests/launch-browser
mise run web:bundle
mise exec -- moon build apps/cli/native --target native --release
NODE_PATH="$(mise where npm:@playwright/test)/lib/node_modules" \
MISSION_CONTROL_TEST_CLI="$(pwd)/_build/native/release/build/moonrockz/mission-control-cli/native/native.exe" \
mise exec -- playwright test -c tests/launch-browser/playwright.config.cjs --project=chromium -g "<pattern>"
```

### Example capability-set scopes (`Focused`)

| Selected capability set | Packages and suites to run in `Focused` mode | Deferred until `Strict` |
| --- | --- | --- |
| OKF & EARS libraries | `pkgs/okf/*`, `pkgs/knowledge/*`, `pkgs/ears`, `tests/okf-laws`, `tests/ears-laws` (4 targets), `tests/okf-acceptance`, `tests/ears-acceptance` (`js` + `native`) | `test:browser` (`okf-browser`), `test:launch`, `test:rego-wasm`, unrelated packages |
| Rego core language & evaluator | `pkgs/rego/*`, `tests/rego-laws` (4 targets), `tests/rego-acceptance` (`js` + `native`) | `test:rego-wasm` (Node + Java SDK), `test:browser` (`rego-wasm-sdk/browser`), `test:launch` |
| Workspace & server core | `pkgs/contracts/app` (plus any other touched `pkgs/contracts/*`), `pkgs/server/core`, `pkgs/server/backends/*`, `tests/workspace-laws`, `tests/launch-laws` (4 targets), `tests/workspace-acceptance` | `test:launch` (real CLI processes), `test:browser`, `test:rego-wasm` |
| Web UI state, theme, assets, and views | `apps/web`, `apps/web/theme`, `apps/web/assets`, `apps/web/ui`, `apps/web/diagrams`, `apps/web/state`, `apps/web/chrome`, `apps/web/plan`, `apps/web/build`, `apps/web/review`, `apps/web/knowledge`, `apps/web/settings` (`moon check --target js`), `apps/web/theme apps/web/assets apps/web/state tests/web-laws` (`js`), `mise run validate:web-assets` | `mise run test:browser` (Playwright E2E), `test:launch`, `mise run check` |
| CLI command parsing & JSONL contract | `apps/cli/command`, `apps/cli/request`, `apps/cli/output`, `tests/cli-laws`, `tests/cli-acceptance` (`js` + `native`) | `mise run test:launch` (`native` + `wasm` binaries), `test:browser`, `mise run check` |

### Strict mode, CI parity, and git hooks

```shell
mise run web:bundle        # includes web:assets
mise run format
mise run lint              # YAML + MoonBit (format check + moon check --deny-warn across workspace and apps/desktop-host)
mise run validate          # workspace packages, versions, web assets, web bundle, OpenSpec, factory checks, and openspec-ext fixture
mise run validate:openspec # OpenSpec validation and repo OpenSpec acceptance tests only
mise run test              # all 4 targets; optional target subset: mise run test -- js native
mise run test:launch
mise run test:browser      # fresh machine: mise run test:browser -- --install
mise run test:rego-wasm
mise run test:extension-kits
mise run test:tutorials
mise run rego:oracle -- version   # subcommands: version | parse <file> | verify-negative [dir] | verify-corpus [dir]
mise run test:scripts      # all task script tests and ExitCode / shared-block checks (scripts/test-scripts.mbtx)
mise run test:native-zig   # manual diagnostic that repeats the native tests with Zig
mise run test:site
mise run check             # lint, validate, test, test:launch, test:rego-wasm, test:extension-kits, test:tutorials, build
mise run ci:local -- --level wave   # --level wave|check|full; --fail-fast; --report <file.json>; --linux (--linux-platform linux/amd64|linux/arm64)
```

Git hooks (`lefthook.yml`, install once with `mise run hooks:install`):
- `pre-commit` runs `mise run format:staged` for staged `.mbt`, `.mbtx` and `.mbt.md` files. This local hook rule also applies to spikes. Run the type check separately when required. The push hook and CI run it through lint.
- **`pre-push`:** `mise run lint` and `mise run validate` (use the hook for this evidence)

## Security and harness isolation (Mission Control)

- Keep secret redaction intact in test harnesses (`tests/launch-acceptance` and `tests/launch-browser` redact tokens and keys as `SECRET`).
- Keep Playwright traces, videos, and screenshots disabled in `tests/launch-browser/playwright.config.cjs`, because browser artifacts can contain a server access link.
- In launch and browser tests, give each scenario its own temporary directory, `MISSION_CONTROL_HOME`, and free-port instance (such as `review-42`), and stop any started server on cleanup.

## Scarce-runner CI and review rules (Mission Control)

- Keep OS-agnostic unit, law, and acceptance tests on Linux (`mise run test` / `mise run check`). Add a test to `.github/actions/smoke-tests/action.yml` **only** when its behavior depends on the operating system (processes, paths/symlinks, native C/Clang/Extism compilation, desktop packaging, archive installation, or guest-kit toolchains).
- Never bypass or weaken `checks/baseline/ci-runner-budget/` (`mise run validate:factory`). Do not add a `pull_request` trigger to release workflows, do not add an ungated macOS or Windows job to `.github/workflows/ci.yml`, do not split `.github/workflows/smoke-tests.yml` into multiple jobs per OS, and do not schedule more than one `macos-latest` runner concurrently in any workflow without `needs` ordering.
- **Minimal `ci:*` PR labels:** Default PR CI runs Linux-only (`0` macOS, `0` Windows). When a PR touches OS-specific behavior (process launching, paths/symlinks, C files, `apps/desktop-host/`, `kits/`, `scripts/dist.mbtx`, or `.github/workflows/`), run local cross-platform checks and apply only the minimal matching PR label (`ci:windows`, `ci:macos`, `ci:binaries`, or `ci:full`) rather than skipping cross-platform checks or defaulting to `ci:full`. After changing labels on an open PR, select **Re-run all jobs** so `scripts/ci-scope.mbtx` reads live labels and reuses passed slice caches.
- **CI merge gate:** `ci-ok` is the required merge gate for CI checks, alongside `UI screenshots` (`.github/workflows/ui-screenshots.yml`) for PR screenshot evidence. Push a tick in `openspec/changes/<name>/tasks.md` only after the code checks pass, because a new push cancels an in-flight CI run.
- **UI screenshots in pull requests (`UI screenshots`):** Pull requests touching `apps/web/`, `apps/desktop-host/`, `apps/site/`, or `site/` (excluding Markdown, tests, `*/moon.mod`, `apps/desktop-host/proton.project.json`, and documentation-only `site/assets/screenshots/*`) — or carrying the `ui-change` label for UI changes outside those paths — must embed at least one HTTPS image with descriptive alt text under `## Screenshots` (or `## Screens`) in the PR description. Capture the current build with fictional sample data (check the entire image for names, addresses, access links, and secrets), show Before and After at the same size when a control moves or a layout changes, and refresh images after visual revisions. Updating a guide alone leaves PR readers without that context. Editing the PR description or toggling labels re-runs the check automatically. Reviewers verify that embedded images load, match the current UI, and cover each visible change. See [Show UI changes in pull requests](https://github.com/moonrockz/moonbase/blob/main/kb/standards/ui-screenshots.md).

## Mission Control review additions

Check these repository-specific items in addition to `.agents/skills/code-review/SKILL.md` and `.agents/factory/profile.md`:

- **I/O boundary packages:** Keep I/O strictly inside `scripts/`, standalone `checks/` entrypoints, `apps/` entrypoints (`apps/cli`, `apps/web`, `apps/desktop-host`, `apps/tools`), OKF store packages (`pkgs/knowledge/fs`, `fs/node`, `fs/browser`, `idb`), `pkgs/server` (excluding pure `pkgs/server/access`, `pkgs/server/core`, `pkgs/server/runs`, and `pkgs/server/backends/*`), and `tests/`.
- **Platform mapping singleton:** Do not add a new copy of the shell function that converts machine platform into `@core.Platform` (use `machine_platform()` in `pkgs/server` for server-importing packages).
- **GitHub Actions:** Apply [the workflow and script boundary](../../CODING_STANDARDS.md#github-actions) to workflows and composite actions. Flag new or changed inline logic, including one-liners and `actions/github-script` bodies. Name the step and suggest a checked-in task. Verify the direct script tests and the YAML wiring separately. Allow direct invocations, including wrapped commands, and documented bootstrap steps.
- **Task script shared blocks:** Verify shared `ExitCode` and helper blocks in `scripts/*.mbtx` with `mise run test:scripts` (`scripts/test-scripts.mbtx`).
- **Scarce-runner workflow regressions:** Flag any workflow change violating `checks/baseline/ci-runner-budget/`, any OS-agnostic test added to `.github/actions/smoke-tests/action.yml`, or any PR touching OS-specific code without local cross-platform evidence or the minimal `ci:*` PR label.
- **Open vocabulary:** Flag a closed list of names for a domain concept that a workspace can extend in RDF, a kind that an unknown value makes unreadable, and an extension whose only test is that the dictionary lists it. The rule is in section 2 of `CODING_STANDARDS.md`, and the decision is `kb/mission-control/decisions/0026-the-vocabulary-is-open.md`.
- **User documentation and UI screenshot parity:** Flag any change that a user or an integrator sees — visible UI (`apps/web/`, `apps/desktop*`), CLI commands (`apps/cli/`), a user workflow, the public API of a package, the extension contract, or a guest kit (`kits/`) — that omits a paired user-documentation update (a guide under `docs/guides/`, a tutorial under `docs/tutorials/`, or a module/package `README.md` or `README.mbt.md`) and has no explicit note. Visible UI changes also refresh their orientation screenshots. An explicit note must explain why no user or integrator surface changed, or name the page and section that already describe the new behavior (a note without a page and section does not close the finding). In a campaign flow (`SOFTWARE_FACTORY.md`), the update can land in the integration pull request of the wave rather than the release pull request (report a missing update on a working branch as a finding that must close before that integration pull request opens). Note when a `user-docs` doc review (`.agents/skills/user-docs/SKILL.md`) is needed.
- **Adversarial review security examples:** Security boundaries in Mission Control include path containment, trust tiers, and user-supplied Rego policies (non-termination, unauthorized data reads, missing depth/size/count limits).

## Performance benchmarks and hot paths (Mission Control)

When running `.agents/skills/performance-auditor/SKILL.md` or `.agents/skills/performance-reviewer/SKILL.md` in Mission Control, use these repository-specific measurement harnesses and hot paths alongside the standard verification roles in `.agents/factory/profile.md`:

- **Server analysis & workspace-problems benchmark:** `mise run bench:server` (options: `mise run bench:server -- native`, `mise run bench:server -- wasm`, `--json`). Builds the release CLI binary for the selected target and runs the `pkgs/server` harness against a synthetic ~300-document + two 1 MB document workspace, reporting 10 phase timings (`stat_walk_ms`, `rule_plan_ms`, `bundle_parse_ms`, `views_ms`, `validate_ms`, `score_ms`, `hub_max_reply_parse_ms`, `warm_board_ms`, `edit_1_doc_ms`, `max_hub_ping_ms`) and 7 `list_workspace_problems` metrics (`problems_warm_ms`, `problems_outside_first_ms`, `problems_outside_warm_ms`, `problems_extension_first_ms`, `problems_extension_repeat_ms`, `problems_reply_bytes`, `problems_reply_max_bytes`).
- **Key Mission Control hot paths:**
  - `pkgs/server` analysis worker loop, incremental file stat-walk, workspace problem derivation, and JSON-RPC reply sizing.
  - `pkgs/okf/*` and `pkgs/knowledge/*` Markdown/frontmatter parsing, link/backlink indexing, rule-plan merging, validation, and exact decimal scoring (`pkgs/numerics`).
  - `pkgs/rego/*` parser, VM evaluator, step-budget enforcement, and Wasm policy bundling across `wasm`, `wasm-gc`, `js`, and `native`.
  - `apps/web/` client bundle size (`pkgs/server/ui/bundle.mbt` built by `mise run web:bundle`) and interactive view derivation/rendering on large workspaces.
- **Cross-target check:** Library optimizations in `pkgs/` must preserve correctness and avoid material regressions across `wasm`, `wasm-gc`, `js`, and `native` (run `mise run bench:server -- native` and `mise run bench:server -- wasm` when tuning shared server/analysis paths).
