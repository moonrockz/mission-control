# Design: Explain and replay decisions (Wave 7)

## Overview

Wave 7 (`explain-and-replay-decisions`) completes Campaign #184 tasks `7.1–7.2`, the Delivery Review remainder of `8.3`, `10.1–10.2`, and `8.4` without adding new published modules or weakening any existing security or workflow invariant.

## Decisions

### DEC-1: Preserve `mc.gates` (5 default gates) and add `mc.decisions` for extended Rego decision replay

- **Preservation:** `default_rego_gate_policy` (`package mc.gates`) and `default_gate_specs` (`Scorecard Floor`, `Error Findings`, `Reading Packet Artifacts`, `Data Dictionary Hygiene`, `Task Completion`) in `pkgs/server/core/scorecards.mbt` remain unchanged so existing `evaluate_workspace_sdlc`, `read_rule_plan`, `read_rule_definition`, and `rule_plan_reply_test.mbt` invariants hold untouched.
- **Extended input:** `pkgs/server/core/decisions.mbt` defines `rego_decision_input_of(...)` which embeds every existing `rego_gate_input_of` field (`score`, `scored`, `lowest_member_score`, `member_count`, `error_findings`, `rule_problems`, `min_scorecard`, `stage`, `artifact_count`, `tasks_completed`, `tasks_total`, `audit_findings`, `require_security_gate`) alongside two additive objects:
  - `reviews`: `{ required_count, satisfied_count, pending_count, blocked_count, approvals_complete, effective_tier, missing_approvals }` derived strictly from Wave 6 `build_workspace_reviews_report` (so self-review, stale approvals, lost authority, and duplicate-principal votes never mark a request `Satisfied`).
  - `dry`: `{ present, change_score, complete, coverage, finding_count, new_or_expanded_count, max_match_confidence, max_reuse_confidence, missing_count, advisory_only }`, derived strictly from `@analysis` assessment JSON (`pkgs/resource/analysis/assessment.mbt`). When `change_score` is `null` or `missing` is non-empty, `complete` is `false`.
- **Canonical digest and replay:**
  - `canonical_json_string(value)` sorts all object keys lexicographically (recursive) so the serialized bytes of a Rego input object are identical across native, JS, wasm, and wasm-gc targets and across CLI and server.
  - `input_digest` is `@text.fingerprint(@text.document_text(canonical_json)).as_str()` (`fnv1a64:...`).
  - `policy_digest` is `@text.fingerprint(@text.document_text(policy_source)).as_str()` (`fnv1a64:...`).
- **`package mc.decisions` policy:**
  - Evaluates the five preserved mandatory gates (`score_floor_ok`, `error_findings_ok`, `artifacts_ok`, `dictionary_clean`, `tasks_ok`) plus mandatory `approvals_ok`:
    ```rego
    default approvals_ok := false
    approvals_ok if {
      input.reviews.required_count == 0
    }
    approvals_ok if {
      input.reviews.required_count > 0
      input.reviews.pending_count == 0
      input.reviews.blocked_count == 0
      input.reviews.approvals_complete
    }
    ```
  - Evaluates advisory DRY rules (`dry_decision_requested`, `dry_coverage_complete`) and returns structured `mandatory_failures` and `advisory_notices` arrays.
  - `allow` requires ALL six mandatory gates (`score_floor_ok`, `error_findings_ok`, `artifacts_ok`, `dictionary_clean`, `tasks_ok`, `approvals_ok`). A `change_score == 100` or `score == 100` never overrides `approvals_ok == false` or `error_findings_ok == false`.
  - Advisory DRY notices (`dry_decision_requested` when `max_match_confidence >= 90 && max_reuse_confidence >= 85` or `new_or_expanded_count > 0`, and `dry_coverage_complete == false` when coverage is partial/incomplete) are always surfaced in `advisory_checks` / `advisory_reasons` and NEVER fail `allow` by themselves (DRY stays strictly report-only until separately promoted under the factory check lifecycle).

### DEC-2: Identical CLI and server replay path (`decision evaluate` / `decision replay` & `read_workspace_decision`)

- **Shared pure core:** Both `apps/cli/command/decision.mbt` and `pkgs/server/decisions.mbt` invoke `@core.evaluate_decision_replay(...)` and `@core.verify_decision_replay(...)` from `pkgs/server/core/decisions.mbt`.
- **Server boundary compliance:** `pkgs/server/decisions.mbt` respects `checks/baseline/analysis-boundary/` by calling `self.analysis_executor().evaluate_workspace_sdlc(target)` for SDLC gate facts rather than calling `evaluate_all_scorecards` directly on the hub, combining that with `self.list_workspace_reviews(target)` and optional workspace-confined `[dry]` snapshot assessment (`mission-control.toml` / `mission-control.local.toml`, `[dry] snapshot = "..."`, workspace-confined, symlink-safe, 1 MiB cap, never written by `save_workspace_workflow`).
- **Source excerpt enrichment:** When `[dry] snapshot` is configured and readable, `pkgs/server/decisions.mbt` resolves candidate and target file paths within the workspace (rejecting `..` traversal, escaping symlinks, and files above 1 MiB) and extracts bounded line-numbered snippets around the finding's byte offsets (`start`, `end`) for **Compare source**. If a referenced source file is absent on disk (for example, an external/base snapshot), the server falls back gracefully with `snippet_lines: []` and an explicit note rather than failing the report.
- **Five-dimension rubric explanation:** `pkgs/server/core/decisions.mbt` maps the `@analysis` report and findings into the five transparent rubric dimensions (`Implementation` / 30, `Abstraction reuse` / 25, `Component reuse` / 15, `Domain knowledge` / 20, `Resolution` / 10, total 100) alongside the raw `@analysis` rubric weights (`body`, `signature`, `visibility`, `dependency`, `targets`, `compatible`, `debit`) and explicit `complete` / `incomplete` coverage status so the UI never fabricates points when required evidence is missing.
- **CLI commands:**
  - `mission-control decision evaluate [--workspace <dir>] [--policy <path>] [--format text|jsonl]`: reads canonical decision input JSON from stdin (or builds workspace decision input when `--workspace <dir>` is given without stdin), runs `@core.evaluate_decision_replay`, and outputs a `v: "0.1.0"` `decision.replay` JSONL record (or plain-English text summary).
  - `mission-control decision replay [--policy <path>] [--format text|jsonl]`: reads a recorded `decision.replay` JSONL line or raw `DecisionReplayEvidence` JSON object from stdin, recomputes canonical `input_digest`, `policy_digest`, `allow`, `mandatory_checks`, and `advisory_checks` via `@core.verify_decision_replay`, prints the verified replay record, and exits `0` on exact match or `1` with concrete mismatch diagnostics on drift/tampering.
- **Tool Registry exposure:** `read_workspace_decision` is registered in `pkgs/contracts/app/commands.mbt` and `pkgs/contracts/app/tool_registry.mbt` with `effect = ReadOnly`, `scope = WorkspaceScoped`, `exposure = ExternalOnly`, and `namespace = "decisions"` (83 total commands; 35 `ReadOnly` exposed tools, updating `tests/tool-registry-laws/`, `tests/tool-registry-acceptance/`, `apps/cli/command/tool_test.mbt`, `pkgs/server/tools_wbtest.mbt`, and `docs/guides/tool-registry.md`).

### DEC-3: Delivery -> Review Finding, Compare source, and Scoring rules UI

- **Surface placement:** Inside **Delivery -> Review** (`apps/web/state/decision.mbt`, `apps/web/review/decisions.mbt`, `apps/web/review/live.mbt`, `apps/web/review/landing.mbt`), add a clean **Decision & DRY** surface with three roving-focus sub-tabs:
  1. **Finding**: active DRY findings list/detail with headline, explanation, clickable `file · line` links (opening the resource in Knowledge with `< Back` return), evidence bullets, contrary/missing facts, primary **Compare source** CTA, and right-hand summary card (**Change DRY score** or `Incomplete`, **Duplication confidence** bar, **Reuse confidence** bar, **Coverage** & **Assurance** status, and **Explain the score ›** link).
  2. **Compare source**: side-by-side **Local copy (Candidate)** vs **Existing target (Shared helper)** cards with `file · line` headers, line-numbered code excerpts (or explicit unavailable-snippet note), caller/importability captions, and comparison callout; stacks cleanly at 390 px without horizontal overflow.
  3. **Scoring rules**: left column with illustrative decision rule thresholds, live Rego decision verdict (`Allowed` vs `Held — missing approval / required error`), `policy_digest`, `input_digest`, mandatory vs advisory check rows, and evidence-quality notes; right column with the five-dimension rubric scorecard (or `Incomplete` breakdown with coverage gaps) and replay verification badge.
- **Epoch safety & Today shortcuts:** Per-workspace sequence epoch prevents late `read_workspace_decision` replies from overwriting newer data. From **Today** focused work, engineers can jump straight to **Find reusable code** (`Finding`), **Compare source**, or **Explain the score** (`Scoring rules`) while keeping `< Back · <ID> in focus` intact.

### DEC-4: Cross-language end-to-end trials (`10.1` and `10.2`)

- **Mission Control trial (`10.1`):** Automated test exercising real standards install -> offline repeat install -> dictionary lookup + local term preservation -> DRY assessment on the real `kb_live.mbt` / `components.mbt` helper pair (plus unchanged-debt case) -> Wave 6 review approval + Wave 7 CLI/server Rego replay parity -> failed standards update rollback.
- **Clean Scala 3 consumer trial (`10.2`):** Automated test in a fresh temp directory compiling clean Scala 3 code with the real `scala-cli`/`scalac` toolchain, installing the locked governance standards bundle from the local Maven JAR fixture (no script execution), verifying offline repeat + shared/local dictionary terms + failed-update rollback, running `mission-control dry` on Scala 3 copy/clean/incomplete/parity fixtures, and running `mission-control decision evaluate` + `mission-control decision replay` proving a 100/100 DRY score still blocks on missing approval and passes once independent approval is present.
- **Domain dictionary:** Record `Decision replay` in `.mission-control/dictionary/local.ttl` using `mission-control dictionary add` and `dictionary format`.
