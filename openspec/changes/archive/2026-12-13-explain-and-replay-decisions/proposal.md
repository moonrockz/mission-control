# Proposal: Explain and replay decisions (Wave 7)

## Why

Waves 1–6 of [Campaign #184](https://github.com/moonrockz/mission-control/issues/184) delivered HTML design review, local and multi-channel standards distribution, the report-only DRY trial (`pkgs/resource/analysis`, `mission-control dry`), product/capability policy inheritance, and RACI review routing (`pkgs/okf/reviews`, `Home / My reviews`, and Approval).

Two final links remain to close the campaign end to end:

1. **Actor-independent Rego decision evaluation and CLI/server replay:** Today `evaluate_workspace_sdlc` runs the five default `mc.gates` Rego rules per live intent item, while `mission-control dry` and Wave 6 review assurance stand separate. Teams need one shared Rego decision policy (`mc.decisions`) evaluated per live intent item (plus a workspace fallback when zero items exist) that extends the exact `mc.gates` input with actor-independent review assurance and advisory DRY facts, preserves all five default gates, records self-contained replay evidence (`policy_digest`, `input_digest`, canonical input JSON) for drift detection, proves that a high DRY or scorecard score can never satisfy a missing approval or error finding, and replays identically in the CLI and server.
2. **Delivery Review explanation UI and cross-language consumer trials:** Reviewers in **Delivery -> Review** need the **Finding**, **Compare source**, and **Scoring rules** views from the Wave 1 prototype wired to real DRY findings, snapshot-based code-point source excerpts, real analyzer rubric contributions, and live Rego replay verdicts. Both Mission Control (MoonBit) and an isolated clean Scala 3 consumer need repeatable end-to-end verification from standards install through offline repeat, DRY assessment, Rego decision replay, and failed-update rollback — while keeping DRY strictly report-only (`draft`).

## What Changes

- **Pure Rego decision engine and actor-independent review completeness (`pkgs/server/core/reviews.mbt`, `pkgs/server/core/decisions.mbt`)**:
  - Preserve `default_rego_gate_policy` (`package mc.gates`, all five default gates unchanged) and `default_gate_specs`.
  - Add an actor-independent review gate projection (`evaluate_workspace_review_gates`) evaluating every non-`Informed` assignment of every request, re-checking authorship on persisted history lines so forged self-approvals are rejected, and tracking `configured` and `problem_count` so unreadable review configs fail closed.
  - Add `package mc.decisions` (`default_decision_policy_text()`, `default_decision_policy_digest()`), per-item `rego_decision_input_of` extending the exact `mc.gates` input facts returned from `AnalysisExecutor` (`WireRegoGateFacts`) with item-scoped `reviews` and advisory `dry` facts, deterministic `input_digest` via `@rego_value.Value::to_json_string`, `evaluate_decision_replay`, and `verify_decision_replay` (distinguishing `Verified`, `PolicyVersionMismatch`, `InputDigestMismatch`, and `VerdictDrift`).
- **Shared contracts, tool registry, server RPC, and CLI commands (`pkgs/contracts/`, `pkgs/server/`, `apps/cli/`)**:
  - Add `read_workspace_decision` (`WorkspaceRef -> WorkspaceDecisionReport`, carrying per-item `ItemDecisionReplay` entries plus workspace fallback replay) in `pkgs/contracts/app/decisions.mbt`, registered in `server_commands` and `tool_registry` as `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` under namespace `decisions` (83 total commands, 35 `ReadOnly` exposed tools).
  - Add workspace-confined `[dry]` config (`snapshot` path, symlink-safe, 2 MiB cap matching `pkgs/resource/analysis/snapshot.mbt::MAX_INPUT`) in layered `mission-control.toml` / `mission-control.local.toml` (separate from `.mission-control/workflow.toml`), extracting Compare source excerpts directly from the snapshot's normalized `DocumentText` Unicode code-point offsets.
  - Add `mission-control decision evaluate` (`--workspace <ref>` calling `read_workspace_decision` OR `--stdin` reading canonical input JSON — mutually exclusive so `--workspace` never hangs reading stdin) and `mission-control decision replay` (`Decision` noun in `pkgs/contracts/contract.mbt`, `decision.replay` JSONL record in `apps/cli/output/`, and `apps/cli/schemas/decision.replay/0.1.json`).
- **Delivery -> Review explanation UI (`apps/web/state/decision.mbt`, `apps/web/review/decisions.mbt`)**: Add keyboard-accessible **Finding**, **Compare source**, and **Scoring rules** sub-tabs inside **Delivery -> Review** (plus Today focused-work shortcuts and `< Back` return navigation), showing DRY findings, snapshot-derived side-by-side source comparison, real analyzer rubric contributions (explicitly marking unassessed dimensions without inventing points), live per-item Rego replay verdict and digests, unconfigured fallback, and 390 px responsive layout.
- **End-to-end MoonBit and clean Scala 3 consumer trials, docs, screenshots, and 3-engine browser tests**: Add Mission Control trial in `tests/standards-support/` (`mise run test`) and clean Scala 3 consumer trial in `scripts/test-scala-consumer.mbtx` (`mise run test:scala-consumer`, pinned `scala-cli = "1.19.0"` + `java = "microsoft-25.0.5.1"`, also executed by `mise run test:extension-kits`), update user guides and dictionary (`Decision replay`), capture HiDPI screenshots, rebuild `pkgs/server/ui/bundle.mbt`, and verify across Chromium, WebKit, and Firefox. DRY remains report-only (`draft`).

## Capabilities

### Modified Capabilities
- `app/scorecards-and-sdlc`: Actor-independent review gate projection, per-item `mc.decisions` Rego evaluation over extended `mc.gates` facts with drift-detecting replay evidence, and Delivery -> Review **Finding**, **Compare source**, and **Scoring rules** views.
- `cli/jsonl-output`: Register the `decision.replay` (`0.1.0`) JSONL record type and schema (`apps/cli/schemas/decision.replay/0.1.json`).
- `contracts/commands`: `decision evaluate` / `decision replay` CLI commands (`Decision` noun), `read_workspace_decision` shared app command, and additive `WireRegoGateFacts` on `WireItemEvaluation`.
- `contracts/tool-registry`: Register `read_workspace_decision` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `decisions`).
- `tooling/dry-assessment`: Cross-language MoonBit and clean Scala 3 consumer end-to-end verification from standards install through decision replay and rollback, keeping DRY report-only.

## Impact

- Pure four-target core: `pkgs/contracts/`, `pkgs/contracts/app/`, `pkgs/server/core/`.
- Imperative shells: `pkgs/server/decisions.mbt`, `apps/cli/command/decision.mbt`, `apps/cli/output/`, `apps/cli/schemas/decision.replay/`.
- Web UI & bundle: `apps/web/state/`, `apps/web/review/`, `apps/web/home/`, `apps/web/connection/`, `apps/web/theme/`, `pkgs/server/ui/bundle.mbt`.
- Verification & docs: `tests/`, `scripts/test-scala-consumer.mbtx`, `.config/mise/config.toml`, `docs/guides/`, `.mission-control/dictionary/local.ttl`, `site/assets/screenshots/`.
- No new published MoonBit modules (`scripts/publish.mbtx` unchanged).
