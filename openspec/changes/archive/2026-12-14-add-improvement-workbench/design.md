# Design

## Context

`apps/web/home` directs people to pending work. `apps/web/chrome/automation.mbt` is the existing automation surface. The web state package is pure. CLI commands and browser effects can use the same server operations.

See the [proposal](proposal.md) and [requirements](specs/app/improvement-workbench/spec.md).

## Goals / Non-Goals

**Goals**

Follow the check cooldown example from an owner report to a per-run decision, with enough information to act from either client.

**Non-Goals**

Keep authorization, scheduling, comparison and revision matching in the server. Clients cannot grant authority or activate an overlay locally.

## Decisions

### NAV-1. Start with the next decision

On Home, separate work for the viewer from work waiting on another role. Show the plan, current stage, required and available artifacts, next decision, owner and deadline. Link a child to its parent and an independent run to its target. Link each participant back to the trial and show the current configuration. Keep the existing run timeline as the entry to history.

Use the [review path](#review-path) in Automation. From the repeated check requests, let the reviewer inspect an observation, add feedback, configure detection, compare citations, combine or dismiss proposals and accept one revision. Expose both starts and the three drafting choices. Existing trigger editing supports the new draft action without an approval field.

#### Review path

```mermaid
flowchart LR
  Home --> Decision[Pending decision]
  Run --> Decision
  Decision --> Evidence
  Evidence --> Plan
  Plan --> Impact[Preview and decide]
  Impact --> History[Run outcomes]
  History --> Home
```

### ACT-1. Make the decision specific

Render trial, cancellation, compensation, promotion and adoption as distinct actions. Show A and B, the one to five minute change, expiry with time zone and baseline before approval. Keep cancel immediately available to the owner on an active trial. Show suppressed work and remaining effects separately. Let the owner select one remedy for one effect.

For promotion show the source diff, review state, comparison, automatic candidates and conflicts. After merge show the outcome for A, any reason B stayed pinned and an explicit selection for C. Clear stale selections on refresh. Preserve valid keyboard focus, return focus when a control disappears and announce errors and changed results in text. Do not rely on color.

### API-1. Share server operations

Use typed project and run references and revision-bound previews over the existing server transport. Keep web state transitions pure. Load and mutate through effects in the shell. Bind responses to the active project, request and revision. Discard late responses and clear restricted data on access changes.

Give the CLI equivalent queries and commands with readable output and versioned JSONL. Require explicit decision arguments for writes and the matching preview reference where applicable. Show individual conflicts even if some targets succeed. Recover uncertain submissions by request ID and refresh the decision history. A generic success message could hide a skipped run.

### TST-1. Verify the real paths

Start a child plan in the browser and inspect it from the CLI. Reverse the clients for an independent plan. Verify focus, refresh, stale access, rollback and a reviewed merge using controlled providers behind real server commands.

These interactions cross client and server boundaries. Use generated laws and boundary fixtures for these checks. A pure `moon prove` model would omit those effects. Reserve `declare` for separately agreed API signatures. This design specifies behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An old preview survives navigation | Bind selections to a project and revision. Discard responses from a different context. |
| An inaccessible citation leaks in a count | Project allowed details on the server and clear cached responses. |

## Migration Plan

Ship server capabilities before enabling controls. Show unsupported operations as unavailable on older connections. Rebuild the embedded web bundle and update guides and screenshots. If clients revert, retain server rollback and recovery until all active trials end.
