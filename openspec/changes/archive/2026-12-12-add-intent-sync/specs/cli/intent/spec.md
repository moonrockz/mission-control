# cli/intent Specification

## Purpose

Let a user, script, or agent inspect intent synchronization status, adopt existing framework artifacts into a product knowledge bundle, materialize `Ready` product intent items into a target component repository, and run drift-checked, digest-bound human-approved reconciliation from the command line using the same server contract commands that the web UI calls.

```console
$ mission-control intent status
ITEM                          FRAMEWORK    DRIFT              FRAMEWORK PATH
kb/billing/alerts.md          openspec     in-sync            openspec/changes/add-billing-alerts
kb/bookmarks/removal.md       superpowers  both-changed       docs/superpowers/specs/2026-12-10-bookmark-removal-design.md

$ mission-control intent materialize kb/billing/alerts.md --framework openspec --slug add-billing-alerts --dry-run
dry-run  materialize  openspec  4 files planned  (no files written)

$ mission-control intent reconcile kb/bookmarks/removal.md --resolve keep-product
draft    reconcile    superpowers  both-changed  1 conflict  draft-digest=fnv1a64:7b2e19c4081a3d55:412
(run again with --approve --draft-digest <digest> --expected-product-digest <digest> --expected-framework-digest <digest> --resolve keep-product to apply)
```

## ADDED Requirements

### Requirement: Intent command tree and Proton identifiers
The contracts and CLI SHALL add the `intent` noun with verbs `status`, `adopt`, `materialize`, and `reconcile`, mapping to Proton IDs `mission-control.intent.<verb>`. IF a user runs `mission-control intent` without a verb, THEN the command SHALL print `intent` usage text to standard error and SHALL exit with 2.

#### Scenario: Intent command paths parse to typed commands
- **WHEN** a caller parses `intent status`, `intent adopt`, `intent materialize`, and `intent reconcile`
- **THEN** each path parses to its typed `Intent` command variant with its CLI path and Proton ID `mission-control.intent.<verb>`

#### Scenario: Intent noun without a verb
- **WHEN** a user runs `mission-control intent`
- **THEN** the command prints `intent` usage help to standard error and exits with 2

### Requirement: Intent status command
WHEN a user runs `mission-control intent status [ITEM]`, the command SHALL call `intent_sync_status` on the server and SHALL print each linked item with its framework, drift or unavailable-peer state, and framework origin path or portable URI. IF `--check` is set and any inspected item is drifted, missing a side, or has an unavailable peer workspace, THEN the command SHALL exit with 1; otherwise the command SHALL exit with 0.

#### Scenario: Status lists synced, drifted, and unavailable-peer items
- **WHEN** a user runs `mission-control intent status` in a workspace with one `InSync` OpenSpec link, one `BothChanged` Superpowers link, and one link whose peer workspace is unavailable
- **THEN** the command prints all three rows including the portable URI for the unavailable peer and exits with 0

#### Scenario: Status with check flag fails on drift or unavailable peer
- **WHEN** a user runs `mission-control intent status --check` in a workspace containing a `ProductChanged`, `MissingProduct`, or `PeerWorkspaceUnavailable` link
- **THEN** the command prints the failing items and exits with 1

### Requirement: Intent adopt command
WHEN a user runs `mission-control intent adopt FRAMEWORK_PATH --bundle BUNDLE`, the command SHALL call `adopt_intent` on the server to import the unlinked artifact into the product bundle. WHEN `--dry-run` is given, the command SHALL print the planned file and fingerprints without writing to disk and SHALL exit with 0. IF the server refuses adoption, THEN the command SHALL print the reason and SHALL exit with 1.

#### Scenario: Adopt OpenSpec change with dry-run
- **WHEN** a user runs `mission-control intent adopt openspec/changes/add-bookmark-removal --bundle kb/bookmarks --framework openspec --dry-run`
- **THEN** the command prints the planned product intent path and fingerprints, writes no file, and exits with 0

#### Scenario: Adopt already-linked artifact fails
- **WHEN** a user runs `mission-control intent adopt` for an artifact that is already linked in any registered bundle
- **THEN** the command prints the existing product intent link and exits with 1

### Requirement: Intent materialize command
WHEN a user runs `mission-control intent materialize PRODUCT_INTENT --framework openspec|superpowers --slug SLUG`, the command SHALL call `materialize_intent` on the server. WHEN `--dry-run` is given, the command SHALL print each planned framework file without writing to disk and SHALL exit with 0. IF the server refuses materialization or reports `PartialSyncFailure`, THEN the command SHALL print the reason and recovery step and SHALL exit with 1.

#### Scenario: Materialize Ready product intent into OpenSpec
- **WHEN** a user runs `mission-control intent materialize kb/billing/alerts.md --framework openspec --slug add-billing-alerts --capability billing/alerts`
- **THEN** the command calls `materialize_intent`, prints the created OpenSpec files and recorded fingerprints, and exits with 0

#### Scenario: Materialize Draft product intent refused
- **WHEN** a user runs `mission-control intent materialize kb/billing/draft.md --framework superpowers --slug billing-alerts --date 2026-12-10` and `draft.md` has status `Draft`
- **THEN** the command prints that the product intent item must have status `Ready`, writes no file, and exits with 1

### Requirement: Intent reconcile draft review
WHEN a user runs `mission-control intent reconcile PRODUCT_INTENT [--resolve keep-product|keep-framework]` without `--approve`, the command SHALL call only `plan_intent_reconcile`, SHALL print the drift state, canonical `draft_digest`, expected exact-byte digests, planned updates, and conflicts, and SHALL write no file. IF `--check` is set and conflicts exist, THEN the command SHALL exit with 1; otherwise the command SHALL exit with 0.

#### Scenario: Default reconcile produces reviewable draft with draft digest only
- **WHEN** a user runs `mission-control intent reconcile kb/bookmarks/removal.md --resolve keep-product` on a drifted link
- **THEN** the command prints the reconcile draft, canonical `draft_digest`, expected exact-byte digests, and conflicts, leaves disk unchanged, and exits with 0

### Requirement: Intent reconcile explicit approval
WHEN a user runs `mission-control intent reconcile PRODUCT_INTENT --approve` with `--draft-digest`, `--expected-product-digest`, and `--expected-framework-digest`, the command SHALL call `apply_intent_reconcile` and SHALL print the updated files. IF `--approve` omits `--draft-digest` or expected digests, THEN the command SHALL exit with 2. IF the server refuses or returns `PartialSyncFailure`, THEN the command SHALL print details and recovery steps and SHALL exit with 1.

#### Scenario: Approved reconcile applies edits with matching draft digest and exact-byte digests
- **WHEN** a user runs `mission-control intent reconcile kb/bookmarks/removal.md --approve --draft-digest fnv1a64:7b2e19c4081a3d55:412 --expected-product-digest fnv1a64:0123456789abcdef:240 --expected-framework-digest fnv1a64:fedcba9876543210:518 --resolve keep-product`
- **THEN** the command invokes `apply_intent_reconcile`, prints the updated files and new fingerprints, and exits with 0

#### Scenario: Approve without draft digest rejected
- **WHEN** a user runs `mission-control intent reconcile kb/bookmarks/removal.md --approve` without `--draft-digest`
- **THEN** the command prints a usage error requiring `--draft-digest` and reviewed expected exact-byte digests and exits with 2

### Requirement: Intent sync JSONL records and schemas
WHEN any `mission-control intent` command runs with `--format jsonl`, the command SHALL emit version `0.1.0` records (`intent.sync.status`, `intent.sync.plan`, `intent.sync.conflict`, `intent.sync.result`, and `error` carrying structured `PartialSyncFailure` details on partial failure) conforming to their `0.1` JSON Schemas under `apps/cli/schemas/` with constructor-wrapper union encoding.

#### Scenario: Reconcile draft in JSONL format
- **WHEN** a user runs `mission-control intent reconcile kb/bookmarks/removal.md --format jsonl` for a `BothChanged` link with one conflict
- **THEN** standard output contains one `intent.sync.conflict` record and one `intent.sync.plan` record (including `draft_digest` and expected exact-byte digests) at version `0.1.0` matching their schemas under `apps/cli/schemas/` and no `error` record
