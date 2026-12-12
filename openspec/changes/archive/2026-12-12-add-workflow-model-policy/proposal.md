# Proposal

## Why

Teams that run AI agents inside multi-stage workflows need strict control over which provider and model each step selects. Today `moonrockz/mission-control-agents` has no hierarchical model policy, no cross-step separation-of-duties evaluation, and no structured model-selection audit trace. A workspace cannot bound which models a workflow or step selects, a review stage cannot require a different model family from an implementation stage, and an unavailable default has no fail-closed contract that prevents silent fallback.

Example: An engineering workspace allows models from `claude` and `codex`, excludes legacy preview models, and sets an exact `default` of `claude/claude-sonnet-4.6`. Its delivery workflow runs an `implement` stage with that default, then requires the `review` stage to use `different-family-from: implement` with an exact `default` of `codex/gpt-5.4`. If `codex/gpt-5.4` is unavailable, excluded, or absent from the trusted catalog, resolution returns a blocked owner action item naming the blocking level and reason instead of selecting another model.

Scope boundary: This change (Change 2) delivers the pure model-policy library, the immutable `ApprovedModelSelection` proof value, fail-closed blocked owner action items, and structured audit types. Mandatory runtime enforcement at workflow step execution and `TurnRequest` creation is wired in sibling Change 3 (`add-live-workflow-runs`) and is tracked as a downstream release dependency; Change 2 alone does not prevent direct callers of `TurnRequest` from supplying a raw `ModelName`.

## What Changes

- Extract a pure four-target bounded linear-time (ReDoS-safe) glob and RE2 NFA pattern engine from `pkgs/rego/builtins/glob.mbt` and `pkgs/rego/builtins/regex.mbt` into `pkgs/rego/pattern` (`moonrockz/rego/pattern`). Both YAML model policy matchers and Rego `glob.*` / `regex.*` built-ins share this engine across `wasm`, `wasm-gc`, `js`, and `native`, enforcing hard pure-core compilation limits (256-byte pattern length, nesting depth 16, and 2048 NFA instructions/states) with typed fail-closed errors.
- Extend `pkgs/rego/policy` (`@policy.PreparedPolicy`) with `strict_builtin_errors~ : Bool = false` (wired to `@vm.EngineOptions::with_strict_builtin_errors`) and budget-counted evaluation (`evaluate_counted` over `@vm.eval_rule_counted`) so model-policy Rego evaluations always run with `strict_builtin_errors = true` and share one aggregate VM step budget across all levels and candidates.
- Add immutable `ModelFamily`, `ModelVersion`, and `ModelDescriptor` (`provider`, `family`, `version`, `id`) to `pkgs/agents/core` alongside `ProviderId` and `ModelName`, with an honest raw-identifier fallback (`family = None`, `version = None`) for custom or uncataloged models.
- Add a pure four-target `pkgs/agents/model_policy` sub-package in `moonrockz/mission-control-agents`:
  - Validate candidate descriptors through a trusted `ModelCatalog` that caps catalogs at 256 candidates and rejects duplicate `(provider, id)` entries with conflicting `family` or `version` metadata.
  - Evaluate a five-level monotonic narrowing stack (`workspace -> workflow_chain -> stage -> step -> run_chain`) supporting ordered nested workflow chains and ancestor-to-child run chains with per-layer provenance, plus pure `check_narrowing_compatible` so update-time widening checks agree with resolution-time intersection.
  - Enforce declarative YAML `default` (exact `(provider, id)` selector only, rejecting wildcards), `allow`, `exclude` (fail-closed on `family = None` or `version = None` when constrained), cross-step relations (`different-family-from`, `different-model-from`), and an optional OPA Rego escape hatch capped at 64 KiB source size with mandatory `strict_builtin_errors = true` and one shared aggregate VM step budget.
  - Return an immutable `ApprovedModelSelection` on success, or fail closed with a `BlockedActionItem` distinguishing `DefaultUnknown`, `DefaultExcluded`, `DefaultUnavailable`, `NoAllowedModel`, `NoDefaultConfigured`, `PriorStepMissing`, `RegoEvaluationError`, and `ResourceLimitExceeded`.
  - Emit an immutable `ModelAuditRecord` containing five ordered level entries (`Workspace..Run`), each with an explicit `Evaluated | Blocked | NotEvaluated` status and per-layer chain provenance.
- Reorder `moonrockz/rego` ahead of `moonrockz/mission-control-agents` in the release publish list (`scripts/publish.mbtx`, `scripts/release.mbtx`, `docs/guides/release-process.md`) because `moonrockz/mission-control-agents` now imports `moonrockz/rego`.

Out of scope:

- Mandatory runtime enforcement at workflow step execution and `TurnRequest` creation (wired in sibling Change 3 `add-live-workflow-runs`, tracked as a downstream release dependency; Change 2 keeps `TurnRequest` backward-compatible).
- Workflow nesting YAML schemas, the overarching 6-stage pack, and RDF roles (`add-workflow-nesting-and-roles`).
- Live run event store and CLI persistence (`add-live-workflow-runs`).
- SDD intent sync (`add-intent-sync`).
- Automatic trigger actions on blocked owner action items (Project 4, #118).
- Server RPC handlers, CLI subcommands, or web UI controls for editing model policies.

## Capabilities

### New Capabilities

- `agents/model-policy`: Bounded shared linear-time glob and RE2 pattern core, trusted `ModelCatalog`, five-level monotonic narrowing with nested workflow and run chains, update-time widening check, fail-closed metadata exclusions, strict aggregate-budgeted OPA Rego escape hatch, unambiguous exact default selection producing `ApprovedModelSelection`, fail-closed `BlockedActionItem`, and five-level `ModelAuditRecord`.

### Modified Capabilities

- `agents/core`: Add validated `ModelFamily` and `ModelVersion` identifiers and immutable structured `ModelDescriptor` with raw-identifier fallback alongside `ProviderId` and `ModelName`.

## Tracking

This proposal is Change 2 of the Project 3 (#117) campaign (decision 0022). Downstream runtime enforcement at workflow step dispatch and `TurnRequest` creation is tracked in sibling Change 3 (`add-live-workflow-runs`). Beads (`bd`) task issues will be linked to each story group in `tasks.md` once the requirements wave is approved.

## Impact

- Published module `moonrockz/rego` (`pkgs/rego`): Adds pure four-target sub-package `pkgs/rego/pattern`; updates `pkgs/rego/builtins` to import `moonrockz/rego/pattern` with bounded compilation limits and no regression in OPA `v1.23.0` behavior; adds backward-compatible `strict_builtin_errors~ : Bool = false` and `evaluate_counted` to `pkgs/rego/policy`.
- Published module `moonrockz/mission-control-agents` (`pkgs/agents`): Adds `ModelFamily`, `ModelVersion`, and `ModelDescriptor` in `pkgs/agents/core` (zero new dependencies in `core`); adds pure four-target `pkgs/agents/model_policy` with `ModelCatalog`, `PolicyStack`, `check_narrowing_compatible`, `ApprovedModelSelection`, `BlockedActionItem`, and `ModelAuditRecord`; adds `moonrockz/rego@0.15.0` and `moonbit-community/yaml@0.0.10` to `pkgs/agents/moon.mod`.
- Unpublished workspace test member `moonrockz/mission-control-tests` (`tests/`): Adds `tests/model-policy-laws/` for QuickCheck laws and `tests/model-policy-acceptance/` for Gherkin acceptance scenarios.
- Release scripts and documentation: Moves `moonrockz/rego` before `moonrockz/mission-control-agents` in `scripts/publish.mbtx`, `scripts/release.mbtx`, and `docs/guides/release-process.md`, and updates `docs/guides/product-layout.md`.
- No changes to `moonrockz/okf`, `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-desktop`, or `moonrockz/mission-control-web`.
