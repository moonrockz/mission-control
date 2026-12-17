///|
/// The embedding host supplies verified repository snapshots and optional
/// assistance. No operation on the wire can register its own provider.
pub struct ImprovementPorts {
  priv feedback_provider : &FeedbackProvider?
  priv delivery_proof : (@app.ProjectId, @evidence.Reference, DeliveryEvidence) -> Bool
  priv repository : &PromotionRepository?
  priv issues : &TrialIssues?
  priv suggest : (async (ReadOnlyArray[@improvements.Observation]) -> Suggestion)?
  priv draft : (async (ReadOnlyArray[CitedLearning]) -> DraftAnswer)?
}

///|
pub fn ImprovementPorts::ImprovementPorts(
  feedback_provider? : &FeedbackProvider,
  delivery_proof~ : (@app.ProjectId, @evidence.Reference, DeliveryEvidence) -> Bool = (
    _,
    _,
    _,
  ) => false,
  repository? : &PromotionRepository,
  issues? : &TrialIssues,
  suggest? : async (ReadOnlyArray[@improvements.Observation]) -> Suggestion,
  draft? : async (ReadOnlyArray[CitedLearning]) -> DraftAnswer,
) -> ImprovementPorts {
  { repository, issues, suggest, draft, feedback_provider, delivery_proof, }
}

///|
priv enum ReviewedImpact {
  Handoff(HandoffTerms)
  Trial(TrialRequest, TrialPreview)
  Promotion(PromotionPreview)
}

///|
/// Pending previews are intentionally short-lived. Restart requires a new
/// preview. Submitted requests and committed decisions survive restart.
pub struct ImprovementWorkbench {
  priv trials : WorkflowTrials
  priv ports : ImprovementPorts
  priv previews : Map[
    (@app.ProjectId, @evidence.Author, @app.RevisionId),
    ReviewedImpact,
  ]
}

///|
pub fn ImprovementWorkbench::ImprovementWorkbench(
  trials : WorkflowTrials,
  ports : ImprovementPorts,
) -> ImprovementWorkbench {
  { trials, ports, previews: Map([]), }
}

///|
#derive(ToJson, FromJson)
priv struct WorkbenchReceipt {
  key : @evidence.Reference
  actor : @evidence.Author
  operation : String
  digest : @app.RevisionId
  expected : String?
  at : @app.UnixMillis
}

///|
priv struct WorkbenchCall {
  service : ImprovementWorkbench
  actor : @evidence.Author
  caller : &@host_auth.AccessProvider
  input : @app.ImprovementRequest
  folder : @core.FolderPath
  rows : Array[@app.ImprovementItem]
  feedback : Array[@app.FeedbackRow]
  mut preview : @app.RevisionId?
}

///|
fn WorkbenchCall::field(self : WorkbenchCall, name : String) -> String raise {
  guard self.input.get(name) is Some(value) else { raise ChangedPreview }
  value
}

///|
fn WorkbenchCall::reference(
  self : WorkbenchCall,
  name : String,
) -> @evidence.Reference raise {
  @evidence.Reference(self.field(name))
}

///|
fn WorkbenchCall::revision(
  self : WorkbenchCall,
  name : String,
) -> @app.RevisionId raise {
  @app.RevisionId(self.field(name))
}

///|
fn WorkbenchCall::time(
  self : WorkbenchCall,
  name : String,
) -> @app.UnixMillis raise {
  @app.UnixMillis(@string.parse_int64(self.field(name)))
}

///|
fn WorkbenchCall::values(
  self : WorkbenchCall,
  name : String,
) -> ReadOnlyArray[String] raise {
  split_selection(self.field(name))
}

///|
fn split_selection(value : String) -> ReadOnlyArray[String] raise {
  let values = value.split(",").map(x => x.trim().to_owned()).collect()
  guard values.length() <= 100 &&
    !values.iter().any(s => s.is_empty()) &&
    Set::from_array(values).length() == values.length() else {
    raise ChangedPreview
  }
  ReadOnlyArray::from_array(values)
}

///|
fn WorkbenchCall::target(self : WorkbenchCall) -> @evidence.Subject raise {
  feedback_subject(self.field("target"))
}

///|
fn feedback_subject(target : String) -> @evidence.Subject raise {
  if target == "general" {
    return General
  }
  guard target.split_once(":") is Some((kind, value)) else {
    raise ChangedPreview
  }
  let id = value.to_owned()
  match kind.to_owned() {
    "project" => Project(@evidence.Reference(id))
    "component" => Component(@evidence.Reference(id))
    "capability" => Capability(@evidence.Reference(id))
    "journey" => Journey(@evidence.Reference(id))
    "workflow" => Workflow(@evidence.Reference(id))
    "practice" => Practice(@evidence.Reference(id))
    "intent" => Intent(@evidence.Reference(id))
    "run" => Run(@app.LiveRunId(id))
    "work" => Work(@app.WorkItemRef(id))
    "product" => Product(@app.RunProductRef(id))
    "step" => {
      guard id.rev_split_once(":") is Some((parent, step)) &&
        parent.rev_split_once(":") is Some((run, stage)) else {
        raise ChangedPreview
      }
      Step({
        run: @app.LiveRunId(run.to_owned()),
        stage: @app.WireStageId(stage.to_owned()),
        step: @app.WireStepId(step.to_owned()),
      })
    }
    _ => raise ChangedPreview
  }
}

///|
fn WorkbenchCall::push(
  self : WorkbenchCall,
  kind : @app.ImprovementKind,
  id : String,
  title : String,
  detail : String,
  run? : @app.LiveRunId,
  next? : String,
  state? : String,
  trial? : @app.RevisionId,
  version? : String,
  parent? : @app.LiveRunId,
  waiting~ : Bool = false,
) -> Unit {
  self.rows.push({
    kind,
    id,
    title,
    detail,
    run,
    next,
    state,
    trial,
    version,
    parent,
    waiting,
  })
}

///|
fn WorkbenchCall::remember(
  self : WorkbenchCall,
  id : @app.RevisionId,
  impact : ReviewedImpact,
) -> Unit {
  let cache = self.service.previews
  if cache.length() >= 128 && cache.keys().next() is Some(first) {
    cache.remove(first)
  }
  cache[(self.input.project, self.actor, id)] = impact
  self.preview = Some(id)
}

///|
fn WorkbenchCall::reviewed(self : WorkbenchCall) -> ReviewedImpact raise {
  let id = self.revision("preview")
  guard self.service.previews.get((self.input.project, self.actor, id))
    is Some(impact) else {
    raise ChangedPreview
  }
  impact
}

///|
fn WorkbenchCall::promotions(self : WorkbenchCall) -> WorkflowPromotions raise {
  guard self.service.ports.repository is Some(repo) else { raise MissingProof }
  WorkflowPromotions(self.service.trials, repo, self.folder)
}

///|
fn WorkbenchCall::receipt_key(
  self : WorkbenchCall,
  request : String,
) -> @evidence.Reference raise {
  improvement_id(ToJson::to_json((self.input.project, self.actor, request)))
}

///|
fn WorkbenchCall::authorize(self : WorkbenchCall) -> ImprovementAccess raise {
  let access = self.service.trials.improvements.access(
    self.input.project,
    caller=self.caller,
  )
  guard access.author() == self.actor && access.allows(Read, Project) else {
    raise Denied
  }
  access
}

///|
/// A request key is scoped to the verified actor. A lost response can be
/// queried without resubmitting a decision or returning a cached projection.
async fn WorkbenchCall::submit(self : WorkbenchCall) -> Unit {
  let input = self.input
  let t = self.service.trials
  let svc = t.improvements
  let key = self.receipt_key(input.request)
  let digest = trial_digest(ToJson::to_json(input))
  let mut existing = false
  let book = svc.book(input.project, book => {
    ignore(self.authorize())
    if book.receipts.get(key) is Some(r) {
      guard r.digest == digest else { raise ChangedPreview }
      existing = true
      return None
    }
    Some(
      Submitted({
        key,
        actor: self.actor,
        operation: input.operation.name(),
        digest,
        expected: self.expected(),
        at: t.now(),
      }),
    )
  })
  if existing {
    if book.refused.contains(key) {
      raise ChangedPreview
    }
    guard book.completed.contains(key) else { raise UnconfirmedRequest }
    return
  }
  self.perform() catch {
    ImprovementError::Denied
    | TrialError::_
    | PromotionError::PendingReview
    | WorkbenchError::ProviderUnavailable
    | PromotionError::ChangedPreview as err => {
      // Reconciliation can stop after one or more outcomes were committed.
      // Its durable rows take precedence over an interrupted provider call.
      if !(input.operation is (Adopt | Reconcile)) &&
        (
          !(err is ImprovementError::Denied) ||
          input.operation
          is (Accept
          | Defer
          | Dismiss
          | Refine
          | Combine
          | AuthorizeHandoff
          | GroupFeedback
          | LinkIntent
          | AssignFeedback
          | RecordDelivery
          | CheckOutcome)
        ) {
        ignore(
          svc.book(input.project, current => {
            if current.refused.contains(key) ||
              current.feedback.authorizations.contains(key) {
              return None
            }
            Some(NotAccepted(key))
          }),
        )
      }
      raise err
    }
    err => raise err
  }
  @async.protect_from_cancel(() => {
    ignore(svc.book(input.project, _ => Some(Confirmed(key))))
  })
}

///|
#derive(Debug)
priv suberror WorkbenchError {
  UnconfirmedRequest
  ProviderUnavailable
}

///|
pub async fn ImprovementWorkbench::call(
  self : ImprovementWorkbench,
  input : @app.ImprovementRequest,
  folder : @core.FolderPath,
  caller : &@host_auth.AccessProvider,
  active~ : () -> Bool = () => true,
) -> @app.ImprovementReport {
  let project = input.project
  let source = self.trials.improvements
  let initial = source.access(project, caller~)
  let actor = initial.author()
  guard active() &&
    initial.decision(Read, Project) is Some(read) &&
    read.allowed() &&
    read.revision is Some(revision) else {
    raise Denied
  }
  // Pin every consulted project until the last asynchronous read finishes.
  let revisions = Map([(project, revision)])
  let scoped = {
    ..source,
    authority: p => {
      guard active() else { return None }
      let fresh = source.access(p, caller~) catch { _ => return None }
      guard fresh.actor.actor() == initial.actor.actor() &&
        (p != project || fresh.policy.owner == initial.policy.owner) &&
        fresh.decision(Read, Project) is Some(decision) &&
        decision.allowed() &&
        decision.revision is Some(current) &&
        revisions.get(p).unwrap_or(current) == current else {
        return None
      }
      if !revisions.contains(p) {
        revisions[p] = current
      }
      Some(fresh.policy)
    },
  }
  let service = { ..self, trials: { ..self.trials, improvements: scoped, }, }
  let call : WorkbenchCall = {
    service,
    actor,
    caller,
    input,
    folder,
    rows: [],
    feedback: [],
    preview: None,
  }
  if input.operation.writes() {
    call.submit()
  } else {
    call.perform()
  }
  call.project_rows()
  if input.operation == History {
    call.history()
  }
  for p in revisions.keys() {
    guard (scoped.authority)(p) is Some(_) else { raise Denied }
  }
  {
    project,
    request: input.request,
    operation: input.operation,
    preview: call.preview,
    rows: ReadOnlyArray::from_array(call.rows),
    feedback: ReadOnlyArray::from_array(call.feedback),
  }
}

///|
async fn App::improvements(
  self : App,
  input : @app.ImprovementRequest,
) -> @app.ImprovementReport raise Refusal {
  guard self.trigger_service().workbench is Some(call) else {
    raise Refusal("Improvement access is unavailable.")
  }
  ignore(self.entry_of(input.project))
  call(input) catch {
    PromotionError::PendingReview =>
      raise Refusal("Review is open. Check the merge again later.")
    PromotionError::NotSynchronized =>
      raise Refusal("Synchronize the project and check the merge again.")
    PromotionError::DifferentMerge =>
      raise Refusal(
        "The reviewed change does not match the merge. Preview again.",
      )
    PromotionError::ProtectedSource =>
      raise Refusal("The owning workflow source cannot be edited.")
    PromotionError::MissingProof | WorkbenchError::ProviderUnavailable =>
      raise Refusal("The required provider is unavailable.")
    WorkbenchError::UnconfirmedRequest =>
      raise Refusal(
        "Request already submitted. Refresh history before making another decision.",
      )
    ImprovementError::Denied =>
      raise Refusal(
        "Access is unavailable. Refresh and check your permissions.",
      )
    _ =>
      raise Refusal(
        "The selection or decision is no longer valid. Refresh and preview again.",
      )
  }
}
