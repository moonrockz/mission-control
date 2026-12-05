# Design: Canonical Intent Domain Model

## Overview

`pkgs/intent` (`moonrockz/intent`) is a pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) domain library that defines the shared vocabulary for specification-driven work items and reading packets across Mission Control.

```text
  OpenSpec files / BMAD files / Custom SDD files
                      |
                      v  pub(open) trait IntentAdapter
              IntentProjection
        +-------------+--------------+
        |             |              |
   IntentItem[]  MainSpecs[]   IntentDiagnostic[]
        |
   ReadingPacket (step 1..N)
     +-- PacketDocument (Proposal | Design | SpecDelta | Tasks | MainSpec | Custom)
           +-- RequirementDelta[]
           +-- TaskItem[] -> TaskProgress
```

## Decisions

### 1. Validated Domain Types & Smart Constructors
- `IntentId` is a deterministic RFC 8141 URN `urn:mc:intent:<slug>-<fnv1a32hex>` derived from `(workspace_urn, adapter_id, origin_key)` so peer worktrees and distinct adapters never collide.
- `AdapterId` and `StageId` are validated lowercase slug types (`[a-z][a-z0-9-]{0,31}`), keeping adapter and SDLC stage axes open while providing canonical constructors (`StageId::explore()`, `propose()`, `implement()`, `verify()`, `release()`).
- `DocumentPath` enforces strict workspace-relative path confinement (`1..256` chars, no `\`, `:`, leading `/`, `.` or `..` segments, empty segments, or control chars).
- `IntentTitle` enforces trimmed non-empty single-line titles (`1..200` chars, no control characters).
- All collections exposed from domain values use `ReadOnlyArray` so callers cannot mutate invariants after construction.

### 2. Monotonic Reading Packets & Derived Task Progress
- `ReadingPacket::ReadingPacket(docs)` assigns 1-based monotonic step numbers `1..N` at construction time, making out-of-order or duplicate step indices unrepresentable.
- `TaskProgress` is derived from `PacketDocument.tasks` rather than stored separately, preventing contradictory completion counts.

### 3. Open-Closed `IntentAdapter` Composition
- `pub(open) trait IntentAdapter` accepts a workspace URN and immutable `(DocumentPath, String)` file snapshots and returns an `IntentProjection`.
- `compose_projections` merges projections from multiple adapters deterministically, sorts items by `IntentId`, and records `IntentDiagnosticKind::DuplicateId` whenever two adapters emit the same `IntentId` while preserving the first item.
