# Proposal

## Why

Mission Control stores out-of-band operational state across separate orphan Git branches and ad-hoc workflow inputs. Today, the workflow ledger defaults to `workflow-ledger` (`moonrockz/eventing-git`), the factory situation ledger uses a separate worktree-managed `factory-ledger` branch, and release gate overrides rely on Track A's interim `workflow_dispatch` boolean flags (`skip_macos_smoke` and `skip_windows_smoke`) without durable commit-bound audit records or channel separation.

This split causes four operational problems:

1. **Fragmented out-of-band state:** Teams must configure, protect, and sync multiple unrelated orphan branches (`workflow-ledger`, `factory-ledger`, and future branches for attestations, releases, and flags).
2. **Ephemeral release overrides:** Interim `workflow_dispatch` skip inputs live only in GitHub Actions run logs. They do not bind an owner decision to an immutable artifact digest, cannot be authored or inspected in Mission Control, and cannot distinguish pre-1.0 policy from production policy.
3. **Slow, all-or-nothing releases:** Because all builds treat `stable` as the only release path, scarce macOS and Windows runners block every release before users can test non-production builds, and teams cannot promote an already-built prerelease to `stable` without rebuilding artifacts.
4. **No out-of-band progressive enablement:** Enabling or disabling a runtime capability after post-release cross-OS smoke checks currently requires a new commit on `main`, a pull request, and a full release cycle.

This change consolidates out-of-band state onto one `moonrockz/eventing-git`-backed orphan branch named `__mission-control__`, introduces first-class cryptographically verifiable **Attestations**, classifies release **Channels** into **Non-Production** and **Production** grades with attestation-backed promotion, and adds out-of-band **Feature flags** for post-release progressive enablement.

## What Changes

1. **Single consolidated orphan branch store (`__mission-control__`):**
   - Standardize on one `moonrockz/eventing-git`-backed orphan branch named `__mission-control__` (using the `__` prefix to mark an internal state ref, not a code branch).
   - Organize all out-of-band state into disjoint, validated stream namespaces on `__mission-control__`: `wf/` (workflow ledger), `attest/` (attestations), `flags/` (feature flags), `release/` (release channel and post-release verification state), and `factory/` (migration target for the situation ledger).
   - Coordinate the small upstream prerequisite in `moonrockz/eventing-git@0.6.1` to permit a leading `_` in `Branch::Branch` (while still forbidding leading `-` and non-portable characters), and mirror that rule in Mission Control's `WireJournalBranchName` and `JournalBranchName`.
   - Keep private local storage outside Git as the default before explicit opt-in publication, and preserve backward compatibility for existing explicit `workflow-ledger` and legacy `factory-ledger` branch configurations during migration.

2. **First-class Attestations:**
   - Propose canonical domain definitions in `.mission-control/dictionary/` that keep `Attestation`, `Review verdict`, `Intent handoff`, `Channel`, `Channel grade`, `Release promotion`, `Feature flag`, and `State journal` distinct.
   - Model typed, immutable, commit- and artifact-digest-bound Attestations (`actor`, `authority_role`, `target`, `scope`, `disposition`, `policy_context`, `rationale`, allowlisted `evidence_refs`, timestamps, optional expiry, `canonical_digest`, and detached SSH signature or CI verification reference).
   - Add CLI (`mission-control attest ...`) and Web UI authoring, inspection, verification, revocation, and opt-in publication to `attest/` on `__mission-control__`.
   - Upgrade `.github/workflows/release.yml` and `scripts/release.mbtx` to verify signed Mission Control attestations against exact release commit SHA, version, artifact digest, and live GitHub `admin` authority, building on Track A's interim `workflow_dispatch` inputs.

3. **Channel Grades and Release Promotion:**
   - Extend `Channel` in `pkgs/contracts/contract.mbt` (`Dev`, `Nightly`, `Insiders`, `Preview`, `Stable`) and add `ChannelGrade` (`NonProduction` and `Production`).
   - Route `NonProduction` channels through a fast release path (GitHub `prerelease`, Linux + browser + build verification) followed by asynchronous post-release cross-OS smoke verification recorded in `release/` on `__mission-control__`.
   - Gate `Production` (`stable`) releases on full verification OR attestation-backed promotion of an existing verified `NonProduction` GitHub Release (`prerelease` to `latest`) without rebuilding binaries or changing checksums.
   - Enforce `mooncakes.io` version immutability: channels, promotions, and flags govern GitHub Releases and runtime capabilities, while `mooncakes.io` publication enforces its explicit pre-publish bar and never overwrites a published version.

4. **Out-of-band Feature Flags and Post-Release Progressive Enablement:**
   - Store runtime capability flags in `flags/` on `__mission-control__`, evaluated deterministically across `wasm`, `wasm-gc`, `js`, and `native`.
   - Enable fast releases whose new capabilities remain disabled or conditional until asynchronous post-release verification passes or a signed owner attestation enables the flag, with immediate kill-switch disablement and fail-closed offline fallback to compiled-in defaults.
   - Add CLI (`mission-control flag ...`, `mission-control release ...`) and Web UI inspection and management views using the same server operations.

### Out of Scope

- Replacing GitHub Releases, Git tags, or `mooncakes.io` as artifact distribution registries.
- Modifying `moon.mod` version syntax to add semver prerelease suffixes on `mooncakes.io`.
- Removing legacy `factory-ledger` worktree mode or explicit `workflow-ledger` branch overrides in this change (they remain supported during migration).
- Implementing Sigstore/Fulcio keyless OIDC signing or HSM/KMS integrations (detached SSH signatures via `ssh-keygen -Y` and GitHub Actions API verification cover the initial trust boundary; other signature backends can plug into `AttestationSignature` later).
- Rewriting or force-pushing historical `workflow-ledger` or `factory-ledger` branches.

## Capabilities

### New Capabilities

- `app/state-store`: Consolidated out-of-band `moonrockz/eventing-git` orphan branch (`__mission-control__`) with disjoint stream namespaces (`wf/`, `attest/`, `flags/`, `release/`, `factory/`), branch naming rules, capacity budgeting, local-first storage, and fail-closed integrity guarantees.
- `app/attestations`: Typed, immutable, commit- and artifact-digest-bound attestations with cryptographic signature verification, repository authority checks, local-first storage, opt-in publication to `attest/`, CLI commands, and Web UI surface.
- `app/release-channels`: Channel grades (`NonProduction` and `Production`), out-of-band release and post-release verification records in `release/`, attestation-gated promotion without artifact rebuilds, and `mooncakes.io` immutability enforcement.
- `app/feature-flags`: Out-of-band runtime feature flags in `flags/`, deterministic multi-target evaluation, progressive enablement from post-release verification or owner attestation, kill-switch control, and fail-closed offline defaults.

### Modified Capabilities

- `contracts/commands`: Extend `Channel` with `Dev` and `Preview`, add `ChannelGrade`, and add `attest`, `release`, and `flag` command nouns to the shared command tree.
- `contracts/tool-registry`: Register fail-closed `ToolSpec` exposure (`ExternalOnly` for read queries, `InternalRpcOnly` for signing, revocation, promotion, and flag mutations) for all new commands.
- `app/workflow-ledger`: Adopt `__mission-control__` as the default consolidated journal branch while keeping `wf/` streams and legacy explicit `workflow-ledger` configurations compatible.
- `tooling/release`: Upgrade `.github/workflows/release.yml` and `scripts/release.mbtx` to verify signed Mission Control attestations against exact commit SHA and artifact digest, support channel-graded releases and async post-release verification, and promote non-production releases to `stable` without rebuilding artifacts.
- `tools/factory-commands`: Add `journal` storage mode targeting `factory/` streams on `__mission-control__` and a verified one-way migration command from legacy `factory-ledger` branches.

## Tracking

- Track B planning proposal following Track A's interim release smoke override (`skip_macos_smoke` / `skip_windows_smoke` in `.github/workflows/release.yml` and `scripts/release.mbtx`).
- Upstream prerequisite tracked in `moonrockz/eventing` (`moonrockz/eventing-git@0.6.1`: relax `Branch::Branch` to permit leading `_`).
- Beads issue IDs will be assigned to each wave group in `tasks.md` after owner approval of this proposal.

## Impact

- **Affected published mooncakes.io modules:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts`): `Channel`, `ChannelGrade`, `Command` (`Attest`, `Release`, `Flag`), `WireJournalBranchName` leading-`_` rule, and wire DTOs for state store, attestations, release channels, and feature flags.
  - `moonrockz/mission-control-server` (`pkgs/server`): Consolidated state-store journal adapter (`moonrockz/eventing-git@0.6.1`), pure 4-target domain cores and local outside-Git stores for attestations, release channels, and feature flags, SSH signature verifier, and unified RPC handlers.
  - `moonrockz/mission-control-cli` (`apps/cli`): `mission-control attest`, `mission-control release`, and `mission-control flag` subcommands and versioned JSONL schemas.
  - `moonrockz/mission-control-web` (`apps/web`): Pure Rabbita views and state actions for inspecting and authoring attestations, viewing channel grades and release promotions, and managing feature flags (plus regenerated `pkgs/server/ui/bundle.mbt`).
  - `moonrockz/mission-control-desktop` (`apps/desktop`): Channel-aware desktop lookup compatibility for `Dev` and `Preview` channels alongside `Nightly`, `Insiders`, and `Stable`.
- **Affected GitHub-released workspace modules and tooling:**
  - `moonrockz/mission-control-tools` (`apps/tools`) and `moonrockz/mission-control-factory` (`pkgs/factory`): `journal` storage mode (`factory/` streams on `__mission-control__`) and verified `factory migrate` command.
  - `.github/workflows/release.yml`, new `.github/workflows/post-release-verify.yml`, and `scripts/release.mbtx`: Signed attestation verification, channel-graded release flow, post-release verification recording, and no-rebuild promotion.
  - `.mission-control/dictionary/artifact-kinds.ttl` and `.mission-control/dictionary/local.ttl`: Canonical domain definitions.
  - External dependency: `moonrockz/eventing-git@0.6.1` (upstream prerequisite before Wave 1 can merge).
