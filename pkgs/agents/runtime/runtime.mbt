///|
/// Raised when starting or executing operations on `SessionRuntime` fails.
#derive(Debug)
pub(all) suberror SessionRuntimeError {
  ActorSpawnFailed(String)
  StoreError(@eventing.EventStoreError)
  PublishFailed(session_id~ : @core.SessionId, cause~ : String)
}

///|
/// Per-dispatch context propagated through mediator middleware, committed
/// event metadata, and ordered post-commit topic fan-out.
#derive(Eq, Debug)
pub struct CommandContext {
  priv correlation_id : @eventing.CorrelationId?
  priv causation_id : @eventing.CausationId?
}

///|
/// Constructs a `CommandContext`.
pub fn CommandContext::CommandContext(
  correlation_id~ : @eventing.CorrelationId? = None,
  causation_id~ : @eventing.CausationId? = None,
) -> CommandContext {
  { correlation_id, causation_id, }
}

///|
/// Empty `CommandContext` with no correlation or causation identifiers.
pub fn CommandContext::empty() -> CommandContext {
  { correlation_id: None, causation_id: None, }
}

///|
/// Returns the optional correlation identifier for tracing related events.
pub fn CommandContext::correlation_id(
  self : CommandContext,
) -> @eventing.CorrelationId? {
  self.correlation_id
}

///|
/// Returns the optional causation identifier for tracing the triggering event.
pub fn CommandContext::causation_id(
  self : CommandContext,
) -> @eventing.CausationId? {
  self.causation_id
}

///|
/// Converts `CommandContext` to `moonrockz/eventing` `EventMetadata`.
pub fn CommandContext::to_event_metadata(
  self : CommandContext,
) -> @eventing.EventMetadata {
  @eventing.EventMetadata(
    correlation_id?=self.correlation_id,
    causation_id?=self.causation_id,
  )
}

///|
/// Request envelope sent through the runtime mediator `Sender` to a session's
/// single-writer `DeciderActor`.
#derive(Eq, Debug)
pub struct SessionEnvelope {
  priv session_id : @core.SessionId
  priv command : @core.SessionCommand
}

///|
/// Constructs a `SessionEnvelope`.
pub fn SessionEnvelope::SessionEnvelope(
  session_id~ : @core.SessionId,
  command~ : @core.SessionCommand,
) -> SessionEnvelope {
  { session_id, command, }
}

///|
/// Returns the target session identifier.
pub fn SessionEnvelope::session_id(self : SessionEnvelope) -> @core.SessionId {
  self.session_id
}

///|
/// Returns the decider command carried by this envelope.
pub fn SessionEnvelope::command(self : SessionEnvelope) -> @core.SessionCommand {
  self.command
}

///|
/// Committed event batch published in commit order after `EventStore::append`.
#derive(Eq, Debug)
pub struct PublishedBatch {
  priv session_id : @core.SessionId
  priv events : ReadOnlyArray[@eventing.StoredEvent[@core.SessionEvent]]
  priv state_after : @core.SessionState
}

///|
/// Returns the session identifier that committed this batch.
pub fn PublishedBatch::session_id(self : PublishedBatch) -> @core.SessionId {
  self.session_id
}

///|
/// Returns the ordered committed events in this batch.
pub fn PublishedBatch::events(
  self : PublishedBatch,
) -> ReadOnlyArray[@eventing.StoredEvent[@core.SessionEvent]] {
  self.events
}

///|
/// Returns the authoritative folded `SessionState` after committing this batch.
pub fn PublishedBatch::state_after(self : PublishedBatch) -> @core.SessionState {
  self.state_after
}

///|
/// Canonical `moonrockz/eventing` `StreamType` for agent session streams.
pub fn agent_session_stream_type() -> @eventing.StreamType {
  @eventing.StreamType("agent-session") catch {
    _ => abort("invalid built-in stream type: agent-session")
  }
}

///|
/// Canonical `moonrockz/eventing` `StreamId` for an `AgentSession`.
pub fn session_stream_id(session_id : @core.SessionId) -> @eventing.StreamId {
  @eventing.StreamId("agent-session:\{session_id.as_string()}") catch {
    _ => abort("invalid derived stream id for session")
  }
}

///|
fn session_id_from_stream_id(
  stream_id : @eventing.StreamId,
) -> @core.SessionId? {
  let raw = stream_id.as_string()
  if !raw.has_prefix("agent-session:") {
    return None
  }
  let suffix = raw[14:].to_owned()
  Some(@core.SessionId(suffix)) catch {
    _ => None
  }
}

///|
/// Package-private in-memory projection store updated exclusively by the
/// runtime's `ProjectionActor` catch-up loop.
struct SessionProjectionStore {
  summaries : Map[@core.SessionId, @core.SessionSummaryView]
  transcripts : Map[@core.SessionId, @core.SessionTranscriptView]
  summary_view : @eventing.View[
    @core.SessionSummaryView,
    @core.SequencedSessionEvent,
  ]
  transcript_view : @eventing.View[
    @core.SessionTranscriptView,
    @core.SequencedSessionEvent,
  ]
}

///|
fn SessionProjectionStore::SessionProjectionStore() -> SessionProjectionStore {
  {
    summaries: Map([]),
    transcripts: Map([]),
    summary_view: @core.session_summary_view(),
    transcript_view: @core.session_transcript_view(),
  }
}

///|
fn SessionProjectionStore::apply_batch(
  self : SessionProjectionStore,
  batch : ReadOnlyArray[@eventing.StoredEvent[@core.SessionEvent]],
) -> Unit {
  for stored in batch {
    let sid = match session_id_from_stream_id(stored.stream_id()) {
      Some(s) => s
      None => continue
    }
    let seq = @core.SessionSequence(stored.stream_version().to_int64()) catch {
      _ => continue
    }
    let sequenced = @core.SequencedSessionEvent(
      sequence=seq,
      event=stored.data(),
    )
    let cur_summary = self.summaries
      .get(sid)
      .unwrap_or(self.summary_view.initial())
    self.summaries[sid] = self.summary_view.evolve(cur_summary, sequenced)
    let cur_transcript = self.transcripts
      .get(sid)
      .unwrap_or(self.transcript_view.initial())
    self.transcripts[sid] = self.transcript_view.evolve(
      cur_transcript, sequenced,
    )
  }
}

///|
fn SessionProjectionStore::summary(
  self : SessionProjectionStore,
  session_id : @core.SessionId,
) -> @core.SessionSummaryView? {
  self.summaries.get(session_id)
}

///|
fn SessionProjectionStore::transcript(
  self : SessionProjectionStore,
  session_id : @core.SessionId,
) -> @core.SessionTranscriptView? {
  self.transcripts.get(session_id)
}

///|
fn SessionProjectionStore::list_summaries(
  self : SessionProjectionStore,
) -> ReadOnlyArray[@core.SessionSummaryView] {
  let out : Array[@core.SessionSummaryView] = []
  self.summaries.each((_, v) => out.push(v))
  ReadOnlyArray::from_array(out)
}

///|
/// Async post-commit subscriber invoked through the runtime's ordered
/// mediator `Topic` in strict per-session commit order.
pub struct BatchSubscriber {
  priv handle : async (CommandContext, PublishedBatch) -> Unit
}

///|
/// Constructs a `BatchSubscriber`.
pub fn BatchSubscriber::BatchSubscriber(
  handle : async (CommandContext, PublishedBatch) -> Unit,
) -> BatchSubscriber {
  { handle, }
}

///|
/// Recorded post-commit subscriber failure when `PublishFailurePolicy` is
/// `RecordAndContinue`.
#derive(Debug)
pub struct SubscriberFailure {
  priv subscriber_index : Int32
  priv session_id : @core.SessionId
  priv first_version : Int64
  priv error_message : String
}

///|
/// Returns the zero-based subscriber index that raised the error.
pub fn SubscriberFailure::subscriber_index(self : SubscriberFailure) -> Int32 {
  self.subscriber_index
}

///|
/// Returns the session identifier whose batch triggered the subscriber failure.
pub fn SubscriberFailure::session_id(
  self : SubscriberFailure,
) -> @core.SessionId {
  self.session_id
}

///|
/// Returns the first committed stream version of the failed batch.
pub fn SubscriberFailure::first_version(self : SubscriberFailure) -> Int64 {
  self.first_version
}

///|
/// Returns the formatted error text raised by the subscriber.
pub fn SubscriberFailure::error_message(self : SubscriberFailure) -> String {
  self.error_message
}

///|
priv enum PublishOutcome {
  Published
  Failed(Error)
}

///|
priv struct PendingPublish {
  ctx : CommandContext
  batch : PublishedBatch
  reply : @actors_rt.Reply[PublishOutcome]
}

///|
priv enum PublisherMsg {
  SeedSession(session_id~ : @core.SessionId, next_version~ : Int64)
  AddSubscriber(BatchSubscriber)
  AddTopicMiddleware(
    @med_async.Middleware[CommandContext, PublishedBatch, Unit],
  )
  Publish(
    ctx~ : CommandContext,
    batch~ : PublishedBatch,
    reply~ : @actors_rt.Reply[PublishOutcome],
  )
  SnapshotFailures(@actors_rt.Reply[ReadOnlyArray[SubscriberFailure]])
}

///|
priv struct PublisherState {
  failure_policy : @eventing_med.PublishFailurePolicy
  mut subscriber_count : Int32
  mut topic : @med_async.Topic[CommandContext, PublishedBatch]
  next_expected : Map[@core.SessionId, Int64]
  pending : Map[@core.SessionId, Map[Int64, PendingPublish]]
  failures : Array[SubscriberFailure]
}

///|
fn PublisherState::new(
  failure_policy : @eventing_med.PublishFailurePolicy,
) -> PublisherState {
  {
    failure_policy,
    subscriber_count: 0,
    topic: @med_async.topic(fn(_ctx, _batch) { () }),
    next_expected: Map([]),
    pending: Map([]),
    failures: [],
  }
}

///|
async fn PublisherState::deliver_one(
  self : PublisherState,
  ctx : CommandContext,
  batch : PublishedBatch,
) -> PublishOutcome {
  try {
    self.topic.publish(ctx, batch)
    Published
  } catch {
    err => Failed(err)
  }
}

///|
async fn PublisherState::handle_message(
  self : PublisherState,
  msg : PublisherMsg,
) -> @actors_rt.Next[PublisherState] {
  match msg {
    SeedSession(session_id~, next_version~) => {
      if self.next_expected.get(session_id) is None {
        self.next_expected[session_id] = next_version
      }
      @actors_rt.Next::Continue(self)
    }
    AddSubscriber(sub) => {
      let idx = self.subscriber_count
      self.subscriber_count += 1
      let policy = self.failure_policy
      let failures = self.failures
      self.topic = self.topic.add(async fn(ctx, batch) {
        (sub.handle)(ctx, batch) catch {
          err =>
            match policy {
              PropagateError => raise err
              RecordAndContinue => {
                let first_v = if batch.events.length() > 0 {
                  batch.events[0].stream_version().to_int64()
                } else {
                  0L
                }
                failures.push({
                  subscriber_index: idx,
                  session_id: batch.session_id,
                  first_version: first_v,
                  error_message: "\{err}",
                })
              }
            }
        }
      })
      @actors_rt.Next::Continue(self)
    }
    AddTopicMiddleware(mw) => {
      self.topic = self.topic.use_(mw)
      @actors_rt.Next::Continue(self)
    }
    Publish(ctx~, batch~, reply~) => {
      if batch.events.is_empty() {
        let _ = reply.send(Published)
        return @actors_rt.Next::Continue(self)
      }
      let sid = batch.session_id
      let first_ver = batch.events[0].stream_version().to_int64()
      let expected = match self.next_expected.get(sid) {
        Some(v) => v
        None => {
          self.next_expected[sid] = first_ver
          first_ver
        }
      }
      if first_ver > expected {
        let queue = match self.pending.get(sid) {
          Some(q) => q
          None => {
            let fresh : Map[Int64, PendingPublish] = Map([])
            self.pending[sid] = fresh
            fresh
          }
        }
        queue[first_ver] = { ctx, batch, reply, }
        return @actors_rt.Next::Continue(self)
      }
      let res = self.deliver_one(ctx, batch)
      let _ = reply.send(res)
      let last_ver = batch.events[batch.events.length() - 1]
        .stream_version()
        .to_int64()
      let mut cur_next = last_ver + 1L
      self.next_expected[sid] = cur_next
      match self.pending.get(sid) {
        Some(queue) =>
          while true {
            match queue.get(cur_next) {
              Some(stashed) => {
                queue.remove(cur_next)
                let stashed_res = self.deliver_one(stashed.ctx, stashed.batch)
                let _ = stashed.reply.send(stashed_res)
                let stashed_last = stashed.batch.events[stashed.batch.events.length() -
                  1]
                  .stream_version()
                  .to_int64()
                cur_next = stashed_last + 1L
                self.next_expected[sid] = cur_next
              }
              None => break
            }
          }
        None => ()
      }
      @actors_rt.Next::Continue(self)
    }
    SnapshotFailures(reply) => {
      let _ = reply.send(ReadOnlyArray::from_array(self.failures.copy()))
      @actors_rt.Next::Continue(self)
    }
  }
}

///|
/// Portable `moon-lander@0.20.0` runtime hosting per-session single-writer
/// `DeciderActor` instances (via a serialized registry actor), an in-process
/// `ProjectionActor` catch-up worker on `@actors_rt.Scope`, and ordered
/// post-commit `@med_async.Topic` fan-out under an explicit
/// `PublishFailurePolicy`.
pub struct SessionRuntime[ES] {
  priv scope : @actors_rt.Scope
  priv store : ES
  priv id_generator : @eventing.IdGenerator
  priv registry : @actors_rt.ServiceRef[
    Map[
      @core.SessionId,
      @eventing_actors.DeciderActor[
        @core.SessionCommand,
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ],
  ]
  priv publisher : @actors_rt.Actor[PublisherMsg, Unit]
  priv projections : SessionProjectionStore
  priv projection_actor : @eventing_actors.ProjectionActor
  priv mailbox_policy : @actors_policy.MailboxPolicy
  priv sender_middlewares : Array[
    @med_async.Middleware[
      CommandContext,
      SessionEnvelope,
      @eventing.CommandOutcome[
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ],
  ]
}

///|
fn default_poll_interval() -> @lander_core.TimeLimit {
  @lander_core.TimeLimit::millis(50) catch {
    _ => abort("invalid built-in poll interval")
  }
}

///|
/// Package-private constructor allowing whitebox tests to inject a faulted
/// `CheckpointStore` while keeping the public API strictly paired with a fresh
/// zero-position checkpoint store.
fn[ES : @eventing.EventStore, CS : @eventing.CheckpointStore] SessionRuntime::start_with_checkpoints(
  scope : @actors_rt.Scope,
  store~ : ES,
  checkpoints~ : CS,
  id_generator~ : @eventing.IdGenerator,
  failure_policy~ : @eventing_med.PublishFailurePolicy = RecordAndContinue,
  mailbox_capacity~ : @actors_policy.MailboxCapacity = @actors_policy.MailboxCapacity::default(),
  poll_interval~ : @lander_core.TimeLimit = default_poll_interval(),
) -> SessionRuntime[ES] raise SessionRuntimeError {
  let projections = SessionProjectionStore()
  let batch_size = @eventing.BatchSize(128) catch {
    err =>
      raise ActorSpawnFailed("invalid batch size: \{@debug.to_string(err)}")
  }
  let proj_name = @eventing.ProjectionName("agent-session-projections") catch {
    err =>
      raise ActorSpawnFailed(
        "invalid projection name: \{@debug.to_string(err)}",
      )
  }
  let handler = @eventing.ProjectionHandler(fn(batch) {
    projections.apply_batch(batch)
  })
  let runner = @eventing.CatchUpRunner(
    store~,
    checkpoints~,
    projection_name=proj_name,
    batch_size~,
    codec=@core.session_event_codec(),
    handler~,
    stream_type=agent_session_stream_type(),
  )
  let proj_options = @eventing_actors.ProjectionOptions::default()
    .with_catch_up_mode(DrainAll)
    .with_poll_interval(poll_interval)
    .with_poll_on_start(true)
  let mailbox_policy = @actors_policy.MailboxPolicy::Bounded(mailbox_capacity)
  let projection_actor = @eventing_actors.ProjectionActor::spawn(
    scope,
    runner,
    options=proj_options,
    mailbox=mailbox_policy,
  ) catch {
    err =>
      raise ActorSpawnFailed(
        "failed to spawn ProjectionActor: \{@debug.to_string(err)}",
      )
  }
  let registry : @actors_rt.ServiceRef[
    Map[
      @core.SessionId,
      @eventing_actors.DeciderActor[
        @core.SessionCommand,
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ],
  ] = scope.create(Map([]), mailbox=mailbox_policy) catch {
    err =>
      raise ActorSpawnFailed(
        "failed to spawn registry actor: \{@debug.to_string(err)}",
      )
  }
  let publisher = scope.start(
    PublisherState::new(failure_policy),
    async fn(state, msg) { state.handle_message(msg) },
    mailbox=mailbox_policy,
  ) catch {
    err =>
      raise ActorSpawnFailed(
        "failed to spawn publisher actor: \{@debug.to_string(err)}",
      )
  }
  {
    scope,
    store,
    id_generator,
    registry,
    publisher,
    projections,
    projection_actor,
    mailbox_policy,
    sender_middlewares: [],
  }
}

///|
/// Starts a `SessionRuntime` with a fresh zero-position in-memory
/// `CheckpointStore`, guaranteeing full replay on startup over any `EventStore`
/// and making empty-view + nonzero-checkpoint states unrepresentable.
pub fn[ES : @eventing.EventStore] SessionRuntime::start(
  scope : @actors_rt.Scope,
  store~ : ES,
  id_generator~ : @eventing.IdGenerator,
  failure_policy~ : @eventing_med.PublishFailurePolicy = RecordAndContinue,
  mailbox_capacity~ : @actors_policy.MailboxCapacity = @actors_policy.MailboxCapacity::default(),
  poll_interval~ : @lander_core.TimeLimit = default_poll_interval(),
) -> SessionRuntime[ES] raise SessionRuntimeError {
  let checkpoints = @eventing_mem.InMemoryCheckpointStore()
  SessionRuntime::start_with_checkpoints(
    scope,
    store~,
    checkpoints~,
    id_generator~,
    failure_policy~,
    mailbox_capacity~,
    poll_interval~,
  )
}

///|
/// Registers an ordered post-commit subscriber on the runtime's mediator
/// `Topic`.
pub async fn[ES] SessionRuntime::subscribe(
  self : SessionRuntime[ES],
  subscriber : BatchSubscriber,
) -> Unit {
  self.publisher.send(AddSubscriber(subscriber))
}

///|
/// Composes a mediator middleware onto the post-commit event `Topic`.
pub async fn[ES] SessionRuntime::use_topic_middleware(
  self : SessionRuntime[ES],
  middleware : @med_async.Middleware[CommandContext, PublishedBatch, Unit],
) -> Unit {
  self.publisher.send(AddTopicMiddleware(middleware))
}

///|
/// Composes a mediator middleware onto the runtime command `Sender`.
pub fn[ES] SessionRuntime::use_sender_middleware(
  self : SessionRuntime[ES],
  middleware : @med_async.Middleware[
    CommandContext,
    SessionEnvelope,
    @eventing.CommandOutcome[
      @core.SessionState,
      @core.SessionEvent,
      @core.SessionRejection,
    ],
  ],
) -> Unit {
  self.sender_middlewares.push(middleware)
}

///|
/// Returns the recorded post-commit subscriber failures under
/// `RecordAndContinue`.
pub async fn[ES] SessionRuntime::publish_failures(
  self : SessionRuntime[ES],
) -> ReadOnlyArray[SubscriberFailure] {
  self.publisher.ask(reply => SnapshotFailures(reply))
}

///|
/// Looks up the projected `SessionSummaryView` for `session_id`, if any.
pub fn[ES] SessionRuntime::summary(
  self : SessionRuntime[ES],
  session_id : @core.SessionId,
) -> @core.SessionSummaryView? {
  self.projections.summary(session_id)
}

///|
/// Looks up the projected `SessionTranscriptView` for `session_id`, if any.
pub fn[ES] SessionRuntime::transcript(
  self : SessionRuntime[ES],
  session_id : @core.SessionId,
) -> @core.SessionTranscriptView? {
  self.projections.transcript(session_id)
}

///|
/// Returns all projected session summaries currently known to the runtime.
pub fn[ES] SessionRuntime::list_summaries(
  self : SessionRuntime[ES],
) -> ReadOnlyArray[@core.SessionSummaryView] {
  self.projections.list_summaries()
}

///|
/// Wakes the background `ProjectionActor` immediately to drain newly appended
/// events.
pub fn[ES] SessionRuntime::wake_projections(self : SessionRuntime[ES]) -> Unit {
  ignore(self.projection_actor.wake())
}

///|
/// Returns the live status snapshot of the hosted `ProjectionActor`.
pub async fn[ES] SessionRuntime::projection_status(
  self : SessionRuntime[ES],
) -> @eventing_actors.ProjectionStatus {
  self.projection_actor.status()
}

///|
async fn[ES : @eventing.EventStore] SessionRuntime::actor_for(
  self : SessionRuntime[ES],
  session_id : @core.SessionId,
) -> @eventing_actors.DeciderActor[
  @core.SessionCommand,
  @core.SessionState,
  @core.SessionEvent,
  @core.SessionRejection,
] {
  let scope = self.scope
  let store = self.store
  let id_generator = self.id_generator
  let mailbox_policy = self.mailbox_policy
  let publisher = self.publisher
  self.registry.ask(async fn(actors) {
    match actors.get(session_id) {
      Some(existing) => existing
      None => {
        let stream_id = session_stream_id(session_id)
        let tail_opts = @eventing.ReadStreamOptions::default()
          .with_direction(Backward)
          .with_batch_size(Some(@eventing.BatchSize::first()))
        let tail_ver : Int64 = match
          (Some(store.read_stream(stream_id, options=tail_opts)) catch {
            _ => None
          }) {
          Some(events) if events.length() > 0 =>
            events[0].stream_version().to_int64()
          _ => 0L
        }
        publisher.send(SeedSession(session_id~, next_version=tail_ver + 1L))
        let actor = @eventing_actors.DeciderActor::spawn(
          scope,
          stream_id~,
          store~,
          decider=@core.agent_session_decider(),
          codec=@core.session_event_codec(),
          id_generator~,
          stream_type=agent_session_stream_type(),
          mailbox=mailbox_policy,
        )
        actors[session_id] = actor
        actor
      }
    }
  })
}

///|
/// Returns the authoritative `SessionState` directly from the session's
/// single-writer `DeciderActor`.
pub async fn[ES : @eventing.EventStore] SessionRuntime::query_state(
  self : SessionRuntime[ES],
  session_id : @core.SessionId,
) -> @core.SessionState {
  let actor = self.actor_for(session_id)
  actor.state()
}

///|
/// Builds a `moon-lander-mediator/async` `Sender` wrapping `SessionRuntime`,
/// applying any registered mediator middlewares and publishing committed
/// batches in strict per-session commit order.
pub fn[ES : @eventing.EventStore] SessionRuntime::sender(
  self : SessionRuntime[ES],
) -> @med_async.Sender[
  CommandContext,
  SessionEnvelope,
  @eventing.CommandOutcome[
    @core.SessionState,
    @core.SessionEvent,
    @core.SessionRejection,
  ],
] {
  let mut s = @med_async.sender(async fn(
    ctx : CommandContext,
    env : SessionEnvelope,
  ) {
    let actor = self.actor_for(env.session_id)
    let outcome = actor.execute(env.command, metadata=ctx.to_event_metadata())
    match outcome {
      Accepted(state~, events~) => {
        if !events.is_empty() {
          let batch : PublishedBatch = {
            session_id: env.session_id,
            events,
            state_after: state,
          }
          let pub_res = self.publisher.ask(reply => {
            Publish(ctx~, batch~, reply~)
          })
          match pub_res {
            Published => ()
            Failed(err) => raise err
          }
          ignore(self.projection_actor.wake())
        }
        outcome
      }
      NoOp(..) | Rejected(..) => outcome
    }
  })
  for mw in self.sender_middlewares {
    s = s.use_(mw)
  }
  s
}

///|
/// Dispatches one `SessionCommand` for `session_id` through the runtime's
/// mediator `Sender`, committing via the single-writer `DeciderActor`,
/// publishing committed batches in strict commit order, and waking
/// `ProjectionActor`.
pub async fn[ES : @eventing.EventStore] SessionRuntime::dispatch(
  self : SessionRuntime[ES],
  session_id : @core.SessionId,
  command : @core.SessionCommand,
  context~ : CommandContext = CommandContext::empty(),
) -> @eventing.CommandOutcome[
  @core.SessionState,
  @core.SessionEvent,
  @core.SessionRejection,
] {
  let s = self.sender()
  s.send(context, SessionEnvelope(session_id~, command~))
}

///|
/// Stops all hosted session `DeciderActor`s, the ordered publisher actor, the
/// registry actor, and the `ProjectionActor`.
pub async fn[ES] SessionRuntime::stop(self : SessionRuntime[ES]) -> Unit {
  let snapshot = self.registry.ask(fn(actors) {
    let list : Array[
      @eventing_actors.DeciderActor[
        @core.SessionCommand,
        @core.SessionState,
        @core.SessionEvent,
        @core.SessionRejection,
      ],
    ] = []
    actors.each((_, actor) => list.push(actor))
    actors.clear()
    list
  })
  for actor in snapshot {
    actor.stop()
  }
  self.registry.close()
  let _ = self.publisher.close()
  self.projection_actor.stop()
}
