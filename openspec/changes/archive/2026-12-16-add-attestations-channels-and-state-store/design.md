# Design

## Context

See [proposal.md](proposal.md) for the problem statement, scope, and affected modules.

Observed constraints in the current repository and dependencies shape this design:

1. **`moonrockz/eventing-git@0.6.0` branch and storage limits:**
   - `Branch::Branch` (`git.mbt:21-31`) currently requires the first character to be an ASCII letter (`a-z`, `A-Z`), which rejects `__mission-control__`.
   - `Journal::load_files` and `Journal::files` (`tree.mbt:4-10`, `149-190`) enforce hard immutable caps per branch: `max_files = 1024` (covering `manifest.json`, stream files `s-<sha256>.json`, and archive files `a-<hex>.json`), `max_blob = 8 MiB`, and `max_total = 32 MiB`. Per-batch caps (`core/model.mbt:86-88`) are `4096` events and `4 MiB` payload.
   - `Journal::require_extension` (`tree.mbt:275-291`) enforces monotonic linear history: no merge commits, no stream deletions, and any external history rewrite raises `HistoryReplaced`.
   - `git_environment` (`git.mbt:71-85`) and `Journal::run` (`git.mbt:89-125`) always commit with hardcoded author `Eventing Journal <journal@localhost>`, `-c commit.gpgSign=false`, and `-c core.hooksPath=/dev/null`. Git commit metadata on `__mission-control__` therefore **cannot** authenticate a writer, and GitHub branch rulesets on `__mission-control__` MUST NOT enable "Require signed commits".
   - `StreamId` (`moonrockz/eventing@0.6.0` `identifiers.mbt:1-85`) accepts any non-empty printable UTF-8 text up to 256 UTF-16 code units with no leading/trailing whitespace or ASCII control characters, and `@journal.file_name` hashes each `StreamId` to `s-<64-hex>.json` (`core/codec.mbt:70-72`). Slash-delimited namespaces (`wf/`, `attest/`, `flags/`, `release/`, `factory/`) are therefore already valid and collision-free.
2. **Existing Mission Control contracts and workflows:**
   - `pkgs/server/workflow_ledger/publication.mbt:517-547` writes published streams under `wf/d/<discovery_id>` (one stream per discovery) and `wf/links`.
   - `pkgs/contracts/app/workflow_ledger_publication.mbt:13-61` enforces `WireJournalBranchName` (currently leading ASCII letter, blocking `factory-ledger`, `main`, `master`, `head`, `develop`, `trunk`).
   - `pkgs/contracts/contract.mbt:1524-1567` defines `Channel` (`Stable`, `Insiders`, `Nightly`) with `Channel::current()` returning `Stable`, used by `InstanceName::of_channel` (`pkgs/contracts/app/instance.mbt:75-78`) and `desktop_candidates` (`pkgs/server/core/desktop_app.mbt:60-76`). `InstanceName::dev()` already uses `"dev"`.
   - `openspec/specs/contracts/tool-registry/spec.md:12,34` requires one `ToolSpec` per server command with explicit fail-closed `ToolExposure`.
   - `.github/workflows/release.yml` and `scripts/release.mbtx` currently implement Track A's interim `workflow_dispatch` inputs (`skip_macos_smoke`, `skip_windows_smoke`) verified against GitHub's collaborator permission API (`admin`). Currently `release.yml` declares no GitHub `environment:`, and `release` depends on `publish` being `success`.
   - `mooncakes.io` versions are permanent and immutable (`docs/guides/release-process.md:113`), `scripts/publish.mbtx` skips already-published versions idempotently, and `scripts/release.mbtx:136-149` uses `major.minor.patch` versions.
   - `apps/tools` (`moonrockz/mission-control-tools`) manages `factory-ledger` through a dedicated Git worktree anchored beneath `git-common-dir` (`apps/tools/factory_git.mbt`), writing `changes/<change-id>/events.jsonl`.

## Goals / Non-Goals

### Goals

- Consolidate out-of-band Mission Control state onto one `moonrockz/eventing-git`-backed orphan branch (`__mission-control__`) with strict namespace separation and a reserved capacity quota for security-critical governance streams.
- Provide cryptographically verifiable, commit- and artifact-digest-bound Attestations verified on **both write and read** so a collaborator with push access to `__mission-control__` cannot forge release verification, promotions, or `Production` feature flag changes.
- Enforce CI verifier integrity through a protected GitHub Environment (`main` / `v*` deployment policy) and explicit `origin/main` signer lookup.
- Support fast Non-Production releases, asynchronous post-release cross-OS verification, no-rebuild promotion to Production (`stable`) with dynamic runtime channel resolution, and strict preservation of `mooncakes.io` immutability.
- Provide out-of-band feature flags with deterministic 4-target evaluation, progressive enablement tied to read-verified attestations, and fail-closed offline fallback.
- Unify CLI (`apps/cli`), server (`pkgs/server`), tool registry (`pkgs/contracts`), and Web UI (`apps/web`) on one shared contract.

### Non-Goals

- Adding GPG/SSH commit signing to `moonrockz/eventing-git` itself (authenticity is enforced at the payload level so it remains verifiable independent of Git transport metadata).
- Auto-migrating existing `workflow-ledger` or `factory-ledger` branches silently without an explicit owner command.
- Storing private local drafts, raw live run logs, prompts, secrets, or local absolute paths on `__mission-control__`.

## End-to-End Worked Example

To anchor the design, trace release **`v0.19.0`** at commit `a1b2c3d4...` with `dist/checksums.txt` SHA-256 digest `sha256:9f8e...`, carrying a new desktop auto-update feature guarded by flag `desktop.auto-update` (compiled default: `Disabled`):

1. **Fast Non-Production release (`preview`):** The maintainer triggers a `preview` release via `workflow_dispatch -f channel=preview` (or pushes a release PR to `main` in a repository whose `mission-control.toml` sets `[release] default_channel = "preview"`). `.github/workflows/release.yml` runs `validate`, `test-browser` (all 3 engines), `binaries`, `build-desktop`, `build`, `smoke-linux`, `smoke-desktop-linux`, and `smoke-engine`, skips `publish` (`mooncakes.io` deferred), creates GitHub Release `v0.19.0` with `prerelease: true`, tags `v0.19.0` at `a1b2c3d4...`, and publishes `ChannelReleasePublished` to `release/ledger` on `__mission-control__` (`channel: Preview`, `grade: NonProduction`, `checksums_digest: sha256:9f8e...`, `verification_status: Pending([macos, windows])`).
2. **Asynchronous post-release verification:** `.github/workflows/release.yml` dispatches `.github/workflows/post-release-verify.yml` at **`--ref v0.19.0`** (the immutable tag pointing at `a1b2c3d4...`). `verify-windows` succeeds against the published `v0.19.0` assets and appends a CI attestation `CiRunJobRef(workflow_run_id, job_id, job_name: "verify-windows", workflow_ref: ".github/workflows/post-release-verify.yml", expected_platform: Windows)` to `attest/2026` plus `PostReleaseVerificationRecorded(platform: Windows, outcome: Passed, attestation_id)` to `release/ledger`. Suppose `macos-latest` runners are starved for 6 hours.
3. **Owner local verification and signed Attestation:** The owner downloads the exact `v0.19.0` macOS archive locally, verifies `sha256sum -c checksums.txt`, runs local smoke checks, and authors a signed attestation in Mission Control CLI (or Web UI):
   ```shell
   mission-control attest record \
     --scope smoke:macos \
     --disposition waived \
     --policy-context pre-1.0 \
     --version 0.19.0 \
     --commit a1b2c3d4... \
     --artifact-digest sha256:9f8e... \
     --rationale "macos-latest runner starved; verified darwin-arm64 archive and desktop launch locally" \
     --sign
   ```
   Mission Control writes the attestation to private outside-Git storage first, computes its canonical SHA-256 digest (`mc-attest-v1:<digest>`), signs it with the owner's SSH key (`ssh-keygen -Y sign -n mission-control-attestation`), previews publication, and on digest-bound confirm publishes it to `attest/2026` on `__mission-control__`.
4. **No-rebuild promotion to Production (`stable`):** The owner signs a `channel:stable` promotion attestation bound to `Release(0.19.0, a1b2c3d4..., sha256:9f8e...)` and triggers `release.yml` in promotion mode (`promote_version=0.19.0`, `attestation_id=...`) inside the protected `release-production` GitHub Environment. Promotion downloads `checksums.txt` and every asset from GitHub Release `v0.19.0`, verifies `sha256(checksums.txt) == sha256:9f8e...` AND `sha256sum --strict -c checksums.txt`, reads `.config/mission-control-signers` from `origin/main`, verifies the SSH signature, live `admin` permission, non-revocation, and non-expiry (and cross-checks `verify-windows` `CiRunJobRef` job status via GitHub Actions API), checks out exact `ref: a1b2c3d4...` to publish `0.19.0` to `mooncakes.io`, flips GitHub Release `v0.19.0` from `prerelease: true` to `latest` without rebuilding binaries, and appends `ReleasePromoted(from: Preview, to: Stable, attestation_id)` to `release/ledger`.
5. **Dynamic runtime channel and progressive feature flag enablement:** Before promotion, the `0.19.0` binary resolves its effective runtime channel for `Version::current() == 0.19.0` from `release/ledger` as `Preview` (`NonProduction`). After promotion, the exact same binary resolves `Stable` (`Production`). When an owner signs a `flag:desktop.auto-update` attestation and runs `mission-control flag enable desktop.auto-update --channel stable --require-verified-release`, `flags/ledger` records `FlagRuleUpdated(..., attestation_id)`. Clients verify the referenced attestation on read and evaluate `desktop.auto-update` as `Enabled` without a new commit or binary. If a regression appears on `windows-x64`, a signed `Disabled` kill-switch event turns it off out of band.

#### Consolidated Store and Release Flow

```mermaid
flowchart LR
  Main["origin/main (code + .config/mission-control-signers)"] --> Env["GitHub Environment (main / v* only)"]
  Env --> Rel["release.yml"]
  Rel -->|"NonProduction fast path"| GHPre["GitHub Release (prerelease) + tag v0.19.0"]
  GHPre -->|"dispatch --ref v0.19.0"| Async["post-release-verify.yml (macOS / Windows)"]
  Local["Local private store (outside Git)"] -->|"preview + digest confirm"| MC["__mission-control__ orphan branch"]
  Async -->|"attest/YYYY + release/ledger"| MC
  MC -->|"read-verified SSH sig + job API check"| EnvPromo["Protected Promote Job (no rebuild)"]
  EnvPromo --> GHProd["GitHub Release (latest) + mooncakes.io (exact SHA)"]
  MC -->|"flags/ledger + attest/YYYY (verified on read)"| Clients["CLI / Server / Web / Desktop clients"]
```

As shown in [Consolidated Store and Release Flow](#consolidated-store-and-release-flow), `__mission-control__` is the single out-of-band state journal while `origin/main` plus the protected GitHub Environment anchor signer trust and release secrets.

## Decisions

### STORE-1. Standardize on `__mission-control__` with `eventing-git@0.6.1` leading-`_` support

- **Decision:** Standardize on one `moonrockz/eventing-git`-backed orphan branch named `__mission-control__`, configured under `[state_store]` in `mission-control.toml` (`enabled = false` by default, `branch = "__mission-control__"`).
- **Upstream prerequisite:** Release `moonrockz/eventing-git@0.6.1` relaxing `Branch::Branch` (`git.mbt:21-31`) from `text[0] is ('a'..<='z' | 'A'..<='Z')` to `text[0] is ('a'..<='z' | 'A'..<='Z' | '_')`. Leading `-` remains forbidden to prevent Git option injection; all subsequent characters remain `[A-Za-z0-9_-]` with length `1..128`.
- **Mission Control contract alignment:** Update `WireJournalBranchName` (`pkgs/contracts/app/workflow_ledger_publication.mbt`) and `JournalBranchName` (`pkgs/server/workflow_ledger/publication.mbt`) to allow leading `_`. Keep reserved primary branches (`main`, `master`, `head`, `develop`, `trunk`) and legacy worktree branch `factory-ledger` refused case-insensitively.
- **Unambiguous configuration precedence (fail-closed):**
  - When `[state_store] enabled = true`, its **effective branch** is `[state_store].branch` when set, or `"__mission-control__"` by default.
  - If `[workflow_ledger].branch` is explicitly set to any value different from `[state_store]`'s effective branch (including when `[state_store]` uses its default `"__mission-control__"`), configuration parsing **fails closed** with `ConflictingJournalBranchConfig` rather than silently redirecting workflow ledger publication.
  - If `[state_store]` is not enabled and `[workflow_ledger]` is explicitly configured (e.g., `enabled = true`, `branch = "workflow-ledger"`), legacy workflow ledger publication continues targeting that configured branch unchanged.
- **Alternatives considered:**
  - *Keep separate orphan branches:* Rejected because teams would configure and monitor four independent orphan branches.
  - *Silently override `[workflow_ledger].branch` when `[state_store]` is enabled:* Rejected because silent redirection would split or strand existing `workflow-ledger` history.

### STORE-2. Disjoint namespaces with reserved governance capacity quota

- **Decision:** Partition `__mission-control__` into five strictly disjoint `StreamId` prefixes, with a **hard reserved quota** protecting security-critical governance streams (`attest/`, `flags/`, `release/`) from exhaustion by `wf/` or `factory/`:

| Namespace | Stream ID pattern | Stream growth | Quota class |
| --- | --- | --- | --- |
| `attest/` | `attest/<YYYY>` (yearly shard, e.g. `attest/2026`) | 1 stream / year | **Governance reserve** |
| `flags/` | `flags/ledger` | 1 stream total | **Governance reserve** |
| `release/` | `release/ledger` | 1 stream total | **Governance reserve** |
| `wf/` | `wf/d/<discovery_id>`, `wf/links` (existing) | 1 stream / discovery + links | Non-governance cap |
| `factory/` | `factory/<YYYY>-q<1..4>` (quarterly shard) | 4 streams / year | Non-governance cap |

- **Reserved governance quota:** Out of `eventing-git`'s immutable branch caps (`max_files = 1024`, `max_blob = 8 MiB`, `max_total = 32 MiB`), Mission Control enforces a **non-governance cap** of `960` files and `28 MiB` combined for `wf/` + `factory/` + archives (`a-*.json`), reserving at least **`64` files and `4 MiB`** exclusively for `attest/`, `flags/`, and `release/`. Any `wf/` or `factory/` publication that would encroach on the governance reserve fails closed with `NamespaceQuotaExceeded` before writing to Git, guaranteeing that a `flags/ledger` kill switch or `attest/` revocation can still be published even when `wf/` or `factory/` is full.
- **Epoch rollover policy:** When overall capacity crosses 75% (advisory warning in `state-store status` and `mission-control doctor`) or approaches end-of-life, an operator performs a documented, owner-attested epoch rollover (archiving/tagging the old branch tip and pointing `[state_store].branch` at a new epoch branch such as `__mission-control_v2__` — never force-pushing or rewriting the existing branch, which would trigger `HistoryReplaced`).
- **Concurrent writers:** Disjoint `StreamId`s let concurrent syncs to `attest/2026`, `release/ledger`, and `flags/ledger` retry cleanly via `eventing-git`'s `--force-with-lease` loop (`Attempts` up to 16) without merge commits.
- **Alternatives considered:**
  - *Put `wf/` and `factory/` on a separate branch:* Rejected as default because the owner settled on one consolidated `__mission-control__` branch; the reserved governance quota prevents `wf/` discovery growth from starving kill switches or revocations, while explicit `[workflow_ledger].branch` still allows high-volume repos to isolate `wf/` if ever needed.

### STORE-3. Local-first outside-Git storage with explicit digest-bound publication

- **Decision:** Mirror the workflow ledger pattern for `attest/`, `flags/`, and `release/`:
  - Local writes persist first to private outside-Git JSONL streams under `<ledger_dir>/projects/<project>/state_store/` with `publication_state: LocalOnly`.
  - Read operations never write Git refs or trigger implicit pushes.
  - Publishing to `__mission-control__` requires read-only `publish preview` followed by SHA-256 `selection_digest` confirmation (`publish confirm --digest ...` / `publish sync`), with `PrivatePath` scrubbing on `evidence_refs` and rationales.
  - On non-native targets (`wasm`, `js`, `wasm-gc`), the stub Git journal adapter returns `AdapterUnavailable` with zero fallback writes, while all pure domain deciders, evaluators, and JSON codecs run identically across all four targets.

### DICT-1. Domain vocabulary aligned with `.mission-control/dictionary/`

- **Decision:** Keep existing terms intact and add six canonical terms (verified against `.mission-control/dictionary/` and `openspec/specs/tooling/domain-language/spec.md`):

| Preferred label | Target file & IRI | RDF types | Definition & boundary |
| --- | --- | --- | --- |
| `Attestation` | `artifact-kinds.ttl` (`kind:attestation`) | `skos:Concept`, `delivery:ArtifactKind` (`skos:inScheme kind:scheme`) | An immutable, typed, actor- or CI-attributed, commit- or artifact-digest-bound statement asserting that a named scope meets policy under an explicit policy context and rationale. (`skos:scopeNote`: distinct from `Approval` and `Owner approval` — including `approval` CLI / `trigger-authorization` approvals, which are human continuation decisions — and distinct from `Review verdict`, `Intent handoff`, and `Finding exception`.) |
| `Channel` | `local.ttl` (`local:channel`) | `skos:Concept` | A named release distribution track (`dev`, `nightly`, `insiders`, `preview`, or `stable`) with an assigned channel grade governing release verification and promotion rules. (`skos:scopeNote`: distinct from standards bundle archive channels.) |
| `Channel grade` | `local.ttl` (`local:channel-grade`) | `skos:Concept` | The stability classification of a release channel as Non-Production (fast release path with asynchronous post-release verification) or Production (strict verification gate or attestation-backed promotion). |
| `Release promotion` | `local.ttl` (`local:release-promotion`) | `skos:Concept` | An attestation-backed transition that elevates an existing verified release from a Non-Production channel to a Production channel without rebuilding artifacts. (`skos:scopeNote`: distinct from `Workflow promotion`.) |
| `Feature flag` | `local.ttl` (`local:feature-flag`) | `skos:Concept` | An out-of-band named runtime capability toggle stored outside `main` in the state journal, governed by channel, platform, verified release evidence, or owner attestation. |
| `State journal` | `local.ttl` (`local:state-journal`) | `skos:Concept` | The single consolidated `eventing-git` orphan branch (`__mission-control__`) holding namespaced out-of-band Mission Control streams (`wf/`, `attest/`, `flags/`, `release/`, `factory/`) outside working branches. |

- Note: `Attestation` does **not** carry `skos:broader kind:approval`, because `kind:approval` is defined strictly as a human decision whereas CI `Verified` attestations are machine-produced.

### ATT-1. Typed, immutable Attestation model, canonical signing encoding, and forward compatibility

- **Decision:** Model `Attestation` as an immutable value in `pkgs/contracts` (externally tagged constructor-wrapper JSON) and `pkgs/server/state_store` (pure 4-target domain core):
  - `attestation_id : AttestationId` (`1..96` ASCII `[A-Za-z0-9_.:-]`)
  - `schema_version : Int32` (`1`)
  - `actor : ActorIdentity` (normalized lowercase principal for case-insensitive forges, e.g., `github:<lowercase-login>` so `ssh-keygen -Y` exact-case principal matching stays deterministic!)
  - `authority_role : AuthorityRole` (`RepoAdmin`, `ReleaseManager`, `CiVerifier`, `SecurityOfficer`)
  - `target : AttestationTarget`:
    - `Commit(commit_sha~ : GitCommitId, version~ : Version?)` (used for pre-build commit waivers)
    - `Release(version~ : Version, commit_sha~ : GitCommitId, artifact_digest~ : Sha256Digest)` (required for post-build promotion and artifact-bound attestations)
    - `Artifact(artifact_name~ : NonEmptyText, artifact_digest~ : Sha256Digest, commit_sha~ : GitCommitId?)`
  - `scope : AttestationScope`:
    - `SmokePlatform(platform~ : SmokePlatform)` (`Macos`, `Windows`, `Linux`, `DarwinX64`, `WindowsArm64`)
    - `Gate(gate~ : GateKind)` (`Browser`, `Release`, `MooncakesPublish`)
    - `ChannelPromotion(from~ : Channel, to~ : Channel)`
    - `FeatureFlag(flag_key~ : FlagKey)`
    - `Custom(namespace~ : ScopeNamespace, name~ : ScopeName)` (never matches built-in release/gate scopes)
    - `UnrecognizedScope(raw_tag~ : String)` (read-only forward-compat sentinel: decodes cleanly without failing the stream, never satisfies any gate!)
  - `disposition : AttestationDisposition`: `Verified`, `Waived`, `Approved`, or `Revoked(replaces~ : AttestationId)`
  - `policy_context : PolicyContext`: `Pre1_0` or `Production`
  - `rationale : NonEmptyText` (`1..2048` UTF-8 bytes)
  - `evidence_refs : ReadOnlyArray[EvidenceRef]` (portable URIs or `sha256:` digests; local filesystem paths rejected on publication)
  - `issued_at_ms : Int64` and `expires_at_ms : Int64?` (invariant: if present, `expires_at_ms > issued_at_ms`; serialized as decimal `Int64String`)
  - `canonical_digest : Sha256Digest`
  - `signature : AttestationSignature`:
    - `Unsigned` (private local drafts / informational only; rejected by all gates)
    - `SshSig(key_fingerprint~ : Sha256Digest, principal~ : NonEmptyText, namespace~ : NonEmptyText, armored_sig~ : NonEmptyText)`
    - `CiRunJobRef(workflow_run_id~ : NonEmptyText, job_id~ : NonEmptyText, job_name~ : NonEmptyText, workflow_ref~ : NonEmptyText, expected_platform~ : SmokePlatform)`
    - `UnrecognizedSignature(raw_tag~ : String)` (read-only forward-compat sentinel: preserves stream readability for older readers while failing closed on every gate!)
- **Exact canonical signing format (RFC 8785 JCS subset):**
  - Serialize the unsigned attestation body (all fields except `canonical_digest` and `signature`, omitting `None` optional fields) as UTF-8 JSON with lexicographically sorted ASCII object keys, zero insignificant whitespace, `Int64` fields encoded as base-10 strings (`Int64String`), zero floating-point numbers, and standard RFC 8259 string escaping.
  - Domain-separate the hash input: `canonical_digest = "sha256:" + sha256_hex(utf8("mc-attest-v1\n" + canonical_body_json))`.
  - Detached SSH signature covers the exact UTF-8 bytes of `"mc-attest-v1:" + canonical_digest` under fixed namespace `"mission-control-attestation"` (`ssh-keygen -Y sign -f <key> -n mission-control-attestation`).
  - Golden cross-target digest test vectors verify bit-exact agreement across `wasm`, `wasm-gc`, `js`, and `native`.

#### Attestation Lifecycle

```mermaid
stateDiagram-v2
  [*] --> DraftLocal : record (private JSONL)
  DraftLocal --> Published : publish preview + confirm (attest/YYYY)
  Published --> Active : signature + authority + target + TTL valid
  Active --> Expired : now_ms >= expires_at_ms
  Active --> Revoked : append signed Revoked(replaces=id)
  Published --> Rejected : invalid signature / non-admin / digest mismatch / unrecognized variant
```

As shown in [Attestation Lifecycle](#attestation-lifecycle), revocation and expiration are terminal for gate satisfaction while preserving full historical auditability.

### SEC-1. End-to-end cryptographic, read-path, and CI environment trust boundaries

- **Threat 1 (Forged events pushed directly to `__mission-control__`):** Because `eventing-git` commits as `Eventing Journal <journal@localhost>` with `commit.gpgSign=false`, any collaborator with push access to `__mission-control__` could append unsigned `PostReleaseVerificationRecorded`, `ReleasePromoted`, or `FlagRuleUpdated` events directly via Git.
  - **Defense (Verify on READ everywhere):** Every decision-bearing event in `release/ledger` (`PostReleaseVerificationRecorded`, `ReleasePromoted`) and `flags/ledger` (`FlagRuleUpdated` affecting a `Production` channel or any `Enabled`/`Disabled` transition) MUST carry an `attestation_id` referencing an attestation in `attest/<YYYY>`. Both the release promotion checker and the flag evaluator **re-verify the referenced attestation on read** (checking SSH signature against `.config/mission-control-signers` on `origin/main` or CI job verification via `CiRunJobRef`, plus non-revocation and non-expiry). Any decision-bearing event lacking a valid verified attestation is ignored on read (and surfaced as an integrity warning), never yielding `Enabled` or promotion eligibility.
- **Threat 2 (Spoofed `CiRunJobRef` citing a skipped job or unrelated run):**
  - **Defense (Per-job verification + tag ref):** `CiRunJobRef` verification queries the specific GitHub Actions job (`GET /repos/{owner}/{repo}/actions/runs/{workflow_run_id}/jobs`) and requires: (a) run `head_sha == target.commit_sha`, (b) workflow path matches `.github/workflows/post-release-verify.yml` (or `.github/workflows/release.yml`), and (c) the named `job_id` has `job_name` matching `expected_platform`, `status == "completed"`, and **`conclusion == "success"`** (explicitly rejecting `"skipped"`, `"cancelled"`, or `"neutral"`). `.github/workflows/post-release-verify.yml` is dispatched with **`--ref v<version>`** (never moving `main`) so `head_sha` always equals `commit_sha`. Note: build artifact provenance continues to complement this via GitHub's `actions/attest-build-provenance` (already used in `scripts/release-tools.mbtx:288`).
- **Threat 3 (Write collaborator dispatching a modified `release.yml` from a topic branch):**
  - **Defense (Protected GitHub Environment + `origin/main` signer anchor):** `publish`, `release`, and the promotion job in `.github/workflows/release.yml` MUST declare a protected GitHub Environment (`environment: release-production` with deployment branch/tag rules restricted strictly to `main` and `v*`), and `MOONCAKES_USER_TOKEN` MUST live inside that environment so a topic-branch dispatch cannot access release secrets. In addition, the verifier reads `.config/mission-control-signers` explicitly from `refs/remotes/origin/main` (`git show origin/main:.config/mission-control-signers`), never from the checked-out working tree. A baseline factory check verifies that `publish`, `release`, and `promote` jobs declare `environment:`.
- **Threat 4 (Revoked admin key or cross-platform `ssh-keygen` failure):**
  - **Defense:** Live GitHub collaborator permission API re-checks that the verified lowercase SSH principal currently holds `admin`. On hosts lacking OpenSSH >= 8.2 (`ssh-keygen -Y`), signing and verification fail closed with an actionable version diagnostic; cross-platform tests run on Linux, macOS, and Windows (`ci:macos`, `ci:windows`).
- **GitHub Ruleset guidance for `__mission-control__`:** Restrict push to admins and release automation, block force-push and branch deletion, and **leave "Require signed commits" disabled** on `__mission-control__` (because `eventing-git` sets `commit.gpgSign=false`).

### SEC-2. Track A compatibility and split target binding in `release.yml`

- **Decision:** Upgrade `scripts/release.mbtx` and `.github/workflows/release.yml` with clear target binding by phase:
  - **Pre-build direct `stable` smoke waiver (`plan` and `release-ok`):** Because `dist/checksums.txt` does not exist before `build` runs, a direct `stable` smoke waiver (`scope: smoke:macos` or `smoke:windows`) binds **`AttestationTarget::Commit(commit_sha, version)`** (exact commit SHA + version under `Pre1_0`). `plan` verifies the SSH signature against `origin/main:.config/mission-control-signers`, live `admin` permission, non-revocation, and non-expiry before skipping `verify-macos`/`smoke-darwin-x64` or `verify-windows`/`smoke-windows-arm64`; `release-ok` re-verifies the same attestation.
  - **Post-build no-rebuild promotion (`promote_version` + `attestation_id`):** Because `NonProduction` assets and `checksums.txt` already exist on GitHub Release `v<version>`, a promotion attestation (`scope: channel:stable`) MUST bind **`AttestationTarget::Release(version, commit_sha, artifact_digest)`**, verified against both `sha256(checksums.txt)` AND `sha256sum --strict -c checksums.txt` over every downloaded asset!
  - **Track A compatibility:** Retain `workflow_dispatch` inputs `skip_macos_smoke` and `skip_windows_smoke` (requiring `workflow_dispatch` and `GITHUB_TRIGGERING_ACTOR` -> `GITHUB_ACTOR` live `admin` check) during transition under `Pre1_0`; under `Production` policy (`>= 1.0.0`), unsigned `workflow_dispatch` overrides are refused and `test-browser` plus Linux checks are never waivable.

### CHAN-1. Extend `Channel` contract, add `ChannelGrade`, and separate runtime channel resolution

- **Decision:** Extend `Channel` in `pkgs/contracts/contract.mbt` to `Dev`, `Nightly`, `Insiders`, `Preview` (`NonProduction`) and `Stable` (`Production`), with `ChannelGrade` (`NonProduction`, `Production`) and `Channel::grade(self) -> ChannelGrade`.
- **Resolving runtime channel without rebuilding binaries:**
  - `Channel::current()` remains `Stable` for direct repository builds (preserving `contracts/commands` compatibility), and all five `Channel::name()` values (`dev`, `nightly`, `insiders`, `preview`, `stable`) remain valid `InstanceName`s (`pkgs/contracts/app/instance.mbt:75-78`).
  - At runtime, **effective release channel** for flag evaluation and release status is resolved dynamically by looking up `Version::current()` in `release/ledger` on `__mission-control__` (returning the latest verified `ChannelReleasePublished` / `ReleasePromoted` channel for that version, falling back to `Channel::current()` when no release record exists for `Version::current()`).
  - Consequently, one binary built once for `v0.19.0` resolves effective channel `Preview` (`NonProduction`) while `v0.19.0` is a prerelease, and resolves `Stable` (`Production`) immediately after `ReleasePromoted(Preview -> Stable)` is published — with zero binary rebuild!

### CHAN-2. Non-Production fast release path, workflow DAG, and no-rebuild Production promotion

- **Decision:**
  - **Channel selection:** On `push` to `main`, `scripts/release.mbtx` reads `[release] default_channel` from `mission-control.toml` (defaulting to `stable` when omitted); on `workflow_dispatch`, the optional `channel` input overrides it.
  - **Non-Production release (`dev`, `nightly`, `insiders`, `preview`):**
    1. Runs `validate`, `test-browser` (all 3 engines), `binaries`, `build-desktop`, `build`, `smoke-linux`, `smoke-desktop-linux`, and `smoke-engine`.
    2. `publish` (`mooncakes.io`) is skipped unless the explicit `mooncakes.io` pre-publish bar is met. Update `release` job dependencies so `release` runs when `release-ok` and `site` succeed AND `publish` is either `success` or intentionally `skipped` (`needs.plan.outputs.publish-mooncakes == 'false'`).
    3. Creates GitHub Release `v<version>` with `prerelease: true` (never `latest`), appends `ChannelReleasePublished` to `release/ledger` on `__mission-control__`, and dispatches `.github/workflows/post-release-verify.yml` with **`--ref v<version>`**.
    4. Update `scripts/release.mbtx`'s `diagnose` (`release:status`) to classify a complete GitHub prerelease with deferred `mooncakes.io` publication as `PrereleaseDeferred` (healthy non-production state, not a missing-publish error).
  - **No-rebuild Promotion to Production (`stable`):**
    1. Triggered via `release.yml` with `promote_version=<version>` and `attestation_id=<id>` (or automatic promotion check once all required async `CiRunJobRef` jobs pass).
    2. Downloads `checksums.txt` and every listed asset from GitHub Release `v<version>`, verifies `sha256(checksums.txt) == attested_artifact_digest` AND verifies every asset against `checksums.txt` (`sha256sum --strict -c checksums.txt`).
    3. Verifies signed `channel:stable` attestation against `origin/main:.config/mission-control-signers`, live `admin` permission, non-revocation, and non-expiry, plus passing `CiRunJobRef` jobs (or signed platform waivers under `Pre1_0`).
    4. Runs `publish` in the protected `release-production` environment checking out exact **`ref: <commit_sha>`** (from the recorded `ChannelReleasePublished` event, never moving `main`) to publish unpublished modules to `mooncakes.io`.
    5. Flips GitHub Release `v<version>` from `prerelease: true` to `prerelease: false` / `latest` without running `binaries` or `build-desktop`, and appends `ReleasePromoted(from, to: Stable, attestation_id)` to `release/ledger`.

### CHAN-3. `mooncakes.io` version immutability boundary

- **Decision:** Respect `mooncakes.io` permanence (`docs/guides/release-process.md:113`):
  - Non-Production releases defer `mooncakes.io` publication by default (`publish-mooncakes=false`).
  - `mooncakes.io` publication runs only when Linux `validate` (4-target `mise run check`), `test-browser`, `smoke-linux`, `smoke-engine`, AND either passing cross-OS smoke verification (`verify-macos`, `verify-windows`) or a verified signed owner `Attestation` (`gate:mooncakes-publish` or matching platform waivers under `Pre1_0`) are satisfied.
  - On promotion or retry, `scripts/publish.mbtx` skips already-published modules idempotently and never attempts to overwrite a published version.

### FLAG-1. Out-of-band Feature Flags with read-path attestation verification

- **Decision:** Model feature flags in `flags/ledger` on `__mission-control__` with a pure 4-target evaluator in `pkgs/server/state_store`:
  - `FlagKey`: strict lowercase `[a-z][a-z0-9.-]*` (`1..64` chars, no consecutive dots or leading/trailing `.` or `-`).
  - `FlagRule`:
    - `Disabled(reason~ : NonEmptyText)`
    - `EnabledForAll`
    - `Scoped(channels~ : ReadOnlyArray[Channel], platforms~ : ReadOnlyArray[TargetPlatform]?, min_version~ : Version?, require_verified_release~ : Bool)`
  - **Read-path authenticity:** Every `FlagRuleUpdated` event affecting a `Production` channel (or enabling/disabling a flag via kill switch) carries an `attestation_id`. On read, the evaluator folds only events whose `attestation_id` verifies in `attest/<YYYY>` (signed SSH attestation against `origin/main:.config/mission-control-signers`, non-revoked, non-expired) — or, for `require_verified_release = true`, joins against read-verified `PostReleaseVerificationRecorded` (`CiRunJobRef` / signed attestation) for `(version, platform)`. Unverified forged events in `flags/ledger` or `release/ledger` are ignored on read and never yield `Enabled`.
  - **Kill switch:** Publishing a signed `FlagRuleUpdated(Disabled(reason=...))` disables the flag on next read without rebuilding binaries.

### FLAG-2. Fail-closed offline fallback and override precedence

- **Decision:** Flag evaluation follows deterministic precedence using the dynamically resolved effective runtime channel (`CHAN-1`):
  1. Explicit local developer override in `mission-control.local.toml` — honored **only** when the resolved effective channel is `NonProduction` (or when explicit `--allow-local-flag-overrides` is supplied for local testing). Ignored by default when effective channel is `Production` (`Stable`).
  2. Verified `flags/ledger` + `attest/<YYYY>` + `release/ledger` state from the local cached `__mission-control__` snapshot (or private local store in local-only mode).
  3. Compiled-in safe default (`Disabled` for gated capabilities) when `__mission-control__` is absent, unreachable, corrupt (`InvalidObject`), or tampered (`HistoryReplaced`).

### UI-1. Shared CLI, Server, Tool Registry, and Web UI surface

- **Decision:** Follow `openspec/specs/contracts/commands/spec.md` and `openspec/specs/contracts/tool-registry/spec.md`:
  - Add `Attest(AttestCommand)`, `Release(ReleaseCommand)`, and `Flag(FlagCommand)` to `Command` in `pkgs/contracts/contract.mbt`.
  - **Fail-closed tool registry exposure (`contracts/tool-registry`):**
    - Read-only commands (`attest_list`, `attest_show`, `attest_verify`, `release_status`, `release_channels`, `flag_list`, `flag_show`, `flag_evaluate`, `state_store_status`) -> `ReadOnly` / `ExternalOnly`.
    - Mutating, signing, promotion, and flag-control commands (`attest_record`, `attest_revoke`, `attest_publish`, `release_promote`, `flag_set`, `flag_enable`, `flag_disable`, `flag_publish`) -> `AdminOrControl` / `InternalRpcOnly` so AI agents cannot invoke signing, promotion, or flag mutations via `/api/tools/*`, `mission-control tool`, or `mission-control mcp`.
  - Web UI (`apps/web`): Respect the 7-layer acyclic DAG (`apps/web/AGENTS.md`): pure state/views with zero `extern "js"`, transport exclusively in `apps/web/connection`, and host-side SSH signing via server RPC after explicit digest confirmation (private keys never enter browser memory).

### MIG-1. `factory/` migration from legacy `factory-ledger` to `__mission-control__`

- **Decision:** Keep legacy `--storage branch` (`factory-ledger` worktree, `SingleLog` JSONL), `--storage local`, and `--storage in-tree` working unchanged, while adding:
  - `--storage journal` (native via `moonrockz/eventing-git@0.6.1` writing quarterly `factory/<YYYY>-q<1..4>` streams under the non-governance quota on `__mission-control__`; `wasm` stub returning `AdapterUnavailable`).
  - `mission-control-tools factory migrate --from-branch factory-ledger --to-branch __mission-control__`: idempotent migration assigning deterministic `EventId`s (`factory:<change_id>:<seq>`), verifying identical `ResumeBrief`, `PrSummary`, and `FactoryHealth` projections, and leaving `factory-ledger` unmodified.

## Risks / Trade-offs

- **[Upstream dependency on `moonrockz/eventing-git@0.6.1`]** -> Mitigation: Gate Wave 1 explicitly on the minimal `Branch::Branch` change in `moonrockz/eventing` (`git.mbt:21-31`).
- **[`eventing-git` hard limits (`1024` files / `8 MiB` blob / `32 MiB` total)]** -> Mitigation: Reserve 64 files / 4 MiB exclusively for governance streams (`attest/`, `flags/`, `release/`), enforce 960 files / 28 MiB cap on `wf/` + `factory/`, warn at 75%, and document owner-attested epoch rollover (`__mission-control_v2__`) without history rewrite.
- **[`ssh-keygen -Y` availability on Windows/Linux/macOS and principal case sensitivity]** -> Mitigation: Normalize GitHub principals to lowercase (`github:<lowercase-login>`), fail closed with an upgrade diagnostic if OpenSSH < 8.2 (e.g. Windows 10 8.1), and run cross-platform signing tests on Linux, `ci:macos`, and `ci:windows`.
- **[Write collaborator modifying `release.yml` on a non-main branch]** -> Mitigation: Enforce protected GitHub Environment (`main` / `v*` only) on `publish`, `release`, and `promote` jobs, scope `MOONCAKES_USER_TOKEN` to that environment, read `.config/mission-control-signers` from `origin/main`, and verify via a baseline factory check.
- **[Older readers encountering future attestation signature or scope variants]** -> Mitigation: Decode unknown variants as `UnrecognizedSignature` / `UnrecognizedScope` (failing closed for that record without rendering the whole `attest/<YYYY>` stream unreadable).

## Migration Plan

1. **Prerequisite (External):** Publish `moonrockz/eventing-git@0.6.1` permitting leading `_` in `Branch::Branch`.
2. **Wave 1 (Foundation & Consolidated Store):** Update `.mission-control/dictionary/`, upgrade to `eventing-git@0.6.1`, update `WireJournalBranchName` / `JournalBranchName`, implement `[state_store]` config + fail-closed branch conflict check + reserved governance capacity quota, extend `Channel` (`Dev`, `Preview`) + `ChannelGrade`, and register fail-closed `ToolSpec` exposure in `contracts/tool-registry`.
3. **Wave 2 (First-class Attestations — Core, Signing, CLI, Web UI):** Ship pure 4-target attestation core with RFC 8785 JCS canonical digest + forward-compat unknown-variant decoding, local outside-Git store, SSH signing/verification against `origin/main:.config/mission-control-signers`, `attest/<YYYY>` publication, `mission-control attest` CLI + JSONL schemas, and Web UI surface.
4. **Wave 3 (Channel Grades, Release Promotion & `release.yml` Upgrade):** Ship `release/ledger` store with read-path attestation verification and dynamic runtime channel resolution, `mission-control release` CLI, `.github/workflows/post-release-verify.yml` (dispatched at `--ref v<version>`), protected GitHub Environment + baseline check, `scripts/release.mbtx` (`diagnose` `PrereleaseDeferred`, per-job `CiRunJobRef` check, full asset checksum verification), and `.github/workflows/release.yml` upgrade.
5. **Wave 4 (Out-of-Band Feature Flags & Progressive Enablement):** Ship `flags/ledger` pure evaluator with read-path attestation verification, dynamic runtime channel precedence, kill-switch control, `mission-control flag` CLI, and Web UI controls.
6. **Wave 5 (`factory/` Migration):** Add `eventing-git@0.6.1` `--storage journal` mode and verified `mission-control-tools factory migrate` command to `apps/tools`.
7. **Rollback:** Disabling `[state_store]` immediately returns clients to local-only safe defaults (`Disabled` for gated flags) and Track A's `release.yml` behavior without touching `main`, `workflow-ledger`, or `factory-ledger`.

## Adversarial Review Record

- **Review kind:** Adversarial review (`.agents/skills/adversarial-review/SKILL.md`)
- **Reviewer:** Independent read-only `claudeAgent` (`claude-opus-5-5`, effort `high`), fresh context
- **Initial verdict:** `does not hold` (6 `P1`, 6 `P2`, 3 `P3` findings)
- **Disposition of findings in this revision (all design/spec corrections applied; behavioral closure conditions encoded as blocking verification tasks in [tasks.md](tasks.md)):**
  - `P1-1` (Unsigned `release/` and `flags/` events): Addressed in `SEC-1`, `FLAG-1`, `specs/app/release-channels/spec.md`, `specs/app/feature-flags/spec.md`, and blocking laws in Tasks 4.1 & 5.1.
  - `P1-2` (`CiOidcRef` run-level check & moving `main`): Renamed to `CiRunJobRef`, narrowed to per-job `conclusion == "success"` + `--ref v<version>` in `SEC-1`, `CHAN-2`, `specs/app/attestations/spec.md`, and Task 4.3.
  - `P1-3` (CI verifier replaceable without GitHub Environment): Addressed in `SEC-1` (`environment: release-production` + `origin/main` signers lookup) and baseline factory check in Task 4.3.
  - `P1-4` (Compiled-in `Channel::current()` vs no-rebuild promotion): Resolved in `CHAN-1`, `FLAG-2`, `specs/app/release-channels/spec.md`, and acceptance test in Task 4.2.
  - `P1-5` (Shared `1024`-file / `32 MiB` budget exhaustion blocking kill switches): Addressed in `STORE-2` (64-file / 4 MiB reserved governance quota + 960-file / 28 MiB cap on `wf/` + `factory/` + epoch rollover), `specs/app/state-store/spec.md`, and blocking law in Task 2.3.
  - `P1-6` (Pre-build smoke waiver vs post-build artifact digest): Split `AttestationTarget::Commit` (direct `stable` waiver) vs `AttestationTarget::Release` (post-build promotion) in `SEC-2`, `specs/tooling/release/spec.md`, and Task 4.3.
  - `P2-1` (Push channel selection, `release` DAG skipping `publish`, `publish` exact `commit_sha`, `diagnose` deferred state): Addressed in `CHAN-2`, `specs/tooling/release/spec.md`, and Task 4.3.
  - `P2-2` (Dropped clauses in `MODIFIED` deltas & `Consolidated post-build release verification` conflict): Restored every original clause and modified `Consolidated post-build release verification` in `specs/tooling/release/spec.md` and `specs/tools/factory-commands/spec.md`.
  - `P2-3` (Canonical JSON scheme & forward-compat unknown variants): Specified RFC 8785 JCS subset + `mc-attest-v1` domain separation + `UnrecognizedSignature`/`UnrecognizedScope` in `ATT-1`, `specs/app/attestations/spec.md`, and Task 3.1.
  - `P2-4` (Missing `contracts/tool-registry` exposure): Added `specs/contracts/tool-registry/spec.md`, `UI-1`, and tests in Tasks 2.4, 3.4, 4.2, and 5.2.
  - `P2-5` (Ambiguous `[state_store]` vs `[workflow_ledger]` branch precedence): Resolved fail-closed using effective `state_store` branch in `STORE-1`, `specs/app/state-store/spec.md`, and Task 2.3.
  - `P2-6` (Promotion asset drift beyond `checksums.txt`): Required re-hashing every downloaded asset against `checksums.txt` in `CHAN-2`, `specs/app/release-channels/spec.md`, and Task 4.3.
  - `P3-1`, `P3-2`, `P3-3` (Naming consistency, `Attestation` dictionary hierarchy, lowercase principals & cross-OS OpenSSH checks): Unified all names (`promote_version`, `ChannelReleasePublished`, `CiRunJobRef`, `git.mbt:71-125`), removed `skos:broader kind:approval` in `DICT-1`, normalized lowercase GitHub principals, noted "Require signed commits" off on `__mission-control__`, and added `ci:windows`/`ci:macos` OpenSSH checks in Task 3.3.
