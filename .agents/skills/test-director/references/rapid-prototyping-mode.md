# Rapid Prototyping Mode (Opt-In Fast Inner Loop)

`Rapid Prototyping` mode minimizes feedback time while you explore an idea, validate a design hypothesis, or iterate on one vertical slice.

All rules in `.agents/skills/test-director/references/non-negotiables.md` still apply.

## Entry rule (explicit user signal only)

Enter `Rapid Prototyping` mode **only** when the user explicitly requests it, for example:
- "rapid prototyping"
- "fast inner loop"
- "prototype quickly"
- "spike this first"
- "skip the full test matrix for now"

Never infer this mode from urgency, task size, or time pressure. If the user has not explicitly asked for `Rapid Prototyping`, remain in `Strict` mode.

In the campaign flow of `SOFTWARE_FACTORY.md`, the yes of the user to the question at the start of the campaign is this signal for the working branches of the campaign. See the campaign flow exception in section 6 of `.agents/skills/test-director/references/non-negotiables.md`.

## Mandatory disclosure

In every status update or handoff while in `Rapid Prototyping` mode, state:
1. **Active mode:** `Rapid Prototyping`
2. **Checks run:** Exact commands, packages, targets, and filters executed
3. **Checks deferred:** Every check skipped during the inner loop that must run before graduation

## Thin-slice inner-loop rules

### 1. Test one thin vertical slice

- Focus on the single touched package or feature path that proves or disproves the current hypothesis.
- Prefer fast feedback (seconds) so you can inspect results and adjust immediately.

### 2. Run one target only

- Run only the single backend that matches the slice instead of all four targets (`wasm`, `wasm-gc`, `js`, `native`):
  - Use `--target js` for pure library cores, contracts, and `apps/web/*` packages.
  - Use `--target native` for `pkgs/server`, `apps/cli`, `apps/desktop`, and native process or filesystem slices.
- Defer multi-target runs (`wasm`, `wasm-gc`, and secondary backends) until graduation.

### 3. Use package-scoped and test-filtered commands

- Compile-check only the touched package with warnings denied:
  ```shell
  mise exec -- moon check <pkg> --deny-warn --target <target>
  ```
- Run only the touched package and filter to relevant tests with `-f` (glob with `*` and `?`) or `-i` (test index in a single file):
  ```shell
  mise exec -- moon test <pkg> --target <target> -f "*<pattern>*"
  ```
- Remember that `moon test <pkg>` tests only the package at that exact path, not its sub-packages. Pass each touched sub-package explicitly (for example, `mise exec -- moon test apps/web/state apps/web/chrome --target js`).
- Skip full workspace sweeps (`mise run test` and `mise run check`) during the inner loop.

### 4. Interactive UI and browser prototyping

- Verify pure UI transitions first in `apps/web/state` on `js`:
  ```shell
  mise exec -- moon check apps/web/state --deny-warn --target js
  mise exec -- moon test apps/web/state --target js -f "*<pattern>*"
  ```
- When you need real browser verification, rebuild only the web bundle and native CLI, then run **Chromium only** with a targeted test grep against `tests/launch-browser`:
  ```shell
  mise run web:bundle
  mise exec -- moon build apps/cli --target native --release
  NODE_PATH="$(mise where npm:@playwright/test)/lib/node_modules" \
  MISSION_CONTROL_TEST_CLI="$(pwd)/_build/native/release/build/moonrockz/mission-control-cli/mission-control-cli.exe" \
  mise exec -- playwright test -c tests/launch-browser/playwright.config.cjs --project=chromium -g "<pattern>"
  ```
- Defer WebKit, Firefox, `tests/okf-browser`, and `tests/rego-wasm-sdk/browser` until graduation.

### 5. Defer secondary platforms and cross-SDK matrices

While iterating inside the inner loop, defer:
- `wasm` CLI launch scenarios (`mise run test:launch -- wasm`; if launch verification is needed during prototyping, run `mise run test:launch -- native` only)
- Java OPA SDK and full cross-SDK Rego matrices (`mise run test:rego-wasm`; if needed during prototyping, run `mise run test:rego-wasm -- node`)
- Multi-target property-based law sweeps across `wasm`, `wasm-gc`, `js`, and `native`
- Full `mise run check`

### 6. Keep test depth proportionate while prototyping

- Start with focused unit, state, or slice tests that verify real behavior with `moonrockz/expect` and prove or disprove the hypothesis fast.
- Do not write fake or placeholder assertions.
- Expand to full smart-constructor boundary matrices, QuickCheck property laws, Gherkin acceptance scenarios, and cross-browser/multi-target coverage when graduating to `Strict` mode.

## Graduation checklist (`Rapid Prototyping` -> `Strict`)

Complete every applicable item before pushing to a pull request, merging, or ticking an OpenSpec task complete. In the campaign flow, the integration branch of the landing wave completes this checklist, and a merge of a working branch into it is not such a merge (section 6 of `non-negotiables.md`).

- [ ] Expand prototype tests to cover both sides of every smart-constructor limit.
- [ ] Add or update `tests/<area>-laws/` properties (valid-by-construction generators, validity-preserving shrinkers, explicit seeds, case counts, size limits) and `tests/<area>-acceptance/` Gherkin scenarios where required.
- [ ] Regenerate embedded assets and bundle with `mise run web:bundle` if `apps/web/` or its dependencies changed.
- [ ] Format all MoonBit files with `mise run format`.
- [ ] Pass `mise run lint` and `mise run validate`.
- [ ] Pass `mise run check` (all 4 targets, `test:launch` native + wasm, `test:rego-wasm`, and `build`).
- [ ] Pass `mise run test:browser` (Chromium, WebKit, Firefox) if UI, server web UI, OKF browser store, or Rego browser modules changed.
- [ ] Pass `mise run test:scripts` if any `.mbtx` task script or `scripts/features/*.feature` changed.
- [ ] Review the full diff against `.agents/skills/code-review/SKILL.md`.
- [ ] State explicitly in your report that verification has graduated to `Strict` mode with no deferred checks remaining.
