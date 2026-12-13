///|
/// A committed `SessionEvent` paired with its strictly positive monotonic
/// per-session sequence number (`SessionSequence`) for idempotent watermarked
/// folding.
#derive(Eq, Debug)
pub struct SequencedSessionEvent {
  priv sequence : SessionSequence
  priv event : SessionEvent
}

///|
/// Constructs a `SequencedSessionEvent`.
pub fn SequencedSessionEvent::SequencedSessionEvent(
  sequence~ : SessionSequence,
  event~ : SessionEvent,
) -> SequencedSessionEvent {
  { sequence, event, }
}

///|
/// Returns the strictly positive per-session sequence number of this event.
pub fn SequencedSessionEvent::sequence(
  self : SequencedSessionEvent,
) -> SessionSequence {
  self.sequence
}

///|
/// Returns the committed `SessionEvent` payload.
pub fn SequencedSessionEvent::event(
  self : SequencedSessionEvent,
) -> SessionEvent {
  self.event
}

///|
/// Immutable summary projection of one agent session, carrying a
/// `last_committed_sequence` watermark for idempotent replay and reconnect
/// reconciliation.
#derive(Eq, Debug)
pub struct SessionSummaryView {
  priv last_committed_sequence : Int64
  priv status : SessionStatus
  priv session_id : SessionId?
  priv provider_id : ProviderId?
  priv mutation_policy : MutationPolicy
  priv action_id : ActionId
  priv target : SubjectRef?
  priv target_label : SessionTargetLabel?
  priv provenance : SessionProvenance?
  priv active_turn_id : TurnId?
  priv active_owner : TurnOwner?
  priv external_handle : ExternalSessionHandle?
  priv worktree_binding : WorktreeBinding?
  priv turn_count : Int32
  priv total_usage : Usage
}

///|
/// Initial empty `SessionSummaryView`.
pub fn SessionSummaryView::initial() -> SessionSummaryView {
  {
    last_committed_sequence: 0L,
    status: Uninitialized,
    session_id: None,
    provider_id: None,
    mutation_policy: MutationPolicy::default(),
    action_id: ActionId::general(),
    target: None,
    target_label: None,
    provenance: None,
    active_turn_id: None,
    active_owner: None,
    external_handle: None,
    worktree_binding: None,
    turn_count: 0,
    total_usage: Usage::zero(),
  }
}

///|
/// Returns the highest committed per-session event sequence folded into this
/// view (`0L` before any event is applied).
pub fn SessionSummaryView::last_committed_sequence(
  self : SessionSummaryView,
) -> Int64 {
  self.last_committed_sequence
}

///|
/// Returns the projected lifecycle status of the session.
pub fn SessionSummaryView::status(self : SessionSummaryView) -> SessionStatus {
  self.status
}

///|
/// Returns the projected session identifier once started.
pub fn SessionSummaryView::session_id(self : SessionSummaryView) -> SessionId? {
  self.session_id
}

///|
/// Returns the projected provider identifier once started.
pub fn SessionSummaryView::provider_id(
  self : SessionSummaryView,
) -> ProviderId? {
  self.provider_id
}

///|
/// Returns the projected mutation policy for the session.
pub fn SessionSummaryView::mutation_policy(
  self : SessionSummaryView,
) -> MutationPolicy {
  self.mutation_policy
}

///|
/// Returns the projected action identifier bound to the session.
pub fn SessionSummaryView::action_id(self : SessionSummaryView) -> ActionId {
  self.action_id
}

///|
/// Returns the projected Mission Control entity target once started.
pub fn SessionSummaryView::target(self : SessionSummaryView) -> SubjectRef? {
  self.target
}

///|
/// Returns the optional bounded short target label recorded on `SessionStarted`.
pub fn SessionSummaryView::target_label(
  self : SessionSummaryView,
) -> SessionTargetLabel? {
  self.target_label
}

///|
/// Returns the latest committed `SessionProvenance` folded into this summary.
pub fn SessionSummaryView::provenance(
  self : SessionSummaryView,
) -> SessionProvenance? {
  self.provenance
}

///|
/// Returns the identifier of the currently active turn, if any.
pub fn SessionSummaryView::active_turn_id(self : SessionSummaryView) -> TurnId? {
  self.active_turn_id
}

///|
/// Returns the owning server instance and run nonce of the active turn, if any.
pub fn SessionSummaryView::active_owner(
  self : SessionSummaryView,
) -> TurnOwner? {
  self.active_owner
}

///|
/// Returns the captured external provider session handle, if any.
pub fn SessionSummaryView::external_handle(
  self : SessionSummaryView,
) -> ExternalSessionHandle? {
  self.external_handle
}

///|
/// Returns the bound isolated worktree checkout, if any.
pub fn SessionSummaryView::worktree_binding(
  self : SessionSummaryView,
) -> WorktreeBinding? {
  self.worktree_binding
}

///|
/// Returns the total number of turns submitted in this session.
pub fn SessionSummaryView::turn_count(self : SessionSummaryView) -> Int32 {
  self.turn_count
}

///|
/// Returns the cumulative normalized token and exact decimal cost usage across
/// settled turns.
pub fn SessionSummaryView::total_usage(self : SessionSummaryView) -> Usage {
  self.total_usage
}

///|
fn evolve_summary_view(
  view : SessionSummaryView,
  item : SequencedSessionEvent,
) -> SessionSummaryView {
  let seq = item.sequence.to_int64()
  if seq <= view.last_committed_sequence {
    return view
  }
  let base : SessionSummaryView = { ..view, last_committed_sequence: seq, }
  match item.event {
    SessionStarted(
      session_id~,
      provider_id~,
      mutation_policy~,
      action_id~,
      target~,
      target_label~,
      ..
    ) =>
      {
        ..base,
        status: Ready,
        session_id: Some(session_id),
        provider_id: Some(provider_id),
        mutation_policy,
        action_id,
        target: Some(target),
        target_label,
      }
    TurnSubmitted(turn_id~, owner~, ..) =>
      {
        ..base,
        status: Running,
        active_turn_id: Some(turn_id),
        active_owner: Some(owner),
        turn_count: base.turn_count + 1,
      }
    ExternalHandleCaptured(handle~, ..) =>
      { ..base, external_handle: Some(handle), }
    WorktreeBound(binding~, ..) => { ..base, worktree_binding: Some(binding), }
    CancelRequested(..) => { ..base, status: Cancelling, }
    TurnCompleted(usage~, ..) =>
      {
        ..base,
        status: Ready,
        active_turn_id: None,
        active_owner: None,
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    TurnFailed(usage~, ..) =>
      {
        ..base,
        status: Failed,
        active_turn_id: None,
        active_owner: None,
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    TurnCancelled(usage~, ..) | TurnInterrupted(usage~, ..) =>
      {
        ..base,
        status: Ready,
        active_turn_id: None,
        active_owner: None,
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    SessionClosed =>
      { ..base, status: Closed, active_turn_id: None, active_owner: None, }
    ProvenanceRecorded(provenance~) => { ..base, provenance: Some(provenance), }
    TextChunkRecorded(..)
    | ReasoningChunkRecorded(..)
    | ToolActivityRecorded(..)
    | ProposalRecorded(..)
    | VerificationAttached(..)
    | ProposalApplyStarted(..)
    | ProposalApplied(..) => base
  }
}

///|
/// Pure `moonrockz/eventing` `View` folding sequenced session events into
/// `SessionSummaryView` idempotently.
pub fn session_summary_view() -> @eventing.View[
  SessionSummaryView,
  SequencedSessionEvent,
] {
  @eventing.View(
    initial=SessionSummaryView::initial(),
    evolve=evolve_summary_view,
  )
}

///|
/// Recorded tool activity entry inside a projected turn. `detail` is
/// unconstrained human-readable tool output or argument text.
#derive(Eq, Debug)
pub struct ToolActivityEntry {
  priv name : String
  priv status : ToolActivityStatus
  priv detail : String
}

///|
/// Returns the tool name reported by the provider.
pub fn ToolActivityEntry::name(self : ToolActivityEntry) -> String {
  self.name
}

///|
/// Returns the closed lifecycle status of this tool activity entry.
pub fn ToolActivityEntry::status(
  self : ToolActivityEntry,
) -> ToolActivityStatus {
  self.status
}

///|
/// Returns human-readable detail text for this tool activity entry.
pub fn ToolActivityEntry::detail(self : ToolActivityEntry) -> String {
  self.detail
}

///|
/// Status of a single projected turn in `SessionTranscriptView`.
#derive(Eq, Debug)
pub(all) enum ProjectedTurnStatus {
  Active
  Cancelling
  Completed
  Failed(String)
  Cancelled
  Interrupted(String)
}

///|
/// Immutable projected view of one turn inside `SessionTranscriptView`.
#derive(Eq, Debug)
pub struct ProjectedTurn {
  priv turn_id : TurnId
  priv prompt : PromptText
  priv status : ProjectedTurnStatus
  priv streamed_text : String
  priv reasoning_text : String
  priv answer : String
  priv structured_output : @json.Json?
  priv tool_activities : ReadOnlyArray[ToolActivityEntry]
  priv usage : Usage?
  priv proposals : ReadOnlyArray[Proposal]
  priv verification_report : VerificationReport?
}

///|
/// Returns the identifier of this projected turn.
pub fn ProjectedTurn::turn_id(self : ProjectedTurn) -> TurnId {
  self.turn_id
}

///|
/// Returns the validated prompt submitted for this turn.
pub fn ProjectedTurn::prompt(self : ProjectedTurn) -> PromptText {
  self.prompt
}

///|
/// Returns the projected lifecycle status of this turn.
pub fn ProjectedTurn::status(self : ProjectedTurn) -> ProjectedTurnStatus {
  self.status
}

///|
/// Returns the concatenated live-streamed assistant text deltas for this turn.
pub fn ProjectedTurn::streamed_text(self : ProjectedTurn) -> String {
  self.streamed_text
}

///|
/// Returns the concatenated live-streamed reasoning deltas for this turn.
pub fn ProjectedTurn::reasoning_text(self : ProjectedTurn) -> String {
  self.reasoning_text
}

///|
/// Returns the settled final assistant answer for this turn.
pub fn ProjectedTurn::answer(self : ProjectedTurn) -> String {
  self.answer
}

///|
/// Returns the optional structured JSON output settled for this turn.
pub fn ProjectedTurn::structured_output(self : ProjectedTurn) -> @json.Json? {
  self.structured_output
}

///|
/// Returns the ordered tool activity entries recorded during this turn.
pub fn ProjectedTurn::tool_activities(
  self : ProjectedTurn,
) -> ReadOnlyArray[ToolActivityEntry] {
  self.tool_activities
}

///|
/// Returns the normalized per-turn token and exact decimal cost usage once
/// settled.
pub fn ProjectedTurn::usage(self : ProjectedTurn) -> Usage? {
  self.usage
}

///|
/// Returns all draft proposals recorded during this turn.
pub fn ProjectedTurn::proposals(
  self : ProjectedTurn,
) -> ReadOnlyArray[Proposal] {
  self.proposals
}

///|
/// Returns the most recent verification report attached to this turn, if any.
pub fn ProjectedTurn::verification_report(
  self : ProjectedTurn,
) -> VerificationReport? {
  self.verification_report
}

///|
/// Immutable projected transcript of an agent session, carrying a
/// `last_committed_sequence` watermark for idempotent replay and reconnect
/// reconciliation.
#derive(Eq, Debug)
pub struct SessionTranscriptView {
  priv last_committed_sequence : Int64
  priv session_id : SessionId?
  priv provider_id : ProviderId?
  priv provenance : SessionProvenance?
  priv turns : ReadOnlyArray[ProjectedTurn]
  priv total_usage : Usage
}

///|
/// Initial empty `SessionTranscriptView`.
pub fn SessionTranscriptView::initial() -> SessionTranscriptView {
  {
    last_committed_sequence: 0L,
    session_id: None,
    provider_id: None,
    provenance: None,
    turns: [],
    total_usage: Usage::zero(),
  }
}

///|
/// Returns the latest recorded `SessionProvenance`, if any.
pub fn SessionTranscriptView::provenance(
  self : SessionTranscriptView,
) -> SessionProvenance? {
  self.provenance
}

///|
/// Projects a reasoning-free `AgentReviewEvidence` packet from this session
/// transcript. Returns `None` only before `SessionStarted` has been folded.
/// Legacy sessions without a `ProvenanceRecorded` event project
/// `ContextPreparation::UnknownContext`. Every `ReasoningChunkRecorded` chunk
/// is strictly excluded.
pub fn SessionTranscriptView::review_evidence_packet(
  self : SessionTranscriptView,
) -> AgentReviewEvidence? {
  guard self.session_id is Some(sid) && self.provider_id is Some(pid) else {
    return None
  }
  let settled_turn_count : Int32 = self.turns
    .iter()
    .filter(t => t.status is Completed)
    .count()
  match self.provenance {
    Some(prov) =>
      Some({
        session_id: prov.session_id(),
        provider_id: prov.provider_id(),
        model: prov.model(),
        context_preparation: prov.context_preparation(),
        supervisor: prov.supervisor(),
        authored_revisions: prov.authored_revisions(),
        restricted_evidence_refs: prov.restricted_evidence_refs(),
        settled_turn_count,
      })
    None =>
      Some({
        session_id: sid,
        provider_id: pid,
        model: None,
        context_preparation: UnknownContext,
        supervisor: None,
        authored_revisions: [],
        restricted_evidence_refs: [],
        settled_turn_count,
      })
  }
}

///|
/// Returns the highest committed per-session event sequence folded into this
/// transcript (`0L` before any event is applied).
pub fn SessionTranscriptView::last_committed_sequence(
  self : SessionTranscriptView,
) -> Int64 {
  self.last_committed_sequence
}

///|
/// Returns the ordered immutable list of projected turns in this session.
pub fn SessionTranscriptView::turns(
  self : SessionTranscriptView,
) -> ReadOnlyArray[ProjectedTurn] {
  self.turns
}

///|
/// Returns the cumulative normalized token and exact decimal cost usage across
/// settled turns.
pub fn SessionTranscriptView::total_usage(
  self : SessionTranscriptView,
) -> Usage {
  self.total_usage
}

///|
fn map_turn(
  turns : ReadOnlyArray[ProjectedTurn],
  turn_id : TurnId,
  f : (ProjectedTurn) -> ProjectedTurn,
) -> ReadOnlyArray[ProjectedTurn] {
  let out : Array[ProjectedTurn] = []
  for t in turns {
    if t.turn_id == turn_id {
      out.push(f(t))
    } else {
      out.push(t)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn evolve_transcript_view(
  view : SessionTranscriptView,
  item : SequencedSessionEvent,
) -> SessionTranscriptView {
  let seq = item.sequence.to_int64()
  if seq <= view.last_committed_sequence {
    return view
  }
  let base : SessionTranscriptView = { ..view, last_committed_sequence: seq, }
  match item.event {
    TurnSubmitted(turn_id~, prompt~, ..) => {
      let arr = base.turns.iter().collect()
      arr.push({
        turn_id,
        prompt,
        status: Active,
        streamed_text: "",
        reasoning_text: "",
        answer: "",
        structured_output: None,
        tool_activities: [],
        usage: None,
        proposals: [],
        verification_report: None,
      })
      { ..base, turns: ReadOnlyArray::from_array(arr), }
    }
    TextChunkRecorded(turn_id~, text~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          streamed_text: t.streamed_text + text,
        }),
      }
    ReasoningChunkRecorded(turn_id~, text~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          reasoning_text: t.reasoning_text + text,
        }),
      }
    ToolActivityRecorded(turn_id~, name~, status~, detail~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          let arr = t.tool_activities.iter().collect()
          arr.push({ name, status, detail, })
          { ..t, tool_activities: ReadOnlyArray::from_array(arr), }
        }),
      }
    ProposalRecorded(turn_id~, proposal~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          let arr = t.proposals.iter().collect()
          arr.push(proposal)
          { ..t, proposals: ReadOnlyArray::from_array(arr), }
        }),
      }
    CancelRequested(turn_id~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => { ..t, status: Cancelling, }),
      }
    TurnCompleted(turn_id~, answer~, structured_output~, usage~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          status: Completed,
          answer,
          structured_output,
          usage,
        }),
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    TurnFailed(turn_id~, reason~, usage~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          status: Failed(reason),
          usage,
        }),
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    TurnCancelled(turn_id~, usage~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          status: Cancelled,
          usage,
        }),
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    TurnInterrupted(turn_id~, reason~, usage~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          status: Interrupted(reason),
          usage,
        }),
        total_usage: match usage {
          Some(u) => base.total_usage.add(u)
          None => base.total_usage
        },
      }
    VerificationAttached(turn_id~, proposal_id~, report~, admission~) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          let next_props = match (proposal_id, admission) {
            (Some(pid), Some(adm)) =>
              update_proposal_admission(t.proposals, turn_id, pid, adm)
            _ => t.proposals
          }
          { ..t, verification_report: Some(report), proposals: next_props, }
        }),
      }
    ProposalApplyStarted(turn_id~, proposal_id~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          proposals: update_proposal_admission(
            t.proposals,
            turn_id,
            proposal_id,
            Applying,
          ),
        }),
      }
    ProposalApplied(turn_id~, proposal_id~, ..) =>
      {
        ..base,
        turns: map_turn(base.turns, turn_id, t => {
          ..t,
          proposals: update_proposal_admission(
            t.proposals,
            turn_id,
            proposal_id,
            Applied,
          ),
        }),
      }
    SessionStarted(session_id~, provider_id~, ..) =>
      { ..base, session_id: Some(session_id), provider_id: Some(provider_id), }
    ProvenanceRecorded(provenance~) => { ..base, provenance: Some(provenance), }
    ExternalHandleCaptured(..) | WorktreeBound(..) | SessionClosed => base
  }
}

///|
/// Pure `moonrockz/eventing` `View` folding sequenced session events into
/// `SessionTranscriptView` idempotently.
pub fn session_transcript_view() -> @eventing.View[
  SessionTranscriptView,
  SequencedSessionEvent,
] {
  @eventing.View(
    initial=SessionTranscriptView::initial(),
    evolve=evolve_transcript_view,
  )
}
