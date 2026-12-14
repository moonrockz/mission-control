# Design: Explain and replay decisions (Wave 7)

## Overview

Wave 7 (`explain-and-replay-decisions`) completes Campaign #184 tasks `7.1–7.2`, the Delivery Review remainder of `8.3`, `10.1–10.2`, and `8.4`. Every design decision below resolves findings F1–F12 from the independent adversarial review.

## Decisions

### DEC-1: Actor-independent review gate projection and closed-by-default error handling (F1, F2, F6)

- **Actor-independent completeness:** `build_workspace_reviews_report` selects one assignment per request for the active viewer (`select_assignment_for_actor`), which cannot determine workspace approval completeness. `pkgs/server/core/reviews.mbt` adds a dedicated pure function `evaluate_workspace_review_gates(inputs, persisted_history, now_ms)` that:
  1. Never consults the current viewer or `select_assignment_for_actor`.
  2. Resolves **every** non-`Informed` assignment of **every** request via `@reviews.resolve_raci_assignments`, evaluating each `(request_id, rule_id)` with its own `effective_policy_requirements`, `effective_policy_version`, assignment-filtered history, and `@reviews.evaluate_participation`.
  3. Produces identical `reviews` gate facts regardless of which actor (or `None`, or an `Informed`-only actor) queries the workspace.
- **Unreadable review configuration fails closed:** `input.reviews` carries `{ configured, problem_count, required_count, satisfied_count, pending_count, blocked_count, approvals_complete, effective_tier, missing_approvals }`. Whenever `[reviews]` is configured with a missing, invalid, oversized, or escaping fixture — or has corrupt history lines — `problem_count > 0`, so `approvals_ok` evaluates to `false` even when `required_count == 0`. Unconfigured workspaces (`configured == false`, `problem_count == 0`, `required_count == 0`) pass `approvals_ok`.
- **Authority and forged self-review semantics:**
  - Authority lost **before** responding is rejected with `AuthorityDenied` (whereas authority lost **after** an authorized response remains credited via its persisted `AuthoritySnapshot`, per `app/review-assurance/spec.md:31-33`).
  - When projecting `persisted_history` into domain responses for participation and gate evaluation, `pkgs/server/core/reviews.mbt` re-checks `authorship` (`req.author` / `req.authored_revision` vs `rec.actual_actor` / `rec.represented_principal`) so a hand-edited JSONL line falsely marked `Verified` for the author (or author's delegate) is downgraded to `Failed` and cannot satisfy `approvals_complete`.

### DEC-2: Per-item decision subject, `AnalysisExecutor` gate facts, and `mc.decisions` policy (F3, F4, F8, F12)

- **Preservation of `mc.gates`:** `default_rego_gate_policy` (`package mc.gates`) and `default_gate_specs` (5 default gates) in `pkgs/server/core/scorecards.mbt` remain untouched.
- **Per-item decision subject & exact `mc.gates` facts:**
  - `WireItemEvaluation` in `pkgs/contracts/app/sdlc.mbt` gains an additive optional field `gate_facts : WireRegoGateFacts?` (backward-compatible `None` on legacy JSON) populated directly by `evaluate_workspace_scorecards` inside `AnalysisExecutor` with the exact fields passed to `rego_gate_input_of` (`scored`, `score`, `lowest_member_score`, `member_count`, `error_findings`, `rule_problems`, `min_scorecard`, `stage`, `artifact_count`, `tasks_completed`, `tasks_total`, `audit_findings`, `require_security_gate`).
  - `WorkspaceDecisionReport` evaluates **one `ItemDecisionReplay` per live intent item** (matching `evaluate_workspace_sdlc`), plus a `workspace_replay` fallback when zero intent items exist (for example, a standalone library with no OpenSpec changes).
  - **Review-to-item scoping rule:** A review request binds to a specific intent item `item` when its `artifact_path` matches a document in `item.packet.documents` or starts with `openspec/changes/<item.slug>/`, or its `artifact_id` / `scope.artifact_ref` equals `item.slug` or `item.id`. Requests matching a specific intent item apply **only** to that item (never holding unrelated items). Unscoped review requests (matching no specific item) apply to all items in the workspace and to `workspace_replay`.
- **DRY facts aligned with real default rubric (`80 / 92`) and intentional parity:**
  - `input.dry` carries `{ present, change_score, score_complete, coverage, finding_count, actionable_finding_count, max_match_confidence, max_reuse_confidence, missing_count, advisory_only }`.
  - `actionable_finding_count` counts findings with `debit > 0` OR `action == "consider reuse"`, explicitly excluding `action == "preserve intentional parity"` and `action == "no action"` (so intentional parity and unchanged historical debt with debit 0 never trigger a false advisory).
  - `score_complete` is `change_score != null && missing_count == 0`, kept distinct from `coverage` (`"complete"` / `"partial"` / `"none"`), because built-in structural scanners report `partial` reference coverage even on clean 100/100 assessments when `require_references == false`.
- **`package mc.decisions` Rego v1 policy:**
  - Mandatory rules: `score_floor_ok`, `error_findings_ok`, `artifacts_ok`, `dictionary_clean`, `tasks_ok`, and `approvals_ok`:
    ```rego
    default approvals_ok := false
    approvals_ok if {
      input.reviews.problem_count == 0
      input.reviews.required_count == 0
    }
    approvals_ok if {
      input.reviews.problem_count == 0
      input.reviews.required_count > 0
      input.reviews.pending_count == 0
      input.reviews.blocked_count == 0
      input.reviews.approvals_complete
    }
    ```
  - `allow` requires all six mandatory rules. A 100/100 `dry.change_score` or 100/100 `score` never overrides `approvals_ok == false` or `error_findings_ok == false`.
  - Advisory rules: `dry_decision_requested` (`input.dry.present && input.dry.actionable_finding_count > 0`), `dry_score_complete` (`not input.dry.present || input.dry.score_complete`), and `dry_partial_references` (`input.dry.present && input.dry.coverage == "partial"`). Advisory rules populate `advisory_reasons` and never fail `allow` by themselves.
- **Canonical digest & drift detection (not cryptographic tamper proofing):**
  - Canonical input serialization reuses `@rego_value.Value::to_json_string` (`pkgs/rego/value/codec.mbt:180`).
  - `input_digest` and `policy_digest` are FNV-1a 64-bit digests (`fnv1a64:...`) for deterministic **drift detection** (explicitly documented as non-cryptographic integrity checks, not authorization proofs).
  - `DecisionReplayEvidence` is self-contained: `{ policy_id, policy_digest, input_digest, canonical_input_json, allow, advisory_only_dry, mandatory_checks, advisory_checks, blocking_reasons, advisory_reasons, reviews_summary }`.
  - `verify_decision_replay(recorded, current_policy?)` returns a closed enum:
    - `Verified` — `policy_digest`, `input_digest`, `allow`, `mandatory_checks`, and `advisory_checks` all match.
    - `PolicyVersionMismatch(recorded~, current~)` — distinct when replaying an older record against a newer policy digest (so policy upgrades are never misreported as input corruption).
    - `InputDigestMismatch(recorded~, computed~)` — `canonical_input_json` no longer hashes to `input_digest`.
    - `VerdictDrift(details~)` — re-evaluating the policy on `canonical_input_json` yields a different `allow`, mandatory check, or advisory check than recorded.

### DEC-3: Snapshot-based Compare source excerpts, honest rubric decomposition, and CLI/server parity (F5, F7, F9, F10, F12)

- **Workspace `[dry]` config and 2 MiB cap:** Layered `mission-control.toml` / `mission-control.local.toml` accepts `[dry] snapshot = "fixtures/dry-snapshot.json"` (workspace-confined, symlink-safe, max `2_097_152` bytes matching `pkgs/resource/analysis/snapshot.mbt::MAX_INPUT`, never overwritten by `save_workspace_workflow`).
- **Compare source excerpts from snapshot `DocumentText` code-point offsets:** Excerpts are sliced directly from each file's `text` inside the parsed snapshot JSON using `@text.document_text(raw)` (normalized LF) and Unicode code-point offsets (`start`, `end`) — guaranteeing exact line numbers and characters on non-ASCII + CRLF files, zero drift when disk files change later, and zero extra filesystem reads.
- **Real analyzer rubric breakdown (zero invented points):**
  - `DryDecisionSummary` exposes `change_score : Int32?` (strictly `max(0, 100 - sum(debit))` when complete, `None` when incomplete), raw analyzer `rubric` weights (`body`, `signature`, `visibility`, `dependency`, `targets`, `compatible`, `debit`), per-finding contribution breakdowns directly from `@analysis` `evidence.contributions`, and a transparent dimension table:
    - `Implementation` (`Assessed(points=change_score, max=100)` when complete, or `Incomplete(reason)` when missing required checks)
    - `Abstraction reuse`, `Component reuse`, `Domain knowledge`, `Resolution`: explicitly marked `NotAssessed(reason="Not assessed in dry-trial/1")` so no points are ever fabricated.
- **CLI commands (`mission-control decision evaluate|replay`) & JSONL schema:**
  - `mission-control decision evaluate` requires **either** `--workspace <ref>` (optionally `--instance <name>`, `--item <slug>`, calling the running server's `read_workspace_decision` RPC without ever reading stdin) **or** `--stdin` (reading canonical decision input JSON from stdin and evaluating locally via `@core.evaluate_decision_replay`, optional `--policy <path>`). Combining `--workspace` and `--stdin` exits with usage error code `2`.
  - `mission-control decision replay [--policy <path>] [--format text|jsonl]` reads a recorded `decision.replay` JSONL line or raw `DecisionReplayEvidence` JSON from stdin, runs `@core.verify_decision_replay`, prints the verification result, and exits `0` on `Verified` or `1` on drift/mismatch.
  - Registers `decision.replay` (`0.1.0`) in `apps/cli/output/`, `apps/cli/schemas/decision.replay/0.1.json`, and `openspec/specs/cli/jsonl-output/spec.md`.
- **Server & Tool Registry:** `read_workspace_decision` is registered in `server_commands` and `tool_registry` as `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` under namespace `decisions` (83 total commands, 35 `ReadOnly` exposed tools). `pkgs/server/decisions.mbt` obtains SDLC evaluations exclusively via `self.analysis_executor().evaluate_workspace_sdlc(target)` so `checks/baseline/analysis-boundary/` passes.

### DEC-4: Delivery -> Review UI and pinned cross-language consumer trials (F11)

- **Delivery -> Review UI:** Adds `apps/web/state/decision.mbt` and `apps/web/review/decisions.mbt` wired into Delivery -> Review (`live.mbt`, `landing.mbt`) with roving-focus `Finding`, `Compare source`, and `Scoring rules` sub-tabs, per-workspace request epoch, Today focused-work shortcuts preserving `< Back`, honest rubric/contribution display, Rego replay digest & drift status, unconfigured fallback, and 390 px layout without overflow.
- **Pinned consumer trials:**
  - **Mission Control MoonBit trial (`10.1`):** lives in `tests/standards-support/` (runs in `mise run test` using only the pinned MoonBit toolchain).
  - **Clean Scala 3 consumer trial (`10.2`):** lives in `scripts/test-scala-consumer.mbtx`, declared in `.config/mise/config.toml` as `[tasks."test:scala-consumer"]` pinning `scala-cli = "1.19.0"` and `java = "microsoft-25.0.5.1"`, and also invoked by `mise run test:extension-kits` so CI (`smoke-tests` across Linux/Windows/macOS) and `mise run check` execute it with only the pinned tools.
- **Domain dictionary:** Record `Decision replay` in `.mission-control/dictionary/local.ttl` via `dictionary add` / `dictionary format`.
