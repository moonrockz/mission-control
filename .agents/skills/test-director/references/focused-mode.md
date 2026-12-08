# Focused Mode (Opt-In Selected Capability Set)

`Focused` mode is the intermediate verification mode between `Rapid Prototyping` and `Strict`. Use it when you are implementing, refactoring, or hardening a **selected capability set** and want full unit, boundary, law, and in-process acceptance rigor for that capability set **without** running full cross-system integration or end-to-end (E2E) test suites.

All rules in `.agents/skills/test-director/references/non-negotiables.md` still apply.

## Entry rule (explicit user signal + named capability set)

Enter `Focused` mode **only** when the user explicitly requests it and identifies (or confirms) the capability set in scope, for example:
- "focused mode on `<capability>`"
- "use focused capability testing for `<area>`"
- "test only `<capability>` and skip full integration and E2E for now"
- "intermediate mode for `<packages/suites>`"

Never infer this mode silently. If the user has not explicitly asked for `Focused` (or `Rapid Prototyping`), remain in `Strict` mode.

In the campaign flow of `SOFTWARE_FACTORY.md`, the yes of the user to the question at the start of the campaign is this signal for the working branches of the campaign. The capability set of a working branch is the capabilities of its change. See the campaign flow exception in section 6 of `.agents/skills/test-director/references/non-negotiables.md`.

## Mandatory disclosure

In every status update or handoff while in `Focused` mode, state:
1. **Active mode:** `Focused`
2. **Selected capability set:** Exact packages, law suites, and in-process acceptance suites in scope
3. **Checks run:** Exact commands and targets executed
4. **Checks deferred:** Every full integration, E2E, cross-browser, and out-of-scope workspace check deferred until graduation to `Strict`

## Required verification within the selected capability set

Unlike `Rapid Prototyping`, `Focused` mode does **not** cut corners on domain rigor inside the selected capability set:

### 1. Clean compilation with warnings denied across the capability set

- Run `moon check --deny-warn` on every package in the selected capability set across its supported targets (or primary target when a package declares `supported_targets`, such as `js` for `apps/web/*`):
  ```shell
  mise exec -- moon check <pkg1> <pkg2> --deny-warn --target <target>
  ```

### 2. Full unit and smart-constructor boundary tests

- Run the full unit and white-box test suites for every package in the selected capability set (no `-f` cherry-picking once a slice stabilizes).
- Test every smart-constructor rule on **both sides** of each limit and keep regression tests for discovered bugs.
- Group related independent assertions with `expect_all` and `s.expect`, keeping prerequisites outside `expect_all`.

### 3. Property-based laws for the selected capability set

- Add or update property-based laws in the capability's `tests/<area>-laws/` package (valid-by-construction generators, validity-preserving shrinkers, explicit seeds, case counts, and size limits).
- Run the capability's law package across **all of its supported targets** (`wasm`, `wasm-gc`, `js`, `native` for multi-target libraries; `js` for `tests/web-laws`) so cross-target issues are caught before graduation:
  ```shell
  for target in wasm wasm-gc js native; do
    mise exec -- moon test tests/<area>-laws --target "$target"
  done
  ```

### 4. In-process package acceptance tests for the selected capability set

- Run the capability's in-process Gherkin acceptance suite (`tests/<area>-acceptance/`) on its supported target(s) (`js` and/or `native`, or `wasm` where applicable).
- Exercise public APIs only and keep scenario state isolated in each `World`.

### 5. Scoped local validators when relevant

- If OpenSpec artifacts in the capability changed, run `mise run validate:openspec`.
- If `apps/web/` static assets or bundle behavior is part of the selected capability, run `mise run web:assets` or `mise run web:bundle` when checking generated outputs.
- If `.mbtx` task scripts are part of the selected capability, run `mise exec -- moon test scripts/<name>.mbtx` (or `mise run test:scripts`).

## Explicitly deferred checks (outside `Focused` scope)

`Focused` mode intentionally defers heavy cross-system integration, E2E, and unrelated workspace gates until graduation:
- Real-process CLI launch E2E (`mise run test:launch` — `native` and `wasm` binaries)
- Cross-browser Playwright E2E and browser store/SDK runs (`mise run test:browser` — Chromium, WebKit, Firefox across `tests/okf-browser`, `tests/launch-browser`, and `tests/rego-wasm-sdk/browser`)
- External Rego WASM SDK matrices (`mise run test:rego-wasm` — OPA npm and Java SDKs vs. `opa build`), unless Rego WASM SDK compatibility is itself the selected capability
- Docs site E2E (`mise run test:site`), unless `apps/site` is the selected capability
- Unrelated workspace modules and the full workspace gate (`mise run test` across all packages, `mise run check`)

## Example capability-set scopes

| Selected capability set | Packages and suites to run in `Focused` mode | Deferred until `Strict` |
| --- | --- | --- |
| OKF & EARS libraries | `pkgs/okf/*`, `pkgs/ears`, `tests/okf-laws`, `tests/ears-laws` (4 targets), `tests/okf-acceptance`, `tests/ears-acceptance` (`js` + `native`) | `test:browser` (`okf-browser`), `test:launch`, `test:rego-wasm`, unrelated packages |
| Rego core language & evaluator | `pkgs/rego/*`, `tests/rego-laws` (4 targets), `tests/rego-acceptance` (`js` + `native`) | `test:rego-wasm` (Node + Java SDK), `test:browser` (`rego-wasm-sdk/browser`), `test:launch` |
| Workspace & server core | `pkgs/contracts/*`, `pkgs/server/core`, `pkgs/server/backends/*`, `tests/workspace-laws`, `tests/launch-laws` (4 targets), `tests/workspace-acceptance` | `test:launch` (real CLI processes), `test:browser`, `test:rego-wasm` |
| Web UI state, theme, assets, and views | Touched `apps/web/*` sub-packages, `tests/web-laws` (`js`), `mise run validate:web-assets` | `mise run test:browser` (Playwright E2E), `test:launch`, `mise run check` |
| CLI command parsing & output | `apps/cli/command`, `apps/cli/request`, `apps/cli/output`, `tests/cli-laws`, `tests/cli-acceptance` (`js` + `native`) | `mise run test:launch` (`native` + `wasm` binaries), `test:browser`, `mise run check` |

## Graduation checklist (`Focused` -> `Strict`)

Because unit, boundary, law, and in-process acceptance rigor for the selected capability is already in place, graduating from `Focused` to `Strict` focuses on full integration, E2E, and workspace-wide parity before pushing to a pull request, merging, or ticking an OpenSpec task complete. In the campaign flow, the integration branch of the landing wave completes this checklist, and a merge of a working branch into it is not such a merge (section 6 of `non-negotiables.md`).

- [ ] Regenerate embedded assets and bundle with `mise run web:bundle` if `apps/web/` or its dependencies changed.
- [ ] Format all MoonBit files with `mise run format`.
- [ ] Pass `mise run lint` and `mise run validate`.
- [ ] Pass `mise run check` (full workspace `test` across all 4 targets, `test:launch` on `native` and `wasm`, `test:rego-wasm`, and `build`).
- [ ] Pass `mise run test:browser` (Chromium, WebKit, Firefox) if UI, server web UI, OKF browser store, or Rego browser modules changed.
- [ ] Pass `mise run test:scripts` if any `.mbtx` task script or `scripts/features/*.feature` changed.
- [ ] Review the full diff against `.agents/skills/code-review/SKILL.md`.
- [ ] State explicitly in your report that verification has graduated to `Strict` mode with no deferred checks remaining.
