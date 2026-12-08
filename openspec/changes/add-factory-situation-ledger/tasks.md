# Tasks

## 1. Module scaffold and portable domain types (`pkgs/factory`) — `moonbase-1kw.1`

- [ ] 1.1 Scaffold `pkgs/factory` (`moonrockz/mission-control-factory`) with `moonrockz/eventing@0.1.0`, register `./pkgs/factory` in `moon.work`, and verify `mise run validate:packages` and `mise run validate:versions` pass.
- [ ] 1.2 Implement parsed domain value types and smart constructors (`ChangeId`, `ReviewId`, `ReviewScopeId`, `FindingId`, `SituationId`, `EvidenceId`, `ObligationId`, `OwnerIdentity`, `Revision`, `InputDigest`, `CheckName`, `LoopThreshold`) with typed `suberror` diagnostics; verify boundary and portability tests covering case aliases, dot components, path separators, Windows reserved names, and length limits across all four targets (`moon test pkgs/factory --target all --deny-warn`, closes **P2-4** domain part).

## 2. Event model, Decider invariants, atomic loop escalation, and property laws

- [ ] 2.1 Implement the 10-event model, `ChangeState`, and pure `Decider` enforcing lifecycle finality, scope-bound single-use review authorizations with owner attestation boundary (**P1-6**), concrete finding-closure targets (`addresses_findings`, `expected_check`, discharged `Proof(obligation)`) and stale-closure readiness blocking (**P1-5**), blocker resolution rules, required-check & latest-evidence content-addressed freshness including `Missing`, `UnknownInputs`, `d1 -> d2 -> d1` revert, and pass-then-fail supersession (**P1-4**); verify with Given-When-Then BDD scenarios covering every requirement in `specs/tooling/situation-ledger/spec.md` across all four targets.
- [ ] 2.2 Implement atomic `[AttemptRecorded, SituationEscalated(NonConvergingLoop)]` emission in `Decider::decide` at `LoopThreshold` (default `2`), pure pre-flight `can_attempt`, and stateless `@eventing.Reactor[FactoryEvent, FactoryReaction]` (**P1-7**); verify identical attempt payloads against 0-prior vs. 1-prior failure histories, causation/correlation metadata, and immediate reload blocking across all four targets.
- [ ] 2.3 Add QuickCheck property-based laws under `tests/factory-laws/` verifying decider replay determinism, terminal immutability, latest-evidence precedence and content-addressed digest freshness (including `d1 -> d2 -> d1` revert and pass-then-fail supersession), scope-bound review limits, and atomic loop-breaker invariants across all four targets (`moon test tests/factory-laws --target all --deny-warn`).

## 3. Versioned codecs, upcasting, and projected Views (`ResumeBrief`, `PrSummary`, `FactoryHealth`)

- [ ] 3.1 Implement persistence DTOs, externally tagged JSON `EventCodec` with versioned wire `EventType` names (`.v1`), and `@eventing.Upcaster` pipeline rejecting unknown future versions (`UnknownEventType`) without mutating input bytes (**P2-3**); verify round-trip, real `v1 -> v2` migration, and unsupported-future-version tests in `tests/factory-laws/` across all four targets.
- [ ] 3.2 Implement pure `ResumeBrief` (text and JSON), `PrSummary` (Markdown surfacing overrides/waivers), and stream-faithful `FactoryHealth` (cross-change fold of stored events only, closing **P2-2** domain part) `View`s plus `pkgs/factory/README.mbt.md`; verify fresh-process determinism for identical streams after different rejected/read calls and confirm `ResumeBrief` for a PR #96-scale fixture stays under 2 KB and 35 lines.

## 4. Portable CLI, `versions.mbtx` fixture, and per-change JSONL storage (`apps/tools`) — `moonbase-1kw.2`

*(Entry gate per **P2-5**: requires a pinned, published `moonrockz/eventing-jsonl` release demonstrating `SingleLog` locking and recovery on `wasm+native`.)*

- [ ] 4.1 Add `pkgs/factory` and pinned `moonrockz/eventing-jsonl` to `apps/tools/moon.mod`, update `scripts/versions.mbtx` (`set-tools` fixture) to include `pkgs/factory` or derive copied workspace members from `apps/tools`'s dependency graph (**P1-1**), add the `factory` command parser and exit codes (`0`/`1`/`2`), and verify `mise exec -- moon test versions.mbtx --target wasm -f 'set-tools to a new version keeps the tools tests green'` and `apps/tools` unit tests pass.
- [ ] 4.2 Wire `apps/tools` write commands, pre-flight check, independent `CurrentInputs` resolution (Git tree/index + pinned toolchain/config files + optional `--input-digest` overrides, closing **P1-4** CLI part), and read commands (`brief`, `summary`, `health` in text and `--json`) to `moonrockz/eventing-jsonl` `SingleLog` (`changes/<change-id>/events.jsonl`) with `local` and `in-tree` modes and symlink containment verification (**P2-4** storage part); verify end-to-end tests in `tests/factory-acceptance/`.

## 5. Dedicated `factory-ledger` branch, locked 4-phase sync, and Decider-validated merge

- [ ] 5.1 Implement `branch` mode (default) resolving absolute `git-common-dir`, checking out `factory-ledger` once per clone with empty portable `core.hooksPath` directory (**P2-1** hooks part) and stripped repository-local `GIT_*` env vars, plus Git version/capability probe; verify sibling worktree sharing, untouched product `HEAD`/status, hostile `GIT_DIR`/`GIT_INDEX_FILE` isolation, and installed-hook non-execution in `tests/factory-acceptance/`.
- [ ] 5.2 Implement the shared `<abs-git-common-dir>/factory-ledger.lock` 4-phase `factory sync` protocol (`lock->commit`, `fetch`, `lock->merge->commit`, `push` explicit SHA) with first-publication bootstrap, fresh-clone adoption, unrelated-history handling (**P2-1**), and Decider-validated same-change merge reassigning monotonic stream versions via the adapter while preserving competing closes/reviews as recoverable conflicts (**P1-2**, **P1-3**); verify paused two-worktree merge-boundary append, rejected push recovery, competing closes/reviews, identical-event retry, and valid independent append in `tests/factory-acceptance/`.

## 6. Repository integration, cross-platform smoke checks, and trial measurements

- [ ] 6.1 Add thin `factory:*` mise tasks in `.config/mise/config.toml`, update `apps/tools/README.md`, add the ledger to `SOFTWARE_FACTORY.md`, and extend `.github/workflows/release-tools.yml` smoke checks to run a real-binary `mission-control-tools factory` write, reopen, and sync round-trip on Linux, macOS, and Windows (**P2-5**); verify documented commands run and `mise run validate:factory` passes.
- [ ] 6.2 Run the full `Strict` verification gate (`mise run check`) and record the initial trial baseline measurement for `ResumeBrief` size vs. `tighten-factory-verification/tasks.md` (426 lines, 28,120 bytes, 10 checkboxes; **P3-1**).

## Review record

### Adversarial review (completed — 1 of 1)

- **Kind:** `adversarial-review`
- **Reviewer:** Codex (`gpt-6.2-sol`, `reasoningEffort: high`, fresh context)
- **Checked base revision:** `f698f58` (`feat/factory-situation-ledger` uncommitted OpenSpec artifacts)
- **Verdict on initial draft:** `does not hold` (0 P0, 7 P1, 5 P2, 1 P3; proposal structurally validated, behavioral claims require implementation closure)
- **Closure tracking (no second adversarial review per `.agents/skills/adversarial-review/SKILL.md`):**
  - **P3-1 (Closed — verified directly):** Verified `wc -lc` = `426 lines, 28120 bytes` and `rg -c '^- \[[ xX]\]'` = `10` on `openspec/changes/archive/2026-12-08-tighten-factory-verification/tasks.md`; updated `proposal.md`, `design.md`, and `tasks.md`.
  - **P1-4, P1-5, P1-6, P1-7, P2-2, P2-3, P2-4 (Stage 1 domain closures — behavior verified on macOS ARM64 across `wasm`, `wasm-gc`, `js`, `native`):** Verified via `moon test pkgs/factory tests/factory-laws --target all --deny-warn` (**21/21 passed on all four targets**), `mise run lint`, `mise run validate:packages`, and `mise run validate:versions` on MoonBit `1.0.0-rc1+3c0520448`. CLI/storage portions of P1-4 and P2-4 remain gated on Stage 2 (`moonbase-1kw.2`).
  - **P1-1, P1-2, P1-3, P2-1, P2-5 (Spec/design revised; behavioral closure gated on `moonrockz/eventing-jsonl` in Stage 2 Tasks 4.1–6.1 / `moonbase-1kw.2`):** Updated design and tasks for `scripts/versions.mbtx` fixture, Decider-validated merge & conflict preservation, shared worktree lock + 4-phase sync, bootstrap/unrelated-history & empty `core.hooksPath`, and cross-platform real-binary smoke checks. Remain **unresolved** until Stage 2 executable tests pass.

### Code review — Stage 1 (`pkgs/factory` and `tests/factory-laws/`, completed — 1 of 1)

- **Kind:** `code-review`
- **Reviewer:** Codex (`gpt-6.2-sol`, `reasoningEffort: high`, fresh context)
- **Scope:** `pkgs/factory/`, `tests/factory-laws/`, `moon.work`, `tests/moon.mod` (Stage 1 Tasks 1–3)
- **Findings and verified closures (no second review round run):**
  - **CR-1 (P1 — Closed):** Added stale-closure refresh in `evaluate_readiness` (`has_fresh_closure_evidence`) and `CloseFinding`; verified `Ready -> StaleClosureEvidence -> Ready` and confirmed unrelated fresh pass leaves finding blocked (`decider_test.mbt`).
  - **CR-2 (P1 — Closed):** Added `addresses_situations` to `EvidenceRecorded` (wire `v2`) and enforced `EvidenceDoesNotAddressSituation` on `Blocker` resolutions; verified unrelated `lint` pass rejected and addressed evidence or owner waiver resolves (`decider_test.mbt`).
  - **CR-3 (P1 — Closed):** Tracked `loop_blocked_digest` independently of `SituationStatus` and rejected manual `NonConvergingLoop` escalations (`ManualLoopEscalationNotAllowed`); verified loop block survives `OwnerDecisionNeeded` after replay and clears on new digest `d4` (`decider_test.mbt`).
  - **CR-4 (P1 — Closed):** Verified behavioral reproduction references must be `Behavioral`, `Failed`, address the same finding, and match the expected check; verified unrelated failure rejected (`InvalidReproductionReference`) and matching failure/pass closes finding (`decider_test.mbt`).
  - **CR-5 (P2 — Closed):** Added parsed `NonEmptyText` domain type at command and codec decode boundaries; verified empty and whitespace-only inputs raise `NonEmptyTextError::Blank` / `CodecError::MalformedPayload` (`identifiers_test.mbt`, `views_and_codec_test.mbt`).
  - **CR-6 (P2 — Closed):** Unified finding check mismatch under `EvidenceDoesNotAddressFinding` and removed contradictory `discharged: Bool` from `RecordedEvidenceKind::Proof` so unresolved or wrong-obligation proofs return `InsufficientEvidenceKind` (`decider_test.mbt`).
  - **CR-7 (P2 — Closed):** Shipped default `factory_upcaster()` migrating `factory.evidence.recorded.v1` -> `.v2` and dispatched wire event types before payload kind checks; verified `v1 -> v2` upgrade preserves source JSON and `v99` returns `UnknownEventType` for both `Json` and `Binary` payloads (`views_and_codec_test.mbt`, `tests/factory-laws/factory_laws_wbtest.mbt`).
  - **CR-8 (P2 — Closed):** Rendered typed closure requirements (`Behavioral(repro) on <check>`, `Proof(<obligation>)`) in `ResumeBrief::to_text()` while keeping the PR #96-scale fixture under 2 KB and 35 lines (`views_and_codec_test.mbt`).
  - **CR-9 (P2 — Closed):** Added correlation/causation metadata assertions on both persisted atomic loop events in `DeciderRunner`, `UnknownInputs` and non-blocker `Mitigated` tests, and two-store fresh `FactoryHealth` invariance tests across differing rejections and reads (`decider_test.mbt`, `views_and_codec_test.mbt`).
  - **CR-10 (P3 — Closed):** Documented all exported `event_type_*` constants and `FactoryHealth::*` accessors and recorded the `declare` / `moon prove` assessment in `pkgs/factory/README.mbt.md`.
- **Implemented Wire Format, Merge Engine & Boundary Adversarial Review (independent fresh context, Codex `gpt-6.2-sol`, high reasoning):**
  - Reviewed `pkgs/factory/codec.mbt`, `merge.mbt`, `decider.mbt`, `identifiers.mbt`, `apps/tools/factory_env.mbt`, and `factory_cli.mbt`. Returned 4 P1 (`AR-1`..`AR-4`), 6 P2 (`AR-5`..`AR-10`), and 1 P3 (`AR-11`); all pure/CLI findings fixed with executable regression tests and host-side follow-up tracked:
  - **AR-1 (P1 — Closed):** Shared `verify_fresh_passing_evidence` in `merge.mbt` so remote failures supersede passing blocker resolutions (`merge_test.mbt`).
  - **AR-2 (P1 — Closed):** Replaced blind remote-first concatenation with order-preserving topological merge (`order_preserving_union`) plus `StreamMergeConflict::OrderCycle`; verified `[open, pass, fail]` + `[open, fail]` preserves `pass` before `fail` and rejects order cycles (`merge_test.mbt`).
  - **AR-3 (P1 — Closed):** Shared `has_fresh_closure_evidence` in `merge.mbt` (`replay_inputs_for_finding_close`); verified valid closure refresh accepted and competing fresh close rejected with `FindingAlreadyClosed` (`merge_test.mbt`).
  - **AR-4 (P1 — Closed):** Stopped converting backslashes on POSIX inside `is_path_contained_in` and rejected `..`/NUL components (`apps/tools/factory_env.mbt`, `factory_cli_wbtest.mbt`).
  - **AR-5 (P2 — Pure gate closed; host wiring tracked in Tasks 4.2 / 5.2):** Exposed `validate_change_stream(..., owner_policy~)` and verified unauthorized `AdditionalReviewAuthorized` and `WaivedByOwner` records are rejected (`merge_test.mbt`). Stage 2 host load and remote-only adoption MUST call `validate_change_stream` before applying any external stream.
  - **AR-6 (P2 — Closed):** Validated threshold-crossing `AttemptRecorded(Failed)` + `SituationEscalated(NonConvergingLoop)` as one atomic 2-event unit and rejected standalone/duplicate `NonConvergingLoop` escalations (`merge_test.mbt`).
  - **AR-7 (P2 — Closed):** Checked `Json::Number(..., repr~)` with strict base-10 `Int32` token parsing and added `decode_factory_event_raw_json` (`reject_duplicate_keys=true`, `preserve_number_repr=true`); verified `2.0000000000000001`, `2.5`, `2147483648`, and duplicate keys are rejected for both `loop_threshold` and `failures` (`views_and_codec_test.mbt`).
  - **AR-8 (P2 — Closed):** Updated `factory_upcaster()` to reject `v1` `EvidenceRecorded` payloads containing the `v2`-only `addresses_situations` field with `CodecError::MalformedPayload` (`views_and_codec_test.mbt`).
  - **AR-9 (P2 — Closed):** Enabled `reject_duplicate_keys=true` and `preserve_number_repr=true` in `parse_finding_json` and enforced single-key `required_evidence` objects (`factory_cli.mbt`, `factory_cli_wbtest.mbt`).
  - **AR-10 (P2 — Closed):** Enforced Git `check-ref-format --branch` rules in `BranchName` (`identifiers.mbt`, `identifiers_test.mbt`, `factory_cli_wbtest.mbt`).
  - **AR-11 (P3 — Closed):** Fixed `Int32` upper bound check in `parse_positive_int32` so `2147483647` is accepted and `2147483648` is rejected (`factory_cli.mbt`, `factory_cli_wbtest.mbt`).
- **Open follow-up before landing:** Full `Strict` gate (`mise run check`) and task ticks wait until Stage 2 completes (including host-level `validate_change_stream` enforcement on load/adoption and real-OS storage/sync/hook/containment tests once `moonrockz/eventing-jsonl` publishes).

## Workflow follow-up

- Complete Stage 1 (`pkgs/factory` + `tests/factory-laws/`), run the required `code-review`, and pass workspace checks.
- Complete Stage 2 (`apps/tools` + `eventing-jsonl` + `factory-ledger` sync + platform smoke checks) once `moonrockz/eventing-jsonl` publishes, run `code-review` on the added Stage 2 scope, and pass `Strict` + `ci-ok`.
- Archive `add-factory-situation-ledger` with `openspec-archive-change` once all tasks and closure conditions are verified.
- Track opt-in trial metrics across 3–5 real changes before proposing mandatory adoption in `tooling/change-verification` or Phase 2 actor/UI hosting.
