# Intent synchronization (`mission-control intent`)

Product intent items in OKF knowledge bundles describe what a product wants to deliver, while engineering teams execute changes inside component repositories using native SDD frameworks such as OpenSpec and Superpowers. `mission-control intent` keeps both sides synchronized through typed server contract commands without polluting framework files with custom metadata.

## Core concepts

- **Adopt:** Import an existing unlinked framework artifact (such as an OpenSpec change or a Superpowers spec/plan pair) into a product knowledge bundle, recording its `x-intent-sync` metadata and portable `mc-intent:` back-link.
- **Materialize:** Create native framework artifacts in a target component workspace from a `Ready` product intent document. When an active workflow defines a `refine -> deliver` `ready` exit gate (for example `product-lifecycle-v1`), Mission Control checks that gate before writing any files.
- **Reconcile:** Compute semantic drift between a product intent document and its linked framework artifact, emit a reviewable draft with a canonical `draft_digest` and raw-byte concurrency tokens, and apply changes only after explicit human approval.

## Drift states and digests

Mission Control tracks two distinct hashes:

- **`SemanticFingerprint` (`fnv1a64:<16-hex>`):** LF-normalized hash with `x-intent-sync` frontmatter excluded. Used to classify semantic drift (`in-sync`, `product-changed`, `framework-changed`, `both-changed`, `missing-product`, `missing-framework`, or `peer-workspace-unavailable`).
- **`ExactByteDigest` (`fnv1a64:<16-hex>:<byte-len>`):** Raw unnormalized byte hash including `x-intent-sync` metadata and CRLF/LF endings. Checked under cross-workspace lock before publishing so metadata-only or line-ending-only concurrent edits refuse with `StaleInput`.
- **`DraftDigest` (`fnv1a64:<16-hex>:<byte-len>`):** Canonical digest committing to planned writes, target paths, expected exact-byte tokens, and conflict resolutions. Recomputed under lock during `apply_intent_reconcile` so altered outputs refuse with `DraftDigestMismatch`.

## Portable cross-workspace links

Framework files carry a portable back-link URI of the form:

```text
mc-intent:<product_urn>/<intent_id>?path=<percent-encoded-bundle-rel-path>
```

Because no machine-local paths are written into Git-tracked files, both checkouts can be relocated independently and re-registered without breaking sync. Durable local index state lives outside Git at `<instance-dir>/intent-sync-links.jsonl`.

## CLI commands

### Inspect status

```console
mission-control intent status [ITEM] [--workspace WS] [--check] [--format text|jsonl]
```

Prints each linked item with its framework, drift state, and framework origin path (or portable `mc-intent:` URI when a peer workspace is unavailable). With `--check`, exits with `1` if any inspected item is drifted, missing a side, or has an unavailable peer workspace.

### Adopt an existing framework artifact

```console
mission-control intent adopt FRAMEWORK_PATH --bundle BUNDLE \
  [--framework openspec|superpowers] [--source-workspace WS] \
  [--intent-id ID] [--dry-run] [--format text|jsonl]
```

Imports an unlinked OpenSpec change or Superpowers spec/plan into the target OKF bundle. Refuses duplicate adoption across bundles.

### Materialize a Ready product intent item

```console
mission-control intent materialize PRODUCT_INTENT \
  --framework openspec|superpowers --slug SLUG \
  [--target-workspace WS] [--capability PATH] [--date YYYY-MM-DD] \
  [--dry-run] [--format text|jsonl]
```

- **OpenSpec (`openspec`):** Creates native `proposal.md`, `design.md`, `specs/<capability>/spec.md`, and `tasks.md` with zero custom YAML frontmatter and a portable `mc-intent:` link under `## Tracking`. Materialized changes pass `openspec validate --strict` and the OKF OpenSpec profile.
- **Superpowers (`superpowers`):** Creates native `<specs_dir>/<YYYY-MM-DD>-<slug>-design.md` and `<plans_dir>/<YYYY-MM-DD>-<slug>.md` (validating real calendar dates).

### Review and apply a reconcile draft

Planning a reconcile is always read-only:

```console
mission-control intent reconcile PRODUCT_INTENT \
  [--resolve keep-product|keep-framework] [--check] [--format text|jsonl]
```

Applying requires explicit approval bound to the reviewed `draft_digest` and expected exact-byte digests:

```console
mission-control intent reconcile PRODUCT_INTENT \
  --approve \
  --draft-digest <digest> \
  --expected-product-digest <digest> \
  --expected-framework-digest <digest> \
  [--resolve keep-product|keep-framework] [--format text|jsonl]
```

Omitting `--draft-digest`, `--expected-product-digest`, or `--expected-framework-digest` with `--approve` exits with `2`.

## JSONL records and recovery

With `--format jsonl`, commands emit version `0.1.0` records matching schemas under `apps/cli/schemas/`:

- `intent.sync.status`
- `intent.sync.plan`
- `intent.sync.conflict`
- `intent.sync.result`
- `error` (carrying structured `partial_sync_failure` with `succeeded_files`, `rolled_back_files`, `remaining_files`, `reason`, and `recovery_action` if a multi-file batch fails mid-publish)
