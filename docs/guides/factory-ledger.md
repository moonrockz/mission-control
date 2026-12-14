---
title: Factory situation ledger
summary: Track reviews, findings, verification evidence, and retry loops for a change in an append-only event ledger with mission-control-tools factory.
order: 9
---
# Factory situation ledger

The factory situation ledger records the verification state of a change as an
append-only event log. It tracks reviews, findings, evidence, open situations,
and retry loops in `mission-control-tools factory`.

> **Opt-in trial:** The ledger is currently in opt-in trial. It does not replace
> OpenSpec `tasks.md`, and repositories adopt it voluntarily before mandatory
> factory gating is proposed. See `SOFTWARE_FACTORY.md` in the repository root.

## What the ledger prevents

Long-running changes often lose context across sessions or repeat failing steps.
The ledger enforces four rules in its pure domain model:

- **One unrequested review per scope:** A second review of the same kind and
  scope fails until an owner records an authorization with `authorize-review`.
- **Evidence-backed finding closure:** A finding closes only with passing,
  fresh evidence of the required kind (`structural`, `behavioral`, or `proof`)
  for its expected check.
- **Automatic loop breaker:** When failed attempts for a situation reach the
  change loop threshold (default `2`) on the same input digest, the ledger
  escalates the situation as a non-converging loop and blocks further attempts.
- **Freshness tied to repository inputs:** Evidence stays `Fresh` only while
  the repository input digest matches the digest recorded on the evidence.

```mermaid
flowchart LR
  open["factory open"] --> review["record-review"]
  review --> ev["record-evidence"]
  ev --> closeF["close-finding"]
  ev --> brief["brief / summary"]
  open --> sit["open-situation"]
  sit --> att["record-attempt"]
  att -->|threshold hit| esc["Escalated loop"]
  ev --> res["resolve-situation"]
  closeF --> sync["factory sync"]
  res --> sync
  sync --> closeC["factory close"]
```

## Run the command

Inside the Mission Control repository, run the `mise` tasks from source:

| Task | Purpose |
| --- | --- |
| `mise run factory -- <subcommand> ...` | Run any `factory` subcommand |
| `mise run factory:brief -- <change-id>` | Print the compact resume brief for a change |
| `mise run factory:summary -- <change-id>` | Print a Markdown summary for a pull request |
| `mise run factory:health` | Print aggregate metrics across recorded changes |
| `mise run factory:sync` | Sync the orphan `factory-ledger` branch with a remote |

In another repository, install the pinned `mission-control-tools` binary with
`mise` (see [apps/tools/README.md](../../apps/tools/README.md)) and run
`mission-control-tools factory <subcommand> ...`.

`factory install` and `factory check` are not ledger subcommands. They install
and check the files of the factory skills, take no change identifier, and never
open the ledger store. See
[Install the factory skills](../../apps/tools/README.md#install-the-factory-skills).

Every read command (`brief`, `summary`, `health`, `can-attempt`) and `sync`
accepts `--json` for machine-readable output.

## Typical workflow

Open a change stream, record required checks, log review findings, attach fresh
evidence, and print a resume brief:

```shell
# 1. Open the change ledger with required checks
mission-control-tools factory open add-widget \
  --base-branch main \
  --openspec-change add-widget \
  --require-check lint \
  --require-check test

# 2. Record a code review with a finding that requires a behavioral test
mission-control-tools factory record-review add-widget \
  --review-id rev-1 \
  --kind code \
  --scope stage-1 \
  --revision abc1234 \
  --reviewer reviewer-a \
  --finding '{"finding_id":"F1","severity":"Blocker","required_evidence":{"Behavioral":{"require_reproduction":true}},"expected_check":"test","closure_condition":"repro test passes","summary":"Nil input panics"}'

# 3. Record the failing behavioral reproduction, then the passing fix run
mission-control-tools factory record-evidence add-widget \
  --evidence-id ev-repro \
  --check test \
  --kind behavioral \
  --revision abc1234 \
  --outcome failed \
  --detail "Nil input panicked before fix" \
  --addresses-finding F1 \
  --command "moon test"

mission-control-tools factory record-evidence add-widget \
  --evidence-id ev-1 \
  --check test \
  --kind behavioral \
  --reproduced-by ev-repro \
  --revision def5678 \
  --outcome passed \
  --addresses-finding F1 \
  --command "moon test"

# 4. Close the finding against the fresh passing evidence
mission-control-tools factory close-finding add-widget \
  --finding-id F1 \
  --evidence-id ev-1 \
  --note "Added nil-input regression test"

# 5. Inspect readiness or generate a PR summary
mission-control-tools factory brief add-widget
mission-control-tools factory summary add-widget
```

### Track blockers and retry loops

When a check flakes or an environment fault blocks progress, open a situation
and record attempts against it. Check `can-attempt` before retrying:

```shell
mission-control-tools factory open-situation add-widget \
  --situation-id S1 \
  --kind blocker \
  --check test \
  --summary "Windows path separator failure"

mission-control-tools factory can-attempt add-widget --situation-id S1

mission-control-tools factory record-attempt add-widget \
  --situation-id S1 \
  --outcome failed \
  --detail "Still fails on backslash paths"

# Resolve once passing evidence is recorded (or with --mitigated / --waived-by)
mission-control-tools factory resolve-situation add-widget \
  --situation-id S1 \
  --evidence-id ev-2
```

Valid values for `--kind` on `open-situation` are `blocker`, `flaky-check`,
`environment-fault`, `external-wait`, and `scope-conflict`. Valid values for
`--outcome` on `record-attempt` are `failed`, `progress`, and `passed`.

When a change lands or stops, close its stream:

```shell
mission-control-tools factory close add-widget \
  --merged 0123456 \
  --pr-url https://github.com/org/repo/pull/42
```

Use `--abandoned "<reason>"` instead of `--merged` when a change is dropped.

### Record and replay finding exceptions

When an open blocker finding needs a temporary, scope-bound waiver, record an
independently approved exception bound to a check name and input digest:

```shell
# Record an independently approved exception (author must differ from authorized-by)
mission-control-tools factory record-exception add-widget \
  --exception-id ex-1 \
  --finding-id F1 \
  --scope "pkgs/knowledge/reviews" \
  --rationale "Deferred to follow-up wave" \
  --evidence "issue#184#comment-1" \
  --authorized-by alice \
  --author ada \
  --check test:wasm \
  --recorded-at 1000 \
  --expires-at 5000

# Replay deterministically before expiry (Active waives F1 so F1 no longer blocks; Ready once required checks pass)
mission-control-tools factory brief add-widget --now 4000 --json

# Replay at or after expiry (Expired preserves history -> Blocked)
mission-control-tools factory brief add-widget --now 5000 --json
mission-control-tools factory summary add-widget --now 5000

# Permanently invalidate an exception (reverting inputs will never reactivate it)
mission-control-tools factory invalidate-exception add-widget \
  --exception-id ex-1 \
  --reason revoked \
  --by alice \
  --note "Superseded by fix" \
  --at 4500
```

- `--exception-id`, `--finding-id`, `--scope`, `--rationale`, `--evidence`,
  `--authorized-by`, `--author`, and `--check` are required; omitting any of
  them exits with code `2`.
- `--input-digest` defaults to the live Git repository digest when omitted.
- Both live commands and synced stream replay reject self-approval
  (`--authorized-by` equal to `--author`) and invalid expiry
  (`--expires-at <= --recorded-at`).
- `brief` and `summary` accept `--now <epoch-ms>` for deterministic replay. When
  `--now` is omitted, they use the host UTC wall clock and print
  `evaluated_at_ms` (`Evaluated at: <ms> ms`) explicitly in both text and
  `--json` output.
- If inputs move to a new digest or the bound check is missing from current
  inputs, replay marks the exception `InvalidatedByScopeChange` or
  `UnknownInputs` and blocks landing while preserving the historical record.
- Valid values for `--reason` on `invalidate-exception` are `expired`,
  `scope-changed` (requires `--new-digest`), and `revoked` (requires `--by` and
  `--note`). Once invalidated explicitly, reverting inputs never reactivates the
  exception.

## Storage modes

Choose how the ledger stores its per-change `SingleLog` JSONL streams
(`changes/<change-id>/events.jsonl`) with `--storage`:

| Mode | Default location | Best for | Sync support |
| --- | --- | --- | --- |
| `branch` (default) | Dedicated orphan `factory-ledger` worktree under `git-common-dir` | Shared team or multi-worktree work without touching product branches | Yes (`factory sync`) |
| `local` | `.dev/factory` (override with `--store-path`) | Local offline trials, forks, or scratch work | No |
| `in-tree` | `.factory` (override with `--store-path`) | Repositories that track ledger files directly on the working branch | Uses normal Git |

Use `--repo <path>` to target another repository and `--branch <name>` (only
with `--storage branch`) to select a custom orphan branch name.

In `branch` mode, `mission-control-tools`:

- Never modifies any product working branch `HEAD` or index.
- Runs all ledger Git commands with a clean environment (`--local-env-vars`
  stripped) and an isolated empty `core.hooksPath` so product hooks never fire.
- Excludes in-repo ledger paths when computing the repository input digest so
  recording events never marks your own evidence `Stale`.

## Owner allowlist

Owner actions (`authorize-review`, `resolve-situation --waived-by`,
`record-exception`, and `invalidate-exception --reason revoked`) can be
restricted with an optional JSON allowlist at `.config/factory-owners.json` in
the repository root:

```json
{
  "owners": ["alice", "bob"]
}
```

- When `.config/factory-owners.json` does not exist, any valid owner identity
  is accepted.
- When the file exists, only listed owners may authorize extra review rounds or
  waive situations, and reads and `factory sync` reject persisted streams that
  contain unauthorized owner records.
- Symlinks on `.config` or `.config/factory-owners.json`, invalid JSON, or
  unreadable files fail closed.

> **Trust model:** The allowlist checks the recorded owner identity string
> under a trusted-writer model. Cryptographic signing of owner grants is not
> yet implemented.

## Syncing across clones

In `branch` mode, `factory sync` synchronizes the orphan `factory-ledger`
branch with `--remote` (default `origin`):

```shell
mission-control-tools factory sync
mission-control-tools factory sync --remote origin --json
```

`factory sync` follows a four-phase protocol:

1. **Commit pending local writes** under an exclusive per-branch lock.
2. **Fetch the remote branch** without holding the lock, into a unique
   invocation-scoped ref.
3. **Validate and reconcile** under the lock:
   - Validates tree entries (`100644` regular files only), `manifest.json`
     compatibility (`SingleLog`), JSONL stream invariants, and owner policy on
     both local and remote commits before publishing, fast-forwarding, or
     merging.
   - Merges concurrent changes in an isolated staging tree and temporary Git
     index, then updates the branch atomically with crash recovery.
4. **Push** the reconciled commit and retry cleanly on concurrent push races.

If two clones record a conflicting domain decision on the same change (for
example, competing finding closures or incompatible reviews), `factory sync`
aborts with exit code `1` and leaves both the local and remote branches
unchanged.

## Related guides

- [OKF and OpenSpec](okf-and-openspec.md) — OpenSpec schemas and EARS
  validation.
- [Product layout](product-layout.md) — Module layout for `pkgs/factory` and
  `apps/tools`.
- [apps/tools/README.md](../../apps/tools/README.md) — Installing and verifying
  `mission-control-tools` releases.
- `SOFTWARE_FACTORY.md` (repository root) — Delivery flows and trial rules.
