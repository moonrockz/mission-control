// Pure AI Agent Sessions drawer state, watermarked snapshot-vs-live-stream
// reconciliation, idempotent `client_request_id` reconnect recovery,
// `effective_allowed_mutations` policy filtering, late `(turn_id, proposal_id)`
// verification attachment, and typed `ApplyAgentProposalReply` transitions
// (`UI-1`, `UI-2`). Pure — zero `extern "js"`, zero DOM, zero transport.

///|
/// Element ID of the Agent Sessions drawer heading for focus management.
pub let agent_drawer_heading_id : String = "mc-agent-drawer-heading"

///|
/// Element ID of the toolbar button toggling the Agent Sessions drawer.
pub let agent_drawer_toggle_id : String = "mc-agent-drawer-toggle"

///|
/// Element ID of the composer prompt textarea inside the Agent Sessions drawer.
pub let agent_composer_prompt_id : String = "mc-agent-composer-prompt"

///|
/// Active sub-view shown inside the Agent Sessions drawer.
#derive(Eq, Debug)
pub(all) enum AgentDrawerView {
  SessionListView
  ComposerView
  SessionTranscriptView(String)
}

///|
pub extend AgentDrawerView with Eq::{equal, not_equal}

///|
pub extend AgentDrawerView with @debug.Debug::{to_repr}

///|
/// Watermarked synchronization state for one session's snapshot vs. live
/// `agent_session_event` stream (`(session_id, read_generation)` gated).
#derive(Eq, Debug)
pub(all) enum AgentSessionSyncState {
  NotLoaded
  Syncing(
    read_generation~ : Int32,
    buffered_events~ : ReadOnlyArray[@app.AgentSessionEvent],
  )
  Synced(
    read_generation~ : Int32,
    applied_sequence~ : Int64,
    gap_refetch_attempted~ : Bool,
  )
  LoadFailed(read_generation~ : Int32, reason~ : String)
}

///|
pub extend AgentSessionSyncState with Eq::{equal, not_equal}

///|
pub extend AgentSessionSyncState with @debug.Debug::{to_repr}

///|
/// Client-side idempotent submission state for `start_agent_session` and
/// `send_agent_turn` across transport drops (`client_request_id`).
#derive(Eq, Debug)
pub(all) enum AgentSubmitState {
  SubmitIdle
  Submitting(
    client_request_id~ : String,
    is_start~ : Bool,
    session_id~ : String?,
    prior_session_ids~ : ReadOnlyArray[String],
    prior_turn_count~ : Int32,
  )
  PendingReconciliation(
    client_request_id~ : String,
    is_start~ : Bool,
    session_id~ : String?,
    prior_session_ids~ : ReadOnlyArray[String],
    prior_turn_count~ : Int32,
  )
  ReconciledMissing(
    client_request_id~ : String,
    is_start~ : Bool,
    session_id~ : String?,
    notice~ : String,
  )
}

///|
pub extend AgentSubmitState with Eq::{equal, not_equal}

///|
pub extend AgentSubmitState with @debug.Debug::{to_repr}

///|
/// State of an in-flight or completed single-file `apply_agent_proposal` call.
#derive(Eq, Debug)
pub(all) enum AgentApplyStatus {
  ApplyIdle
  ApplyInFlight(session_id~ : String, turn_id~ : String, proposal_id~ : String)
  ApplyNotice(reply~ : @app.ApplyAgentProposalReply)
}

///|
pub extend AgentApplyStatus with Eq::{equal, not_equal}

///|
pub extend AgentApplyStatus with @debug.Debug::{to_repr}

///|
/// Draft state for starting a new AI agent session from the composer.
#derive(Eq, Debug)
pub struct AgentComposerDraft {
  provider_id : String?
  action_id : String
  target : @app.AgentActionTargetDto?
  target_label : String?
  mutation_policy : @app.AgentMutationPolicyDto
  model : String
  prompt : String
  validation_error : String?
}

///|
pub extend AgentComposerDraft with Eq::{equal, not_equal}

///|
pub extend AgentComposerDraft with @debug.Debug::{to_repr}

///|
/// Constructs an empty default composer draft pinned to `general` and `ReadOnly`.
pub fn AgentComposerDraft::initial() -> AgentComposerDraft {
  {
    provider_id: None,
    action_id: "general",
    target: None,
    target_label: None,
    mutation_policy: ReadOnly,
    model: "",
    prompt: "",
    validation_error: None,
  }
}

///|
/// Cached projected transcript and watermark sync state for one agent session.
#derive(Eq, Debug)
pub struct AgentSessionRecord {
  summary : @app.AgentSessionSummaryDto
  turns : ReadOnlyArray[@app.AgentTurnViewDto]
  sync : AgentSessionSyncState
  expanded_tools : ReadOnlyArray[String]
}

///|
pub extend AgentSessionRecord with Eq::{equal, not_equal}

///|
pub extend AgentSessionRecord with @debug.Debug::{to_repr}

///|
/// Complete pure sub-state for the Mission Control Agent Sessions drawer.
#derive(Eq, Debug)
pub struct AgentsState {
  open : Bool
  return_focus_id : String?
  view : AgentDrawerView
  providers : ReadOnlyArray[@app.AgentProviderStatus]
  providers_loading : Bool
  providers_error : String?
  actions : ReadOnlyArray[@app.AgentActionDescriptorDto]
  sessions : ReadOnlyArray[@app.AgentSessionSummaryDto]
  sessions_loading : Bool
  sessions_error : String?
  selected_session_id : String?
  records : ReadOnlyArray[(String, AgentSessionRecord)]
  next_read_generation : Int32
  next_client_request_seq : Int32
  composer : AgentComposerDraft
  follow_up_prompt : String
  submit : AgentSubmitState
  apply_status : AgentApplyStatus
  cancel_in_flight : Bool
  notice : String?
}

///|
pub extend AgentsState with Eq::{equal, not_equal}

///|
pub extend AgentsState with @debug.Debug::{to_repr}

///|
/// Initial closed `AgentsState`.
pub fn AgentsState::initial() -> AgentsState {
  {
    open: false,
    return_focus_id: None,
    view: SessionListView,
    providers: [],
    providers_loading: false,
    providers_error: None,
    actions: [],
    sessions: [],
    sessions_loading: false,
    sessions_error: None,
    selected_session_id: None,
    records: [],
    next_read_generation: 1,
    next_client_request_seq: 1,
    composer: AgentComposerDraft::initial(),
    follow_up_prompt: "",
    submit: SubmitIdle,
    apply_status: ApplyIdle,
    cancel_in_flight: false,
    notice: None,
  }
}

///|
/// Looks up a provider status entry by ID.
pub fn AgentsState::provider_by_id(
  self : AgentsState,
  id : String,
) -> @app.AgentProviderStatus? {
  self.providers.iter().find_first(p => p.id == id)
}

///|
/// Returns the server-computed `effective_allowed_mutations` for `provider_id`
/// (NEVER `declared_capabilities.allowed_mutations`). Falls back to `[ReadOnly]`
/// when no provider is selected or available.
pub fn AgentsState::effective_policies_for(
  self : AgentsState,
  provider_id : String?,
) -> ReadOnlyArray[@app.AgentMutationPolicyDto] {
  match provider_id.bind(id => self.provider_by_id(id)) {
    Some(p) if p.availability is Available(..) &&
      !p.effective_allowed_mutations.is_empty() =>
      ReadOnlyArray::from_array(p.effective_allowed_mutations)
    _ => [ReadOnly]
  }
}

///|
/// Picks the best available default provider ID (`is_preferred` -> `is_default`
/// -> first `Available`).
pub fn pick_default_provider_id(
  providers : ReadOnlyArray[@app.AgentProviderStatus],
) -> String? {
  for p in providers {
    if p.availability is Available(..) && p.is_preferred {
      return Some(p.id)
    }
  }
  for p in providers {
    if p.availability is Available(..) && p.is_default {
      return Some(p.id)
    }
  }
  for p in providers {
    if p.availability is Available(..) {
      return Some(p.id)
    }
  }
  None
}

///|
/// Looks up a cached `AgentSessionRecord` by `session_id`.
pub fn AgentsState::record_of(
  self : AgentsState,
  session_id : String,
) -> AgentSessionRecord? {
  self.records
  .iter()
  .find_first(pair => pair.0 == session_id)
  .map(pair => pair.1)
}

///|
/// Replaces or inserts `record` for `session_id` in `self.records`.
fn AgentsState::with_record(
  self : AgentsState,
  session_id : String,
  record : AgentSessionRecord,
) -> AgentsState {
  let next : Array[(String, AgentSessionRecord)] = []
  let mut replaced = false
  for pair in self.records {
    if pair.0 == session_id {
      next.push((session_id, record))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((session_id, record))
  }
  { ..self, records: ReadOnlyArray::from_array(next), }
}

///|
/// Replaces or prepends `summary` in `self.sessions`.
fn AgentsState::upsert_session_summary(
  self : AgentsState,
  summary : @app.AgentSessionSummaryDto,
) -> AgentsState {
  let next : Array[@app.AgentSessionSummaryDto] = []
  let mut replaced = false
  for s in self.sessions {
    if s.session_id == summary.session_id {
      next.push(summary)
      replaced = true
    } else {
      next.push(s)
    }
  }
  if !replaced {
    let prepended : Array[@app.AgentSessionSummaryDto] = [summary]
    for s in next {
      prepended.push(s)
    }
    return { ..self, sessions: ReadOnlyArray::from_array(prepended), }
  }
  { ..self, sessions: ReadOnlyArray::from_array(next), }
}

///|
/// Updates `composer.provider_id` and resets `composer.mutation_policy` to
/// `ReadOnly` whenever the newly chosen provider's `effective_allowed_mutations`
/// excludes the prior policy selection.
pub fn AgentsState::select_provider(
  self : AgentsState,
  provider_id : String,
) -> AgentsState {
  let allowed = self.effective_policies_for(Some(provider_id))
  let next_policy : @app.AgentMutationPolicyDto = if allowed.contains(
      self.composer.mutation_policy,
    ) {
    self.composer.mutation_policy
  } else {
    ReadOnly
  }
  {
    ..self,
    composer: {
      ..self.composer,
      provider_id: Some(provider_id),
      mutation_policy: next_policy,
      validation_error: None,
    },
  }
}

///|
/// Updates `composer.mutation_policy` only if allowed by the currently selected
/// provider's `effective_allowed_mutations`.
pub fn AgentsState::select_mutation_policy(
  self : AgentsState,
  policy : @app.AgentMutationPolicyDto,
) -> AgentsState {
  let allowed = self.effective_policies_for(self.composer.provider_id)
  if !allowed.contains(policy) {
    return {
      ..self,
      composer: {
        ..self.composer,
        mutation_policy: ReadOnly,
        validation_error: Some(
          "Selected mutation policy is not allowed by the current provider's effective policy ceiling.",
        ),
      },
    }
  }
  {
    ..self,
    composer: {
      ..self.composer,
      mutation_policy: policy,
      validation_error: None,
    },
  }
}

///|
/// Applies an updated provider list from `list_agent_providers`, keeping a
/// valid selected provider or selecting the preferred/default available one,
/// and enforcing `effective_allowed_mutations` on the current draft policy.
pub fn AgentsState::with_providers(
  self : AgentsState,
  providers : ReadOnlyArray[@app.AgentProviderStatus],
) -> AgentsState {
  let current_valid = match self.composer.provider_id {
    Some(id) =>
      providers.iter().any(p => p.id == id && p.availability is Available(..))
    None => false
  }
  let chosen_id = if current_valid {
    self.composer.provider_id
  } else {
    pick_default_provider_id(providers)
  }
  let next = {
    ..self,
    providers,
    providers_loading: false,
    providers_error: None,
  }
  let allowed = next.effective_policies_for(chosen_id)
  let next_policy : @app.AgentMutationPolicyDto = if allowed.contains(
      next.composer.mutation_policy,
    ) {
    next.composer.mutation_policy
  } else {
    ReadOnly
  }
  {
    ..next,
    composer: {
      ..next.composer,
      provider_id: chosen_id,
      mutation_policy: next_policy,
    },
  }
}

///|
/// Prepares a watermarked `read_agent_session` transition for `session_id`,
/// incrementing `next_read_generation` and entering `Syncing(gen, [])`.
pub fn AgentsState::begin_session_read(
  self : AgentsState,
  session_id : String,
  initial_buffered~ : ArrayView[@app.AgentSessionEvent] = [],
) -> (AgentsState, Int32) {
  let gen = self.next_read_generation
  let base_record : AgentSessionRecord = match self.record_of(session_id) {
    Some(existing) =>
      {
        ..existing,
        sync: Syncing(
          read_generation=gen,
          buffered_events=ReadOnlyArray::from_array(initial_buffered.to_owned()),
        ),
      }
    None => {
      let summary : @app.AgentSessionSummaryDto = match
        self.sessions.iter().find_first(s => s.session_id == session_id) {
        Some(s) => s
        None =>
          {
            session_id,
            provider_id: "",
            status: Uninitialized,
            mutation_policy: ReadOnly,
            action_id: "general",
            workspace_id: "",
            turn_count: 0,
            active_turn_id: None,
            external_handle: None,
            total_usage: @app.AgentUsageDto::zero(),
            last_committed_sequence: 0L,
          }
      }
      {
        summary,
        turns: [],
        sync: Syncing(
          read_generation=gen,
          buffered_events=ReadOnlyArray::from_array(initial_buffered.to_owned()),
        ),
        expanded_tools: [],
      }
    }
  }
  let next = {
    ..self,
    selected_session_id: Some(session_id),
    view: SessionTranscriptView(session_id),
    next_read_generation: gen + 1,
  }.with_record(session_id, base_record)
  (next, gen)
}

///|
fn empty_turn_view(turn_id : String, prompt : String) -> @app.AgentTurnViewDto {
  {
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
    verification: None,
  }
}

///|
fn update_turn_in_list(
  turns : ReadOnlyArray[@app.AgentTurnViewDto],
  turn_id : String,
  update_fn : (@app.AgentTurnViewDto) -> @app.AgentTurnViewDto,
  create_if_missing~ : @app.AgentTurnViewDto? = None,
) -> ReadOnlyArray[@app.AgentTurnViewDto] {
  let out : Array[@app.AgentTurnViewDto] = []
  let mut found = false
  for t in turns {
    if t.turn_id == turn_id {
      out.push(update_fn(t))
      found = true
    } else {
      out.push(t)
    }
  }
  if !found {
    if create_if_missing is Some(new_turn) {
      out.push(update_fn(new_turn))
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn update_proposal_admission(
  proposals : Array[@app.AgentProposalDto],
  proposal_id : String,
  next_admission : @app.ProposalAdmissionStateDto,
) -> Array[@app.AgentProposalDto] {
  proposals.map(p => {
    if p.proposal_id == proposal_id {
      { ..p, admission: next_admission, }
    } else {
      p
    }
  })
}

///|
/// Applies one validated, in-order `AgentSessionEvent` to a cached
/// `AgentSessionRecord`, coalescing consecutive streamed text/reasoning deltas
/// and routing late `(turn_id, proposal_id)` verification/apply events strictly
/// to their owning turn even if a newer turn has already started.
fn apply_event_to_record(
  record : AgentSessionRecord,
  ev : @app.AgentSessionEvent,
) -> AgentSessionRecord {
  let mut summary = {
    ..record.summary,
    last_committed_sequence: if ev.sequence >
      record.summary.last_committed_sequence {
      ev.sequence
    } else {
      record.summary.last_committed_sequence
    },
  }
  let mut turns = record.turns
  match ev.payload {
    SessionStarted(provider_id~, mutation_policy~, action_id~, workspace_id~) =>
      summary = {
        ..summary,
        provider_id,
        mutation_policy,
        action_id,
        workspace_id,
        status: Ready,
      }
    TurnSubmitted(turn_id~, prompt~) => {
      let already_present = turns.iter().any(t => t.turn_id == turn_id)
      if !already_present {
        turns = update_turn_in_list(
          turns,
          turn_id,
          t => t,
          create_if_missing=Some(empty_turn_view(turn_id, prompt)),
        )
        summary = {
          ..summary,
          status: Running,
          active_turn_id: Some(turn_id),
          turn_count: summary.turn_count + 1,
        }
      } else {
        summary = { ..summary, status: Running, active_turn_id: Some(turn_id), }
      }
    }
    TextDelta(turn_id~, text~) =>
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, streamed_text: t.streamed_text + text, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
    ReasoningDelta(turn_id~, text~) =>
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, reasoning_text: t.reasoning_text + text, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
    ToolActivity(turn_id~, name~, status~, detail~) =>
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => {
          let next_acts = t.tool_activities.copy()
          next_acts.push({ name, status, detail, })
          { ..t, tool_activities: next_acts, }
        },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
    ExternalHandleCaptured(handle~, ..) =>
      summary = { ..summary, external_handle: Some(handle), }
    WorktreeBound(..) => ()
    TurnCompleted(turn_id~, answer~, structured_output~, usage~) => {
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, status: Completed, answer, structured_output, usage, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
      if summary.active_turn_id == Some(turn_id) ||
        summary.active_turn_id is None {
        summary = { ..summary, status: Ready, active_turn_id: None, }
      }
    }
    TurnFailed(turn_id~, reason~, usage~) => {
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, status: Failed(reason~), usage, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
      if summary.active_turn_id == Some(turn_id) ||
        summary.active_turn_id is None {
        summary = { ..summary, status: Failed, active_turn_id: None, }
      }
    }
    CancelRequested(..) => summary = { ..summary, status: Cancelling, }
    TurnCancelled(turn_id~, usage~) => {
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, status: Cancelled, usage, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
      if summary.active_turn_id == Some(turn_id) ||
        summary.active_turn_id is None {
        summary = { ..summary, status: Ready, active_turn_id: None, }
      }
    }
    TurnInterrupted(turn_id~, reason~, usage~) => {
      turns = update_turn_in_list(
        turns,
        turn_id,
        t => { ..t, status: Interrupted(reason~), usage, },
        create_if_missing=Some(empty_turn_view(turn_id, "")),
      )
      if summary.active_turn_id == Some(turn_id) ||
        summary.active_turn_id is None {
        summary = { ..summary, status: Ready, active_turn_id: None, }
      }
    }
    ProposalRecorded(turn_id~, proposal~) =>
      turns = update_turn_in_list(turns, turn_id, t => {
        let already = t.proposals
          .iter()
          .any(p => p.proposal_id == proposal.proposal_id)
        if already {
          t
        } else {
          let next_props = t.proposals.copy()
          next_props.push(proposal)
          { ..t, proposals: next_props, }
        }
      })
    VerificationAttached(turn_id~, proposal_id~, report~, admission~) =>
      // Attaches strictly to owning `(turn_id, proposal_id)` even if a newer
      // turn has already started!
      turns = update_turn_in_list(turns, turn_id, t => {
        let next_props = match (proposal_id, admission) {
          (Some(pid), Some(adm)) =>
            update_proposal_admission(t.proposals, pid, adm)
          _ => t.proposals
        }
        { ..t, verification: Some(report), proposals: next_props, }
      })
    ProposalApplyStarted(turn_id~, proposal_id~, ..) =>
      turns = update_turn_in_list(turns, turn_id, t => {
        ..t,
        proposals: update_proposal_admission(t.proposals, proposal_id, Applying),
      })
    ProposalApplied(turn_id~, proposal_id~, ..) =>
      turns = update_turn_in_list(turns, turn_id, t => {
        ..t,
        proposals: update_proposal_admission(t.proposals, proposal_id, Applied),
      })
    SessionClosed =>
      summary = { ..summary, status: Closed, active_turn_id: None, }
  }
  { ..record, summary, turns, }
}

///|
/// Reconciles a `read_agent_session` reply gated on `(session_id, read_generation)`:
/// - Obsolete replies whose `(session_id, read_generation)` do not match the
///   currently selected session and active sync generation are discarded.
/// - Matching replies replace the projected turns with `detail`, set
///   `applied_sequence = detail.last_committed_sequence`, sort buffered live
///   events by ascending `sequence`, skip every event with
///   `sequence <= applied_sequence`, and apply strictly newer buffered events.
pub fn AgentsState::receive_session_detail(
  self : AgentsState,
  session_id : String,
  read_generation : Int32,
  detail : @app.AgentSessionDetailDto,
) -> AgentsState {
  guard self.selected_session_id == Some(session_id) else { return self }
  guard self.record_of(session_id) is Some(existing) else { return self }
  guard existing.sync is Syncing(read_generation=expected_gen, buffered_events~) &&
    expected_gen == read_generation else {
    return self
  }
  let mut record : AgentSessionRecord = {
    summary: detail.summary,
    turns: ReadOnlyArray::from_array(detail.turns),
    sync: Synced(
      read_generation~,
      applied_sequence=detail.last_committed_sequence,
      gap_refetch_attempted=false,
    ),
    expanded_tools: existing.expanded_tools,
  }
  let mut applied_seq = detail.last_committed_sequence
  // Sort buffered live events in ascending sequence order and deduplicate against watermark.
  let sorted = buffered_events.iter().collect()
  sorted.sort_by((a, b) => a.sequence.compare(b.sequence))
  for ev in sorted {
    if ev.sequence <= applied_seq {
      continue
    }
    record = apply_event_to_record(record, ev)
    applied_seq = ev.sequence
  }
  record = {
    ..record,
    sync: Synced(
      read_generation~,
      applied_sequence=applied_seq,
      gap_refetch_attempted=false,
    ),
  }
  let mut next = self
    .with_record(session_id, record)
    .upsert_session_summary(record.summary)
  // Reconcile PendingReconciliation for a send_agent_turn on this session if the turn landed.
  match next.submit {
    PendingReconciliation(
      client_request_id~,
      is_start=false,
      session_id=Some(pending_sid),
      prior_turn_count~,
      ..
    ) if pending_sid == session_id =>
      if record.summary.status is Running ||
        record.turns.length() > prior_turn_count ||
        record.summary.last_committed_sequence >
        existing.summary.last_committed_sequence {
        next = { ..next, submit: SubmitIdle, follow_up_prompt: "", }
      } else {
        next = {
          ..next,
          submit: ReconciledMissing(
            client_request_id~,
            is_start=false,
            session_id=Some(session_id),
            notice="Connection dropped before your follow-up turn was confirmed. Retry safely with the same request ID.",
          ),
        }
      }
    _ => ()
  }
  next
}

///|
/// Updates the sessions list and reconciles any `PendingReconciliation` for
/// `start_agent_session` against the newly fetched sessions.
/// Returns `(next_state, matched_new_session_id)`.
pub fn AgentsState::with_sessions(
  self : AgentsState,
  sessions : ReadOnlyArray[@app.AgentSessionSummaryDto],
) -> (AgentsState, String?) {
  let base = {
    ..self,
    sessions,
    sessions_loading: false,
    sessions_error: None,
  }
  match base.submit {
    PendingReconciliation(
      client_request_id~,
      is_start=true,
      prior_session_ids~,
      ..
    ) => {
      let newly_found = sessions
        .iter()
        .find_first(s => {
          !prior_session_ids.contains(s.session_id) &&
          s.action_id == base.composer.action_id
        })
      match newly_found {
        Some(created) =>
          (
            {
              ..base,
              submit: SubmitIdle,
              composer: { ..base.composer, prompt: "", validation_error: None, },
            },
            Some(created.session_id),
          )
        None =>
          (
            {
              ..base,
              submit: ReconciledMissing(
                client_request_id~,
                is_start=true,
                session_id=None,
                notice="Connection dropped before the new session was confirmed. Retry safely with the same request ID.",
              ),
            },
            None,
          )
      }
    }
    _ => (base, None)
  }
}

///|
/// Allocates a deterministic client-side idempotency key (`client_request_id`)
/// for `start_agent_session` or `send_agent_turn`.
pub fn AgentsState::allocate_client_request_id(
  self : AgentsState,
) -> (AgentsState, String) {
  let seq = self.next_client_request_seq
  ({ ..self, next_client_request_seq: seq + 1, }, "mc-web-req-\{seq}")
}

///|
/// Idempotently opens the Agent Sessions drawer. When already open, keeps the
/// current view and selected session intact.
pub fn AgentsState::open_drawer(
  self : AgentsState,
  return_focus_id~ : String?,
) -> AgentsState {
  if self.open {
    self
  } else {
    {
      ..self,
      open: true,
      return_focus_id: match return_focus_id {
        Some(id) => Some(id)
        None => self.return_focus_id
      },
    }
  }
}

///|
/// Opens the Agent Sessions drawer directly in `ComposerView`, pre-bound to
/// `(action_id, target, target_label)`.
pub fn AgentsState::open_composer(
  self : AgentsState,
  action_id~ : String,
  target~ : @app.AgentActionTargetDto?,
  target_label~ : String?,
  prompt~ : String = "",
  return_focus_id~ : String?,
) -> AgentsState {
  let allowed = self.effective_policies_for(self.composer.provider_id)
  let next_policy : @app.AgentMutationPolicyDto = if allowed.contains(
      self.composer.mutation_policy,
    ) {
    self.composer.mutation_policy
  } else {
    ReadOnly
  }
  {
    ..self,
    open: true,
    return_focus_id: if self.open {
      self.return_focus_id
    } else {
      return_focus_id
    },
    view: ComposerView,
    composer: {
      ..self.composer,
      action_id,
      target,
      target_label,
      mutation_policy: next_policy,
      prompt: if prompt.is_empty() {
        self.composer.prompt
      } else {
        prompt
      },
      validation_error: None,
    },
    notice: None,
  }
}

///|
/// Closes the Agent Sessions drawer and returns any saved focus restoration ID.
pub fn AgentsState::close_drawer(self : AgentsState) -> (AgentsState, String?) {
  ({ ..self, open: false, return_focus_id: None, }, self.return_focus_id)
}

///|
/// Returns the currently selected `AgentSessionRecord`, if loaded.
pub fn AgentsState::active_record(self : AgentsState) -> AgentSessionRecord? {
  self.selected_session_id.bind(sid => self.record_of(sid))
}

///|
/// Pre-fills the follow-up composer with a non-fatal rebase prompt after a
/// `StaleConflict` apply reply.
pub fn AgentsState::prepare_rebase_prompt(
  self : AgentsState,
  target_path~ : String,
) -> AgentsState {
  {
    ..self,
    follow_up_prompt: "Rebase the previous proposal for \{target_path} onto the latest file content on disk and emit an updated proposal.",
    notice: Some("Prepared rebase follow-up prompt for \{target_path}."),
  }
}

///|
/// Reconciles one live `agent_session_event` push from SignalR.
///
/// Returns `(next_state, catchup_read)` where `catchup_read` is `Some((sid, gen))`
/// when a sequence gap (`ev.sequence > applied_sequence + 1`) requires one
/// bounded catch-up `read_agent_session`.
pub fn AgentsState::receive_live_event(
  self : AgentsState,
  ev : @app.AgentSessionEvent,
) -> (AgentsState, (String, Int32)?) {
  let sid = ev.session_id
  match self.record_of(sid) {
    None => {
      // Background session summary update only (keep sessions list fresh).
      let next = match
        self.sessions.iter().find_first(s => s.session_id == sid) {
        Some(existing_sum) if ev.sequence > existing_sum.last_committed_sequence => {
          let updated_rec = apply_event_to_record(
            {
              summary: existing_sum,
              turns: [],
              sync: NotLoaded,
              expanded_tools: [],
            },
            ev,
          )
          self.upsert_session_summary(updated_rec.summary)
        }
        _ => self
      }
      (next, None)
    }
    Some(record) =>
      match record.sync {
        Syncing(read_generation~, buffered_events~) => {
          // Buffer live events while snapshot read is in flight (deduplicating exact sequence).
          let already = buffered_events
            .iter()
            .any(b => b.sequence == ev.sequence)
          if already {
            return (self, None)
          }
          let next_buf = buffered_events.iter().collect()
          next_buf.push(ev)
          let updated = {
            ..record,
            sync: Syncing(
              read_generation~,
              buffered_events=ReadOnlyArray::from_array(next_buf),
            ),
          }
          (self.with_record(sid, updated), None)
        }
        Synced(read_generation~, applied_sequence~, gap_refetch_attempted~) => {
          if ev.sequence <= applied_sequence {
            return (self, None)
          }
          if ev.sequence > applied_sequence + 1L && !gap_refetch_attempted {
            // Bounded single catch-up snapshot fetch on sequence gap!
            let (syncing_state, gen) = self.begin_session_read(sid, initial_buffered=[
              ev,
            ])
            return (syncing_state, Some((sid, gen)))
          }
          let updated_rec = apply_event_to_record(record, ev)
          let final_rec = {
            ..updated_rec,
            sync: Synced(
              read_generation~,
              applied_sequence=ev.sequence,
              gap_refetch_attempted~,
            ),
          }
          let next = self
            .with_record(sid, final_rec)
            .upsert_session_summary(final_rec.summary)
          (next, None)
        }
        NotLoaded | LoadFailed(..) => (self, None)
      }
  }
}

///|
/// Marks an active `Submitting` RPC as `PendingReconciliation(client_request_id)`
/// when the transport drops before a reply arrives, preventing duplicate launches.
pub fn AgentsState::on_transport_dropped(self : AgentsState) -> AgentsState {
  let next_submit : AgentSubmitState = match self.submit {
    Submitting(
      client_request_id~,
      is_start~,
      session_id~,
      prior_session_ids~,
      prior_turn_count~,
    ) =>
      PendingReconciliation(
        client_request_id~,
        is_start~,
        session_id~,
        prior_session_ids~,
        prior_turn_count~,
      )
    other => other
  }
  {
    ..self,
    providers_loading: false,
    sessions_loading: false,
    cancel_in_flight: false,
    submit: next_submit,
  }
}

///|
/// Applies a typed `ApplyAgentProposalReply`, updating local proposal state on
/// `Applied` / `AlreadyApplied` and surfacing non-fatal recovery guidance on
/// `StaleConflict` or refusal variants.
pub fn AgentsState::receive_apply_reply(
  self : AgentsState,
  reply : @app.ApplyAgentProposalReply,
) -> AgentsState {
  let mut next = { ..self, apply_status: ApplyNotice(reply~), }
  match reply {
    Applied(session_id~, turn_id~, proposal_id~, ..) =>
      if next.record_of(session_id) is Some(rec) {
        let next_turns = update_turn_in_list(rec.turns, turn_id, t => {
          ..t,
          proposals: update_proposal_admission(
            t.proposals,
            proposal_id,
            Applied,
          ),
        })
        next = next.with_record(session_id, { ..rec, turns: next_turns, })
      }
    AlreadyApplied(proposal_id~, ..) =>
      if next.selected_session_id is Some(sid) &&
        next.record_of(sid) is Some(rec) {
        let next_turns = rec.turns
          .iter()
          .map(t => {
            ..t,
            proposals: update_proposal_admission(
              t.proposals,
              proposal_id,
              Applied,
            ),
          })
          .collect()
        next = next.with_record(sid, {
          ..rec,
          turns: ReadOnlyArray::from_array(next_turns),
        })
      }
    StaleConflict(..)
    | BlockedByVerification(..)
    | NotFound(..)
    | OutOfScope(..)
    | ApplyFailed(..) => ()
  }
  next
}

///|
/// Toggles expanded/collapsed tool & reasoning details for `turn_id` in
/// `session_id` (collapsed by default).
pub fn AgentsState::toggle_turn_tools(
  self : AgentsState,
  session_id : String,
  turn_id : String,
) -> AgentsState {
  guard self.record_of(session_id) is Some(rec) else { return self }
  let exists = rec.expanded_tools.contains(turn_id)
  let next_expanded : Array[String] = if exists {
    rec.expanded_tools.iter().filter(id => id != turn_id).collect()
  } else {
    let arr = rec.expanded_tools.iter().collect()
    arr.push(turn_id)
    arr
  }
  self.with_record(session_id, {
    ..rec,
    expanded_tools: ReadOnlyArray::from_array(next_expanded),
  })
}

///|
/// Resolves a writable in-tree workspace-relative path for a Knowledge Base
/// document, returning `None` for mounted external bundles or read-only sources.
pub fn kb_document_writable_path(
  kb : @app.WorkspaceKnowledge,
  doc : @app.WireKnowledgeDocument,
) -> String? {
  guard kb.bundles.iter().find_first(b => b.source.id == doc.bundle_id)
    is Some(bundle) else {
    return None
  }
  guard bundle.source.container is Workspace &&
    bundle.source.access is ReadWrite else {
    return None
  }
  let mut rest = doc.bundle_path[:]
  while rest.has_prefix("/") {
    rest = rest[1:]
  }
  guard !rest.is_empty() else { return None }
  let path = match bundle.source.location {
    Root => rest.to_owned()
    Subpath(folder) => "\{folder}/\{rest}"
  }
  Some(path)
}

///|
/// Resolves the editable workspace-relative path of a `WirePolicy` when it is
/// an editable workspace rule pack or standalone Rego policy, returning `None`
/// for built-in rule sets, gates, profiles, and read-only configuration layers.
pub fn editable_rule_pack_path(policy : @app.WirePolicy) -> String? {
  guard policy.kind is (RulePack | RegoPolicy) else { return None }
  match policy.files.bind(files => files.get(0)) {
    Some(path) if !path.trim().is_empty() => Some(path)
    _ =>
      match policy.file {
        Some(TooLarge(path~, ..)) | Some(Unreadable(path~, ..)) if !path
          .trim()
          .is_empty() => Some(path)
        _ =>
          if !policy.name.trim().is_empty() {
            Some(policy.name)
          } else {
            None
          }
      }
  }
}

///|
/// Returns the active workspace ID string for agent RPCs, if a workspace is open.
pub fn Model::active_agent_workspace_id(self : Model) -> String? {
  self.active_workspace_value().map(ws => ws.id.to_string())
}

///|
/// Resolves the supported editable contextual target for the currently active
/// view when invoking `Enlist Agent` from the Command Palette. Falls back to
/// `("general", Some(WorkspaceTarget(..)), None)` whenever the active view has
/// a read-only/mounted document, built-in rule set, or no editable target.
pub fn Model::active_contextual_enlist_target(
  self : Model,
) -> (String, @app.AgentActionTargetDto?, String?) {
  guard self.active_workspace_value() is Some(ws) else {
    return ("general", None, None)
  }
  let ws_id = ws.id.to_string()
  match self.perspective {
    Review =>
      if self.review_surface is ReviewReader &&
        self.intent_load(ws.id) is Ready(intent) {
        match self.open_review_document(intent) {
          Some(doc) if !doc.path.trim().is_empty() =>
            (
              "author-document",
              Some(DocumentPath(workspace_id=ws_id, path=doc.path)),
              Some(doc.title),
            )
          _ => ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
        }
      } else {
        ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
      }
    Knowledge =>
      match self.knowledge_view {
        Dictionary =>
          (
            "author-data-dictionary",
            Some(
              DictionaryTarget(
                workspace_id=ws_id,
                graph_id=self.selected_live_dict_graph,
              ),
            ),
            Some("Data Dictionary"),
          )
        KnowledgeBase =>
          if self.kb_surface is KbReader &&
            self.knowledge_load(ws.id) is Ready(kb) {
            match
              self
              .open_kb_document(kb)
              .bind(doc => {
                kb_document_writable_path(kb, doc).map(path => (doc, path))
              }) {
              Some((doc, path)) =>
                (
                  "author-document",
                  Some(DocumentPath(workspace_id=ws_id, path~)),
                  Some(doc.title),
                )
              None =>
                ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
            }
          } else {
            ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
          }
        Rules =>
          match
            self
            .known_rule_plan()
            .bind(plan => selected_policy_entry(plan, self.rule_plans.policy)) {
            Some(policy) =>
              match editable_rule_pack_path(policy) {
                Some(pack_path) =>
                  (
                    "author-rego-rule",
                    Some(RulePackTarget(workspace_id=ws_id, pack_path~)),
                    Some(policy.name),
                  )
                None =>
                  ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
              }
            None => ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
          }
      }
    Plan | Build => ("general", Some(WorkspaceTarget(workspace_id=ws_id)), None)
  }
}

///|
/// Requests fresh agent provider, authoring action, and session lists when connected.
fn Model::ensure_agent_catalog(
  self : Model,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let workspace_id = self.active_agent_workspace_id()
  let effects : Array[Effect] = []
  let mut agents = self.agents
  if force || (agents.providers.is_empty() && !agents.providers_loading) {
    agents = { ..agents, providers_loading: true, providers_error: None, }
    effects.push(Call(ListAgentProviders({ workspace_id, })))
  }
  if force || agents.actions.is_empty() {
    effects.push(Call(ListAgentActions({ workspace_id, })))
  }
  if force || (agents.sessions.is_empty() && !agents.sessions_loading) {
    agents = { ..agents, sessions_loading: true, sessions_error: None, }
    effects.push(Call(ListAgentSessions({ workspace_id, })))
  }
  ({ ..self, agents, }, effects)
}

///|
/// Idempotently opens and focuses the Agent Sessions drawer.
fn Model::open_agent_sessions(
  self : Model,
  return_focus_id~ : String?,
) -> (Model, Array[Effect]) {
  let already_open = self.agents.open
  let next_agents = self.agents.open_drawer(return_focus_id~)
  let base = { ..self, agents: next_agents, sidebar_hover: None, }
  let (next, catalog_effects) = base.ensure_agent_catalog(force=!already_open)
  (next, [..catalog_effects, Focus(AgentDrawerHeading)])
}

///|
/// Opens the Agent Sessions drawer in composer mode pre-bound to a target.
fn Model::open_agent_composer(
  self : Model,
  action_id~ : String,
  target~ : @app.AgentActionTargetDto?,
  target_label~ : String?,
  prompt~ : String = "",
  return_focus_id~ : String?,
) -> (Model, Array[Effect]) {
  let was_open = self.agents.open
  let next_agents = self.agents.open_composer(
    action_id~,
    target~,
    target_label~,
    prompt~,
    return_focus_id~,
  )
  let base = { ..self, agents: next_agents, sidebar_hover: None, }
  let (next, catalog_effects) = base.ensure_agent_catalog(force=!was_open)
  (next, [..catalog_effects, Focus(AgentComposerPrompt)])
}

///|
/// Toggles the Agent Sessions drawer from the workspace chrome button.
fn Model::toggle_agent_drawer(self : Model) -> (Model, Array[Effect]) {
  if self.agents.open {
    self.close_agent_drawer()
  } else {
    self.open_agent_sessions(return_focus_id=Some(agent_drawer_toggle_id))
  }
}

///|
/// Closes the Agent Sessions drawer and restores focus to the invoking control.
fn Model::close_agent_drawer(self : Model) -> (Model, Array[Effect]) {
  guard self.agents.open else { return (self, []) }
  let (next_agents, return_id) = self.agents.close_drawer()
  let focus_effect : Effect = match return_id {
    Some(id) if !id.is_empty() => FocusElementId(id)
    _ => KeepFocus
  }
  ({ ..self, agents: next_agents, }, [focus_effect])
}

///|
/// Validates provider availability & `effective_allowed_mutations`, guards
/// against duplicate submissions, and emits `StartAgentSession` with a
/// deterministic `client_request_id`.
fn Model::submit_agent_start(
  self : Model,
  reuse_request_id~ : String? = None,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else {
    return (
      {
        ..self,
        agents: {
          ..self.agents,
          composer: {
            ..self.agents.composer,
            validation_error: Some("Mission Control is disconnected."),
          },
        },
      },
      [],
    )
  }
  guard !(self.agents.submit is (Submitting(..) | PendingReconciliation(..))) else {
    return (self, [])
  }
  guard self.active_agent_workspace_id() is Some(workspace_id) else {
    return (
      {
        ..self,
        agents: {
          ..self.agents,
          composer: {
            ..self.agents.composer,
            validation_error: Some(
              "Open a workspace before starting a session.",
            ),
          },
        },
      },
      [],
    )
  }
  let draft = self.agents.composer
  let prompt = draft.prompt.trim().to_owned()
  guard !prompt.is_empty() else {
    return (
      {
        ..self,
        agents: {
          ..self.agents,
          composer: {
            ..draft,
            validation_error: Some("Enter a prompt for the agent."),
          },
        },
      },
      [],
    )
  }
  // Re-check provider availability and effective_allowed_mutations at submit time!
  let selected_provider = draft.provider_id.bind(id => {
    self.agents.provider_by_id(id)
  })
  match selected_provider {
    Some(p) =>
      if !(p.availability is Available(..)) {
        return (
          {
            ..self,
            agents: {
              ..self.agents,
              composer: {
                ..draft,
                validation_error: Some(
                  "Provider \{p.display_name} is not currently available.",
                ),
              },
            },
          },
          [],
        )
      } else if !p.effective_allowed_mutations.contains(draft.mutation_policy) {
        return (
          {
            ..self,
            agents: {
              ..self.agents,
              composer: {
                ..draft,
                mutation_policy: ReadOnly,
                validation_error: Some(
                  "Selected mutation policy exceeds \{p.display_name}'s effective allowed mutations; reset to ReadOnly.",
                ),
              },
            },
          },
          [],
        )
      }
    None =>
      return (
        {
          ..self,
          agents: {
            ..self.agents,
            composer: {
              ..draft,
              validation_error: Some("Select an available agent provider."),
            },
          },
        },
        [],
      )
  }
  let (agents_with_id, client_request_id) = match reuse_request_id {
    Some(existing) => (self.agents, existing)
    None => self.agents.allocate_client_request_id()
  }
  let prior_session_ids = ReadOnlyArray::from_array(
    agents_with_id.sessions.iter().map(s => s.session_id).collect(),
  )
  let model_opt : String? = {
    let trimmed = draft.model.trim().to_owned()
    if trimmed.is_empty() {
      None
    } else {
      Some(trimmed)
    }
  }
  let target : @app.AgentActionTargetDto? = match draft.target {
    Some(t) => Some(t)
    None => Some(WorkspaceTarget(workspace_id~))
  }
  let req : @app.StartAgentSessionRequest = {
    provider_id: draft.provider_id,
    workspace_id,
    prompt,
    mutation_policy: Some(draft.mutation_policy),
    model: model_opt,
    client_request_id: Some(client_request_id),
    action: Some(draft.action_id),
    target,
  }
  let next_agents : AgentsState = {
    ..agents_with_id,
    composer: { ..draft, validation_error: None, },
    submit: Submitting(
      client_request_id~,
      is_start=true,
      session_id=None,
      prior_session_ids~,
      prior_turn_count=0,
    ),
    notice: None,
  }
  (
    { ..self, agents: next_agents, },
    [Call(StartAgentSession(client_request_id, req))],
  )
}

///|
/// Submits a follow-up turn to an existing durable session with idempotent
/// `client_request_id` tracking.
fn Model::submit_agent_turn(
  self : Model,
  session_id : String,
  reuse_request_id~ : String? = None,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  guard !(self.agents.submit is (Submitting(..) | PendingReconciliation(..))) else {
    return (self, [])
  }
  let prompt = self.agents.follow_up_prompt.trim().to_owned()
  guard !prompt.is_empty() else { return (self, []) }
  let (agents_with_id, client_request_id) = match reuse_request_id {
    Some(existing) => (self.agents, existing)
    None => self.agents.allocate_client_request_id()
  }
  let prior_turn_count : Int32 = match agents_with_id.record_of(session_id) {
    Some(rec) => rec.turns.length()
    None => 0
  }
  let req : @app.SendAgentTurnRequest = {
    session_id,
    prompt,
    client_request_id: Some(client_request_id),
  }
  let next_agents : AgentsState = {
    ..agents_with_id,
    submit: Submitting(
      client_request_id~,
      is_start=false,
      session_id=Some(session_id),
      prior_session_ids=[],
      prior_turn_count~,
    ),
    notice: None,
  }
  (
    { ..self, agents: next_agents, },
    [Call(SendAgentTurn(client_request_id, req))],
  )
}

///|
/// Handles a typed `ApplyAgentProposalReply`, updating local proposal state and
/// — on `Applied` — invalidating every cached `read_rule_plan` scope (both
/// `PolicyRoot` and all bundle scopes) as well as document text, resource views,
/// scorecards, and workspace sources so UI projections refresh immediately.
fn Model::handle_agent_proposal_applied(
  self : Model,
  reply : @app.ApplyAgentProposalReply,
) -> (Model, Array[Effect]) {
  let next_agents = self.agents.receive_apply_reply(reply)
  let base = { ..self, agents: next_agents, }
  match reply {
    Applied(session_id~, ..) => {
      let ws_id_opt : @app.WorkspaceId? = match
        base.agents
        .record_of(session_id)
        .map(r => r.summary.workspace_id)
        .bind(raw => Some(@app.WorkspaceId(raw)) catch { _ => None }) {
        Some(id) => Some(id)
        None => base.active_workspace_ref().map(r => r.workspace)
      }
      match ws_id_opt {
        Some(ws_id) => {
          let rule_plans = base.rule_plans.invalidate_workspace(ws_id)
          let comments = base.comments.without_texts((key, _) => {
            key.workspace == ws_id
          })
          let resource_views = {
            ..base.resource_views.without_loads((key, _) => {
              key.workspace == ws_id
            }),
            retried_key: match base.resource_views.retried_key {
              Some(k) if k.workspace == ws_id => None
              other => other
            },
          }
          let scorecards = base.scorecards.without_workspace(ws_id)
          let invalidated = {
            ..base,
            rule_plans,
            comments,
            resource_views,
            scorecards,
          }
          match invalidated.active_workspace_ref() {
            Some(ws_ref) if ws_ref.workspace == ws_id =>
              invalidated.ensure_sources(
                ws_ref.project,
                ws_ref.workspace,
                force=true,
              )
            _ => (invalidated, [])
          }
        }
        None => (base, [])
      }
    }
    StaleConflict(..)
    | BlockedByVerification(..)
    | AlreadyApplied(..)
    | NotFound(..)
    | OutOfScope(..)
    | ApplyFailed(..) => (base, [])
  }
}

///|
/// Reconciles Agent Sessions state on SignalR reconnect (`ConnectionChanged(Connected)`).
fn Model::reconcile_agents_on_connect(self : Model) -> (Model, Array[Effect]) {
  let needs_reconcile = self.agents.open ||
    self.agents.submit is PendingReconciliation(..)
  guard needs_reconcile else { return (self, []) }
  let (next, effects) = self.ensure_agent_catalog(force=true)
  match next.agents.selected_session_id {
    Some(sid) => {
      let (next_agents, gen) = next.agents.begin_session_read(sid)
      (
        { ..next, agents: next_agents, },
        [
          ..effects,
          Call(
            ReadAgentSession(sid, gen, {
              session_id: sid,
              after_sequence: None,
            }),
          ),
        ],
      )
    }
    None => (next, effects)
  }
}
