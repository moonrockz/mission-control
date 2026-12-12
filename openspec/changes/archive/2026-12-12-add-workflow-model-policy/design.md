# Design

## Context

See [proposal.md](proposal.md) for motivation and scope. Three workspace facts shape this design:

- `pkgs/rego` (`moonrockz/rego`) implements a pure four-target PikeVM RE2 NFA engine in `pkgs/rego/builtins/regex.mbt` and a `gobwas/glob`-compatible glob compiler in `pkgs/rego/builtins/glob.mbt`. Both are currently private to `pkgs/rego/builtins` and parse recursively without hard caps on pattern length, nesting depth, or compiled NFA size.
- `pkgs/rego/policy/policy.mbt` constructs `@vm.EngineOptions::default().with_step_budget(step_budget)` where `strict_builtin_errors` defaults to `false` (so built-in failures in a `deny` rule silently evaluate to `undefined`), and `PreparedPolicy::evaluate` resets the VM step counter on every call. Meanwhile, `pkgs/rego/vm/budget.mbt` already provides `EngineOptions::with_strict_builtin_errors` and `pkgs/rego/vm/vm.mbt` already provides `eval_rule_counted`.
- `pkgs/agents/core` (`moonrockz/mission-control-agents`) currently represents models only as a validated `ProviderId` and flat `ModelName`. Change 1 (`add-workflow-nesting-and-roles`) owns `okf/workflow-packs` schemas, and Change 3 (`add-live-workflow-runs`) owns live run persistence, runtime step dispatch, and `TurnRequest` enforcement.

## Goals / Non-Goals

**Goals:**
- Share one pure four-target bounded linear-time glob and RE2 NFA engine between YAML model matchers and Rego `glob.*` / `regex.*` built-ins with hard pure-core resource limits.
- Validate canonical model descriptors through a trusted `ModelCatalog` that rejects conflicting metadata and enforces fail-closed exclusion semantics on unknown (`None`) family/version fields.
- Guarantee monotonic narrowing across `workspace -> workflow_chain -> stage -> step -> run_chain`, preserving per-layer provenance and providing a pure `check_narrowing_compatible` check aligned with Change 3 (`add-live-workflow-runs`).
- Require `strict_builtin_errors = true` and a single shared aggregate VM step budget for all model-policy Rego evaluations, returning `ApprovedModelSelection` or fail-closed `BlockedActionItem` with an honest five-level `ModelAuditRecord`.

**Non-Goals:**
- Wiring mandatory runtime enforcement at workflow step execution or restricting `TurnRequest` to require `ApprovedModelSelection` (owned by sibling Change 3 `add-live-workflow-runs` as a downstream release dependency; Change 2 delivers the pure policy library, `ApprovedModelSelection`, and audit types while keeping `TurnRequest` backward-compatible).
- Changing `okf/workflow-packs` YAML schemas or merge structures (owned by Change 1).
- Persisting audit records or blocked action items to disk, event stores, or CLI commands (owned by Change 3).
- Executing automatic remediation triggers on blocked owner action items (deferred to Project 4, #118).

## Decisions

We follow one worked example across the decisions below: a workspace allows `claude` and `codex`, excludes `*-preview*`, and defaults to exact selector `claude/claude-sonnet-4.6`. An outer workflow chains an inner child workflow. Stage `implement` executes with `claude/claude-sonnet-4.6`. Stage `review` (step `adversarial-review`) declares `different-family-from: implement`, sets exact `default` to `codex/gpt-5.4`, and attaches a strict Rego rule over `prior_steps`.

### PAT-1. Bounded shared linear-time glob and RE2 NFA package (`pkgs/rego/pattern`)

Extract the pure NFA compiler and PikeVM matcher from `pkgs/rego/builtins/regex.mbt` and `pkgs/rego/builtins/glob.mbt` into a new pure sub-package `pkgs/rego/pattern` (`moonrockz/rego/pattern`) depending only on the MoonBit core library.

- Public opaque types: `GlobPattern`, `RegexPattern`, `PatternLimits`, and typed `PatternError` (`SyntaxError`, `PatternTooLong`, `NestingTooDeep`, `ProgramTooLarge`).
- Hard pure-core default limits (`PatternLimits::default()`):
  - Max pattern byte length: `256` bytes.
  - Max glob brace / regex group nesting depth: `16`.
  - Max compiled NFA program size: `2048` instructions/states (checked inside `emit_re` before appending, stopping bounded-repeat `{m,n}` expansion before memory blow-up).
- `GlobPattern::compile(pattern : String, delimiters~ : ReadOnlyArray[Char] = [], limits~ : PatternLimits = PatternLimits::default()) -> GlobPattern raise PatternError` and `RegexPattern::compile(pattern : String, reject_bare_rbracket~ : Bool = false, limits~ : PatternLimits = PatternLimits::default()) -> RegexPattern raise PatternError` enforce all three bounds deterministically across `wasm`, `wasm-gc`, `js`, and `native` without stack exhaustion.
- `pkgs/rego/builtins` becomes a thin adapter calling `@pattern` with `PatternLimits::default()` (keeping all 403 OPA `v1.23.0` compliance cases passing). Inside Rego `glob.*` and `regex.*` built-ins, any `PatternError` maps to `@builtins.EvalFailure`, which fails closed when `strict_builtin_errors = true`.
- YAML model matchers compile globs with `delimiters = []` and `PatternLimits::default()`.

*Alternatives considered:*
- Relying only on the Rego VM step budget: fails because glob/regex compilation runs inside a single built-in call before VM ticks resume, and recursive `{...}` parsing can exhaust the native or Wasm call stack. Bounding length, depth, and NFA instruction count inside `pkgs/rego/pattern` closes this gap for both YAML and Rego callers.

### CORE-1. Immutable `ModelDescriptor` and trusted `ModelCatalog`

Add validated `ModelFamily` (lowercase ASCII `a-z`, `0-9`, `-`, `_`, `.`, 1..=64 chars), `ModelVersion` (non-empty token without surrounding whitespace or control characters, 1..=64 chars), and immutable `ModelDescriptor` (`provider`, `family : ModelFamily?`, `version : ModelVersion?`, `id : ModelName`) to `pkgs/agents/core` (zero new dependencies), plus `ModelDescriptor::from_raw(provider~, id~)` for uncataloged models and versioned JSON codecs.

In `pkgs/agents/model_policy`, wrap candidate inputs in a smart-constructed `ModelCatalog` sourced from a trusted catalog or provider authority:

- Rejects more than `256` unique candidates with `CatalogError::CatalogTooLarge(max=256, actual~)`.
- Rejects duplicate `(provider, id)` entries that disagree on `family` or `version` with `CatalogError::ConflictingMetadata(provider~, id~)` so untrusted callers cannot shadow a cataloged model with stripped (`None`) or falsified metadata.
- Deduplicates identical `(provider, id, family, version)` entries and stores entries in canonical sorted `(provider, id)` order so resolution never depends on input slice order.

*Alternatives considered:*
- Accepting a raw `ReadOnlyArray[ModelDescriptor]` directly in `resolve_model`: lets duplicate or stripped descriptors bypass family exclusions and exposes catalog-order sensitivity. Requiring a validated `ModelCatalog` enforces canonical authority at the type boundary.

### POL-1. Five-level monotonic narrowing with nested chains and update-time widening check

Create pure four-target `pkgs/agents/model_policy` defining `PolicyLevel` (`Workspace < Workflow < Stage < Step < Run`), `PolicyLayer` (`layer_id : String`, `policy : LevelPolicy`), and immutable `PolicyStack`:

```moonbit
pub struct PolicyStack {
  priv workspace : PolicyLayer?
  priv workflow_chain : ReadOnlyArray[PolicyLayer] // outer workflow -> nested child workflow
  priv stage : PolicyLayer?
  priv step : PolicyLayer?
  priv run_chain : ReadOnlyArray[PolicyLayer]      // ancestor run -> child run & updates
}
```

As shown in [Five-level monotonic narrowing pipeline](#five-level-monotonic-narrowing-pipeline), evaluation starts from the trusted `ModelCatalog` and narrows monotonically through `workspace`, each layer of `workflow_chain` (outer to inner), `stage`, `step`, and each layer of `run_chain` (ancestor to child). At every layer:

1. **YAML `allow`**: If non-empty, keep only surviving candidates matching at least one `allow` matcher.
2. **YAML `exclude`**: Remove any surviving candidate matching any `exclude` matcher (fail-closed on `None` metadata when `family` or `version` is constrained).
3. **Cross-step relations**: Remove any surviving candidate violating `different-family-from` or `different-model-from`.
4. **OPA Rego escape hatch**: Evaluate the layer's `RegoModelPolicy` with `strict_builtin_errors = true` against every surviving candidate, decrementing the shared aggregate VM step budget. Rego never sees or re-admits already-excluded candidates.

#### Five-level monotonic narrowing pipeline

```mermaid
flowchart LR
  C["Trusted ModelCatalog\n(<= 256 unique)"] --> W["1. Workspace\nPolicyLayer?"]
  W --> WF["2. Workflow Chain\nouter -> inner layers"]
  WF --> ST["3. Stage\nPolicyLayer?"]
  ST --> SP["4. Step\nPolicyLayer?"]
  SP --> R["5. Run Chain\nancestor -> child layers"]
  R --> AV["Intersect Runtime\nAvailability"]
  AV --> DEF["Resolve Exact Default\n(Fail-Closed)"]
  DEF --> OUT["ApprovedModelSelection\nor BlockedActionItem\n+ ModelAuditRecord"]
```

**Update-time widening check (`check_narrowing_compatible`):** Provide pure `check_narrowing_compatible(effective_ceiling : EffectiveCeiling, candidate_layer : LevelPolicy) -> Result[EffectiveCeiling, WideningError]`, where `EffectiveCeiling` is computed from ancestor layers over the trusted `ModelCatalog` (recording `surviving`, `excluded`, and whether an active allowlist exists). Aligned 100% with Change 3 (`add-live-workflow-runs` `LRUN-3`), `check_narrowing_compatible`:

1. Rejects with `WideningError::ExcludedModelReallowed` if any `candidate_layer.allow` matcher or `candidate_layer.default` matches a model in `effective_ceiling.excluded`.
2. Rejects with `WideningError::OutsideHigherAllowlist` if `effective_ceiling` has an active allow restriction and `candidate_layer.allow` or `candidate_layer.default` targets a catalog model outside `effective_ceiling.surviving`.
3. Rejects with `WideningError::InvalidDefault` if `candidate_layer.default` is excluded by `candidate_layer.exclude`, outside `candidate_layer.allow`, or absent from the catalog.
4. Otherwise applies the exact same narrowing function used by `resolve_model` and returns the narrowed `EffectiveCeiling`. Because update-time checking and resolution-time intersection share the same matching and fail-closed metadata engine, both agree on every input.

### POL-2. Declarative YAML schema, asymmetric fail-closed metadata matching, and cross-step rules

`parse_level_policy_yaml(source : String)` parses one level policy using `moonbit-community/yaml` into private DTOs, then builds validated domain values (`LevelPolicy`, `ExactModelSelector`, `ModelMatcher`, `StepReference`, `RegoAttachment`).

- Supported YAML keys: `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`. Unknown keys, duplicate mapping keys, empty `{}` matchers, invalid globs, wildcard `default` values, or Rego sources exceeding `64 KiB` (`65,536` bytes) raise typed `ModelPolicyError`.
- **Unambiguous `default` (`ExactModelSelector`):** `default` accepts only an exact `(provider, id)` pair via `{ provider: <id>, id: <model> }` or `"<provider>/<id>"` shorthand. Wildcard characters (`*`, `?`, `[`, `{`) and `family` or `version` keys inside `default` are rejected at parse time so default selection never depends on catalog order.
- **Asymmetric fail-closed metadata rule (`allow` vs `exclude`):**
  - In `allow`: every specified field (`provider`, `family`, `version`, `id`) must match the candidate; if `family` or `version` is specified and the candidate has `None`, the matcher returns `false` (unknown metadata is not admitted).
  - In `exclude`: every specified field is checked; `provider` and `id` match normally, while if `family` or `version` is specified and the candidate has `None`, that field is treated as matching so the candidate is **excluded (blocked)** rather than bypassing the exclusion. For example, `exclude: [{ family: "codex" }]` excludes `(codex, None, None, gpt-5.4)` and any other candidate with `family = None`, while `exclude: [{ provider: "codex", family: "gpt" }]` excludes `(codex, None, None, custom-gpt)` without excluding `(claude, None, None, custom-claude)`.
- **Cross-step relations (`different-family-from`, `different-model-from`):** Missing prior step references fail closed with `BlockReason::PriorStepMissing(level~, reference~)`; unknown candidate or prior `family = None` under `different-family-from` denies the candidate fail-closed.

### REGO-1. Strict built-in errors, resource limits, and aggregate VM step budget

Extend `pkgs/rego/policy/policy.mbt` backward-compatibly:

- Add `strict_builtin_errors~ : Bool = false` to `PreparedPolicy::PreparedPolicy`, wired directly to `@vm.EngineOptions::default().with_step_budget(step_budget).with_strict_builtin_errors(strict_builtin_errors)`, plus getter `PreparedPolicy::strict_builtin_errors(self) -> Bool`.
- Add `PreparedPolicy::evaluate_counted(self, entrypoint : EntrypointId, input? : @value.Value, data~ : @value.RegoObject = @value.RegoObject::empty(), step_budget? : @vm.StepBudget) -> (Result[@value.Value?, EvaluateError], Int32)` delegating to `@vm.eval_rule_counted` with `self.options.with_step_budget(effective_budget)` so callers obtain the exact VM steps consumed.

`RegoModelPolicy` in `pkgs/agents/model_policy` enforces four hard boundaries:

1. **Source size cap:** Rejects any Rego source exceeding `64 KiB` (`65,536` bytes) at construction/parse time (`RegoSourceTooLarge`).
2. **Mandatory strict built-in errors:** Always prepares `@policy.PreparedPolicy` with `strict_builtin_errors = true`. Any built-in failure inside `deny` or `allow` (such as division by zero, bad argument type, or hostile pattern exceeding `PatternLimits`) raises `BuiltinFailure` and fails closed instead of evaluating to `undefined`.
3. **Aggregate VM step budget:** `resolve_model` accepts one positive aggregate `@vm.StepBudget` (default `100,000` steps) shared across the entire resolution call. Before each Rego entrypoint evaluation (`deny` and optional `allow`) for each candidate at each layer, `resolve_model` passes the remaining budget to `evaluate_counted` and subtracts the consumed steps from `remaining_steps`. The budget is never reset per candidate or per level. When `remaining_steps <= 0` or `BudgetExceeded` occurs, resolution halts immediately and returns `Blocked(RegoEvaluationError(level~, detail=BudgetExceeded(...)))`.
4. **Typed input and output contract:** Evaluates `{ candidate, level, stage, step, run, prior_steps }` against `<pkg>/deny` (set of strings) and/or `<pkg>/allow` (boolean). Non-conforming output shapes fail closed immediately with `RegoEvaluationError`.

### FAIL-1. Unambiguous exact default selection and distinct blocked reasons

After narrowing yields the policy-allowed set `A` and intersecting with runtime availability yields `V`, resolution selects strictly without silent fallback, as shown in [Exact default and fail-closed decision flow](#exact-default-and-fail-closed-decision-flow):

1. Find the narrowest layer declaring `default` by scanning reverse order: innermost-to-outermost `run_chain` -> `step` -> `stage` -> innermost-to-outermost `workflow_chain` -> `workspace`.
2. **When an effective exact default `(L_def, selector)` exists:**
   - If `selector` `(provider, id)` is absent from the trusted `ModelCatalog`, return `Blocked(DefaultUnknown(level=L_def, selector~))`.
   - If `selector` is in the catalog but excluded from `A`, return `Blocked(DefaultExcluded(level=blocking_level, declared_at=L_def, selector~))`.
   - If `selector` is in `A` but absent from `V`, return `Blocked(DefaultUnavailable(level=L_def, selector~))` with blocking source `RuntimeAvailability`.
   - If `selector` is in `V`, return `Selected(ApprovedModelSelection)`.
3. **When no layer declares a `default`:**
   - If `A` is empty, return `Blocked(NoAllowedModel(level=last_blocking_level))`.
   - If `V` is empty while `A` is non-empty, return `Blocked(NoAllowedModel(level=None))` with blocking source `RuntimeAvailability`.
   - If `V` has exactly 1 candidate, return `Selected(ApprovedModelSelection)`.
   - If `V` has more than 1 candidate, return `Blocked(NoDefaultConfigured)` listing the surviving candidates.

#### Exact default and fail-closed decision flow

```mermaid
flowchart TD
  S["Policy Set A, Available Set V"] --> Q1{"Effective exact default\n(provider, id) declared?"}
  Q1 -- Yes --> Q2{"In trusted\nModelCatalog?"}
  Q2 -- No --> BLK0["Blocked: DefaultUnknown"]
  Q2 -- Yes --> Q3{"In policy set A?"}
  Q3 -- No --> BLK1["Blocked: DefaultExcluded(level)"]
  Q3 -- Yes --> Q4{"In available set V?"}
  Q4 -- No --> BLK2["Blocked: DefaultUnavailable"]
  Q4 -- Yes --> SEL1["Selected(ApprovedModelSelection)"]
  Q1 -- No --> Q5{"Size of V?"}
  Q5 -- "0" --> BLK3["Blocked: NoAllowedModel(level)"]
  Q5 -- "1" --> SEL2["Selected(ApprovedModelSelection)"]
  Q5 -- ">1" --> BLK4["Blocked: NoDefaultConfigured"]
```

Because `ExactModelSelector` targets a unique `(provider, id)` in `ModelCatalog` and `V` size `== 1` has a single element, resolution is 100% independent of catalog order.

### AUD-1. `ApprovedModelSelection` and five-level `ModelAuditRecord` with status union

`resolve_model(request)` returns `ResolutionOutcome` (`Selected(ApprovedModelSelection)` | `Blocked(BlockedActionItem)`). `ApprovedModelSelection` is a package-opaque immutable value carrying `descriptor : ModelDescriptor` and `audit : ModelAuditRecord`, constructible only by successful resolution. Downstream Change 3 (`add-live-workflow-runs`) threads `ApprovedModelSelection` into live step execution and `TurnRequest` creation.

Both outcomes carry an immutable `ModelAuditRecord` (`schema_version: 1` JSON DTO codec):

- `context`: `ResolutionContext` (`workflow_id`, `stage_id`, `step_id`, `run_id`)
- `resolved`: `ModelDescriptor?` (`Some` when `Selected`, `None` when `Blocked`)
- `effective_default`: `(PolicyLevel, String?, ExactModelSelector)?`
- `trace`: `ReadOnlyArray[LevelEvaluationTrace]` — always exactly 5 entries in `Workspace`, `Workflow`, `Stage`, `Step`, `Run` order, each carrying an explicit status union:

```moonbit
pub(all) enum LevelTraceStatus {
  Evaluated(LevelEvaluationSummary)
  Blocked(LevelBlockedSummary)
  NotEvaluated
}
```

- `LevelEvaluationSummary` and `LevelBlockedSummary` record per-layer `layer_traces` (preserving every `layer_id` in `workflow_chain` and `run_chain`), candidate counts before/after, matched excludes, cross-step denials, Rego denial reasons, and steps consumed.
- If evaluation halts early at level `L` (for example, `Workspace` Rego exhausts budget or raises `BuiltinFailure`), levels before `L` are `Evaluated(...)`, level `L` is `Blocked(...)`, and every level after `L` is honestly marked `NotEvaluated`, preserving the 5-entry trace contract.
- `blocked_reason`: `BlockReason?`

### MOD-1. Module graph, publish order, and verification suites

- `pkgs/agents/moon.mod` adds `"moonrockz/rego@0.15.0"` and `"moonbit-community/yaml@0.0.10"`.
- Move `("pkgs/agents", "moonrockz/mission-control-agents")` after `("pkgs/rego", "moonrockz/rego")` in `scripts/publish.mbtx`, `scripts/release.mbtx`, and `docs/guides/release-process.md`, and update `docs/guides/product-layout.md`.
- Add `tests/model-policy-laws/` (QuickCheck properties across `wasm`, `wasm-gc`, `js`, `native`: monotonic narrowing across chains, `check_narrowing_compatible` vs `resolve_model` equivalence, exclude-over-allow dominance, fail-closed `None` metadata under family/version exclusions, Rego non-widening and strict built-in failure fail-closed, aggregate budget bound, catalog-order independence, YAML-vs-Rego `glob.match` equivalence, hostile pattern limits, and JSON audit round-trip) and `tests/model-policy-acceptance/` (Gherkin scenarios covering every requirement and adversarial boundary).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Moving `regex.mbt` and `glob.mbt` into `pkgs/rego/pattern` with compilation limits could break OPA `v1.23.0` compliance | Verify `PatternLimits::default()` against the full 403-case `tests/rego-acceptance` corpus and `tests/rego-laws` on all targets as the immediate gate for Task 1.2. |
| Change 2 alone does not prevent direct `TurnRequest` callers from supplying raw `ModelName` | Scope boundary is explicit in `proposal.md` and `design.md`; `ApprovedModelSelection` provides the typed proof value, and Change 3 (`add-live-workflow-runs`) wires mandatory enforcement at workflow step dispatch as a downstream release dependency. |
| Strict `exclude` on `family = None` or `version = None` blocks uncataloged models whenever a family/version exclusion is active | Intentional fail-closed safety: prevents stripped or missing metadata from bypassing exclusions; owners catalog the model in the trusted `ModelCatalog` or scope exclusions by `provider` / `id`. |
| Aggregate VM step budget shared across candidates could exhaust on large catalogs with heavy Rego rules | Cap `ModelCatalog` at 256 candidates and allow callers to configure a larger positive `@vm.StepBudget` when justified; surface exact level and consumed step count in `ModelAuditRecord`. |
| Reordering `publish_list` in only one script breaks release parity | Update `scripts/publish.mbtx`, `scripts/release.mbtx`, and `docs/guides/release-process.md` together and verify with `mise run test:scripts` and `mise run validate:versions`. |

## Migration Plan

1. Reorder `moonrockz/rego` before `moonrockz/mission-control-agents` in `scripts/publish.mbtx`, `scripts/release.mbtx`, and `docs/guides/release-process.md` in the same commit that adds `moonrockz/rego` to `pkgs/agents/moon.mod`.
2. All additions in `pkgs/rego/pattern`, `pkgs/rego/policy`, `pkgs/agents/core`, and `pkgs/agents/model_policy` are additive and backward-compatible with existing `PreparedPolicy`, `AgentProvider`, `TurnRequest`, and `ModelName` callers.
3. Downstream runtime enforcement at workflow step execution and `TurnRequest` creation lands in sibling Change 3 (`add-live-workflow-runs`).
4. Rollback is a clean revert of the branch before merge; no on-disk state or wire format changes occur in existing stores.
