# Proposal: Canonical Intent Domain Model

## Why

Mission Control's Plan, Build, and Review perspectives currently render hardcoded preview mockup items instead of live specification and change artifacts. Before an OpenSpec adapter (or future BMAD / custom SDD adapters) can project real repository files into the workspace shell, the monorepo needs one pure, adapter-agnostic canonical intent and reading packet domain model.

## What Changes

- Add a 4-target pure MoonBit library module `pkgs/intent` (`moonrockz/intent`) in `moon.work`.
- Define validated domain types with smart constructors (`IntentId`, `AdapterId`, `StageId`, `IntentTitle`, `DocumentPath`, `ArtifactRole`, `RequirementDelta`, `TaskItem`, `TaskProgress`, `PacketDocument`, `ReadingPacket`, `IntentStatus`, `IntentItem`, `IntentDiagnostic`, `IntentProjection`).
- Define an open-closed `IntentAdapter` trait and pure `compose_projections` combiner so multiple SDD adapters can project workspace files without coupling to server I/O or wire formats.
- Add four-target property-based laws under `tests/intent-laws/`.

## Capabilities

### New Capabilities
- `intent/canonical-model`: Pure canonical intent items, reading packets, requirement deltas, task progress, diagnostics, and open `IntentAdapter` composition.

### Modified Capabilities
- None.

## Impact

- New module `pkgs/intent` added to `moon.work` and `tests/moon.mod`.
- Unblocks `openspec-adapter` (`moonbase-149.5`), `data-dictionary` (`moonbase-149.6`), and `scorecards-and-sdlc` (`moonbase-149.7`).
