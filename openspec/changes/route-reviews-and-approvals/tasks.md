# Tasks

Track this Wave 6 change in [issue #184](https://github.com/moonrockz/mission-control/issues/184) (Campaign tasks `6.1–6.4`, remainder of `8.2`, approval in `8.3`, and `8.4`).

## 1. Pure RACI routing, participation, and independence (`pkgs/factory`)

- [ ] 1.1 Add validated review identifiers, RACI roles, participant targets, directory, scoped delegation, and assignment resolution in `pkgs/factory/` with workflow-owner fallback and response-time authority re-checks. Verify the PRD (`Consulted`), engineering requirements (`Responsible`), ADR (`Accountable`), and `Informed` journeys from `REV-1` in `tests/factory-acceptance/`.
- [ ] 1.2 Add participation rules (`Designated`, `AnyMember`, `AllMembers`, `Quorum`, `RoleCombination` with bipartite distinct-actor matching), cumulative assurance tiers and additional independence conditions (`Verified` / `Failed` / `Unverified`), revision binding, and duplicate-response idempotence in `pkgs/factory/`. Prove distinct-actor bounds, stale-revision non-crediting, lost-authority rejection, and duplicate-response idempotence as property laws in `tests/factory-laws/`.

## 2. Agent session provenance without private reasoning (`pkgs/agents/core`)

- [ ] 2.1 Add `ContextPreparation` (`FreshContext`, `InheritedContext`, `UnknownContext`), `SessionProvenance`, additive `ProvenanceRecorded` (`agent.provenance.recorded.v1`) event/codec support, and reasoning-free `ReviewAgentEvidence` projection in `pkgs/agents/core/`. Verify fresh context, inherited context, unknown provenance (different model without fresh-context proof stays `Unverified`), author conflicts across sessions, and zero private reasoning leakage in `tests/agents-acceptance/`.

## 3. Verification ledger exceptions and offline replay (`pkgs/factory`, `apps/tools`)

- [ ] 3.1 Add `ExceptionId`, `ExceptionRecorded` (`factory.exception.recorded.v1`), `ExceptionInvalidated` (`factory.exception.invalidated.v1`), independent-approver validation, time-expiry and scope-digest invalidation evaluation, and readiness/brief/summary projections in `pkgs/factory/`.
- [ ] 3.2 Add `record-exception`, `invalidate-exception`, and `--now` deterministic replay flags to `mission-control-tools factory` in `apps/tools/`, test expired and scope-invalidated exception replay end-to-end, and update `docs/guides/factory-ledger.md`.

## 4. Shared contracts, workspace review server RPCs, and tool registry (`pkgs/contracts/app`, `pkgs/server`)

- [ ] 4.1 Add `pkgs/contracts/app/reviews.mbt` wire DTOs and commands (`list_workspace_reviews`, `submit_review_response`), register both in `server_commands` and `tool_registry` (`list_workspace_reviews` as `ExternalOnly` + `ReadOnly`; `submit_review_response` as `InternalRpcOnly` + `WorkspaceMutation`, 82 total tools), and update `tests/tool-registry-laws/` and `apps/cli/command/tool_test.mbt` / `pkgs/server/tools_wbtest.mbt`.
- [ ] 4.2 Add `"moonrockz/mission-control-factory@0.16.0"` to `pkgs/server/moon.mod` and `"../../pkgs/factory"` to `apps/desktop-host/moon.work`, decode `[reviews]` from layered `mission-control.toml` / `mission-control.local.toml` with workspace-confined `reviews_fixture` reads, persist live responses to `.mission-control/reviews-history.jsonl` with symlink/size checks, and implement `list_workspace_reviews` and `submit_review_response` RPCs with acceptance tests.

## 5. Web UI (`Home / My reviews` & Approval view), documentation, and Strict verification (`apps/web`, `docs/`)

- [ ] 5.1 Replace the disabled `Reviewer` placeholder with live `My reviews` in `apps/web/state/home.mbt` and `apps/web/chrome/list_column.mbt`, build `apps/web/home/reviews.mbt` (`My reviews` list + detail, `Recent` informed notices with zero pending action, Approval revision-comparison view, expandable assignment details, prior-revision decision history, stale-revision recovery, and persona-switch preservation), and add state tests and property laws in `apps/web/state/` and `tests/web-laws/`.
- [ ] 5.2 Add settled domain terms (`Review request`, `Participation rule`, `Finding exception`) to `.mission-control/dictionary/local.ttl`, update `docs/guides/web-ui.md`, `docs/guides/tool-registry.md`, `docs/guides/domain-terms.md`, and `docs/guides/factory-ledger.md`, capture real `site/assets/screenshots/home-my-reviews.png` and `site/assets/screenshots/home-review-approval.png`, rebuild `pkgs/server/ui/bundle.mbt`, add Playwright tests covering desktop, keyboard, 390 px, informed notices, and stale-revision recovery, and pass `mise run check` and 3-engine `mise run test:browser`.
