## ADDED Requirements

### Requirement: One decision for each release check
WHEN the release script plans a release or a dry run, the release script SHALL record one decision for each of the checks validation, browser, Linux smoke, macOS smoke and Windows smoke: run, covered by a named CI run, waived by a named authority, or deferred by the channel. IF a check does not permit a decision, THEN the release script SHALL stop with a typed error.

#### Scenario: Preview channel defers checks
- **WHEN** the plan runs with `channel=preview` and no skip flag
- **THEN** the decisions for macOS smoke and Windows smoke are deferred, and no decision is a waiver

#### Scenario: Admin waives one platform
- **WHEN** an administrator starts a `stable` release with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the decision for macOS smoke is a waiver with the actor and the reason, and the decision for Windows smoke is run

#### Scenario: Signed waiver for a check that does not permit it
- **WHEN** a plan has a signed waiver for browser checks
- **THEN** the release script stops with a typed error that names the check

#### Scenario: Waiver that is not necessary
- **WHEN** an administrator starts a `preview` release with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the decision for macOS smoke is deferred, and the audit record also names the waiver as requested and not necessary

#### Scenario: Browser waiver after a CI pass
- **WHEN** an administrator starts a release with `skip_browser=true` and a valid `attestation_reason`, and CI passed the three browsers for the same commit
- **THEN** the decision for browser checks names the CI run, and the audit record also names the waiver as requested and not necessary

#### Scenario: Waiver that is not necessary and not permitted
- **WHEN** a person with the permission `write` starts a `preview` release with `skip_macos_smoke=true`
- **THEN** the release script stops with a typed error, and no build starts

### Requirement: Release jobs follow the plan
The Release workflow SHALL run a job other than `release-ok` after `plan` only when the plan selects that job, and a job that needs the release files SHALL also require the result `success` of `build`. IF a job condition does not have the form for its job, or a job reads an output that `plan` does not declare, THEN the factory check of the release conditions SHALL fail and SHALL name the job. IF `release-ok` can pass without its verification command, THEN the factory check SHALL fail.

#### Scenario: Reused files are verified
- **WHEN** a run with `reuse_run_id` skips the builders, and `build` succeeds
- **THEN** each smoke and verify job that the plan selects runs with the reused files

#### Scenario: No release files
- **WHEN** the build of one binary fails or is cancelled
- **THEN** no smoke or verify job starts

#### Scenario: Condition of another job
- **WHEN** the condition of `verify-macos` reads the entry of `verify-windows`
- **THEN** `mise run validate:factory` fails and names `verify-macos`

#### Scenario: Gate that verifies nothing
- **WHEN** the step of `release-ok` that runs the gate has `continue-on-error: true`
- **THEN** `mise run validate:factory` fails and names `release-ok`

#### Scenario: Missing entry
- **WHEN** the plan has no entry for `publish` in a `stable` release
- **THEN** `publish` does not run, and `release` creates no GitHub release

#### Scenario: Prerelease keeps its grade
- **WHEN** a `preview` release passes the gate
- **THEN** `release` creates the GitHub release with `prerelease: true`

### Requirement: Release audit record
WHEN a release or a dry run has a check that does not run, the release script SHALL write the check and the reason from its decision to `GITHUB_STEP_SUMMARY`. The record SHALL name an administrator or a signer only for a waiver that the script verified.

#### Scenario: Deferred checks are not a waiver
- **WHEN** the gate passes for a `preview` release with no skip flag
- **THEN** the record says that the channel defers macOS smoke and Windows smoke, and names no administrator

#### Scenario: A second administrator runs the failed jobs again
- **WHEN** one administrator starts a release with a waiver, and a different administrator runs its failed jobs again
- **THEN** the gate verifies the permission of the second administrator, and the record names both

### Requirement: Publication after the gate
The Release workflow SHALL start `publish` only after `release-ok` has the result `success`, for a release and for a promotion.

#### Scenario: Failed gate stops a promotion
- **WHEN** an administrator starts a promotion, `verify-promotion` succeeds, and `release-ok` fails
- **THEN** `publish` and `promote` do not run

## MODIFIED Requirements

### Requirement: Admin smoke override
WHERE a `workflow_dispatch` release enables an unsigned skip flag without a verified signed attestation, the release script SHALL require a single-line `attestation_reason` (8 to 1000 characters), verify via GitHub API that `GITHUB_TRIGGERING_ACTOR` holds `admin`, and restrict unsigned overrides on `>= 1.0.0` releases and `skip_linux_smoke`, `skip_validate`, and `skip_browser` to pre-1.0 releases. IF any guard fails, THEN the script SHALL fail with a typed error before building.

#### Scenario: Administrator skips macOS smoke
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` on `main` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release plan succeeds, selects `verify-windows` and does not select `verify-macos`, and writes an audit record with the actor and reason to `GITHUB_STEP_SUMMARY`

#### Scenario: Missing attestation reason blocks override
- **WHEN** a triggering actor with repository permission `admin` starts `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and an empty `attestation_reason` and no verified signed attestation
- **THEN** the release script stops with a typed error requiring `attestation_reason`, and no build starts

#### Scenario: Non-administrator attempts smoke override
- **WHEN** a triggering actor with repository permission `write` starts or re-runs `release.yml` via `workflow_dispatch` with `skip_macos_smoke=true` and a valid `attestation_reason`
- **THEN** the release script stops with a typed error stating that only a repository administrator may skip platform smoke checks, and no build starts

#### Scenario: Push event with skip environment variable
- **WHEN** the release plan runs for a `push` event with `SKIP_MACOS_SMOKE=true` and no verified signed attestation
- **THEN** the release script refuses the override with a typed error

### Requirement: Signed Mission Control attestation smoke waiver
WHERE a direct `Production` release uses a Mission Control attestation on `__mission-control__` to waive `smoke:macos` or `smoke:windows` before `build`, the release script SHALL require a `Commit`-targeted SSH-signed attestation bound to exact `commit_sha` and `version` under `Pre1_0`, verified against `origin/main:.config/mission-control-signers`, non-revocation, non-expiry, and live GitHub `admin` permission.

#### Scenario: Pre-build commit-bound attestation waives macOS smoke
- **WHEN** `__mission-control__` contains a valid SSH-signed `Commit(commit_sha, version)` `smoke:macos` waiver verified against `origin/main:.config/mission-control-signers` and live `admin` permission
- **THEN** `plan` records a signed waiver for macOS smoke and does not select `verify-macos`, `release-ok` re-verifies the attestation, and the attestation ID and signer appear in `GITHUB_STEP_SUMMARY`

#### Scenario: Wrong commit SHA refuses smoke waiver
- **WHEN** a signed `smoke:macos` attestation binds commit `aaaa...` while `release.yml` runs on commit `bbbb...`
- **THEN** `plan` fails closed with a commit-mismatch error and skips no smoke job

#### Scenario: Waiver is revoked during the run
- **WHEN** `plan` accepts a signed `smoke:macos` waiver, and the waiver is revoked before `release-ok` runs
- **THEN** `release-ok` fails and names the attestation, and neither `publish` nor `release` runs

#### Scenario: Attestation with a different skip flag
- **WHEN** an administrator starts a pre-1.0 release with `skip_macos_smoke=true`, `skip_browser=true`, a valid `attestation_reason` and an attestation that is not valid
- **THEN** `plan` stops with a typed error, and no build starts

### Requirement: Release verification gate
The Release workflow SHALL gate `publish` and `release` through `release-ok` (`if: always()`), re-verifying inputs, admin role, `attestation_reason`, `reuse_run_id`, resolved channel grade, and active attestations, comparing them with the plan, and allowing `skipped` only for a job that the plan does not select. The `publish` and `release` jobs SHALL check `!cancelled()` and `needs.<job>.result == 'success'` (allowing skipped `publish` on `NonProduction` releases).

#### Scenario: Admin skip does not skip GitHub release
- **WHEN** an administrator runs a release with `skip_macos_smoke=true` and a valid `attestation_reason`, `verify-macos` and `smoke-darwin-x64` are `skipped`, and every other required job is `success`
- **THEN** `release-ok` succeeds, `publish` runs, and `release` creates the GitHub release

#### Scenario: Cancelled macOS runner blocks publish
- **WHEN** a normal `stable` release has no active macOS override or attestation and GitHub cancels `verify-macos` in the queue
- **THEN** `release-ok` fails, and neither `publish` nor `release` runs

#### Scenario: Non-Production release creates GitHub prerelease when publish is skipped
- **WHEN** `channel=preview` sets `publish-mooncakes=false`, `release-ok` succeeds, and `publish` is `skipped`
- **THEN** `release` still executes and creates GitHub Release `v0.19.0` with `prerelease: true`

#### Scenario: Plan and inputs disagree
- **WHEN** the plan has a waiver for Windows smoke, and the dispatch inputs do not have `skip_windows_smoke=true`
- **THEN** `release-ok` fails and names the check, and neither `publish` nor `release` runs

#### Scenario: Dry run has a plan that publishes
- **WHEN** the dispatch input `dry_run` is `true`, and the purpose of the plan is a publication
- **THEN** `release-ok` fails and names the purpose, and neither `publish` nor `release` runs

#### Scenario: Empty output
- **WHEN** a release has no `reuse_run_id`, and GitHub gives the gate no value for the output `reuse-run-id`
- **THEN** the gate reads the output as empty text, and does not fail for it

#### Scenario: Value for the jobs is not the value of the plan
- **WHEN** the plan is for `preview`, and the output `channel-grade` is `Production`
- **THEN** `release-ok` fails and names the output, and no GitHub release is created

#### Scenario: Failed job that the gate does not need
- **WHEN** the plan selects `verify-windows`, and `release-ok` does not need `verify-windows`
- **THEN** `release-ok` fails and names the job

#### Scenario: Job that the plan does not know
- **WHEN** `release-ok` needs a job that the plan does not name
- **THEN** `release-ok` fails and names the job

#### Scenario: Nothing to release
- **WHEN** a push finds a version whose release is complete
- **THEN** `release-ok` succeeds only when each build, smoke and verify job is `skipped`
