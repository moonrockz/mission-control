# Tasks: canonical-intent

## 1. Module & Core Domain Model

- [x] 1.1 Add `pkgs/intent` (`moonrockz/intent`) to `moon.work`, `tests/moon.mod`, and `docs/guides/product-layout.md`
- [x] 1.2 Implement validated domain types (`IntentId`, `AdapterId`, `StageId`, `IntentTitle`, `DocumentPath`, `ArtifactRole`, `RequirementDelta`, `TaskItem`, `TaskProgress`, `PacketDocument`, `ReadingPacket`, `IntentStatus`, `IntentItem`, `IntentDiagnostic`, `IntentProjection`)
- [x] 1.3 Implement open `IntentAdapter` trait and deterministic `compose_projections` combiner with unit and boundary tests

## 2. Property-Based Laws & Verification

- [x] 2.1 Add 4-target property-based laws under `tests/intent-laws/` (`IntentId` derivation/round-trip, `DocumentPath` confinement, `ReadingPacket` monotonicity & `TaskProgress` bounds, `compose_projections` determinism)
- [x] 2.2 Verify 4-target tests (`wasm`, `wasm-gc`, `js`, `native`), `mise run lint`, and `mise run validate`
