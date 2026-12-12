# agents/model-policy Specification

## Purpose

Provide pure four-target five-level AI model selection policy evaluation (`workspace -> workflow_chain -> stage -> step -> run_chain`) backed by a bounded shared linear-time glob and RE2 pattern engine, a trusted model catalog, declarative YAML matchers with fail-closed metadata exclusions, cross-step separation-of-duties rules, a strict aggregate-budgeted OPA Rego escape hatch, unambiguous exact default selection producing `ApprovedModelSelection`, fail-closed owner action items, and structured five-level audit records.

Running example: A workspace allows `claude/*` and `codex/*`, excludes `*-preview*`, and sets exact `default` to `claude/claude-sonnet-4.6`. The `implement` stage runs with `claude/claude-sonnet-4.6`. The `review` stage declares `different-family-from: implement` and sets exact `default` to `codex/gpt-5.4`. Resolution returns `ApprovedModelSelection` for `codex/gpt-5.4` with a five-level audit record, or returns a `BlockedActionItem` if `codex/gpt-5.4` is unknown, excluded, or unavailable.

```yaml
default:
  provider: codex
  id: gpt-5.4
allow:
  - family: gpt
  - family: gemini
exclude:
  - id: "*-preview*"
different-family-from: implement
```

## Requirements

### Requirement: Bounded shared linear-time glob and RE2 pattern engine
The library SHALL provide a pure four-target linear-time glob and RE2 NFA pattern engine shared by YAML matchers and Rego `glob.*` and `regex.*` built-ins with identical semantics. IF a pattern exceeds 256 bytes, nesting depth 16, or 2048 NFA instructions/states, OR has invalid syntax, THEN the engine SHALL raise a typed `PatternError` without stack exhaustion across all four targets.

#### Scenario: YAML glob matcher matches Rego glob.match semantics
- **WHEN** a caller evaluates the glob pattern `claude-{sonnet,opus}-4.*` against `claude-sonnet-4.6` through both the YAML model matcher and Rego `glob.match("claude-{sonnet,opus}-4.*", null, "claude-sonnet-4.6")`
- **THEN** both return `true` across `wasm`, `wasm-gc`, `js`, and `native`

#### Scenario: Pathological pattern executes in linear time
- **WHEN** a caller evaluates an RE2 pattern `(a?){25}a{25}` or a nested wildcard glob within resource limits against a non-matching input
- **THEN** the PikeVM engine completes in deterministic linear time without catastrophic backtracking

#### Scenario: Hostile pattern exceeding compilation limits fails closed without stack exhaustion
- **WHEN** a caller compiles a pattern longer than 256 bytes, a glob or regex nested deeper than 16 levels, or a repeated expression expanding past 2048 NFA instructions
- **THEN** compilation raises a typed `PatternError` without stack exhaustion across `wasm`, `wasm-gc`, `js`, and `native`

#### Scenario: Invalid glob or regex syntax raises a typed error
- **WHEN** a caller compiles an unclosed glob `[a-z` or an invalid RE2 pattern `(unclosed`
- **THEN** compilation raises a typed `PatternError` describing the syntax failure

### Requirement: Trusted model catalog validation and candidate cap
The library SHALL require candidate descriptors to enter policy resolution through a validated `ModelCatalog` sourced from a trusted catalog or provider authority, deduplicating identical entries in canonical order. IF the input exceeds 256 unique candidates OR contains duplicate `(provider, id)` entries with conflicting `family` or `version` metadata, THEN the library SHALL fail closed with a typed error.

#### Scenario: Conflicting metadata for the same provider and id is rejected
- **WHEN** a caller builds a `ModelCatalog` containing `(codex, Some(codex), Some(5.4), gpt-5.4)` and `(codex, None, None, gpt-5.4)`
- **THEN** construction fails with a typed `ConflictingMetadata` error naming `(codex, gpt-5.4)`

#### Scenario: Catalog exceeding 256 candidates fails closed
- **WHEN** a caller builds a `ModelCatalog` containing 257 distinct `(provider, id)` entries
- **THEN** construction fails with a typed `CatalogTooLarge` error naming the limit 256

### Requirement: Declarative YAML model policy parsing with exact defaults and source cap
The parser SHALL parse a level policy from YAML without I/O, accepting exact `(provider, id)` `default`, `allow`, `exclude`, `different-family-from`, `different-model-from`, and `rego`. IF the YAML contains unknown or duplicate keys, an empty matcher, a wildcard or `family`/`version` key in `default`, an invalid glob, or Rego source over 64 KiB, THEN the parser SHALL raise a typed error.

#### Scenario: Valid YAML policy parses all fields
- **WHEN** a caller parses a YAML policy with exact `default: codex/gpt-5.4`, `allow`, `exclude`, and `different-family-from: implement`
- **THEN** parsing succeeds and returns an immutable `LevelPolicy`

#### Scenario: Wildcard default selector is rejected at parse time
- **WHEN** a caller parses a YAML policy with `default: { provider: codex, id: "gpt-*" }` or `default: { family: claude }`
- **THEN** the parser raises a typed error stating that `default` requires an exact `(provider, id)` selector

#### Scenario: Unknown or duplicate YAML key is rejected
- **WHEN** a caller parses a YAML policy containing an unknown key `fallback` or two `default` keys in the same mapping
- **THEN** the parser raises a typed error naming the offending key and line number

#### Scenario: Empty matcher mapping is rejected
- **WHEN** a caller parses an `allow` entry `{}` with none of `provider`, `family`, `version`, or `id`
- **THEN** the parser raises a typed error stating that a matcher requires at least one field

#### Scenario: Rego source larger than 64 KiB is rejected fail-closed
- **WHEN** a caller parses or prepares a level policy whose Rego source exceeds 65,536 bytes
- **THEN** the library raises a typed `RegoSourceTooLarge` error before compiling the Rego module

### Requirement: Glob matching and fail-closed metadata exclusions
The library SHALL match each `ModelMatcher` using the shared glob engine with empty delimiters across specified fields (`provider`, `family`, `version`, `id`). WHEN an `allow` matcher constrains `family` or `version`, a `None` field SHALL evaluate to `false`. WHEN an `exclude` matcher constrains `family` or `version` and other specified fields match, a `None` field SHALL exclude the candidate fail-closed.

#### Scenario: Multi-field matcher matches structured descriptor
- **WHEN** an `allow` matcher specifies `provider: claude`, `family: claude`, and `version: "4.*"` against `(claude, Some(claude), Some(4.6), claude-sonnet-4.6)`
- **THEN** the matcher evaluates to `true`

#### Scenario: Family allow matcher does not admit raw-identifier fallback
- **WHEN** an `allow` matcher specifies `family: claude` against `(custom, None, None, claude-proxy)`
- **THEN** the matcher evaluates to `false`

#### Scenario: Family exclude blocks candidate with absent family metadata
- **WHEN** a level declares `exclude: [{ family: "codex" }]` and the catalog contains `(codex, None, None, gpt-5.4)`
- **THEN** the candidate is excluded fail-closed and cannot bypass the family exclusion

#### Scenario: Scoped provider and family exclude preserves unrelated provider
- **WHEN** a level declares `exclude: [{ provider: "codex", family: "gpt" }]` against `(claude, None, None, custom-claude)` and `(codex, None, None, custom-gpt)`
- **THEN** `(codex, None, None, custom-gpt)` is excluded while `(claude, None, None, custom-claude)` is not excluded

#### Scenario: Raw-identifier fallback still matches provider and id globs
- **WHEN** a matcher specifies `provider: custom` and `id: "*-proxy"` against `(custom, None, None, claude-proxy)`
- **THEN** the matcher evaluates to `true`

### Requirement: Five-level monotonic narrowing with nested workflow and run chains
The evaluator SHALL apply policies strictly in order `workspace -> workflow_chain -> stage -> step -> run_chain`, preserving per-layer provenance for outer-to-inner nested workflows and ancestor-to-child runs. The evaluator SHALL give `exclude` precedence over `allow` across all layers and SHALL NEVER allow any lower YAML rule or Rego policy to re-admit an excluded candidate.

#### Scenario: Lower allow rule cannot undo a higher exclusion
- **WHEN** `workspace` excludes `id: "*-preview*"` and a `run_chain` layer declares `allow: [{ id: "gpt-5-preview" }]`
- **THEN** `gpt-5-preview` remains excluded and cannot be selected

#### Scenario: Exclude wins over allow at the same level
- **WHEN** a single layer declares `allow: [{ provider: claude }]` and `exclude: [{ id: "claude-haiku-*" }]`
- **THEN** `claude-sonnet-4.6` remains allowed and `claude-haiku-4.5` is excluded

#### Scenario: Nested workflow chain narrows monotonically with per-layer provenance
- **WHEN** an outer workflow allows `claude` and `codex` and a nested child workflow in `workflow_chain` allows only `codex`
- **THEN** only `codex` candidates survive and the `Workflow` audit entry records separate provenance traces for both outer and child workflows

### Requirement: Update-time narrowing compatibility check
The library SHALL provide pure `check_narrowing_compatible(effective_ceiling, candidate_layer)` using the exact same matching and fail-closed exclusion semantics as resolution-time intersection. IF `candidate_layer` attempts to re-allow an excluded model, widen an active allowlist, or set an invalid default, THEN the library SHALL reject the layer with a typed `WideningError`.

#### Scenario: Parent run exclusion blocks child run override and widening updates
- **WHEN** a parent run excludes `codex/gpt-5.4`, a child run requests `allow: [{ provider: codex, id: "gpt-5.4" }]`, or a subsequent run update attempts to re-allow `codex/gpt-5.4`
- **THEN** `check_narrowing_compatible` rejects the widening layer with `ExcludedModelReallowed` and resolution keeps `codex/gpt-5.4` excluded across `run_chain`

#### Scenario: Compatible narrower run update passes check_narrowing_compatible
- **WHEN** a parent run allows `claude` and `codex` and a subsequent run update adds `exclude: [{ id: "claude-haiku-*" }]`
- **THEN** `check_narrowing_compatible` succeeds and returns the narrowed ceiling matching resolution-time intersection

### Requirement: Cross-step model and family relation rules
WHEN a layer declares `different-family-from` or `different-model-from` referencing one or more prior stages or steps, the evaluator SHALL exclude any candidate whose family or `(provider, id)` matches the recorded prior step. IF a referenced prior step is absent from `prior_steps`, OR IF `different-family-from` is active and either the candidate or the prior step has `family = None`, THEN the evaluator SHALL deny the candidate fail-closed.

#### Scenario: Review stage excludes the family used by implement
- **WHEN** `prior_steps` records stage `implement` with `(claude, Some(claude), Some(4.6), claude-sonnet-4.6)` and stage `review` declares `different-family-from: implement`
- **THEN** all `claude` family candidates are excluded and `codex/gpt-5.4` (family `gpt`) remains allowed

#### Scenario: Different-model-from permits another model in the same family
- **WHEN** `prior_steps` records step `draft` with `claude/claude-sonnet-4.6` and step `polish` declares `different-model-from: draft`
- **THEN** `claude/claude-sonnet-4.6` is excluded while `claude/claude-opus-4.6` remains allowed

#### Scenario: Missing prior step reference fails closed
- **WHEN** stage `review` declares `different-family-from: implement` and `prior_steps` contains no entry for `implement`
- **THEN** resolution fails closed with a blocked owner action item naming `stage` and the missing reference `implement`

#### Scenario: Unknown candidate family is denied under different-family-from
- **WHEN** stage `review` declares `different-family-from: implement` and a candidate has raw-identifier fallback `family = None`
- **THEN** the candidate is denied because family separation cannot be proved

### Requirement: PreparedPolicy strict built-in errors and counted evaluation
The Rego policy package SHALL expose `strict_builtin_errors~ : Bool = false` on `@policy.PreparedPolicy` (wired to `@vm.EngineOptions::with_strict_builtin_errors`) and counted evaluation over `@vm.eval_rule_counted` returning the exact VM steps consumed.

#### Scenario: PreparedPolicy with strict_builtin_errors raises BuiltinFailure
- **WHEN** a caller prepares a `@policy.PreparedPolicy` with `strict_builtin_errors = true` and evaluates a rule whose built-in fails
- **THEN** evaluation raises `EvaluationFailed(BuiltinFailure(...))` instead of returning undefined across `wasm`, `wasm-gc`, `js`, and `native`

#### Scenario: Counted evaluation reports exact consumed VM steps
- **WHEN** a caller evaluates an entrypoint through `evaluate_counted` with an explicit `StepBudget`
- **THEN** the call returns both the evaluation outcome and the positive step count consumed

### Requirement: Strict aggregate-budgeted OPA Rego policy escape hatch
WHERE a layer attaches a Rego policy, the evaluator SHALL prepare `@policy.PreparedPolicy` with `strict_builtin_errors = true`, SHALL evaluate typed input `{ candidate, level, stage, step, run, prior_steps }` for surviving candidates, and SHALL decrement one shared aggregate `StepBudget` across all levels, nested layers, and candidates without resetting per candidate. The Rego policy SHALL NEVER re-admit an excluded candidate.

#### Scenario: Rego deny rule narrows surviving candidates using prior_steps
- **WHEN** a stage Rego policy defines `deny contains "same provider"` when `input.candidate.provider == input.prior_steps[0].provider`
- **THEN** candidates from the prior provider are denied with that reason recorded in the level trace

#### Scenario: Rego allow rule cannot widen a workspace exclusion
- **WHEN** `workspace` excludes `codex/gpt-4o-mini` and a `step` Rego policy returns `allow := true` for every input
- **THEN** `codex/gpt-4o-mini` remains excluded and is not re-admitted

#### Scenario: Shared aggregate VM step budget bounds multi-candidate evaluation
- **WHEN** an aggregate `StepBudget` permits 150 steps, each candidate evaluation consumes 60 steps, and 4 candidates survive to a Rego policy
- **THEN** evaluation halts fail-closed on `BudgetExceeded` before the 4th candidate completes instead of resetting the budget per candidate

### Requirement: Fail-closed Rego evaluation error handling
IF evaluating a layer's Rego policy raises a built-in error under `strict_builtin_errors = true`, exhausts the shared aggregate `StepBudget`, raises any runtime VM error, or returns a value outside the boolean `allow` or string-set `deny` contract, THEN the evaluator SHALL halt immediately fail-closed and return a blocked owner action item naming that policy level and error.

#### Scenario: Failing built-in inside a Rego deny rule fails closed across all targets
- **WHEN** a `deny` rule invokes a failing built-in (such as division by zero or an invalid `glob.match` / `regex.match` call) during candidate evaluation
- **THEN** evaluation raises `BuiltinFailure` and returns a blocked owner action item naming that level without letting the candidate survive across `wasm`, `wasm-gc`, `js`, and `native`

#### Scenario: Workspace Rego budget exhaustion blocks fail-closed and marks later levels not evaluated
- **WHEN** a `workspace` Rego policy exhausts the shared aggregate `StepBudget`
- **THEN** evaluation returns a blocked owner action item naming `Workspace` and `BudgetExceeded`, with `ModelAuditRecord.trace` containing five ordered entries where `Workspace` is `Blocked(...)` and `Workflow`, `Stage`, `Step`, and `Run` are each `NotEvaluated`

#### Scenario: Invalid Rego output shape blocks the step fail-closed
- **WHEN** a `step` Rego policy returns an integer from its `allow` entrypoint
- **THEN** evaluation returns a blocked owner action item naming `Step` and the invalid output shape

### Requirement: Unambiguous exact default selection without silent fallback
The evaluator SHALL pick the effective exact `(provider, id)` `default` from the narrowest declaring layer, independently of catalog order, and SHALL return `Selected(ApprovedModelSelection)` when it is cataloged, allowed, and available. IF the default is unknown, excluded, or unavailable, OR IF zero allowed models remain, OR IF multiple allowed models remain without a default, THEN the evaluator SHALL fail closed without fallback.

#### Scenario: Narrowest allowed and available exact default wins
- **WHEN** `workspace` sets `default` to `claude/claude-sonnet-4.6` and `stage` sets `default` to `codex/gpt-5.4`, and both are cataloged, allowed, and available
- **THEN** resolution returns `Selected(ApprovedModelSelection)` for `codex/gpt-5.4`

#### Scenario: Unknown effective default fails closed with DefaultUnknown
- **WHEN** `stage` sets `default` to `codex/nonexistent-model` which is absent from the trusted `ModelCatalog`
- **THEN** resolution fails closed with `DefaultUnknown` naming `stage` and `codex/nonexistent-model`

#### Scenario: Excluded effective default fails closed with DefaultExcluded without fallback
- **WHEN** `workspace` excludes `codex/*` and sets `default` to `claude/claude-sonnet-4.6`, and `run_chain` sets `default` to `codex/gpt-5.4`
- **THEN** resolution fails closed with `DefaultExcluded(Workspace)` and does not fall back to `claude/claude-sonnet-4.6`

#### Scenario: Unavailable effective default fails closed with DefaultUnavailable without fallback
- **WHEN** `stage` sets `default` to `codex/gpt-5.4`, policy allows both `codex/gpt-5.4` and `claude/claude-sonnet-4.6`, and only `claude/claude-sonnet-4.6` is available at runtime
- **THEN** resolution fails closed with `DefaultUnavailable` naming `RuntimeAvailability` and does not start with `claude/claude-sonnet-4.6`

#### Scenario: Zero allowed models fails closed with NoAllowedModel
- **WHEN** `stage` excludes the last surviving candidate and no default is declared
- **THEN** resolution fails closed with `NoAllowedModel(Stage)`

#### Scenario: Resolution outcome is independent of catalog order
- **WHEN** callers evaluate the same policy stack against two `ModelCatalog` instances constructed from permuted orders of the same descriptors
- **THEN** both evaluations return identical `ResolutionOutcome` and `ModelAuditRecord` values

#### Scenario: Unique allowed available candidate resolves when no default is declared
- **WHEN** no layer declares a `default` and narrowing leaves exactly one allowed and available candidate `claude/claude-opus-4.6`
- **THEN** resolution returns `Selected(ApprovedModelSelection)` for `claude/claude-opus-4.6`

### Requirement: Structured blocked owner action item
WHEN model resolution fails closed, the evaluator SHALL return an immutable `BlockedActionItem` containing the blocking source (`PolicyLevel` or `RuntimeAvailability`), a distinct typed `BlockReason` (`DefaultUnknown`, `DefaultExcluded`, `DefaultUnavailable`, `NoAllowedModel`, `NoDefaultConfigured`, `PriorStepMissing`, `RegoEvaluationError`, or `ResourceLimitExceeded`), a summary naming the blocking level and reason, and next steps.

#### Scenario: Blocked action item names blocking level and reason
- **WHEN** `stage` excludes the last available candidate through `different-family-from: implement`
- **THEN** the returned `BlockedActionItem` identifies blocking source `PolicyLevel::Stage`, reason `NoAllowedModel(Stage)`, a summary naming `stage` and `different-family-from: implement`, and non-empty suggested actions

### Requirement: Structured five-level model resolution audit record
Every model resolution attempt SHALL produce an immutable `ModelAuditRecord` with context, resolved descriptor when selected, blocked reason when blocked, deterministic JSON serialization, and five ordered level entries (`Workspace..Run`). Each level entry SHALL carry an explicit `Evaluated(...) | Blocked(...) | NotEvaluated` status with per-layer provenance for `workflow_chain` and `run_chain`.

#### Scenario: Selected resolution emits complete five-level Evaluated audit record
- **WHEN** model resolution returns `ApprovedModelSelection` for `codex/gpt-5.4` at stage `review`, step `adversarial-review`
- **THEN** the emitted `ModelAuditRecord` carries `provider = codex`, `model = gpt-5.4`, the full `ModelDescriptor`, five ordered `Evaluated(...)` level entries, `blocked_reason = None`, and round-trips through JSON identically

#### Scenario: Blocked resolution at default selection emits trace and distinct reason
- **WHEN** model resolution blocks because `workspace` excluded the effective default
- **THEN** the emitted `ModelAuditRecord` carries `resolved = None`, `blocked_reason = Some(DefaultExcluded(...))`, and five ordered level entries recording the exclusion at `Workspace`

### Requirement: Deterministic target-portable evaluation and independent attachment
The model policy library SHALL perform zero I/O, SHALL accept five-level policy inputs keyed by workflow, stage, step, and run identifiers independently of `okf/workflow-packs` data structures, and SHALL return byte-identical resolution outcomes and serialized audit records across `wasm`, `wasm-gc`, `js`, and `native`.

#### Scenario: Identical resolution across all four MoonBit targets
- **WHEN** callers evaluate the same five-level policy stack, `ModelCatalog`, availability set, and `prior_steps` on `wasm`, `wasm-gc`, `js`, and `native`
- **THEN** all four targets produce byte-identical resolution outcomes and serialized audit records
