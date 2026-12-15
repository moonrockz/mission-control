///|
fn feedback_target(subject : @evidence.Subject) -> String {
  match subject {
    General => "general"
    Project(x) => "project:" + x.text
    Component(x) => "component:" + x.text
    Capability(x) => "capability:" + x.text
    Journey(x) => "journey:" + x.text
    Workflow(x) => "workflow:" + x.text
    Practice(x) => "practice:" + x.text
    Intent(x) => "intent:" + x.text
    Product(p) => "product:" + p.to_string()
    Work(w) => "work:" + w.to_string()
    Run(r) => "run:" + r.to_string()
    Step(s) =>
      "step:" +
      s.run.to_string() +
      ":" +
      s.stage.to_string() +
      ":" +
      s.step.to_string()
  }
}

///|
fn FeedbackContext::row(
  self : FeedbackContext,
  kind : @app.FeedbackKind,
  id : String,
  title : String,
  state : String,
  values : Array[(String, String)],
  action? : @app.FeedbackAction,
  subject? : @evidence.Reference,
) -> Unit {
  let fields : Array[@app.ImprovementField] = []
  let lines = []
  for (name, value) in values {
    if !value.is_empty() {
      fields.push({ name, value, })
      lines.push(name + " · " + value)
    }
  }
  // Hints apply to this reader and this projection only. Every command
  // still checks the live policy and journal under the writer lock.
  let reviewer = self.access.allows(Review, Project)
  let owner = self.access.actor.actor() == self.access.policy.owner
  if reviewer && subject is Some(key) {
    let assigned = self.book.feedback.responsible.contains(key)
    let mine = self.mine(key)
    if kind is Claim &&
      (!assigned || mine) &&
      (state == "Pending" || state == "Deferred") {
      fields.push({ name: "can_review", value: "true", })
    }
    if (kind is Claim && (state == "Pending" || state == "Deferred")) ||
      (kind is IntentLink && state != "Verified" && state != "Replaced") {
      if assigned && (mine || owner) {
        fields.push({ name: "can_release", value: "true", })
      } else if !assigned && state != "Deferred" {
        fields.push({ name: "can_assign", value: "true", })
      }
    }
  }
  if owner &&
    kind is (IntentLink | Handoff) &&
    self.access.allows(Dispatch, Project) {
    fields.push({ name: "can_dispatch", value: "true", })
  }
  self.call.feedback.push({
    kind,
    id,
    title,
    state,
    action,
    detail: lines.join("\n"),
    fields: ReadOnlyArray::from_array(fields),
  })
}

///|
fn FeedbackContext::observation_row(
  self : FeedbackContext,
  r : @evidence.Record,
  title : String,
  unavailable : String,
) -> Unit raise {
  let scope = feedback_scope(r)
  let values = [
    ("target", feedback_target(r.key.subject)),
    ("at", r.at.iso8601()),
  ]
  match r.key.source {
    Person(a) | Agent(a) => {
      values.push(("author", a.subject.text))
      values.push(("issuer", a.issuer.text))
      values.push(
        ("source", if r.key.source is Agent(_) { "agent" } else { "person" }),
      )
    }
    _ => values.push(("source", ToJson::to_json(r.key.source).stringify()))
  }
  if r.fact is Reported(f) {
    values.push(
      ("links", f.supporting.iter().map(x => x.text).collect().join(",")),
    )
    if f.capture is Some(c) {
      values.push(("context", c.context.unwrap_or("")))
      if c.build is Some(b) {
        values.push(("build", b.text))
      }
      if c.environment is Some(e) {
        values.push(("environment", e.text))
      }
    }
  } else {
    values.push(("links", r.evidence.text))
  }
  values.push(("scope", scope.to_string()))
  self.row(
    Observation,
    observation_id(r.key),
    title,
    if unavailable.is_empty() {
      "Recorded"
    } else {
      "Unavailable"
    },
    values,
  )
}

///|
fn FeedbackContext::mine(
  self : FeedbackContext,
  id : @evidence.Reference,
) -> Bool {
  self.access.allows(Review, Project) &&
  self.book.feedback.responsible.get(id) == Some(self.call.actor)
}

///|
fn FeedbackContext::claim_row(
  self : FeedbackContext,
  l : @improvements.Learning,
  status : String,
  source : String,
) -> Unit raise {
  let ids = l.citations.map(key => observation_id(key)).iter().collect()
  let fields = [
    ("evidence", ids.join(",")),
    ("predecessors", l.predecessors.iter().map(x => x.text).collect().join(",")),
    ("author", l.actor.subject.text),
    ("source", source),
  ]
  if l.reviewer is Some(person) {
    fields.push(("reviewer", person.subject.text))
  }
  if self.book.feedback.responsible.get(l.id) is Some(person) {
    fields.push(("responsible", person.subject.text))
  }
  let state = if self.book.claims
    .iter()
    .any(next => next.predecessors.contains(l.id)) {
    "Replaced"
  } else {
    status
  }
  self.row(
    Claim,
    l.id.text,
    l.claim.text,
    state,
    fields,
    subject=l.id,
    action?=if state == "Pending" && self.mine(l.id) {
      Some(Review)
    } else {
      None
    },
  )
}

///|
fn FeedbackContext::link_row(
  self : FeedbackContext,
  id : @evidence.Reference,
) -> Unit raise {
  let h = self.book.feedback
  let link = self.outcome(id)
  let claim = self.learning(link.learning)
  let fields = [
    ("learning", link.learning.text),
    ("intent", link.intent.text),
    ("scope", link.scope.to_string()),
  ]
  let journey = self.view.selection(self.access, claim.citations)
  let contexts = []
  for o in journey {
    if o.record.fact
      is Reported({ capture: Some({ context: Some(text), .. }), .. }) {
      contexts.push(text)
    }
  }
  fields.push(("context", contexts.join("\n")))
  fields.push(
    (
      "observations",
      claim.citations.map(k => observation_id(k)).iter().collect().join(","),
    ),
  )
  let mut state = "Linked"
  let mut action : @app.FeedbackAction? = None
  if h.responsible.get(id) is Some(person) {
    fields.push(("responsible", person.subject.text))
  }
  let stale = self.book.claims
    .iter()
    .any(next => next.predecessors.contains(link.learning))
  if h.handoff.get(id) is Some(batch) {
    let terms = self.batch(batch)
    fields.push(("handoff", batch.text))
    fields.push(("steps", terms.steps))
    state = "Waiting"
    // Later deliveries for a sibling cannot move a passed check to another build.
    let delivery = match h.attempts.get(id) {
      Some((_, { result: Pass, build, revision, .. })) =>
        Some(Build(build, revision))
      _ => h.builds.get(id)
    }
    if delivery is Some(Build(build, revision)) {
      fields.push(("build", build.text))
      fields.push(("revision", revision.text))
      state = "Ready"
      if self.mine(id) {
        action = Some(Check)
      }
    }
    if h.attempts.get(id) is Some((previous, attempt)) {
      fields.push(("previous", previous.text))
      fields.push(("evidence", attempt.evidence.text))
      if attempt.result == Pass {
        state = "Verified"
        action = None
      } else {
        state = "Reopened"
        if self.mine(id) {
          action = Some(FollowUp)
        }
      }
    }
  } else if stale {
    state = "Replaced"
  }
  self.row(
    IntentLink,
    id.text,
    claim.claim.text,
    state,
    fields,
    action?,
    subject=id,
  )
}

///|
fn FeedbackContext::handoff_row(
  self : FeedbackContext,
  id : @evidence.Reference,
  terms : HandoffTerms,
  state : String,
  preview~ : Bool = false,
) -> Unit raise {
  let lines = []
  for outcome in terms.outcomes {
    guard self.book.feedback.links.get(outcome) is Some(link) else {
      raise CorruptEvidence
    }
    let learning = self.learning(link.learning)
    lines.push(
      link.scope.to_string() +
      " / " +
      link.intent.text +
      " · " +
      learning.claim.text +
      " (" +
      learning.id.text +
      ")",
    )
  }
  self.row(
    if preview {
      Preview
    } else {
      Handoff
    },
    id.text,
    terms.destination.text,
    state,
    [
      ("outcomes", terms.outcomes.map(x => x.text).join(",")),
      ("destination", terms.destination.text),
      ("claims", lines.join("\n")),
      ("attachments", terms.attachments.map(x => x.text).join(",")),
      ("steps", terms.steps),
    ],
  )
}

///|
fn FeedbackContext::history_rows(self : FeedbackContext) -> Unit raise {
  let h = self.book.feedback
  for (id, action, actor, next) in self.book.decisions {
    ignore(self.learning(id)) catch {
      _ => continue
    }
    let fields = [("learning", id.text), ("reviewer", actor.subject.text)]
    let state = match action {
      Accept => "Accepted"
      Dismiss => "Dismissed"
      Defer => "Deferred"
      Refine(_) | Merge(_, _) => {
        ignore(self.learning(next)) catch {
          _ => continue
        }
        fields.push(("successor", next.text))
        if action is Merge(peer, _) {
          fields.push(("peer", peer.text))
        }
        if action is Refine(_) {
          "Refined"
        } else {
          "Combined"
        }
      }
    }
    self.row(
      Decision,
      improvement_id(ToJson::to_json((id, action, actor))).text,
      state,
      state,
      fields,
    )
  }
  // Reuse only this reader's projection. Observations and claims have
  // already passed the same access checks as wave members. Replay puts
  // each link and handoff before any attempt or delivery that cites it.
  let observations = Set([])
  let claims = Set([])
  let links = Set([])
  let batches = Set([])
  for row in self.call.feedback {
    match row.kind {
      Observation => observations.insert(row.id)
      Claim => claims.insert(row.id)
      _ => ()
    }
  }
  for record in h.events {
    let id = record.id
    match record.change {
      Assign(_) | Release(_) => ()
      Group(m) => {
        if !m.evidence.iter().all(key => observations.contains(key.text)) ||
          !m.learnings.iter().all(key => claims.contains(key.text)) {
          continue
        }
        self.row(Wave, id.text, m.wave.text, "Grouped", [
          ("wave", m.wave.text),
          ("evidence", m.evidence.map(x => x.text).join(",")),
          ("learnings", m.learnings.map(x => x.text).join(",")),
        ])
      }
      Link(_) => {
        self.link_row(id) catch {
          ImprovementError::Denied => continue
          err => raise err
        }
        links.insert(id)
      }
      Prepared(_) | Unconfirmed(_) => {
        let terms = self.batch(id) catch { _ => continue }
        let state = if terms.outcomes.iter().all(o => h.builds.contains(o)) {
          "Delivered"
        } else if h.receipts.contains(id) {
          "Confirmed"
        } else if record.change is Prepared(_) {
          "Prepared"
        } else {
          "Unconfirmed"
        }
        self.handoff_row(id, terms, state)
        batches.insert(id)
      }
      Delivered(batch, fact) => {
        if !batches.contains(batch) {
          continue
        }
        let fields = [
          ("handoff", batch.text),
          ("kind", fact.name()),
          ("reference", fact.reference().text),
          ("author", record.actor.subject.text),
          ("at", record.at.iso8601()),
        ]
        match fact {
          Build(_, revision) => fields.push(("revision", revision.text))
          BuildFor(_, revision, key) => {
            fields.push(("revision", revision.text))
            fields.push(("outcome", key.text))
          }
          _ => ()
        }
        self.row(Delivery, id.text, fact.reference().text, fact.name(), fields)
      }
      Checked(c) => {
        if !links.contains(c.outcome) {
          continue
        }
        let fields = [
          ("outcome", c.outcome.text),
          ("build", c.build.text),
          ("revision", c.revision.text),
          ("environment", c.environment.text),
          ("evidence", c.evidence.text),
          ("result", if c.result == Pass { "pass" } else { "fail" }),
          ("author", record.actor.subject.text),
          ("at", record.at.iso8601()),
        ]
        if c.previous is Some(previous) {
          fields.push(("previous", previous.text))
        }
        self.row(
          Attempt,
          id.text,
          c.build.text,
          if c.result == Pass {
            "Passed"
          } else {
            "Failed"
          },
          fields,
        )
      }
    }
  }
  if self.call.input.operation == PreviewHandoff &&
    self.call.preview is Some(id) &&
    self.call.service.previews.get(
      (self.call.input.project, self.call.actor, id),
    )
    is Some(Handoff(terms)) {
    let packet = self.packet(terms)
    guard packet.id == id else { raise ChangedPreview }
    guard !terms.outcomes.iter().any(o => h.handoff.contains(o)) else {
      raise ChangedPreview
    }
    self.handoff_row(
      @evidence.Reference(id.to_string()),
      terms,
      if !packet.automatic {
        "Manual"
      } else {
        "Provider"
      },
      preview=true,
    )
  }
}
