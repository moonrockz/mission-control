# Design

## Context

Home currently edits one setup step at a time. The terminal uses the same setup report but prompts for values. Studio Assist form targets a product editor and requires a workspace. Setup also runs before registration.

## Goals / Non-Goals

Keep one checklist and one set of decisions. Keep drafts in the client. Do not persist a transcript, change permissions or run periodic detection.

## Decisions

### UX-1. Follow the approved path

Use the [approved interactive mockup](setup-assist.html) (SHA-256 `4fea4ba6993fb06f5aa0f66cfa2a3f4859b0021f37994d9b3949e627b30d4b29`). Preserve compact rows, spacing, evidence disclosure, segmented choices, edit, manual return and draft review. Use native controls, semantic colors, keyboard focus and narrow layouts. Omit demo controls and simulated data. Carry the file unchanged through archive.

```mermaid
stateDiagram-v2
  Manual --> Sources
  Sources --> Waiting: Suggest answers
  Waiting --> Sources: cancel or retry
  Waiting --> Suggestions: current result
  Suggestions --> Sources
  Suggestions --> Review: selected and complete
  Review --> Suggestions: back
  Review --> Draft: apply
  Draft --> Manual: edit and save individually
  Suggestions --> Manual
```

### SRC-1. Limit the read-only turn

Build a local offer from the current setup report. Resolve the registered project and workspace on the server. Use Studio catalog metadata and a bounded, contained README link check, never arbitrary paths. Display what each source contributes. Keep identity and directory values local where possible. Use opaque candidate references and minimal facts instead of raw files. Optional work text is explicit, bounded and screened for secrets. Check provider availability and read-only policy again at request time. Reuse Assist form provider, environment and scratch safeguards without a durable session or tool bridge. Accept only eligible references from a bounded structured answer. Drop invalid items, deduplicate and suppress provider diagnostics. Recheck context on return and before application. A cancelled client ignores late replies.

### REV-1. Separate suggestions from actions

Put typed choices, selection rules and preview in shared contracts. Bind the offer to its source snapshot. Invalidate it on context changes and protect touched fields even when empty. Keep selected drafts apart from manual answers until explicit application. Clients enter existing editors with the reviewed values. Normal save, identity verification, membership confirmation, Studio file placement and factory preview still apply. Exit discards unsaved work. Saved setup remains common to both clients.

For moonrockz/moonbase show Moonbase and its description from kb/products/moonbase/product.md. Cite README.md only for an actual link. A whole product link reuses the document. A component needs a name. The owner text is a lookup, never proof of type or membership. Ask for Team, Organization or Decide later. Search People & teams before offering a new entry. An Individual only identifies a Config DB entry. Account and Persona keep their dictionary meanings. A new Studio draft requires a supplied name and no existing match. Existing repository, identity, directory and factory choices are reviewed locally. Responsibility text can guide a persona recommendation. Nothing in an answer is a command.

## Risks / Trade-offs

A restricted recommendation vocabulary can yield fewer suggestions. Show missing evidence and keep manual entry available. Use runtime boundary tests and generated laws for the changing report and wire values. Static declarations or arithmetic proofs would not verify process isolation or user consent.

### SAFE-1. Close the review conditions

The ordinary agent orientation includes project details. Bypass it and the hosted tool bridge. Build a setup-only turn from explicit inputs. Distinguish an unavailable catalog from an empty one and require disambiguation by source. Carry manual field edits separately from defaults. Never turn a cancelled assisted prompt into a saved skip. Test these boundaries before delivery.
