# Design

## Context

The workflow library resolves presets, policy root packs and workspace files. Live runs check a digest of the resolved workflow before a change. See the [proposal](proposal.md) and [requirements](specs/okf/workflow-packs/spec.md).

## Goals / Non-Goals

**Goals**

Give a rule a stable identity, a source location and a reproducible revision. A trigger is a rule that requests an action for a run when an observation meets its conditions.

**Non-Goals**

An effective rule does not establish the identity or rights of its author or executor.

## Decisions

### TRG-1. Declare the rule with the workflow

An owner adds a budget review to a definition. This fragment shows the proposed syntax.

```yaml
triggers:
  - id: budget-review
    on:
      event: run.health_changed
      to: OffPlan
    action:
      kind: enlist_agent
      role: delivery-manager
    policy: automatic
```

Use a list with unique, nonempty local IDs. Qualify each ID with the project and nested workflow path. Separate trigger files would need their own order of precedence. Keep this rule with its workflow so the resolver can report the file and layer for every decision.

### TRG-2. Parse closed data at the boundary

Parse YAML in the existing pack reader into immutable variants. Select one event and its arguments. Support `run.started`, `run.stage_entered`, `run.step_recorded`, `run.blocked`, `run.completed`, `run.cancelled`, `run.health_changed`, `run.budget_exceeded`, `pr.checks_changed`, `filesystem.changed`, `time.elapsed` and `time.schedule`. The file variant carries a root reference, patterns, exclusions, change kinds and debounce. Time variants carry a positive duration and condition or a local time, weekdays and zone.

Optional conditions are a conjunction of typed tests on stage, step, health, check result and artifact status. Reject unknown tests. Unknown facts cannot match. Use check IDs, role IDs, an item template or a configured repository and issue template for actions. Bind values as data. Free-form programs would make simulation and permission review unreliable.

### TRG-3. Keep changes local to the intended rule

A workspace can add a rule subject to owner limits, further restrict a rule or disable one where permitted. Reject protected replacements and changes that broaden effective rights. Keep the previous value and trace each refusal. A duplicate in one file is a parse error.

Hash canonical resolved behavior, including conditions, policy and defaults, with ordered keys and explicit variant tags. Keep presentation and paths out of this hash. Bind reviews of the file separately to its exact bytes. Including the rule in the existing workflow digest would prevent an unrelated stage advance after an edit. Preserve that digest and give each run a separate immutable set of trigger revisions.

### TST-1. Verification choice

Check canonicalization and monotonic restrictions with generated packs and four-target laws. Parser fixtures cover source locations and input errors that a proof over parsed values would omit.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An old reader rejects the new key. | Update readers first and keep trigger declarations optional. |

## Migration Plan

Start with no rules. Check old digest fixtures. Before a downgrade, pause dispatch and restore packs without the new key. Preserve live records.
