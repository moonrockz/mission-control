# Proposal: Explain and replay decisions (Wave 7)

## Why

Waves 1–6 of [Campaign #184](https://github.com/moonrockz/mission-control/issues/184) delivered HTML design review, local and multi-channel standards distribution, the report-only DRY trial (`pkgs/resource/analysis`, `mission-control dry`), product/capability policy inheritance, and RACI review routing (`pkgs/okf/reviews`, `Home / My reviews`, and Approval).

Two final links remain to close the campaign end to end:

1. **Deterministic Rego decision evaluation and CLI/server replay:** Today `evaluate_workspace_sdlc` runs the five default `mc.gates` Rego rules over scorecard and OpenSpec facts, while `mission-control dry` and Wave 6 review assurance stand separate. Teams need one shared Rego decision policy (`mc.decisions`) that extends the existing gate input with review assurance and advisory DRY facts, preserves all five default gates, records canonical `input_digest` and `policy_digest` replay evidence, proves that a high DRY or scorecard score can never satisfy a missing approval or error finding, and replays identically in the CLI and server.
2. **Delivery Review explanation UI and cross-language consumer trials:** Reviewers in **Delivery -> Review** need the **Finding**, **Compare source**, and **Scoring rules** views from the Wave 1 prototype wired to real DRY findings, workspace source excerpts, five-dimension rubric breakdown, and live Rego replay verdicts. Both Mission Control (MoonBit) and an isolated clean Scala 3 consumer need repeatable end-to-end verification from standards install through offline repeat, DRY assessment, Rego decision replay, and failed-update rollback — while keeping DRY strictly report-only (`draft`).

## What Changes

- **Pure Rego decision engine and replay (`pkgs/server/core/decisions.mbt`)**: Preserve `default_rego_gate_policy` (`package mc.gates`, all five default gates unchanged) and `default_gate_specs`. Add `package mc.decisions` (`default_decision_policy_text()`, `default_decision_policy_digest()`), canonical sorted-key JSON input assembly (`rego_decision_input_of`) extending `rego_gate_input_of` with `reviews` and `dry` facts, deterministic `input_digest` (`fnv1a64:...`), `evaluate_decision_replay`, and `verify_decision_replay`.
- **Shared contracts, tool registry, server RPC, and CLI commands (`pkgs/contracts/`, `pkgs/server/`, `apps/cli/`)**:
  - Add `read_workspace_decision` (`WorkspaceRef -> WorkspaceDecisionReport`) in `pkgs/contracts/app/decisions.mbt`, registered in `server_commands` and `tool_registry` as `ReadOnly` / `WorkspaceScoped` / `ExternalOnly` under namespace `decisions` (83 total commands, 35 `ReadOnly` exposed tools).
  - Add workspace-confined `[dry]` config (`snapshot` path, symlink-safe, 1 MiB cap) in layered `mission-control.toml` / `mission-control.local.toml` (separate from `.mission-control/workflow.toml`), delegating SDLC gate evaluation through `AnalysisExecutor` in `pkgs/server/decisions.mbt`.
  - Add `mission-control decision evaluate` and `mission-control decision replay` (`Decision` noun in `pkgs/contracts/contract.mbt`, `decision.replay` JSONL record in `apps/cli/output/`) calling the exact same pure Rego engine as the server.
- **Delivery -> Review explanation UI (`apps/web/state/decision.mbt`, `apps/web/review/decisions.mbt`)**: Add keyboard-accessible **Finding**, **Compare source**, and **Scoring rules** sub-tabs inside **Delivery -> Review** (plus Today focused-work shortcuts and `< Back` return navigation), showing DRY findings, side-by-side source comparison, five-dimension rubric breakdown, live Rego replay digest/verdict, unconfigured fallback, and 390 px responsive layout.
- **End-to-end MoonBit and clean Scala 3 consumer trials, docs, screenshots, and 3-engine browser tests**: Add repeatable end-to-end tests covering Mission Control and a compiling Scala 3 consumer (`scala-cli`/`scalac`), update user guides and dictionary (`Decision replay`), capture HiDPI screenshots, rebuild `pkgs/server/ui/bundle.mbt`, and verify across Chromium, WebKit, and Firefox. DRY remains a report-only draft check; any promotion to blocking baseline follows the separate factory check lifecycle.

## Capabilities

### Modified Capabilities
- `app/scorecards-and-sdlc`: Extended Rego decision input (`reviews`, `dry`), `mc.decisions` policy evaluation with canonical `input_digest`/`policy_digest` replay evidence, and Delivery -> Review **Finding**, **Compare source**, and **Scoring rules** views.
- `contracts/commands`: `decision evaluate` / `decision replay` CLI commands, `read_workspace_decision` shared app command, and `decision.replay` JSONL output record.
- `contracts/tool-registry`: Register `read_workspace_decision` (`ReadOnly`, `WorkspaceScoped`, `ExternalOnly`, namespace `decisions`).
- `tooling/dry-assessment`: Cross-language MoonBit and clean Scala 3 consumer end-to-end verification from standards install through decision replay and rollback, keeping DRY report-only.

## Impact

- Pure four-target core: `pkgs/contracts/`, `pkgs/contracts/app/`, `pkgs/server/core/`.
- Imperative shells: `pkgs/server/decisions.mbt`, `apps/cli/command/decision.mbt`, `apps/cli/output/`.
- Web UI & bundle: `apps/web/state/`, `apps/web/review/`, `apps/web/home/`, `apps/web/connection/`, `apps/web/theme/`, `pkgs/server/ui/bundle.mbt`.
- Verification & docs: `tests/`, `docs/guides/`, `.mission-control/dictionary/local.ttl`, `site/assets/screenshots/`.
- No new published MoonBit modules (`scripts/publish.mbtx` unchanged).
