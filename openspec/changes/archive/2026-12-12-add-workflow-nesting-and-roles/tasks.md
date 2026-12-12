# Tasks

## 1. Domain values, dictionary vocabulary, and RDF projections

<!-- Beads: attach issue ID when created -->

- [x] 1.1 Add `Role` (`https://mission-control.local/ns/role#`), `StepId`, and `GateId` smart constructors and `WorkflowValueError` variants in `pkgs/okf/workflows/values.mbt`, and verify unit tests pass across `wasm`, `wasm-gc`, `js`, and `native` via `moon test pkgs/okf/workflows --target all`.
- [x] 1.2 Extend `.mission-control/dictionary/delivery-model.ttl` with `delivery:Role`, `delivery:Step`, `delivery:hasRole` (range `delivery:Role`, domain `delivery:Stage` or `delivery:Step` documented without conjunctive `rdfs:domain`), `delivery:hasStep`, and `delivery:hasNestedWorkflow`, add `.mission-control/dictionary/roles.ttl` with `role:scheme` and initial roles, update `tests/cli-acceptance/project_dictionary_wbtest.mbt`, format with `moon run -q apps/cli -- dictionary format`, and verify `moon test pkgs/okf/workflows tests/cli-acceptance` passes.
- [x] 1.3 Update `EffectiveWorkflow::to_dataset()` and `delivery_term_names` in `pkgs/okf/workflows/projections.mbt` to emit `delivery:hasRole` on both enabled stage subjects and enabled step subjects, exclude disabled steps (`enabled: false`) and disabled stages from RDF projection, and emit `delivery:hasStep`, `delivery:hasNestedWorkflow`, and `delivery:hasGate`; add direct dataset unit tests in `pkgs/okf/workflows/projections_test.mbt` covering stage roles, step roles, disabled-step exclusion, disabled-stage exclusion, nested workflows, and gates, and verify `moon test pkgs/okf/workflows tests/okf-laws` passes.

## 2. Pack schema, bounded nested workflows, steps, roles, and built-in product lifecycle

<!-- Beads: attach issue ID when created -->

- [x] 2.1 Extend `DefinedStage`, `StageChange`, `StageTransition`, `EffectiveStage`, `EffectiveWorkflow` (with normalized `children : ReadOnlyArray[(WorkflowName, EffectiveWorkflow)]`), `ProblemCode` (`NestedWorkflowUnknown`, `NestedWorkflowCycle`, `NestedWorkflowLimitExceeded`), and `WorkflowPack::parse` in `pkgs/okf/workflows/` to support `steps:`, `roles:`, `remove-roles:`, `workflows:`, `remove-workflows:`, transition `gate:`, and optional `model:` YAML hook key validation and raw text preservation (`default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, `rego`), rejecting duplicates, invalid names/IRIs, unknown `model:` keys, and self-nesting; verify `moon test pkgs/okf/workflows` passes.
- [x] 2.2 Implement normalized `children` resolution (resolving each distinct child workflow once), hard caps (`max_depth = 8`, `64` distinct workflows, `512` total stages, `2048` total steps), ancestor-stack cycle rejection, separate child resolution under a policy pin (built-in child, workspace child, eligible policy-root change packs, unusable `WorkspaceInPolicyChain` reporting), and layer monotonicity rules for steps, roles, and nested workflows in `pkgs/okf/workflows/merge.mbt`; add regression tests in `pkgs/okf/workflows/merge_test.mbt` for wide acyclic DAG bounded deterministic resolution, cap enforcement, and pinned-parent child resolution, and verify `moon test pkgs/okf/workflows` passes.
- [x] 2.3 Add built-in `product-lifecycle-v1` (`intake -> explore -> refine -> deliver -> release -> improve` with `gate: ready` on `refine -> deliver` and nested built-in delivery workflows on `deliver`) in `pkgs/okf/workflows/builtin.mbt`, add `.mission-control/workflows/{campaign-flow-with-landing-waves,spike-flow,product-lifecycle}.yaml`, update `tests/okf-acceptance/repository_workflows_wbtest.mbt` to merge repository packs together, and verify `moon test pkgs/okf/workflows tests/okf-acceptance` passes.
- [x] 2.4 Add Gherkin acceptance scenarios in `tests/okf-acceptance/` (wide acyclic DAG, cap exceeded, cycles, unknown refs, pinned parent with built-in/workspace/unusable child, steps, roles, step-role RDF projection and disabled-step exclusion, `model:` hook, `ready` gate, `product-lifecycle-v1`) and property laws in `tests/okf-laws/` (cycle termination, wide-DAG boundedness and determinism, layer monotonicity, backward compatibility), plus update `docs/guides/workflow-packs.md`, and verify `moon test tests/okf-acceptance tests/okf-laws` passes.

## 3. Shared workflow contracts and server operations

<!-- Beads: attach issue ID when created -->

- [x] 3.1 Add `Workflow(WorkflowCommand)` (`List`, `Show`, `Validate`, `Effective`) and `Noun::Workflow` to `pkgs/contracts/contract.mbt`, extend `WireWorkflowStage` (ordered `nested_workflows : ReadOnlyArray[WireWorkflowName]`, `stage_steps`, `roles`), `WireStageTransition` (`gate`), `WireEffectiveWorkflow` (normalized `children` table with `64`/`512`/`2048` cap enforcement), and `WireWorkflowProblemCode` (`NestedWorkflowUnknown`, `NestedWorkflowCycle`, `NestedWorkflowLimitExceeded`, and forward-compatible `Unknown(String)`) in `pkgs/contracts/app/sdlc_workflow.mbt`, add explicit decoder tests in `pkgs/contracts/app/sdlc_workflow_test.mbt` and `tests/server-laws/` for pre-change JSON decoded by new reader and `Unknown(raw)` round-trip handling, and add `list_workflows`, `show_workflow`, `validate_workflows`, and `inspect_effective_workflow` contract commands in `pkgs/contracts/app/`; verify `moon test pkgs/contracts pkgs/contracts/app tests/server-laws` pass.
- [x] 3.2 Update workflow mapping in `pkgs/server/core/workflows.mbt`, update problem severity mapping in `pkgs/server/core/problems.mbt` (including new codes and `Unknown(_)`), and register handlers in `pkgs/server/` for `list_workflows`, `show_workflow`, `validate_workflows`, and `inspect_effective_workflow`; verify `moon test pkgs/server/core pkgs/server` pass.
- [x] 3.3 Update compile-only wire test fixtures in `apps/web/plan/workflow_test.mbt` and `apps/web/state/workflow_wbtest.mbt`, update `apps/web/state/problems.mbt` and `apps/web/state/problems_wbtest.mbt` for new `WireWorkflowProblemCode` variants and `Unknown(_)`, rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, and verify `moon test apps/web/plan apps/web/state` and `mise run validate:web-assets` pass.

## 4. `mission-control workflow` CLI commands and JSONL schemas

<!-- Beads: attach issue ID when created -->

- [x] 4.1 Implement request parsing (`apps/cli/request/`), command execution with `app_info` version verification (`apps/cli/command/workflow.mbt`), text table/detail rendering (`apps/cli/output/`), and versioned JSONL records (`workflow.pack`, `workflow.effective`, `workflow.finding`, `workflow.validation`) with JSON Schemas under `apps/cli/schemas/`, and verify `moon test apps/cli/request apps/cli/command apps/cli/output` pass.
- [x] 4.2 Add CLI acceptance tests in `tests/cli-acceptance/` (covering `workflow list`, `show`, `validate`, `effective` in text and JSONL modes, version mismatch check, error exits, and unavailable replies) and CLI JSONL round-trip laws in `tests/cli-laws/`, and verify `moon test tests/cli-acceptance tests/cli-laws` pass.

## 5. Cross-module integration verification

<!-- Beads: attach issue ID when created -->

- [x] 5.1 Run `mise run format`, `mise run lint`, `mise run validate`, and `mise run ci:local -- --level wave` and verify all checks and tests pass with zero warnings.

## Workflow follow-up

- Run `adversarial-review` on this proposal and design before starting implementation task 1.1.
- Run `code-review` and `delivery-manager` checkpoints before opening a pull request or landing a campaign wave.
- Archive the change with `openspec-archive-change` after review and merge requirements are satisfied.
