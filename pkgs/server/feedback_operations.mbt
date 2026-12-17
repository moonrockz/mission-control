///|
/// Only the reviewed outcomes and selected attachments go to the destination.
pub struct FeedbackPacket {
  project : @app.ProjectId
  automatic : Bool
  id : @app.RevisionId
  destination : @evidence.Reference
  steps : String
  attachments : ReadOnlyArray[@evidence.Reference]
  outcomes : ReadOnlyArray[FeedbackOutcome]
}

///|
/// A claim at an exact revision and its selected intent.
#derive(ToJson)
pub struct FeedbackOutcome {
  id : @evidence.Reference
  learning : @evidence.Reference
  claim : @evidence.Reference
  scope : @app.ProjectId
  intent : @evidence.Reference
}

///|
/// The host may install a provider that returns external evidence.
/// Missing or ambiguous receipts always require manual reconciliation.
pub(open) trait FeedbackProvider {
  fn supports(Self, @app.ProjectId, @evidence.Reference) -> Bool
  async fn handoff(Self, FeedbackPacket) -> DeliveryEvidence?
}

///|
priv struct FeedbackContext {
  book : ReviewBook
  view : ImprovementView
  access : ImprovementAccess
  call : WorkbenchCall
}

///|
fn FeedbackContext::learning(
  self : FeedbackContext,
  id : @evidence.Reference,
) -> @improvements.Learning raise {
  guard self.book.claims.iter().find_first(l => l.id == id) is Some(l) else {
    raise Denied
  }
  ignore(self.view.selection(self.access, l.citations))
  l
}

///|
fn FeedbackContext::intent(
  self : FeedbackContext,
  link : OutcomeLink,
  op : ImprovementOperation,
) -> ImprovementAccess raise {
  guard self.access.in_project(link.scope) is Some(access) &&
    access.allows(Read, Project) &&
    access.allows(Read, Intent(link.intent)) &&
    access.allows(op, Project) &&
    access.allows(op, Intent(link.intent)) else {
    raise Denied
  }
  ignore(self.learning(link.learning))
  access
}

///|
fn FeedbackContext::reference(
  self : FeedbackContext,
  ref_ : @evidence.Reference,
  op : ImprovementOperation,
) -> Unit raise {
  guard self.access.allows(Read, Supporting(ref_)) &&
    self.access.allows(op, Supporting(ref_)) else {
    raise Denied
  }
  if op != Read &&
    !(self.call.service.trials.improvements.available)(
      self.call.input.project,
      ref_,
    ) {
    raise Denied
  }
}

///|
fn FeedbackContext::group(
  self : FeedbackContext,
  group : WaveMembers,
) -> Unit raise {
  for id in group.evidence {
    guard self.view.observations
      .iter()
      .find_first(o => observation_id(o.record.key) == id.text)
      is Some(o) &&
      self.access.permits(Read, o.record) else {
      raise Denied
    }
  }
  for id in group.learnings {
    ignore(self.learning(id))
  }
}

///|
/// Hide the whole selection if any member, attachment or receipt is restricted.
fn FeedbackContext::batch(
  self : FeedbackContext,
  id : @evidence.Reference,
) -> HandoffTerms raise {
  let h = self.book.feedback
  guard h.batches.get(id) is Some(terms) &&
    self.access.allows(Read, Destination(terms.destination)) else {
    raise Denied
  }
  for ref_ in terms.attachments {
    self.reference(ref_, Read)
  }
  for outcome in terms.outcomes {
    guard h.links.get(outcome) is Some(link) else { raise CorruptEvidence }
    ignore(self.intent(link, Read))
  }
  for fact in h.receipts.get(id).unwrap_or([]) {
    self.reference(fact.reference(), Read)
  }
  terms
}

///|
fn FeedbackContext::outcome(
  self : FeedbackContext,
  id : @evidence.Reference,
) -> OutcomeLink raise {
  let h = self.book.feedback
  guard h.links.get(id) is Some(link) else { raise Denied }
  ignore(self.intent(link, Read))
  if h.handoff.get(id) is Some(batch) {
    ignore(self.batch(batch))
  }
  for evidence in h.checks.get(id).unwrap_or([]) {
    self.reference(evidence, Read)
  }
  link
}

///|
fn FeedbackContext::dispatch_owner(self : FeedbackContext) -> Unit raise {
  let access = self.access
  guard access.actor.actor() == access.policy.owner &&
    access.allows(Dispatch, Project) else {
    raise Denied
  }
}

///|
/// Rebuild the packet under the writer lock. Bind policy revisions and the
/// verified owner in addition to all the fields the provider will receive.
fn FeedbackContext::packet(
  self : FeedbackContext,
  terms : HandoffTerms,
) -> FeedbackPacket raise {
  self.dispatch_owner()
  let access = self.access
  guard access.allows(Read, Destination(terms.destination)) &&
    access.allows(Dispatch, Destination(terms.destination)) &&
    access.decision(Dispatch, Project) is Some({ revision: Some(policy), .. }) else {
    raise Denied
  }
  for ref_ in terms.attachments {
    self.reference(ref_, Dispatch)
  }
  let outcomes : Array[FeedbackOutcome] = []
  let policies = [policy.text()]
  for id in terms.outcomes {
    guard self.book.feedback.links.get(id) is Some(link) else { raise Denied }
    let l = self.book.current_claim(link.learning)
    guard l.status is Accepted && l.reviewer is Some(_) else {
      raise ChangedPreview
    }
    let other = self.intent(link, Dispatch)
    guard other.decision(Dispatch, Project)
      is Some({ revision: Some(revision), .. }) else {
      raise Denied
    }
    policies.push(revision.text())
    self.call.service.trials.improvements.require_available(
      self.view.selection(access, l.citations),
    )
    outcomes.push({
      id,
      learning: l.id,
      claim: l.claim,
      scope: link.scope,
      intent: link.intent,
    })
  }
  let project = self.call.input.project
  let automatic = self.call.service.ports.feedback_provider is Some(provider) &&
    provider.supports(project, terms.destination)
  let prior = terms.outcomes.map(key => self.book.feedback.withdrawn.get(key))
  let id = trial_digest(
    ToJson::to_json(
      (project, self.call.actor, policies, terms, outcomes, automatic, prior),
    ),
  )
  {
    project,
    automatic,
    id,
    destination: terms.destination,
    steps: terms.steps,
    attachments: ReadOnlyArray::from_array(terms.attachments),
    outcomes: ReadOnlyArray::from_array(outcomes),
  }
}

///|
fn WorkbenchCall::refs(
  self : WorkbenchCall,
  name : String,
) -> Array[@evidence.Reference] raise {
  if self.input.get(name) is None {
    return []
  }
  self.values(name).map(s => @evidence.Reference(s)).iter().collect()
}

///|
fn WorkbenchCall::delivery(self : WorkbenchCall) -> DeliveryEvidence raise {
  let ref_ = self.reference("reference")
  if self.input.get("outcome") is Some(item) {
    guard self.field("kind") == "build" else { raise ChangedPreview }
    return BuildFor(ref_, self.reference("revision"), @evidence.Reference(item))
  }
  match (self.field("kind"), self.input.get("revision")) {
    ("thread", None) => Thread(ref_)
    ("pr", None) => PullRequest(ref_)
    ("merge", None) => Merge(ref_)
    ("build", Some(rev)) => Build(ref_, @evidence.Reference(rev))
    _ => raise ChangedPreview
  }
}

///|
fn FeedbackContext::delivery(
  self : FeedbackContext,
  id : @evidence.Reference,
  fact : DeliveryEvidence,
) -> FeedbackChange raise {
  self.dispatch_owner()
  let terms = self.batch(id)
  if fact is BuildFor(_, _, key) && !terms.outcomes.contains(key) {
    raise ChangedPreview
  }
  for link in terms.outcomes {
    guard self.book.feedback.links.get(link) is Some(item) else {
      raise CorruptEvidence
    }
    ignore(self.intent(item, Dispatch))
  }
  for ref_ in terms.attachments {
    self.reference(ref_, Dispatch)
  }
  guard self.access.allows(Dispatch, Destination(terms.destination)) &&
    (self.call.service.ports.delivery_proof)(self.call.input.project, id, fact) else {
    raise Denied
  }
  self.reference(fact.reference(), Dispatch)
  Delivered(id, fact)
}

///|
fn FeedbackContext::change(self : FeedbackContext) -> FeedbackChange raise {
  let call = self.call
  let h = self.book.feedback
  if call.input.operation == RecordDelivery {
    return self.delivery(call.reference("handoff"), call.delivery())
  }
  guard self.access.allows(Review, Project) else { raise Denied }
  match call.input.operation {
    AssignFeedback => {
      let item = call.reference("item")
      if h.links.contains(item) {
        ignore(self.outcome(item))
      } else {
        ignore(self.learning(item))
      }
      match call.field("responsible") {
        "me" => Assign(item)
        "none" if h.responsible.get(item) == Some(call.actor) ||
          self.access.actor.actor() == self.access.policy.owner => Release(item)
        _ => raise Denied
      }
    }
    GroupFeedback => {
      let members : WaveMembers = {
        wave: call.reference("wave"),
        evidence: call.refs("evidence"),
        learnings: call.refs("learnings"),
      }
      self.group(members)
      Group(members)
    }
    LinkIntent => {
      let scope = call.input
        .get("scope")
        .map(s => @app.ProjectId(s))
        .unwrap_or(call.input.project)
      let key = call.reference("intent")
      // Bind the policy resource and journal identity to the same canonical URI.
      let intent = try {
        if key.text.has_prefix("mc-intent:") {
          @evidence.Reference(@intent.PortableIntentUri(key.text).as_str())
        } else {
          ignore(@workflow_ledger.WorkItemKey(key.text))
          key
        }
      } catch {
        _ => raise ChangedPreview
      }
      let link : OutcomeLink = {
        learning: call.reference("learning"),
        scope,
        intent,
      }
      ignore(self.intent(link, Review))
      Link(link)
    }
    CheckOutcome => {
      let outcome = call.reference("outcome")
      ignore(self.outcome(outcome))
      let evidence = call.reference("evidence")
      self.reference(evidence, Review)
      let result : CheckDecision = match call.field("result") {
        "pass" => Pass
        "fail" => Fail
        _ => raise ChangedPreview
      }
      Checked({
        outcome,
        build: call.reference("build"),
        revision: call.reference("revision"),
        environment: call.reference("environment"),
        result,
        evidence,
        previous: call.input.get("previous").map(s => @evidence.Reference(s)),
      })
    }
    _ => raise Denied
  }
}

///|
/// Commit uncertainty before any provider I/O. A second request, including
/// one with a new ID after restart, cannot reserve the same outcome again.
async fn WorkbenchCall::feedback_operation(self : WorkbenchCall) -> Unit {
  let svc = self.service.trials.improvements
  let project = self.input.project
  let view = svc.review(project, self.caller)
  let mut send : FeedbackPacket? = None
  let mut preview : (HandoffTerms, FeedbackPacket)? = None
  ignore(
    svc.book(project, book => {
      let ctx : FeedbackContext = {
        book,
        view,
        access: self.authorize(),
        call: self,
      }
      let request = self.receipt_key(self.input.request)
      let mut id = request
      let change : FeedbackChange = match self.input.operation {
        PreviewHandoff => {
          let terms : HandoffTerms = {
            outcomes: self.refs("outcomes"),
            destination: self.reference("destination"),
            steps: self.field("steps"),
            attachments: self.refs("attachments"),
          }
          guard !terms.outcomes
            .iter()
            .any(o => book.feedback.handoff.contains(o)) else {
            raise ChangedPreview
          }
          preview = Some((terms, ctx.packet(terms)))
          return None
        }
        AuthorizeHandoff => {
          ctx.dispatch_owner()
          guard self.reviewed() is Handoff(terms) else { raise ChangedPreview }
          let packet = ctx.packet(terms)
          guard packet.id == self.revision("preview") else {
            raise ChangedPreview
          }
          id = @evidence.Reference(packet.id.to_string())
          if packet.automatic {
            send = Some(packet)
            Unconfirmed(terms)
          } else {
            Prepared(terms)
          }
        }
        _ => ctx.change()
      }
      Some(
        FeedbackEvent({
          id,
          request,
          actor: self.actor,
          at: self.service.trials.now(),
          change,
        }),
      )
    }),
  )
  if preview is Some((terms, packet)) {
    self.remember(packet.id, Handoff(terms))
  }
  if send is Some(packet) &&
    self.service.ports.feedback_provider is Some(provider) {
    let id = @evidence.Reference(packet.id.to_string())
    // A definite refusal before the call releases this reservation only.
    // Once the provider is entered, even a lost receipt must fence retries.
    try {
      let fresh = svc.book(project, _ => None)
      let ctx : FeedbackContext = {
        book: fresh,
        view,
        access: self.authorize(),
        call: self,
      }
      guard fresh.feedback.batches.get(id) is Some(terms) &&
        ctx.packet(terms).id == packet.id else {
        raise ChangedPreview
      }
    } catch {
      ImprovementError::Denied | PromotionError::ChangedPreview as err => {
        let key = self.receipt_key(self.input.request)
        ignore(
          svc.book(project, book => {
            guard book.feedback.authorizations.get(key) == Some(id) &&
              !book.feedback.receipts.contains(id) else {
              return None
            }
            Some(NotAccepted(key))
          }),
        )
        raise err
      }
      err => raise err
    }
    let outcome = provider.handoff(packet) catch { _ => None }
    if outcome is Some(fact) {
      ignore(
        svc.book(project, book => {
          let ctx : FeedbackContext = {
            book,
            view,
            access: self.authorize(),
            call: self,
          }
          let change = ctx.delivery(id, fact)
          Some(
            FeedbackEvent({
              id: improvement_id(ToJson::to_json((id, fact))),
              request: self.receipt_key(self.input.request),
              actor: self.actor,
              at: self.service.trials.now(),
              change,
            }),
          )
        }),
      )
    }
  }
}
