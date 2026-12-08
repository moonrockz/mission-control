# Spec Delta

## Purpose

Host event-sourced agent sessions on `moonrockz/moon-lander` `0.20.0` (`moon-lander-eventing`, `moon-lander-actors`, `moon-lander-mediator`) across all four targets with explicit scope ownership, ordered post-commit mediator publication, and consistent state-and-cursor projection recovery.

## ADDED Requirements

### Requirement: Explicit actor scope and single-writer DeciderActor per session
The agent runtime SHALL own an actor-runtime `Scope` for spawning one bounded-mailbox `moon-lander-eventing` `DeciderActor` per active `SessionId`, and SHALL serialize concurrent commands to the same session without data races.

#### Scenario: Concurrent turn commands serialize deterministically
- **WHEN** two callers submit distinct `SubmitTurn` commands concurrently to the same `SessionId`
- **THEN** the `DeciderActor` accepts the first turn and rejects the second turn with `TurnAlreadyActive`

### Requirement: Ordered post-commit mediator publication
The agent runtime SHALL route session commands through typed `moon-lander-mediator` `decider_sender` pipelines with middleware (correlation/causation propagation, policy enforcement, diagnostics), and SHALL publish committed `SessionEvent` batches in commit order through post-commit `EventPublisher` to mediator `Topic` subscribers under a defined `PublishFailurePolicy` so a slow or failing subscriber never corrupts committed state.

#### Scenario: Committed session events reach live topic subscribers in order despite a failing peer subscriber
- **WHEN** two `Topic` subscribers are registered, one raises on delivery, and a caller commits `SessionStarted` and `TurnSubmitted` through the mediator
- **THEN** the healthy subscriber receives both committed events in commit order with matching correlation identifiers and the actor mailbox remains healthy

### Requirement: State-and-cursor consistent ProjectionActor recovery
The agent runtime SHALL host `ProjectionActor` catch-up workers inside a `moon-lander-eventing/hosting` `EventingScope`, SHALL pair empty in-memory views with a fresh zero-position cursor on restart (or restore durable view state and cursor atomically together), and SHALL produce identical summary, transcript, and usage projections after a checkpoint save failure compared to a full fold of the authoritative `EventStore`.

#### Scenario: Restarting with an in-memory view replays the full log despite prior runtime checkpoints
- **WHEN** a runtime processes events through a nonzero checkpoint and a fresh runtime starts with an empty in-memory view over the same `EventStore`
- **THEN** the fresh `ProjectionActor` replays from position 0 and restores the complete session summary, transcript, usage totals, and external resume handle

#### Scenario: Injected checkpoint save failure does not duplicate projected content
- **WHEN** a `CheckpointStore` fails once after view application and the catch-up worker replays the batch
- **THEN** the watermarked projection skips already-applied sequences and equals a full fold of the authoritative log

### Requirement: Four-target deterministic runtime verification including wasm-gc
The agent runtime SHALL execute its actor serialization, ordered mediator fan-out, and projection restart scenarios on `wasm`, `wasm-gc`, `js`, and `native` using an in-memory `EventStore`, `TestClock`, and `moon-lander-runtime`'s virtual driver for `wasm-gc` synchronous test entrypoints.

#### Scenario: All four targets execute the core runtime scenarios without real sleeps
- **WHEN** the test runner executes the runtime test packages on `wasm`, `wasm-gc`, `js`, and `native`
- **THEN** actor serialization, mediator fan-out, and projection restart tests each execute and pass on all four targets
