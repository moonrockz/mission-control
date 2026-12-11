# Strict Mode (Default)

`Strict` mode is Mission Control's default verification standard. Use it for all production changes, pre-push verification, pull requests, CI parity, and releases.

All rules in `.agents/skills/test-director/references/non-negotiables.md` apply here.

## Required test layers

### 1. Package unit and smart-constructor boundary tests

- Keep focused unit and regression tests beside each production package (`*_test.mbt` for black-box public API tests; `*_wbtest.mbt` only when white-box coverage of internal transitions is needed).
- Test every smart-constructor rule with boundary values on **both sides** of each limit (valid minimum, valid maximum, just below minimum, just above maximum, empty/whitespace, invalid characters or formats).
- Use `moonrockz/expect` with `expect_all` and `s.expect` for independent assertions, keeping prerequisite checks outside `expect_all`.
- When you fix a bug found by a law test or user report, keep a focused regression test for the discovered counterexample.

### 2. Property-based laws (`tests/<area>-laws/`)

- Add or update property-based laws under `tests/<area>-laws/` for domain types, state transitions, parsers, codecs, and pure web models.
- Use `moonrockz/expect`'s `for_all` with MoonBit QuickCheck.
- Generate valid domain inputs by construction, provide shrinkers that preserve validity, and declare explicit seeds, case counts, and size limits so failures reproduce across machines and backends.
- Verify law packages on all four targets (`wasm`, `wasm-gc`, `js`, `native`) unless `moon.pkg` explicitly restricts `supported_targets` with a comment explaining why (for example, `tests/web-laws` sets `supported_targets = "js"` to match `apps/web/moon.mod`).

### 3. Gherkin acceptance tests (`tests/<area>-acceptance/`)

- Write behavioral scenarios in `.feature` files with `moonrockz/moonspec` step definitions under `tests/<area>-acceptance/`.
- Test through public APIs only and verify observable outcomes, not private internals.
- Keep all scenario state local to each `World`.

### 4. CLI launch acceptance (`mise run test:launch`)

- `mise run test` excludes `tests/launch-acceptance` because it requires built CLI binaries.
- Run `mise run test:launch` to build the command in release mode (`apps/cli/native` for the native form and `apps/cli` for the wasm form) and execute all launch scenarios against **both** the `native` and `wasm` CLI builds.

### 5. Browser E2E and store conformance (`mise run test:browser`)

- Run `mise run test:browser` whenever you change `apps/web/`, server web UI endpoints or bundle, OKF browser storage, or Rego browser policy modules.
- This runs all three Playwright suites in headless Chromium, WebKit, and Firefox:
  - `tests/okf-browser` (OPFS store conformance)
  - `tests/launch-browser` (real server + web UI workflows)
  - `tests/rego-wasm-sdk/browser` (OPA npm SDK policy modules in browsers)
- Run `mise run test:browser -- --install` once on a fresh machine to install the pinned browsers.

### 6. Rego WASM SDK and OPA oracle

- Run `mise run test:rego-wasm` whenever you change Rego compilation, VM evaluation, WASM engine/bundler output, or policy modules. It verifies modules against the OPA npm (Node) and Java SDKs and compares against `opa build`.
- Use `mise run rego:oracle` when adding or auditing Rego v1 syntax, negative syntax fixtures, or compliance corpus cases against the pinned OPA `v1.23.0` oracle.

### 7. Task script tests and OpenSpec validation

- Run `mise run test:scripts` whenever you change `scripts/*.mbtx` or `scripts/features/*.feature`. Package-wide `moon test` excludes standalone `.mbtx` scripts, so `mise run test:scripts` is their test runner (on the `wasm` backend) and verifies shared script copies such as `ExitCode`.
- Per section 6 of `CODING_STANDARDS.md`, CI runs `mise run test`, `mise run validate`, `mise run test:scripts`, `mise run test:browser`, and `mise run test:rego-wasm` only on Linux. Whenever a change touches the shell, a script, a generator, or a test harness, run those checks locally on your system before pushing and record which systems ran them (in the campaign issue and pull request description).
- Run `mise run validate:openspec` (included in `mise run validate`) whenever you touch `openspec/` or OpenSpec checks. It runs `openspec validate --all --strict` and `moon test tests/okf-openspec-acceptance --deny-warn --target js`.
- Factory checks and fixtures live under `checks/`. Baseline validation (`validate:factory`, included in `validate`) checks their formatting, tests and repository behavior. Trial a draft explicitly with `mise run checks -- draft <id>`. See the [factory lifecycle](../../../../SOFTWARE_FACTORY.md#factory-check-lifecycle); a draft trial does not replace the Strict gate.

### 8. Docs site tests

- Run `mise run test:site` when changing `apps/site/` or docs site generation.

### 9. Guest kits of the extension contract (`mise run test:extension-kits`)

- `mise run test` excludes `tests/extension-kits-acceptance` because it requires the example modules of the guest kits.
- Run `mise run test:extension-kits` whenever you change `kits/`, the extension contract or its readers, the extension host, or `scripts/extension-kits.mbtx`. It checks the types and runs the unit tests of each kit, builds the example extension in TypeScript and in Scala, and runs each module through the real extension host. CI runs it inside the consolidated `.github/actions/smoke-tests` job on Linux by default, on Windows/macOS when `ci:windows` / `ci:macos` / `ci:full` is labeled on a pull request, and during releases.

### 10. Declared contracts and formal proofs

- When a change uses `declare` contracts or proof obligations, run the additional checks in [Compiler contracts and formal proofs](contracts-and-proofs.md). Include affected dependency contracts. These checks supplement the gate below.

## Pre-push and pre-PR gate

Before pushing to a pull request, merging, or ticking tasks complete in `openspec/changes/<name>/tasks.md`, run and pass the steps below.

In the campaign flow with landing waves of `SOFTWARE_FACTORY.md`, this gate applies to the integration branch of a landing wave, before its pull request opens and before each later push to that pull request. A merge of a working branch into the integration branch does not need this gate. See the campaign flow exception in section 6 of `.agents/skills/test-director/references/non-negotiables.md`.

In the CI-optimized campaign flow of `SOFTWARE_FACTORY.md`, this gate applies to the integration branch before the final pull request opens and before each later push to that pull request. A squash wave does not need this gate: its gate is `mise run ci:local` (lint, validate and test) on the platform that runs the work. Tick the tasks after this gate, in the first push of the final pull request. See the CI-optimized campaign flow exception in section 6 of `.agents/skills/test-director/references/non-negotiables.md`.

1. **Refresh generated assets and bundle (if web UI or its dependencies changed):**
   ```shell
   mise run web:bundle
   ```
2. **Format MoonBit code:**
   ```shell
   mise run format
   ```
3. **Run the full CI parity gate:**
   ```shell
   mise run check
   ```
   (`mise run check` executes `lint`, `validate`, `test` on all 4 targets, `test:launch` on `native` and `wasm`, `test:rego-wasm`, `test:extension-kits`, and `build`.)
   Do not run lint and validate separately as preliminary steps in the same uninterrupted gate. If a check fails or its relevant inputs change, correct the fault and rerun the affected checks. Record which checks passed for the resulting revision; an incomplete or failed run does not pass this gate. Existing git hooks and the `ci-ok` merge gate still apply.
4. **Run cross-browser E2E checks when relevant:**
   ```shell
   mise run test:browser
   ```
5. **Run task script tests when scripts changed (and local cross-platform checks when touching shell, scripts, generators, or test harnesses):**
   ```shell
   mise run test:scripts
   ```
   When the change touches the shell, a script, a generator, or a test harness, also run `mise run test`, `mise run validate`, `mise run test:scripts`, `mise run test:browser`, and `mise run test:rego-wasm` on your system before pushing (section 6 of `CODING_STANDARDS.md`) and record which systems ran them.
6. **Review the diff** against `.agents/skills/code-review/SKILL.md`.
7. **Select minimal `ci:*` PR labels for OS-specific changes:** Default PR CI runs Linux-only (`0` macOS, `0` Windows). When the PR changes OS-specific behavior (process launching, paths/symlinks, C files, `apps/desktop-host/`, `kits/`, `scripts/dist.mbtx`, or `.github/workflows/`), apply only the minimal matching label (`ci:windows`, `ci:macos`, `ci:binaries`, or `ci:full`) rather than skipping cross-platform checks or defaulting to `ci:full`. If you add or remove a label after CI has already run, select **Re-run all jobs** so `scripts/ci-scope.mbtx` reads live labels and reuses passed slice caches.
8. **CI note:** Push a tick in `openspec/changes/<name>/tasks.md` only after the code checks pass, because a new push cancels an in-flight CI run.
