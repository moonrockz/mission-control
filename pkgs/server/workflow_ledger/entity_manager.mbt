// Local Moon-Lander `EntityManager` (`moonrockz/moon-lander-eventing@0.24.0`)
// bridges for workflow ledger discovery streams and project link/observation
// streams (`add-workflow-ledger` Task 2.3, `design.md` PUB-1).
//
// Builds across all four targets (`wasm`, `wasm-gc`, `js`, `native`).

///|
fn discovery_event_timestamp(event : WorkflowLedgerEvent) -> @app.UnixMillis {
  match event {
    DiscoveryRecorded(recorded_at~, ..)
    | RevisionRecorded(recorded_at~, ..)
    | DiscoveryDeferred(recorded_at~, ..)
    | DiscoveryWithdrawn(recorded_at~, ..)
    | IntentHandoffRecorded(recorded_at~, ..) => recorded_at
    RecordSetAside(marker~) => marker.recorded_at()
  }
}

///|
/// Builds a pure `@eventing.Decider` for one discovery's workflow ledger stream.
pub fn discovery_decider() -> @eventing.Decider[
  WorkflowLedgerCommand,
  WorkflowLedgerState,
  WorkflowLedgerEvent,
  WorkflowLedgerRejection,
] {
  @eventing.Decider(
    initial=WorkflowLedgerState::initial(),
    decide=(cmd, state) => decide(state, cmd),
    evolve=(state, ev) => {
      let next_seq = state.last_sequence() + 1L
      let stored = StoredLedgerEvent(
        sequence=next_seq,
        recorded_at=discovery_event_timestamp(ev),
        event=ev,
      ) catch {
        _ => abort("positive sequence is valid")
      }
      state.apply(stored)
    },
  )
}

///|
/// Builds a bidirectional `@eventing.EventCodec` for `WorkflowLedgerEvent`.
pub fn discovery_event_codec() -> @eventing.EventCodec[WorkflowLedgerEvent] {
  @eventing.EventCodec(
    encode=ev => {
      let event_type = @eventing.EventType(event_type_name(ev)) catch {
        err =>
          raise @eventing.CodecError::EncodeFailed(reason=@debug.to_string(err))
      }
      let schema_version = @eventing.SchemaVersion(event_schema_version(ev)) catch {
        err =>
          raise @eventing.CodecError::EncodeFailed(reason=@debug.to_string(err))
      }
      @eventing.EncodedEvent(
        event_type~,
        schema_version~,
        payload=@eventing.Payload::Json(encode_event_json(ev)),
      )
    },
    decode=(event_type, payload) => {
      match payload {
        Json(j) => {
          let ev = decode_event_json(j) catch {
            err =>
              raise @eventing.CodecError::MalformedPayload(
                event_type~,
                reason=err.message(),
              )
          }
          let expected_tag = event_type_name(ev)
          if event_type.as_string() != expected_tag {
            raise @eventing.CodecError::MalformedPayload(
              event_type~,
              reason="event_type '\{event_type.as_string()}' does not match decoded payload '\{expected_tag}'",
            )
          }
          ev
        }
        other =>
          raise @eventing.CodecError::PayloadMismatch(
            event_type~,
            expected=@eventing.PayloadKind::Json,
            actual=other.kind(),
          )
      }
    },
  )
}

///|
/// Builds a pure `@eventing.Decider` for one project's single owning link,
/// observation, and correction stream (`g_links`).
pub fn links_decider(
  project : @app.ProjectId,
) -> @eventing.Decider[
  LedgerLinkCommand,
  LedgerLinkState,
  LedgerLinkEvent,
  LedgerLinkRejection,
] {
  @eventing.Decider(
    initial=LedgerLinkState::initial(project),
    decide=(cmd, state) => decide_links(state, cmd),
    evolve=(state, ev) => state.apply_event(state.last_sequence() + 1L, ev),
  )
}

///|
/// Builds a bidirectional `@eventing.EventCodec` for `LedgerLinkEvent`.
pub fn links_event_codec() -> @eventing.EventCodec[LedgerLinkEvent] {
  @eventing.EventCodec(
    encode=ev => {
      let event_type = @eventing.EventType(link_event_type_name(ev)) catch {
        err =>
          raise @eventing.CodecError::EncodeFailed(reason=@debug.to_string(err))
      }
      let schema_version = @eventing.SchemaVersion(
        link_event_schema_version(ev),
      ) catch {
        err =>
          raise @eventing.CodecError::EncodeFailed(reason=@debug.to_string(err))
      }
      @eventing.EncodedEvent(
        event_type~,
        schema_version~,
        payload=@eventing.Payload::Json(encode_link_event_json(ev)),
      )
    },
    decode=(event_type, payload) => {
      match payload {
        Json(j) => {
          let ev = decode_link_event_json(j) catch {
            err =>
              raise @eventing.CodecError::MalformedPayload(
                event_type~,
                reason=err.message(),
              )
          }
          let expected_tag = link_event_type_name(ev)
          if event_type.as_string() != expected_tag {
            raise @eventing.CodecError::MalformedPayload(
              event_type~,
              reason="event_type '\{event_type.as_string()}' does not match decoded payload '\{expected_tag}'",
            )
          }
          ev
        }
        other =>
          raise @eventing.CodecError::PayloadMismatch(
            event_type~,
            expected=@eventing.PayloadKind::Json,
            actual=other.kind(),
          )
      }
    },
  )
}

///|
/// Scoped local `EntityManager` managing warm single-writer actors for
/// discovery streams (`d_<encode_discovery_key(id)>`) backed by any
/// `@eventing.EventStore` (`design.md` PUB-1, Task 2.3).
pub struct DiscoveryEntityManager {
  priv inner : @eventing_actors.EntityManager[
    DiscoveryId,
    WorkflowLedgerCommand,
    WorkflowLedgerState,
    WorkflowLedgerEvent,
    WorkflowLedgerRejection,
  ]
}

///|
/// Spawns a scoped `DiscoveryEntityManager` with configurable capacity, idle
/// retirement, and optimistic-concurrency retry policies.
pub fn[ES : @eventing.EventStore] DiscoveryEntityManager::spawn(
  scope : @actors_rt.Scope,
  store~ : ES,
  id_generator~ : @eventing.IdGenerator,
  retry_policy~ : @eventing.RetryPolicy = @eventing.RetryPolicy::default(),
  options~ : @eventing_actors.EntityManagerOptions = @eventing_actors.EntityManagerOptions::default(),
  observer~ : @eventing_bridge.EventingObserver = @eventing_bridge.EventingObserver::noop(),
  name? : @actors_policy.ActorName,
) -> DiscoveryEntityManager raise @actors_rt.ActorError {
  let inner = @eventing_actors.EntityManager::spawn(
    scope,
    resolve_key=id => {
      @eventing.StreamId(discovery_stream_name(id)) catch {
        _ => abort("bijective discovery stream name is always a valid StreamId")
      }
    },
    store~,
    decider=discovery_decider(),
    codec=discovery_event_codec(),
    id_generator~,
    retry_policy~,
    options~,
    observer~,
    name?,
  )
  { inner, }
}

///|
/// Executes `command` against the warm actor for `discovery_id`, rejecting
/// `RecordDiscovery` commands whose payload `discovery_id` disagrees with the
/// target stream key.
pub async fn DiscoveryEntityManager::execute(
  self : DiscoveryEntityManager,
  discovery_id : DiscoveryId,
  command : WorkflowLedgerCommand,
  metadata? : @eventing.EventMetadata,
  timeout? : @actors_rt.WaitPolicy,
) -> @eventing.CommandOutcome[
  WorkflowLedgerState,
  WorkflowLedgerEvent,
  WorkflowLedgerRejection,
] {
  if command is RecordDiscovery(discovery_id=cmd_id, ..) &&
    cmd_id != discovery_id {
    return @eventing.CommandOutcome::Rejected(
      rejection=DiscoveryKeyMismatch(expected=discovery_id, actual=cmd_id),
    )
  }
  self.inner.execute(discovery_id, command, metadata?, timeout?)
}

///|
/// Reads the current hydrated `WorkflowLedgerState` for `discovery_id`.
pub async fn DiscoveryEntityManager::state(
  self : DiscoveryEntityManager,
  discovery_id : DiscoveryId,
  timeout? : @actors_rt.WaitPolicy,
) -> WorkflowLedgerState {
  self.inner.state(discovery_id, timeout?)
}

///|
/// Gracefully stops the discovery entity manager and its active entity actors.
pub async fn DiscoveryEntityManager::stop(
  self : DiscoveryEntityManager,
) -> Unit {
  self.inner.stop()
}

///|
/// Waits until the discovery entity manager has fully shut down.
pub async fn DiscoveryEntityManager::join(
  self : DiscoveryEntityManager,
) -> Unit {
  self.inner.join()
}

///|
/// Scoped local `EntityManager` managing the single owning relationship,
/// observation, and correction stream (`g_links`) for a project.
pub struct ProjectLinksEntityManager {
  priv inner : @eventing_actors.EntityManager[
    Unit,
    LedgerLinkCommand,
    LedgerLinkState,
    LedgerLinkEvent,
    LedgerLinkRejection,
  ]
}

///|
/// Spawns a scoped `ProjectLinksEntityManager` backed by `store` for `project`.
pub fn[ES : @eventing.EventStore] ProjectLinksEntityManager::spawn(
  scope : @actors_rt.Scope,
  project~ : @app.ProjectId,
  store~ : ES,
  id_generator~ : @eventing.IdGenerator,
  retry_policy~ : @eventing.RetryPolicy = @eventing.RetryPolicy::default(),
  options~ : @eventing_actors.EntityManagerOptions = @eventing_actors.EntityManagerOptions::default(),
  observer~ : @eventing_bridge.EventingObserver = @eventing_bridge.EventingObserver::noop(),
  name? : @actors_policy.ActorName,
) -> ProjectLinksEntityManager raise @actors_rt.ActorError {
  let inner = @eventing_actors.EntityManager::spawn(
    scope,
    resolve_key=_ => {
      @eventing.StreamId(project_links_stream_name) catch {
        _ => abort("g_links is always a valid StreamId")
      }
    },
    store~,
    decider=links_decider(project),
    codec=links_event_codec(),
    id_generator~,
    retry_policy~,
    options~,
    observer~,
    name?,
  )
  { inner, }
}

///|
/// Executes `command` against the project's single owning link stream actor.
pub async fn ProjectLinksEntityManager::execute(
  self : ProjectLinksEntityManager,
  command : LedgerLinkCommand,
  metadata? : @eventing.EventMetadata,
  timeout? : @actors_rt.WaitPolicy,
) -> @eventing.CommandOutcome[
  LedgerLinkState,
  LedgerLinkEvent,
  LedgerLinkRejection,
] {
  self.inner.execute((), command, metadata?, timeout?)
}

///|
/// Reads the current hydrated `LedgerLinkState` for the project's link stream.
pub async fn ProjectLinksEntityManager::state(
  self : ProjectLinksEntityManager,
  timeout? : @actors_rt.WaitPolicy,
) -> LedgerLinkState {
  self.inner.state((), timeout?)
}

///|
/// Gracefully stops the project links entity manager.
pub async fn ProjectLinksEntityManager::stop(
  self : ProjectLinksEntityManager,
) -> Unit {
  self.inner.stop()
}

///|
/// Waits until the project links entity manager has fully shut down.
pub async fn ProjectLinksEntityManager::join(
  self : ProjectLinksEntityManager,
) -> Unit {
  self.inner.join()
}
