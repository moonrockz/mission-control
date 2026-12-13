///|
/// High-level lifecycle status of an `AgentSession`.
#derive(Eq, Hash, Debug)
pub(all) enum SessionStatus {
  Uninitialized
  Ready
  Running
  Cancelling
  Failed
  Closed
}

///|
/// Typed domain rejections returned by the `AgentSession` decider.
#derive(Eq, Debug)
pub(all) enum SessionRejection {
  SessionNotStarted
  SessionAlreadyStarted
  SessionAlreadyClosed
  UnsupportedMutationPolicy(provider~ : ProviderId, policy~ : MutationPolicy)
  PolicyCeilingExceeded(requested~ : MutationPolicy, ceiling~ : MutationPolicy)
  TurnAlreadyActive(active_turn_id~ : TurnId)
  NoActiveTurn
  StaleTurn(turn_id~ : TurnId)
  OwnerMismatch(expected~ : TurnOwner, actual~ : TurnOwner?)
  ProposalNotFound(turn_id~ : TurnId, proposal_id~ : ProposalId)
  ProposalNotEligible(
    proposal_id~ : ProposalId,
    admission~ : ProposalAdmissionState,
  )
  ProposalTurnMismatch(expected_turn_id~ : TurnId, proposal_turn_id~ : TurnId)
  DuplicateProposal(turn_id~ : TurnId, proposal_id~ : ProposalId)
  ProposalTargetMismatch(
    proposal_id~ : ProposalId,
    expected_path~ : String,
    actual_path~ : String,
  )
  StartRequestDigestMismatch
  SingleTurnActionDisallowsFollowUp(action_id~ : ActionId)
  ProvenanceSessionMismatch(expected~ : SessionId, actual~ : SessionId)
  ProvenanceProviderMismatch(expected~ : ProviderId, actual~ : ProviderId)
}

///|
/// Commands handled by the pure `AgentSession` decider.
#derive(Eq, Debug)
pub(all) enum SessionCommand {
  StartSession(
    session_id~ : SessionId,
    provider_id~ : ProviderId,
    capabilities~ : CapabilitySet,
    policy_ceiling~ : MutationPolicy,
    mutation_policy~ : MutationPolicy,
    action_id~ : ActionId,
    target~ : SubjectRef,
    target_label~ : SessionTargetLabel?,
    client_request_id~ : ClientRequestId?,
    start_request_digest~ : String?,
  )
  SubmitTurn(
    turn_id~ : TurnId,
    prompt~ : PromptText,
    owner~ : TurnOwner,
    client_request_id~ : ClientRequestId?,
  )
  RecordStreamChunk(turn_id~ : TurnId, text~ : String)
  RecordReasoningChunk(turn_id~ : TurnId, text~ : String)
  RecordToolActivity(
    turn_id~ : TurnId,
    name~ : String,
    status~ : ToolActivityStatus,
    detail~ : String,
  )
  CaptureExternalHandle(turn_id~ : TurnId, handle~ : ExternalSessionHandle)
  BindWorktree(turn_id~ : TurnId, binding~ : WorktreeBinding)
  RecordProposal(turn_id~ : TurnId, proposal~ : Proposal)
  CompleteTurn(
    turn_id~ : TurnId,
    answer~ : String,
    structured_output~ : @json.Json?,
    usage~ : Usage?,
  )
  FailTurn(turn_id~ : TurnId, reason~ : String, usage~ : Usage?)
  RequestCancel(turn_id~ : TurnId)
  CompleteCancel(turn_id~ : TurnId, usage~ : Usage?)
  RecoverOrphanedTurn(
    turn_id~ : TurnId,
    expected_owner~ : TurnOwner,
    reason~ : String,
    usage~ : Usage?,
  )
  AttachVerification(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId?,
    report~ : VerificationReport,
    admission~ : ProposalAdmissionState?,
  )
  StartProposalApply(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId,
    target_path~ : String,
    content_digest~ : String,
  )
  CompleteProposalApply(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId,
    applied_fingerprint~ : String,
  )
  RecordProvenance(provenance~ : SessionProvenance)
  CloseSession
}

///|
/// Immutable domain events persisted in an `AgentSession` event stream.
#derive(Eq, Debug)
pub(all) enum SessionEvent {
  SessionStarted(
    session_id~ : SessionId,
    provider_id~ : ProviderId,
    mutation_policy~ : MutationPolicy,
    action_id~ : ActionId,
    target~ : SubjectRef,
    target_label~ : SessionTargetLabel?,
    client_request_id~ : ClientRequestId?,
    start_request_digest~ : String?,
  )
  TurnSubmitted(
    turn_id~ : TurnId,
    prompt~ : PromptText,
    owner~ : TurnOwner,
    client_request_id~ : ClientRequestId?,
  )
  TextChunkRecorded(turn_id~ : TurnId, text~ : String)
  ReasoningChunkRecorded(turn_id~ : TurnId, text~ : String)
  ToolActivityRecorded(
    turn_id~ : TurnId,
    name~ : String,
    status~ : ToolActivityStatus,
    detail~ : String,
  )
  ExternalHandleCaptured(turn_id~ : TurnId, handle~ : ExternalSessionHandle)
  WorktreeBound(turn_id~ : TurnId, binding~ : WorktreeBinding)
  ProposalRecorded(turn_id~ : TurnId, proposal~ : Proposal)
  TurnCompleted(
    turn_id~ : TurnId,
    answer~ : String,
    structured_output~ : @json.Json?,
    usage~ : Usage?,
    cumulative_baseline~ : Usage?,
  )
  TurnFailed(
    turn_id~ : TurnId,
    reason~ : String,
    usage~ : Usage?,
    cumulative_baseline~ : Usage?,
  )
  CancelRequested(turn_id~ : TurnId)
  TurnCancelled(
    turn_id~ : TurnId,
    usage~ : Usage?,
    cumulative_baseline~ : Usage?,
  )
  TurnInterrupted(
    turn_id~ : TurnId,
    reason~ : String,
    usage~ : Usage?,
    cumulative_baseline~ : Usage?,
  )
  VerificationAttached(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId?,
    report~ : VerificationReport,
    admission~ : ProposalAdmissionState?,
  )
  ProposalApplyStarted(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId,
    target_path~ : String,
    content_digest~ : String,
  )
  ProposalApplied(
    turn_id~ : TurnId,
    proposal_id~ : ProposalId,
    applied_fingerprint~ : String,
  )
  ProvenanceRecorded(provenance~ : SessionProvenance)
  SessionClosed
}

///|
/// Folded authoritative state of one `AgentSession` decider.
#derive(Eq, Debug)
pub struct SessionState {
  priv status : SessionStatus
  priv session_id : SessionId?
  priv provider_id : ProviderId?
  priv mutation_policy : MutationPolicy
  priv action_id : ActionId
  priv target : SubjectRef?
  priv target_label : SessionTargetLabel?
  priv start_request_id : ClientRequestId?
  priv start_request_digest : String?
  priv active_turn_id : TurnId?
  priv active_owner : TurnOwner?
  priv external_handle : ExternalSessionHandle?
  priv worktree_binding : WorktreeBinding?
  priv turn_count : Int32
  priv total_usage : Usage
  priv cumulative_usage_baseline : Usage?
  priv committed_turn_ids : ReadOnlyArray[TurnId]
  priv committed_turn_requests : ReadOnlyArray[(ClientRequestId, TurnId)]
  priv proposals : ReadOnlyArray[Proposal]
  priv provenance : SessionProvenance?
}

///|
/// Initial uninitialized `SessionState`.
pub fn SessionState::initial() -> SessionState {
  {
    status: Uninitialized,
    session_id: None,
    provider_id: None,
    mutation_policy: MutationPolicy::default(),
    action_id: ActionId::general(),
    target: None,
    target_label: None,
    start_request_id: None,
    start_request_digest: None,
    active_turn_id: None,
    active_owner: None,
    external_handle: None,
    worktree_binding: None,
    turn_count: 0,
    total_usage: Usage::zero(),
    cumulative_usage_baseline: None,
    committed_turn_ids: [],
    committed_turn_requests: [],
    proposals: [],
    provenance: None,
  }
}

///|
/// Returns the latest recorded `SessionProvenance`, if any.
pub fn SessionState::provenance(self : SessionState) -> SessionProvenance? {
  self.provenance
}

///|
/// Returns the current lifecycle status of the session.
pub fn SessionState::status(self : SessionState) -> SessionStatus {
  self.status
}

///|
/// Returns the session identifier once started.
pub fn SessionState::session_id(self : SessionState) -> SessionId? {
  self.session_id
}

///|
/// Returns the provider identifier once started.
pub fn SessionState::provider_id(self : SessionState) -> ProviderId? {
  self.provider_id
}

///|
/// Returns the session's active mutation policy.
pub fn SessionState::mutation_policy(self : SessionState) -> MutationPolicy {
  self.mutation_policy
}

///|
/// Returns the session's bound action identifier.
pub fn SessionState::action_id(self : SessionState) -> ActionId {
  self.action_id
}

///|
/// Returns the optional canonical request digest recorded when this session
/// started (present for `assist-form`, omitted for other actions).
pub fn SessionState::start_request_digest(self : SessionState) -> String? {
  self.start_request_digest
}

///|
/// Returns the session's bound Mission Control entity target once started.
pub fn SessionState::target(self : SessionState) -> SubjectRef? {
  self.target
}

///|
/// Returns the optional bounded short target label recorded when the session
/// started.
pub fn SessionState::target_label(self : SessionState) -> SessionTargetLabel? {
  self.target_label
}

///|
/// Returns the identifier of the currently active turn, if any.
pub fn SessionState::active_turn_id(self : SessionState) -> TurnId? {
  self.active_turn_id
}

///|
/// Returns the owning server instance and run nonce of the active turn, if any.
pub fn SessionState::active_owner(self : SessionState) -> TurnOwner? {
  self.active_owner
}

///|
/// Returns the captured external provider session handle, if any.
pub fn SessionState::external_handle(
  self : SessionState,
) -> ExternalSessionHandle? {
  self.external_handle
}

///|
/// Returns the bound isolated worktree checkout, if any.
pub fn SessionState::worktree_binding(self : SessionState) -> WorktreeBinding? {
  self.worktree_binding
}

///|
/// Returns the total number of turns submitted to this session.
pub fn SessionState::turn_count(self : SessionState) -> Int32 {
  self.turn_count
}

///|
/// Returns the cumulative normalized token and exact decimal cost usage across
/// settled turns.
pub fn SessionState::total_usage(self : SessionState) -> Usage {
  self.total_usage
}

///|
/// Returns the most recent provider cumulative usage snapshot baseline, if any.
pub fn SessionState::cumulative_usage_baseline(self : SessionState) -> Usage? {
  self.cumulative_usage_baseline
}

///|
/// Looks up a previously committed `TurnId` for an idempotent
/// `ClientRequestId`.
pub fn SessionState::turn_id_for_request(
  self : SessionState,
  req_id : ClientRequestId,
) -> TurnId? {
  for pair in self.committed_turn_requests {
    if pair.0 == req_id {
      return Some(pair.1)
    }
  }
  None
}

///|
/// Looks up a recorded `Proposal` by `(turn_id, proposal_id)`.
pub fn SessionState::find_proposal(
  self : SessionState,
  turn_id : TurnId,
  proposal_id : ProposalId,
) -> Proposal? {
  for p in self.proposals {
    if p.turn_id() == turn_id && p.proposal_id() == proposal_id {
      return Some(p)
    }
  }
  None
}

///|
fn update_proposal_admission(
  proposals : ReadOnlyArray[Proposal],
  turn_id : TurnId,
  proposal_id : ProposalId,
  admission : ProposalAdmissionState,
) -> ReadOnlyArray[Proposal] {
  let out : Array[Proposal] = []
  for p in proposals {
    if p.turn_id() == turn_id && p.proposal_id() == proposal_id {
      out.push(p.with_admission(admission))
    } else {
      out.push(p)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn normalize_optional_usage(
  usage : Usage?,
  baseline : Usage?,
) -> (Usage?, Usage?) {
  match usage {
    None => (None, baseline)
    Some(u) => {
      let (delta, next_baseline, _) = u.normalize_against_baseline(baseline)
      (Some(delta), next_baseline)
    }
  }
}

///|
fn require_active_turn(
  state : SessionState,
  turn_id : TurnId,
) -> Result[Unit, SessionRejection] {
  match state.status {
    Uninitialized => Err(SessionNotStarted)
    Closed => Err(SessionAlreadyClosed)
    Running | Cancelling =>
      match state.active_turn_id {
        Some(active) if active == turn_id => Ok(())
        _ => Err(StaleTurn(turn_id~))
      }
    Ready | Failed => Err(StaleTurn(turn_id~))
  }
}

///|
fn decide_session(
  command : SessionCommand,
  state : SessionState,
) -> Result[ReadOnlyArray[SessionEvent], SessionRejection] {
  match command {
    StartSession(
      session_id~,
      provider_id~,
      capabilities~,
      policy_ceiling~,
      mutation_policy~,
      action_id~,
      target~,
      target_label~,
      client_request_id~,
      start_request_digest~,
    ) => {
      if state.status == Closed {
        return Err(SessionAlreadyClosed)
      }
      if state.status != Uninitialized {
        if client_request_id is Some(req) && state.start_request_id == Some(req) {
          let involves_assist = state.action_id.as_string() == "assist-form" ||
            action_id.as_string() == "assist-form"
          if involves_assist &&
            (
              state.action_id != action_id ||
              state.start_request_digest != start_request_digest
            ) {
            return Err(StartRequestDigestMismatch)
          }
          return Ok([])
        }
        return Err(SessionAlreadyStarted)
      }
      if !mutation_policy.is_within_ceiling(policy_ceiling) {
        return Err(
          PolicyCeilingExceeded(
            requested=mutation_policy,
            ceiling=policy_ceiling,
          ),
        )
      }
      if !capabilities.supports_mutation(mutation_policy) {
        return Err(
          UnsupportedMutationPolicy(
            provider=provider_id,
            policy=mutation_policy,
          ),
        )
      }
      Ok([
        SessionStarted(
          session_id~,
          provider_id~,
          mutation_policy~,
          action_id~,
          target~,
          target_label~,
          client_request_id~,
          start_request_digest~,
        ),
      ])
    }
    SubmitTurn(turn_id~, prompt~, owner~, client_request_id~) => {
      if state.status == Uninitialized {
        return Err(SessionNotStarted)
      }
      if state.status == Closed {
        return Err(SessionAlreadyClosed)
      }
      if client_request_id is Some(req) &&
        state.turn_id_for_request(req) is Some(_) {
        return Ok([])
      }
      if state.action_id.as_string() == "assist-form" &&
        !state.committed_turn_ids.is_empty() {
        return Err(SingleTurnActionDisallowsFollowUp(action_id=state.action_id))
      }
      if state.committed_turn_ids.contains(turn_id) {
        return Err(StaleTurn(turn_id~))
      }
      match state.active_turn_id {
        Some(active) => Err(TurnAlreadyActive(active_turn_id=active))
        None =>
          Ok([TurnSubmitted(turn_id~, prompt~, owner~, client_request_id~)])
      }
    }
    RecordStreamChunk(turn_id~, text~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => Ok([TextChunkRecorded(turn_id~, text~)])
      }
    RecordReasoningChunk(turn_id~, text~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => Ok([ReasoningChunkRecorded(turn_id~, text~)])
      }
    RecordToolActivity(turn_id~, name~, status~, detail~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => Ok([ToolActivityRecorded(turn_id~, name~, status~, detail~)])
      }
    CaptureExternalHandle(turn_id~, handle~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => Ok([ExternalHandleCaptured(turn_id~, handle~)])
      }
    BindWorktree(turn_id~, binding~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => Ok([WorktreeBound(turn_id~, binding~)])
      }
    RecordProposal(turn_id~, proposal~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) =>
          if proposal.turn_id() != turn_id {
            Err(
              ProposalTurnMismatch(
                expected_turn_id=turn_id,
                proposal_turn_id=proposal.turn_id(),
              ),
            )
          } else if state.find_proposal(turn_id, proposal.proposal_id())
            is Some(_) {
            Err(DuplicateProposal(turn_id~, proposal_id=proposal.proposal_id()))
          } else {
            Ok([ProposalRecorded(turn_id~, proposal~)])
          }
      }
    CompleteTurn(turn_id~, answer~, structured_output~, usage~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => {
          let (delta, next_baseline) = normalize_optional_usage(
            usage,
            state.cumulative_usage_baseline,
          )
          Ok([
            TurnCompleted(
              turn_id~,
              answer~,
              structured_output~,
              usage=delta,
              cumulative_baseline=next_baseline,
            ),
          ])
        }
      }
    FailTurn(turn_id~, reason~, usage~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => {
          let (delta, next_baseline) = normalize_optional_usage(
            usage,
            state.cumulative_usage_baseline,
          )
          Ok([
            TurnFailed(
              turn_id~,
              reason~,
              usage=delta,
              cumulative_baseline=next_baseline,
            ),
          ])
        }
      }
    RequestCancel(turn_id~) =>
      match state.status {
        Uninitialized => Err(SessionNotStarted)
        Closed => Err(SessionAlreadyClosed)
        Running =>
          match state.active_turn_id {
            Some(active) if active == turn_id => Ok([CancelRequested(turn_id~)])
            _ => Err(StaleTurn(turn_id~))
          }
        Cancelling =>
          match state.active_turn_id {
            Some(active) if active == turn_id => Ok([])
            _ => Err(StaleTurn(turn_id~))
          }
        Ready | Failed => Err(StaleTurn(turn_id~))
      }
    CompleteCancel(turn_id~, usage~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) => {
          let (delta, next_baseline) = normalize_optional_usage(
            usage,
            state.cumulative_usage_baseline,
          )
          Ok([
            TurnCancelled(
              turn_id~,
              usage=delta,
              cumulative_baseline=next_baseline,
            ),
          ])
        }
      }
    RecoverOrphanedTurn(turn_id~, expected_owner~, reason~, usage~) =>
      match require_active_turn(state, turn_id) {
        Err(r) => Err(r)
        Ok(_) =>
          if state.active_owner != Some(expected_owner) {
            Err(
              OwnerMismatch(expected=expected_owner, actual=state.active_owner),
            )
          } else {
            let (delta, next_baseline) = normalize_optional_usage(
              usage,
              state.cumulative_usage_baseline,
            )
            Ok([
              TurnInterrupted(
                turn_id~,
                reason~,
                usage=delta,
                cumulative_baseline=next_baseline,
              ),
            ])
          }
      }
    AttachVerification(turn_id~, proposal_id~, report~, admission~) => {
      if state.status == Uninitialized {
        return Err(SessionNotStarted)
      }
      if state.status == Closed {
        return Err(SessionAlreadyClosed)
      }
      if proposal_id is Some(pid) && state.find_proposal(turn_id, pid) is None {
        return Err(ProposalNotFound(turn_id~, proposal_id=pid))
      }
      Ok([VerificationAttached(turn_id~, proposal_id~, report~, admission~)])
    }
    StartProposalApply(turn_id~, proposal_id~, target_path~, content_digest~) => {
      if state.status == Uninitialized {
        return Err(SessionNotStarted)
      }
      if state.status == Closed {
        return Err(SessionAlreadyClosed)
      }
      match state.find_proposal(turn_id, proposal_id) {
        None => Err(ProposalNotFound(turn_id~, proposal_id~))
        Some(prop) =>
          match prop.admission() {
            Eligible =>
              if prop.target_path() != target_path {
                Err(
                  ProposalTargetMismatch(
                    proposal_id~,
                    expected_path=prop.target_path(),
                    actual_path=target_path,
                  ),
                )
              } else if prop.content_digest() != content_digest {
                Err(
                  ProposalNotEligible(
                    proposal_id~,
                    admission=BlockedByVerification("content digest mismatch"),
                  ),
                )
              } else {
                Ok([
                  ProposalApplyStarted(
                    turn_id~,
                    proposal_id~,
                    target_path~,
                    content_digest~,
                  ),
                ])
              }
            Applying => Ok([])
            other => Err(ProposalNotEligible(proposal_id~, admission=other))
          }
      }
    }
    CompleteProposalApply(turn_id~, proposal_id~, applied_fingerprint~) => {
      if state.status == Uninitialized {
        return Err(SessionNotStarted)
      }
      if state.status == Closed {
        return Err(SessionAlreadyClosed)
      }
      match state.find_proposal(turn_id, proposal_id) {
        None => Err(ProposalNotFound(turn_id~, proposal_id~))
        Some(prop) =>
          match prop.admission() {
            Applied => Ok([])
            Applying | Eligible =>
              Ok([ProposalApplied(turn_id~, proposal_id~, applied_fingerprint~)])
            other => Err(ProposalNotEligible(proposal_id~, admission=other))
          }
      }
    }
    RecordProvenance(provenance~) =>
      match state.status {
        Uninitialized => Err(SessionNotStarted)
        Closed => Err(SessionAlreadyClosed)
        Ready | Running | Cancelling | Failed => {
          if state.session_id is Some(expected_sid) &&
            provenance.session_id() != expected_sid {
            return Err(
              ProvenanceSessionMismatch(
                expected=expected_sid,
                actual=provenance.session_id(),
              ),
            )
          }
          if state.provider_id is Some(expected_pid) &&
            provenance.provider_id() != expected_pid {
            return Err(
              ProvenanceProviderMismatch(
                expected=expected_pid,
                actual=provenance.provider_id(),
              ),
            )
          }
          if provenance.model() is Some(model) &&
            model.provider() != provenance.provider_id() {
            return Err(
              ProvenanceProviderMismatch(
                expected=provenance.provider_id(),
                actual=model.provider(),
              ),
            )
          }
          Ok([ProvenanceRecorded(provenance~)])
        }
      }
    CloseSession =>
      match state.status {
        Uninitialized => Err(SessionNotStarted)
        Closed => Err(SessionAlreadyClosed)
        Running | Cancelling =>
          match state.active_turn_id {
            Some(active) => Err(TurnAlreadyActive(active_turn_id=active))
            None => Err(NoActiveTurn)
          }
        Ready | Failed => Ok([SessionClosed])
      }
  }
}

///|
fn evolve_session(state : SessionState, event : SessionEvent) -> SessionState {
  match event {
    SessionStarted(
      session_id~,
      provider_id~,
      mutation_policy~,
      action_id~,
      target~,
      target_label~,
      client_request_id~,
      start_request_digest~,
    ) =>
      {
        ..state,
        status: Ready,
        session_id: Some(session_id),
        provider_id: Some(provider_id),
        mutation_policy,
        action_id,
        target: Some(target),
        target_label,
        start_request_id: client_request_id,
        start_request_digest,
      }
    TurnSubmitted(turn_id~, owner~, client_request_id~, ..) => {
      let next_requests = match client_request_id {
        None => state.committed_turn_requests
        Some(req) => {
          let arr = state.committed_turn_requests.iter().collect()
          arr.push((req, turn_id))
          ReadOnlyArray::from_array(arr)
        }
      }
      let next_turn_ids = state.committed_turn_ids.iter().collect()
      next_turn_ids.push(turn_id)
      {
        ..state,
        status: Running,
        active_turn_id: Some(turn_id),
        active_owner: Some(owner),
        turn_count: state.turn_count + 1,
        committed_turn_ids: ReadOnlyArray::from_array(next_turn_ids),
        committed_turn_requests: next_requests,
      }
    }
    TextChunkRecorded(..)
    | ReasoningChunkRecorded(..)
    | ToolActivityRecorded(..) => state
    ExternalHandleCaptured(handle~, ..) =>
      { ..state, external_handle: Some(handle), }
    WorktreeBound(binding~, ..) => { ..state, worktree_binding: Some(binding), }
    ProposalRecorded(proposal~, ..) => {
      let arr = state.proposals.iter().collect()
      arr.push(proposal)
      { ..state, proposals: ReadOnlyArray::from_array(arr), }
    }
    TurnCompleted(usage~, cumulative_baseline~, ..) => {
      let next_usage = match usage {
        Some(u) => state.total_usage.add(u)
        None => state.total_usage
      }
      {
        ..state,
        status: Ready,
        active_turn_id: None,
        active_owner: None,
        total_usage: next_usage,
        cumulative_usage_baseline: cumulative_baseline,
      }
    }
    TurnFailed(usage~, cumulative_baseline~, ..) => {
      let next_usage = match usage {
        Some(u) => state.total_usage.add(u)
        None => state.total_usage
      }
      {
        ..state,
        status: Failed,
        active_turn_id: None,
        active_owner: None,
        total_usage: next_usage,
        cumulative_usage_baseline: cumulative_baseline,
      }
    }
    CancelRequested(..) => { ..state, status: Cancelling, }
    TurnCancelled(usage~, cumulative_baseline~, ..)
    | TurnInterrupted(usage~, cumulative_baseline~, ..) => {
      let next_usage = match usage {
        Some(u) => state.total_usage.add(u)
        None => state.total_usage
      }
      {
        ..state,
        status: Ready,
        active_turn_id: None,
        active_owner: None,
        total_usage: next_usage,
        cumulative_usage_baseline: cumulative_baseline,
      }
    }
    VerificationAttached(turn_id~, proposal_id~, admission~, ..) =>
      match (proposal_id, admission) {
        (Some(pid), Some(adm)) =>
          {
            ..state,
            proposals: update_proposal_admission(
              state.proposals,
              turn_id,
              pid,
              adm,
            ),
          }
        _ => state
      }
    ProposalApplyStarted(turn_id~, proposal_id~, ..) =>
      {
        ..state,
        proposals: update_proposal_admission(
          state.proposals,
          turn_id,
          proposal_id,
          Applying,
        ),
      }
    ProposalApplied(turn_id~, proposal_id~, ..) =>
      {
        ..state,
        proposals: update_proposal_admission(
          state.proposals,
          turn_id,
          proposal_id,
          Applied,
        ),
      }
    ProvenanceRecorded(provenance~) =>
      { ..state, provenance: Some(provenance), }
    SessionClosed =>
      { ..state, status: Closed, active_turn_id: None, active_owner: None, }
  }
}

///|
/// Pure `moonrockz/eventing` `Decider` for an `AgentSession`.
pub fn agent_session_decider() -> @eventing.Decider[
  SessionCommand,
  SessionState,
  SessionEvent,
  SessionRejection,
] {
  @eventing.Decider(
    initial=SessionState::initial(),
    decide=decide_session,
    evolve=evolve_session,
    is_terminal=s => s.status == Closed,
  )
}
