---
title: Consolidated out-of-band state store
summary: Configure the __mission-control__ orphan state journal, disjoint stream namespaces, reserved governance capacity quotas, epoch rollover, and branch rulesets.
order: 15
---
# Consolidated out-of-band state store

Mission Control keeps out-of-band operational state off working code branches. By default, every record stays in private storage outside Git repositories. When a team opts in to shared publication, Mission Control consolidates all shared streams onto one orphan Git branch named **`__mission-control__`** backed by `moonrockz/eventing-git`.

> [!NOTE]
> The leading double underscore (`__mission-control__`) marks an internal out-of-band state journal ref (similar to Dolt's `__dolt_remote_info__`), not a regular feature or release branch. Publishing to `__mission-control__` requires `moonrockz/eventing-git@0.6.1` or later.

## Enable `[state_store]`

Add `[state_store]` to `mission-control.toml` (or override locally in `mission-control.local.toml`):

```toml
[state_store]
enabled = true
branch = "__mission-control__"
```

| Setting | Default | Rule |
| --- | --- | --- |
| `enabled` | `false` | Publication stays disabled until explicitly set to `true`. All read operations remain local-only and never write Git refs. |
| `branch` | `"__mission-control__"` (when enabled) | `1..128` ASCII letters, digits, `-`, and `_`, starting with an ASCII letter or `_`. Leading `-` and reserved branches (`main`, `master`, `head`, `develop`, `trunk`, `factory-ledger`) are always refused case-insensitively. |

### Legacy `[workflow_ledger]` compatibility

- If `[state_store]` is disabled or omitted and `[workflow_ledger]` is explicitly configured (for example, `branch = "workflow-ledger"`), workflow ledger publication continues targeting `workflow-ledger` without silent migration.
- If `[state_store]` is enabled and `[workflow_ledger].branch` explicitly specifies a different branch name (even when `[state_store]` uses its default `"__mission-control__"`), configuration loading **fails closed** with `ConflictingJournalBranchConfig` so publication never silently splits across two branches.

## Disjoint stream namespaces and reserved governance quota

Each subsystem writes strictly within its own `StreamId` prefix on `__mission-control__`. Cross-namespace writes fail closed with `NamespaceViolation`.

| Namespace | Stream ID pattern | Quota class | Purpose |
| --- | --- | --- | --- |
| `attest/` | `attest/<YYYY>` (yearly shard) | Governance reserve | Signed owner and CI-verified attestations plus append-only revocations |
| `flags/` | `flags/ledger` | Governance reserve | Out-of-band runtime feature flags and kill switches |
| `release/` | `release/ledger` | Governance reserve | Channel grades, post-release verification results, and promotions |
| `wf/` | `wf/d/<discovery_id>`, `wf/links` | Non-governance cap | Allowlisted workflow ledger discoveries, handoffs, and links |
| `factory/` | `factory/<YYYY>-q<1..4>` (quarterly shard) | Non-governance cap | Migrated factory situation and verification ledger events |

Because `moonrockz/eventing-git` enforces immutable per-branch caps (`1024` files, `8 MiB` per blob, `32 MiB` total tree) and forbids deleting streams without triggering `HistoryReplaced`, Mission Control protects security-critical governance streams with a hard reserved quota:

- **Non-governance cap (`wf/` + `factory/`):** `960` files and `28 MiB` combined. Writes beyond this cap fail with `NamespaceQuotaExceeded`.
- **Governance reserve (`attest/` + `flags/` + `release/`):** `64` files and `4 MiB` reserved exclusively so an operator can always publish a `flags/ledger` kill switch or an `attest/` revocation even if `wf/` or `factory/` is full.
- **Advisory capacity warning:** Status checks (`state_store_status`) warn at **75%** of file, blob, or total byte limits.

## Epoch rollover

Never force-push or rewrite `__mission-control__` to reclaim space; external history rewrites trigger `HistoryReplaced` and cause clients to fall back to safe defaults. Instead, when overall capacity approaches limits:

1. Tag the current tip for long-term audit (`git tag archive/mission-control-v1 origin/__mission-control__`).
2. Update `[state_store].branch` in `mission-control.toml` to a new epoch branch name (such as `__mission-control_v2__`) via reviewed pull request on `main`.
3. Keep the archived tag intact so historical attestations and receipts remain verifiable.

## GitHub ruleset guidance for `__mission-control__`

Protect `refs/heads/__mission-control__` on your Git remote with these rules:

- Restrict pushes to repository administrators and trusted release automation.
- Block force pushes and branch deletion so history stays strictly linear.
- **Leave "Require signed commits" disabled on `__mission-control__`.** `moonrockz/eventing-git` writes commits with `-c commit.gpgSign=false` and fixed commit metadata (`Eventing Journal <journal@localhost>`). Authenticity for attestations, promotions, and Production feature flags is enforced at the payload level through detached SSH signatures verified against `.config/mission-control-signers` on `origin/main` and per-job GitHub Actions verification.

## Next steps

- [Trace an idea in the workflow ledger](workflow-ledger.md) covers local-first discovery, intent handoffs, and digest-bound publication under `wf/`.
- [Release process](release-process.md) covers versioning, `mooncakes.io` immutability, and release verification.
- [Record and audit domain terms](domain-terms.md) explains how `State journal`, `Attestation`, `Channel`, `Channel grade`, `Release promotion`, and `Feature flag` are defined in `.mission-control/dictionary/`.
