# Design

## Context

See [proposal.md - Why](proposal.md#why) for the motivation and [specs/](specs/) for the requirements.

Observed facts from the v0.14.0 release runs (`48597486126`, `48597486181`, `48604471413`, `48604471623`), current workflows, and the pre-implementation adversarial review (Claude Opus 5.5, high effort):

- GitHub cancels hosted `macos-latest` jobs that wait 15 minutes without acquiring a runner. On v0.14.0, `ci.yml` (3 `macos-latest`) and `release.yml` Wave 1 (4 `macos-latest`) started at the same second (`17:27:57Z`), queuing 7 `macos-latest` and 9 `windows-latest` jobs simultaneously and requiring 6 attempts (2h 26m) to publish.
- `.github/workflows/smoke-tests.yml` fans out into 3 separate jobs per OS (`test-launch` ~15 min, `test-extension-kits` ~2 min, `check-desktop` ~30–45 s), even though `.github/actions/setup` installs the full MoonBit toolchain (`MOON_HOME/include/moonbit.h`) on Linux and macOS and `hustcer/setup-moonbit` does the same on Windows.
- `.github/workflows/release.yml` currently triggers on `pull_request` for almost every code path (`apps/cli/**`, `apps/web/**`, `pkgs/server/**`, `pkgs/okf/**`, etc.), adding 9 non-Linux runners and duplicating `binaries.yml` on ordinary pull requests.
- Since December 2, 2026, GitHub blocks `pull_request_target` by default in all public repositories unless an explicit Actions event policy is configured (`gh api repos/moonrockz/mission-control/actions/policies` returns `total_count: 0`).
- On a GitHub Actions workflow re-run, GitHub preserves the initial `GITHUB_EVENT_PATH` payload from attempt 1, so `github.event.pull_request.labels` is stale unless fetched live from `GET /repos/{owner}/{repo}/pulls/{number}`.
- In GitHub Actions, a skipped upstream job causes downstream jobs with implicit `success()` (such as `release` depending on `publish`) to be skipped as well, and `cancelled()` reports workflow cancellation rather than a cancelled needed job. An explicit `if: always()` gate job inspecting `toJSON(needs)` avoids both defects.
- A job-level `if:` cannot reference the `matrix` context, so conditionally skippable smoke platforms must be separate static jobs rather than rows of one static matrix.
- A local composite action (`uses: ./.github/actions/...`) requires `actions/checkout` to run in the caller first, needs explicit `shell:` on every `run:` step, and cannot access `secrets` directly.

## Goals / Non-Goals

**Goals:**

- Reduce unlabeled PR and `push` to `main` scarce-runner usage to 0 macOS and 0 Windows runners.
- Allow opting into Windows, macOS, and binary cross-build checks on a pull request via additive `ci:*` labels (picked up on push or on "Re-run all jobs" via live API lookup, reusing passed slice caches) without adding a `pull_request_target` workflow.
- Reduce peak simultaneous `macos-latest` demand during a release from 7 to 1 (total 2 sequential acquisitions) while keeping `smoke-desktop` on a fresh machine that did not build the desktop app.
- Provide an explicit, audited admin `workflow_dispatch` smoke-override guard on both release workflows, paired with a strict `release-ok` / `release-tools-ok` gate job that blocks on cancelled/failed/unexpected-skip jobs and lets intentional admin skips reach `publish` and `release`.
- Enforce the scarce-runner budget mechanically in `mise run validate:factory` via `checks/baseline/ci-runner-budget/` using DAG concurrency analysis.

**Non-Goals:**

- Auto-triggering re-runs on label edits via `pull_request_target` (requires an external GitHub Actions event policy and adds privileged surface).
- Moving `MOONCAKES_USER_TOKEN` into a protected GitHub Environment (tracked as a future option if non-admin `write` collaborators are added).
- Changing the JSON schema (`format: 1`) of `scripts/factory-metrics.mbtx`.
- Moving `smoke-darwin-x64` in `release.yml` off `macos-15-intel` onto Rosetta 2.
- Cross-run artifact reuse (`reuse_run_id`) during an admin override release.
- Scheduled nightly cross-platform runs on `main`.

## Decisions

The worked example follows a feature pull request that changes `apps/cli/main.mbt`, adds `ci:macos` after Linux passes and clicks "Re-run all jobs", merges to `main`, and later ships in a release. [Label-gated CI flow](#label-gated-ci-flow) and [Consolidated release flow](#consolidated-release-flow) show the end-to-end execution.

#### Label-gated CI flow

```mermaid
sequenceDiagram
    participant Dev as Contributor
    participant PR as Pull Request
    participant CI as ci.yml (pull_request)
    participant API as GitHub API
    participant Cache as Actions Cache

    Dev->>PR: Push code (no ci:* label)
    PR->>CI: Trigger pull_request
    CI->>API: lint: GET /pulls/{n} (labels = none)
    CI->>CI: Run Linux jobs + smoke-tests-linux (0 macOS, 0 Windows)
    CI->>Cache: ci-ok verifies selected slices succeeded, saves ci-linux-passed-<code-sha>

    Dev->>PR: Add label ci:macos, click "Re-run all jobs"
    PR->>CI: Re-run pull_request workflow
    CI->>API: lint: GET /pulls/{n} (live labels = [ci:macos])
    CI->>Cache: Lookup ci-linux-passed-<code-sha> (HIT -> linux-scope=skip)
    CI->>Cache: Lookup ci-macos-passed-<code-sha> (MISS -> macos-scope=run)
    CI->>CI: Run smoke-tests-macos (1x macos-latest)
    CI->>Cache: ci-ok verifies smoke-tests-macos == success, saves ci-macos-passed-<code-sha>
```

#### Consolidated release flow

```mermaid
flowchart LR
    P["plan (ubuntu-latest)<br/>parses skip_*_smoke + admin guard"] --> V["validate (ubuntu-latest, ~30m)"]
    P --> B1["binaries (5x ubuntu, 1x windows-latest)"]
    P --> D1["build-desktop<br/>(1x ubuntu-22.04, 1x windows-latest, 1x macos-latest)"]
    P --> S["site-asset (ubuntu-latest)"]

    B1 & D1 --> PK["build / pack dist/ (ubuntu-latest, ~5m)"]

    PK --> SL["smoke-linux + smoke-desktop-linux<br/>+ smoke-engine"]
    PK --> VM["verify-macos (1x macos-latest)<br/>if: skip_macos_smoke != 'true'<br/>1. smoke + smoke-desktop [clean]<br/>2. checkout + smoke-tests"]
    PK --> VW["verify-windows (1x windows-latest)<br/>if: skip_windows_smoke != 'true'<br/>1. smoke + smoke-desktop [clean]<br/>2. checkout + smoke-tests"]
    PK --> MX["smoke-darwin-x64 (1x macos-15-intel)<br/>if: skip_macos_smoke != 'true'"]
    PK --> WA["smoke-windows-arm64 (1x windows-11-arm)<br/>if: skip_windows_smoke != 'true'"]

    V & SL & VM & VW & MX & WA --> OK["release-ok (if: always())<br/>allows skipped ONLY if plan skipped it"]
    OK --> PUB["publish (ubuntu-latest)"]
    PUB & S --> REL["release (ubuntu-latest)"]
```

### RUN-1. Linux-only default CI on pull requests and `main`

In the worked example, pushing `apps/cli/main.mbt` to an unlabeled pull request runs only the Linux jobs in `ci.yml` (`lint`, `build`, `build-portable`, `test`, `test-portable`, `test-native-zig`, `test-scripts`, `test-browser`, `test-rego-wasm`, `smoke-tests-linux`, and `site`). `smoke-tests-windows`, `smoke-tests-macos`, `binaries`, and `cross-build` are skipped. When the pull request merges into `main`, `push` to `main` also runs Linux-only (as does `merge_group`).

This eliminates both per-PR scarce-runner burn and the `ci.yml` / `release.yml` collision on release merges (where 3 CI + 4 Release `macos-latest` jobs previously competed at T+0).

Alternatives considered:
- **Keep Windows smoke tests and `binaries (windows-x64)` on default PRs:** Still acquires 2–4 Windows runners per PR and duplicates `release.yml`'s binary build (`moonbase-cot`).
- **Auto-select macOS/Windows on version-bump PRs (`moon.mod`):** Doubles macOS usage per release because `release.yml` runs full macOS/Windows verification immediately on merge to `main`.

### RUN-2. Additive `ci:*` labels with live API lookup on re-run (no `pull_request_target`)

Four additive repository labels control optional non-Linux slices on pull requests:

| Label | Slices selected (in addition to Linux) |
| --- | --- |
| *(none)* | Linux only |
| `ci:windows` | `smoke-tests-windows` (`1x windows-latest`) |
| `ci:macos` | `smoke-tests-macos` (`1x macos-latest`) |
| `ci:binaries` | `binaries` + `cross-build` (`5x ubuntu-latest`, `1x windows-latest`) |
| `ci:full` | `ci:windows` + `ci:macos` + `ci:binaries` |

Manual `workflow_dispatch` runs of `ci.yml` accept a `slices` input (`linux`, `windows`, `macos`, `binaries`, `full`, or a comma-separated list, defaulting to `linux`).

Because GitHub blocks `pull_request_target` by default in public repositories since December 2, 2026 (requiring an external Actions event policy and adding an `actions: write` privileged workflow), this design intentionally omits a `ci-request.yml` workflow. To add or remove a `ci:*` label without pushing a commit, a contributor toggles the label on the pull request and clicks **"Re-run all jobs"** (or runs `gh run rerun <id>`). Because GitHub freezes `GITHUB_EVENT_PATH` across re-runs, `scripts/ci-scope.mbtx` fetches live PR labels via `GET /repos/{owner}/{repo}/pulls/{number}` when `GITHUB_EVENT_NAME == "pull_request"` and `GITHUB_TOKEN` is present (`pull-requests: read` on `lint`).

Alternatives considered:
- **Separate `ci-request.yml` on `pull_request_target`:** Blocked by default since December 2, 2026 unless an external Actions event policy is configured, cannot be verified before merge, and adds privileged `actions: write` surface.
- **Adding `labeled` directly to `ci.yml`:** Cancels in-progress runs on unrelated labels (`bug`, `documentation`).

### RUN-3. Three smoke caller jobs, per-slice cache records, and strict `ci-ok`

`ci.yml` splits smoke tests into three caller jobs so each OS has an independent job result and slice gate:
- `smoke-tests-linux` (`runners: '["ubuntu-latest"]'`, `if: needs.lint.outputs.linux-scope == 'run'`)
- `smoke-tests-windows` (`runners: '["windows-latest"]'`, `if: needs.lint.outputs.windows-scope == 'run'`)
- `smoke-tests-macos` (`runners: '["macos-latest"]'`, `if: needs.lint.outputs.macos-scope == 'run'`)

`.github/actions/scope` runs `scripts/ci-scope.mbtx` and checks four independent Actions cache keys for same-repo pull requests (`ci-linux-passed-<code-sha>`, `ci-windows-passed-<code-sha>`, `ci-macos-passed-<code-sha>`, `ci-binaries-passed-<code-sha>`). It emits `linux-scope`, `windows-scope`, `macos-scope`, and `binaries-scope` (`run` or `skip`) plus the four cache keys. A slice is `run` only when the change has code, the slice is selected by the event/labels, and its cache lookup missed.

`ci-ok` (`if: always()`) depends on every job in `ci.yml` (removing the old `macos-passed` job). It checks `toJSON(needs)` against the four scope outputs:
- Every job belonging to a slice with scope `run` **must** have result `success` (refusing `failure`, `cancelled`, or an unexpected `skipped`).
- Every job belonging to a slice with scope `skip` must have result `success` or `skipped`.
- On a same-repo pull request, `ci-ok` saves the cache record for each slice whose scope was `run` and whose jobs all succeeded.

### RUN-4. Remove `pull_request` from `release.yml`

`.github/workflows/release.yml` drops `on.pull_request`, the `scope` (`release-dry-run`) step in `plan`, and `dry-run-ok`, matching `.github/workflows/release-tools.yml`. `scripts/release.mbtx` removes `PullRequest` from `RunTrigger` so only `push` and `workflow_dispatch` are accepted. Branch release dry runs use `gh workflow run release.yml --ref <branch> -f dry_run=true`. This resolves `moonbase-cot`.

### RUN-5. Shared composite action `.github/actions/smoke-tests` and Release Wave 1 / Wave 2

Every caller runs `actions/checkout@v6` **before** calling `./.github/actions/smoke-tests` (required by GitHub Actions for local composite actions). `.github/actions/smoke-tests/action.yml` accepts `github-token` as an input (no `secrets` context inside a composite action), specifies an explicit `shell:` on every `run:` step, installs the platform toolchain (`./.github/actions/setup` with `include-task-tools: 'true'` on Linux/macOS; `windows-unzip`, `hustcer/setup-moonbit`, `jdx/mise-action` on Windows) plus the Coursier cache, and runs sequentially:
1. `check-desktop` (using `${MOON_HOME:-$(dirname "$(command -v moon)")/..}/include` for `clang -fsyntax-only` + `moon check --deny-warn --target native` in `apps/desktop-host`).
2. `mise run test:extension-kits`.
3. `test-launch` (native and wasm) and the platform whitebox/acceptance tests.

`.github/workflows/smoke-tests.yml` collapses from 3 jobs per OS to **1 job per OS** (`smoke-tests (${{ matrix.os }})`, timeout 45 min) doing `actions/checkout@v6` then `./.github/actions/smoke-tests`.

In `.github/workflows/release.yml`:
- **Wave 1 (Build):** `validate`, `site`, `binaries` (`1x windows-latest`, `5x ubuntu-latest`), and `build-desktop` (`1x ubuntu-22.04`, `1x windows-latest`, `1x macos-latest`). Peak `macos-latest` demand = **1**.
- **Pack:** `build` packs `dist/` and `extension-smoke/` on `ubuntu-latest`.
- **Wave 2 (Clean post-build verification):**
  - `verify-macos` (`1x macos-latest`, `if: needs.plan.outputs.skip-macos-smoke != 'true'`, timeout 45 min): downloads `dist/` and `extension-smoke/` first on the clean machine, runs `darwin-arm64` archive smoke (`version` + `kb validate`) and `smoke-desktop` (`darwin-arm64`), then runs `actions/checkout@v6` and `./.github/actions/smoke-tests`.
  - `verify-windows` (`1x windows-latest`, `if: needs.plan.outputs.skip-windows-smoke != 'true'`, timeout 45 min): downloads `dist/` first on the clean machine, runs `windows-x64` archive smoke (`version`) and `smoke-desktop` (`windows-x64`), then runs `actions/checkout@v6` and `./.github/actions/smoke-tests`.
  - `smoke-linux` (matrix: `linux-x64`, `linux-x64-musl`, `linux-arm64`), `smoke-desktop-linux` (`ubuntu-22.04`), and `smoke-engine` (`ubuntu-latest`) always run.
  - `smoke-darwin-x64` (`macos-15-intel`, `if: needs.plan.outputs.skip-macos-smoke != 'true'`) and `smoke-windows-arm64` (`windows-11-arm`, `if: needs.plan.outputs.skip-windows-smoke != 'true'`) are separate static jobs so job-level `if:` skips them without acquiring a runner.

### RUN-6. Audited admin smoke-override guard and `release-ok` / `release-tools-ok` gate

Both `.github/workflows/release.yml` and `.github/workflows/release-tools.yml` add two `workflow_dispatch` boolean inputs (default `false`): `skip_macos_smoke` and `skip_windows_smoke`.

`scripts/release.mbtx` and `scripts/release-tools.mbtx` parse both flags into a typed `SmokeOverride` (`{ skip_macos : Bool, skip_windows : Bool }`, rejecting any string other than `"true"`, `"false"`, or `""`). If either flag is `true`:
1. The script requires `GITHUB_EVENT_NAME == "workflow_dispatch"` (refusing `push`).
2. The script reads `GITHUB_TRIGGERING_ACTOR` (falling back to `GITHUB_ACTOR` when empty) so a non-admin re-running an earlier admin run cannot inherit the override.
3. The script queries `GET /repos/{owner}/{repo}/collaborators/{actor}/permission` using `GH_TOKEN` and parses the `permission` field into a typed `ActorRole` (`Admin` vs `NonAdmin`). Only `Admin` is accepted; any other role or API error stops `plan` with a typed error before any build starts.
4. `plan` writes `skip-macos-smoke` and `skip-windows-smoke` to `GITHUB_OUTPUT` and appends an audit warning naming the actor and skipped platforms to `GITHUB_STEP_SUMMARY`.

Note on trust model: because `MOONCAKES_USER_TOKEN` remains a repository secret, this script check is an **audited workflow guard** against accidental or unauthorized invocations on `main`, not a branch-isolation security boundary against a malicious `write` collaborator dispatching a modified branch.

To prevent skipped smoke jobs from cascading into a skipped `release` job (and to guarantee that a queue-cancelled `verify-macos` job always stops publication), `release.yml` adds `release-ok` (`runs-on: ubuntu-latest`, `if: always()`) depending on `[plan, validate, build, smoke-linux, smoke-desktop-linux, smoke-engine, verify-macos, smoke-darwin-x64, verify-windows, smoke-windows-arm64]`. Its script checks `toJSON(needs)`:
- `plan`, `validate`, `build`, `smoke-linux`, `smoke-desktop-linux`, and `smoke-engine` must be `success` (when `release == 'true'` or `dry_run == 'true'`).
- `verify-macos` and `smoke-darwin-x64` must be `success` when `skip-macos-smoke != 'true'`, or `skipped` when `skip-macos-smoke == 'true'`.
- `verify-windows` and `smoke-windows-arm64` must be `success` when `skip-windows-smoke != 'true'`, or `skipped` when `skip-windows-smoke == 'true'`.
- Any `failure`, `cancelled`, or unexpected `skipped` fails `release-ok`.
- `publish` depends on `[plan, release-ok]` and `release` depends on `[plan, publish, site]` with standard `success()` propagation.

### RUN-7. Consolidate `release-tools.yml` into static per-OS smoke jobs and `release-tools-ok`

In `.github/workflows/release-tools.yml`, split `smoke` into three static jobs:
- `smoke-linux` (matrix: `linux-x64` on `ubuntu-latest`, `linux-arm64` on `ubuntu-24.04-arm`) — always runs.
- `smoke-macos` (`runs-on: macos-latest`, `if: needs.plan.outputs.skip-macos-smoke != 'true'`) — acquires **one** `macos-latest` runner, verifies attestations and runs `scripts/smoke-tools.mbtx` for both `darwin-arm64` (native) and `darwin-x64` (Rosetta 2, preserving `lipo -archs` and `arch -x86_64`).
- `smoke-windows` (`runs-on: windows-latest`, `if: needs.plan.outputs.skip-windows-smoke != 'true'`) — verifies and runs `windows-x64`.

Add `release-tools-ok` (`if: always()`) with the same strict `toJSON(needs)` check as `release-ok`, and make `release` depend on `[plan, release-tools-ok]` with plain `success()`.

Keep `scripts/factory-metrics.mbtx` (`format: 1`) unchanged and update `AGENTS.md` and `SOFTWARE_FACTORY.md` alongside the spec deltas.

### RUN-8. Scarce-runner budget factory check (DAG analysis) and testing/review guardrails

1. **Executable factory check (`ci-runner-budget`):** Author under `checks/drafts/ci-runner-budget/` (`check.mbtx`, `README.md`, valid and defective workflow `fixtures/`), trial with `mise run checks -- draft ci-runner-budget`, and promote into `checks/baseline/ci-runner-budget/` so `mise run validate` runs it in both the pre-push hook and CI `lint`:
   - Forbids `on.pull_request` in `release.yml` and `release-tools.yml`.
   - Resolves every job's concrete runner list from `runs-on`, static `strategy.matrix` (`os` / `runner` / `include`), and local `uses: ./.github/workflows/...` calls (using `with.runners` when passed), **failing closed** on any unresolved runner expression.
   - Verifies every `macos-*` or `windows-*` job (or reusable workflow call passing them, including `binaries.yml`) in `ci.yml` has a non-linux slice gate (`windows-scope`, `macos-scope`, `binaries-scope`).
   - Computes the transitive `needs` reachability DAG of each workflow and **fails if any two `macos-latest` job instances (counting matrix rows) have neither job as an ancestor of the other** — catching overlapping jobs even at different graph depths (e.g., depth 1 vs depth 2).
   - Verifies `smoke-tests.yml` has at most 1 job per OS.
2. **Testing guidance (`.agents/skills/test-director/`):**
   - Add a scarce-runner hygiene invariant to `.agents/skills/test-director/references/non-negotiables.md`.
   - Add minimal `ci:*` PR label selection to `.agents/skills/test-director/references/strict-mode.md` and update stale CI job references in `strict-mode.md` and `test-catalog-and-commands.md`.
3. **Code review checklist (`.agents/skills/code-review/SKILL.md`):**
   - Add checks to Section 6 (*Cross-platform rules*) to flag scarce-runner budget violations, OS-agnostic tests added to `.github/actions/smoke-tests`, and OS-specific PRs missing local cross-platform evidence or `ci:*` label guidance.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Windows or macOS regressions are not caught on unlabeled PRs or `push` to `main`. | Contributors apply `ci:windows` / `ci:macos` / `ci:full` on platform-sensitive PRs; `release.yml` runs full macOS and Windows verification before every normal release. |
| Toggling a `ci:*` label without a push requires manually clicking "Re-run all jobs". | Documented clearly in `AGENTS.md`, `SOFTWARE_FACTORY.md`, and `test-director`; avoids `pull_request_target` (blocked by default on public repos) and `actions: write`. |
| A `ci:macos` label blocks `ci-ok` during a macOS runner outage. | Removing `ci:macos` and clicking "Re-run all jobs" re-plans back to Linux-only and immediately unblocks `ci-ok`. |
| `GITHUB_TOKEN` permission for `GET /repos/{o}/{r}/collaborators/{actor}/permission` is untested live. | Closed on the first `workflow_dispatch` dry run with `skip_macos_smoke=true` (task 6.2). |
| Combined Windows smoke job runtime could approach timeout. | Set 45-minute timeout on `smoke-tests.yml` and `verify-windows` (current Windows runtime is ~17 min total: 13.5m launch + 3m kits + 45s desktop check). |
| Future workflow edits reintroduce scarce-runner fan-out or bloated smoke tests. | `checks/baseline/ci-runner-budget/` hard-fails in `mise run validate` using DAG non-ancestor analysis, reinforced by `test-director` and `code-review`. |

## Migration Plan

1. Create the four GitHub repository labels (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`) via `gh label create`.
2. Land the workflow, action, script, factory check, skill, test, spec, and guide updates in one pull request.
3. Verify on the pull request before merge:
   - Unlabeled push runs Linux-only and passes `ci-ok`.
   - Adding `ci:macos` and clicking "Re-run all jobs" fetches the live label, reuses the Linux cache, runs 1 `macos-latest` job, and passes `ci-ok`.
   - Manual `workflow_dispatch` dry runs of `release.yml` and `release-tools.yml` (both normal and with `skip_macos_smoke=true`) validate Wave 1 / Wave 2 consolidation, `release-ok` / `release-tools-ok`, and live `GITHUB_TOKEN` collaborator-permission lookup.
4. Rollback: revert the pull request commit; unused `ci:*` labels and cache entries have no side effects.
