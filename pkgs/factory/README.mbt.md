# moonrockz/mission-control-factory

Pure four-target event-sourced situation and verification ledger domain model built on `moonrockz/eventing`.

## Capabilities

- **Portable parsed identifiers:** `ChangeId` (strict lowercase ASCII kebab-case without dots, separators, or Windows reserved names), `NonEmptyText`, `ReviewScopeId`, `FindingId`, `SituationId`, `EvidenceId`, `ObligationId`, `OwnerIdentity`, `CheckName`, `InputDigest`, and `LoopThreshold`.
- **Ten-event `Decider`:** Enforces lifecycle finality, scope-bound single-use review overrides with an explicit trusted-writer attestation policy, concrete finding-closure targets with stale-closure refresh, content-addressed input-digest freshness, situation-addressed blocker protection, and atomic `[AttemptRecorded, SituationEscalated(NonConvergingLoop)]` emission at the configured failure threshold.
- **Stateless escalation `Reactor`:** Maps `SituationEscalated` events to advisory `PauseAndNotifyOwner` reactions.
- **Versioned externally tagged codecs:** Encodes events with constructor-keyed JSON and versioned wire `EventType` names (`.v1` / `.v2`), includes a default `factory_upcaster()` migrating `factory.evidence.recorded.v1` to `.v2`, and fails cleanly with `UnknownEventType` on unsupported future versions regardless of payload format.
- **Projected `View`s:** `ResumeBrief` (compact plain text and JSON with typed finding requirements), `PrSummary` (Markdown), and stream-faithful `FactoryHealth`.

## Contracts and formal proofs assessment

Per `CODING_STANDARDS.md` section 5, we assessed `declare` and `moon prove` for `pkgs/factory`:

- **Interface contracts:** The public package interface is checked mechanically via `pkg.generated.mbti` (`moon info` + `mise run lint`), smart constructors with private fields, and exhaustive enum matching under `--deny-warn`.
- **Formal proofs (`moon prove`):** Not selected for Stage 1. The core state machine operates over variable-length `ReadOnlyArray` event histories, string identifiers, and JSON payloads that fall outside `moon prove`'s practical SMT subset. Instead, every behavioral invariant (replay determinism, terminal finality, freshness and `d1 -> d2 -> d1` revert, scope-bound review budget, atomic loop escalation, codec round-trip, and `v1 -> v2` upcasting) is verified across all four targets (`wasm`, `wasm-gc`, `js`, `native`) with Given-When-Then BDD scenarios and QuickCheck property-based laws in `tests/factory-laws/`.

## Example

```mbt check
///|
test "open a change and project a compact resume brief" {
  let decider = @factory.factory_decider()
  let cid = @factory.ChangeId("add-widget")
  let lint = @factory.CheckName("lint")
  let d1 = @factory.InputDigest("d1")
  let open_evt = match
    decider.decide(
      OpenChange(
        change_id=cid,
        base_branch=@factory.BranchName("main"),
        openspec_change=Some(cid),
        required_checks=@factory.RequiredCheckSet([lint]),
        loop_threshold=@factory.LoopThreshold::default(),
      ),
      decider.initial(),
    ) {
    Ok(events) => events
    Err(_) => fail("expected OpenChange to succeed")
  }
  let state = decider.fold(open_evt)
  let brief = @factory.project_resume_brief(
    state,
    @factory.CurrentInputs([(lint, d1)]),
  )
  assert_true(brief.to_text().contains("BLOCKED"))
}
```
