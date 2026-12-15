///|
/// The transport supplies a correlation key, never a principal. Control
/// calls require independent evidence for each invocation. A view key is
/// scoped to its current connection, not a durable identity.
pub(all) enum TriggerPeer {
  Control(@app.RevisionId)
  View(String)
}

///|
/// Resolve this snapshot from owner-controlled configuration for each check.
/// Times passed to Moon-Lander are Unix seconds. A project cannot supply
/// its own identity, grants, or worker credentials through a workflow.
pub(all) struct TriggerAuthority {
  project : @app.ProjectId
  profile : @host_auth.Profile
  tenant : @host_auth.Tenant
  owner : @host_auth.Principal
  owner_access : &@host_auth.AccessProvider
  worker : &@host_auth.AccessProvider
  authority : @host_auth.Authority
}

///|
/// A registered action's current limits and input fingerprint. The host
/// resolves arguments again for grant previews and delayed execution.
pub(all) struct TriggerActionBinding {
  limits : @trigger_auth.Limits
  inputs : @app.RevisionId
  expires : @app.UnixMillis
}

///|
/// Trusted local services installed by the embedding application. The
/// authority, caller, binding and document lookups are synchronous snapshots.
/// They must never perform I/O while a journal lock is held.
pub struct TriggerHost {
  priv workbench : ImprovementPorts
  priv evidence_available : (@app.ProjectId, @evidence.Reference) -> Bool
  priv patterns : (@app.ProjectId, @app.UnixMillis) -> ReadOnlyArray[
    @improvements.Pattern,
  ]
  priv check_attempt : (@app.ProjectId, @execution.Reference) -> @evidence.Attempt?
  priv authority : (@app.ProjectId) -> TriggerAuthority?
  priv caller : (TriggerPeer) -> &@host_auth.AccessProvider?
  priv binding : (
    @app.ProjectId,
    @app.LiveRunId,
    @execution.Rule,
    @execution.Request?,
    @app.UnixMillis,
  ) -> TriggerActionBinding?
  priv providers : &TriggerProviders
  priv proposals : &TriggerProposals?
  priv worktree : (@app.LiveRunSummary) -> @core.FolderPath?
  priv first : (@trigger_sources.Subscription) -> Bool
  priv permit : (TriggerBinding, @trigger_sources.Root) -> @core.FolderPath?
  priv facts : (@app.ProjectId, @app.LiveRunId) -> @trigger_plan.Facts?
  priv continuity : (TriggerBinding, @workflows.TriggerCondition) -> @trigger_sources.Evidence
  priv report : (TriggerBinding, TriggerCoverage) -> Unit
  priv packet : (
    @trigger_auth.Context,
    @execution.Request,
    @execution.Reference,
  ) -> (@app.WorkspaceRef, @app.WireIntentItem, @app.WirePacketDocument)?
}

///|
/// Configure instance-local services. Unavailable evidence, unknown file
/// roots and unrecognized documents give no additional access. Only attest a
/// first subscription when no durable checkpoint has previously been created.
pub fn TriggerHost::TriggerHost(
  workbench~ : ImprovementPorts = ImprovementPorts(),
  evidence_available~ : (@app.ProjectId, @evidence.Reference) -> Bool = (_, _) => {
    false
  },
  patterns~ : (@app.ProjectId, @app.UnixMillis) -> ReadOnlyArray[
    @improvements.Pattern,
  ] = (_, _) => [],
  check_attempt~ : (@app.ProjectId, @execution.Reference) -> @evidence.Attempt? = (
    _,
    _,
  ) => None,
  authority~ : (@app.ProjectId) -> TriggerAuthority?,
  caller~ : (TriggerPeer) -> &@host_auth.AccessProvider?,
  binding~ : (
    @app.ProjectId,
    @app.LiveRunId,
    @execution.Rule,
    @execution.Request?,
    @app.UnixMillis,
  ) -> TriggerActionBinding?,
  providers~ : &TriggerProviders,
  worktree~ : (@app.LiveRunSummary) -> @core.FolderPath?,
  first~ : (@trigger_sources.Subscription) -> Bool,
  facts~ : (@app.ProjectId, @app.LiveRunId) -> @trigger_plan.Facts?,
  proposals? : &TriggerProposals,
  permit~ : (TriggerBinding, @trigger_sources.Root) -> @core.FolderPath? = (
    _,
    _,
  ) => None,
  continuity~ : (TriggerBinding, @workflows.TriggerCondition) -> @trigger_sources.Evidence = (
    _,
    _,
  ) => Unknown,
  report~ : (TriggerBinding, TriggerCoverage) -> Unit = (_, _) => (),
  packet~ : (@trigger_auth.Context, @execution.Request, @execution.Reference) -> (
    @app.WorkspaceRef,
    @app.WireIntentItem,
    @app.WirePacketDocument,
  )? = (_, _, _) => None,
) -> TriggerHost {
  {
    workbench,
    check_attempt,
    patterns,
    evidence_available,
    authority,
    caller,
    binding,
    providers,
    worktree,
    first,
    facts,
    proposals,
    permit,
    continuity,
    report,
    packet,
  }
}

///|
/// One request holds one source of evidence. Never cache a verified caller
/// on App or share caller state with the background worker.
priv struct HostAccess {
  host : TriggerHost
  caller : &@host_auth.AccessProvider?
  registered : (@app.ProjectId) -> Bool
  now : () -> @app.UnixMillis
}

///|
fn HostAccess::context(
  self : HostAccess,
  project : @app.ProjectId,
  now : @app.UnixMillis,
  worker~ : Bool,
) -> @trigger_auth.Context? {
  guard (self.registered)(project) &&
    (self.host.authority)(project) is Some(policy) &&
    policy.project == project &&
    policy.owner.kind == Person else {
    return None
  }
  let seconds = now.to_int64() / 1000L
  let provider = if worker {
    policy.worker
  } else {
    guard self.caller is Some(source) else { return None }
    source
  }
  let caller = provider.verify(policy.profile, seconds)
  if !worker && !(caller is Verified(_)) {
    return None
  }
  let verified = match caller {
    Verified(access) if worker && access.actor().kind is Person =>
      @host_auth.Verification::Rejected
    other => other
  }
  Some(
    @trigger_auth.Context(
      authority=policy.authority,
      owner=policy.owner,
      owner_access=policy.owner_access.verify(policy.profile, seconds),
      caller=verified,
      tenant=policy.tenant,
      project~,
      now~,
    ),
  )
}

///|
impl TriggerAccess for HostAccess with fn caller(self, project, now) {
  self.context(project, now, worker=false)
}

///|
fn HostAccess::dispatch_for(
  self : HostAccess,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  rule : @execution.Rule,
  request : @execution.Request?,
  now : @app.UnixMillis,
) -> @trigger_auth.Dispatch? {
  guard self.context(project, now, worker=true) is Some(context) &&
    (self.host.binding)(project, run, rule, request, now) is Some(binding) else {
    return None
  }
  Some({
    context,
    limits: binding.limits,
    inputs: binding.inputs,
    expires: binding.expires,
  })
}

///|
impl TriggerAccess for HostAccess with fn worker(self, project, request, now) {
  self.dispatch_for(project, request.run, request.rule, Some(request), now)
}

///|
impl TriggerAccess for HostAccess with fn for_grant(
  self,
  project,
  snapshot,
  rule,
  now,
) {
  self.dispatch_for(project, snapshot.run, rule, None, now)
}

///|
impl TriggerDecisionPort for HostAccess with fn conditions(_, _, _) {
  Unknown
}

///|
/// Health, checks and artifact state come from the host. Stage and step
/// must come from the committed run read under the very same dispatch lock.
fn HostAccess::current_conditions(
  self : HostAccess,
  project : @app.ProjectId,
  request : @execution.Request,
  summary : @app.LiveRunSummary,
) -> @execution.Conditions {
  guard (self.registered)(project) &&
    (self.host.facts)(project, request.run) is Some(facts) else {
    return Unknown
  }
  let target = @trigger_plan.Target(request.rule, 1L, @app.UnixMillis::zero()) catch {
    _ => return Unknown
  }
  let current = { ..facts, stage: summary.stage, step: summary.step, }
  current.conditions(target.rule)
}

///|
/// Reconciliation may look up an existing receipt. It never starts a new
/// action or consumes another approval.
impl TriggerDecisionPort for HostAccess with fn decide(self, project, operation) {
  guard operation is Reconcile(attempt) &&
    self.dispatch_for(
      project,
      attempt.request.run,
      attempt.request.rule,
      Some(attempt.request),
      (self.now)(),
    )
    is Some(dispatch) &&
    dispatch.context.permissions(attempt.request.run, attempt.request.rule.id).history &&
    dispatch.context.assess(
      attempt.request,
      dispatch.limits,
      inputs=dispatch.inputs,
      expires=dispatch.expires,
    ).result
    is (Automatic | Notify | Awaiting(_)) else {
    return Unavailable
  }
  Allow(attempt.request.id)
}

///|
fn TriggerHost::document(
  self : TriggerHost,
  caller : @trigger_auth.Context,
  request : @execution.Request,
  ref_ : @execution.Reference,
) -> @app.TriggerDocument? {
  guard (self.packet)(caller, request, ref_) is Some((workspace, item, doc)) &&
    workspace.project == caller.project &&
    !item.id.is_empty() &&
    !doc.path.is_empty() &&
    item.packet.documents.contains(doc) &&
    item.packet.documents
    .iter()
    .filter(d => d.step == doc.step && d.role == doc.role)
    .count() ==
    1 else {
    return None
  }
  let path_digest = @app.TriggerDocument::digest_path(doc.path) catch {
    _ => return None
  }
  Some({
    workspace,
    item: item.id,
    step: doc.step,
    role: doc.role,
    path_digest,
  })
}
