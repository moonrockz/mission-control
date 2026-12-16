///|
/// Store optional text separately. Only the selected text enters IssueContext.
#derive(Eq, Debug)
pub struct IssueChoice {
  decision : @app.IssueDecision
  excerpt : String
  include_text : Bool
}

///|
/// Only this exact, displayed selection may start a provider turn.
#derive(Eq, Debug)
pub struct IssueConsent {
  choice : IssueChoice
  context : @app.IssueContext
  offer : @app.IssuePlanReply
  sources : ReadOnlyArray[@app.IssueExcerpt]
  stamp : String
}

///|
/// Plain text with a local source reference. None means read only.
#derive(Eq, Debug)
pub struct IssueAdvice {
  field : IssueField?
  text : String
  source : String
  picked : Bool
  original : String
}

///|
/// The draft is frozen while advice is open. No advice can trigger a save.
#derive(Eq, Debug)
pub(all) enum IssueAssist {
  Closed
  Choosing(IssueChoice)
  Consent(IssueConsent)
  External(IssueConsent, String, String)
  Suggestions(IssueConsent, ReadOnlyArray[IssueAdvice], String)
}

///|
/// The decision stays the same through selection, consent and review.
pub fn IssueAssist::decision(self : IssueAssist) -> @app.IssueDecision? {
  match self {
    Closed => None
    Choosing(choice) => Some(choice.decision)
    Consent(offer) | External(offer, _, _) | Suggestions(offer, _, _) =>
      Some(offer.choice.decision)
  }
}

///|
fn IssuePlan::advice(
  self : IssuePlan,
  offer : IssueConsent,
  row : @app.IssueSuggestion,
) -> IssueAdvice? {
  guard !row.evidence.is_empty() &&
    offer.sources.iter().any(s => s.reference == row.evidence) else {
    return None
  }
  let (field, original) : (IssueField?, String) = match
    (offer.choice.decision, row.field) {
    (Draft, "why") => (Some(Why), self.proposal.why)
    (Draft, "changes") => (Some(Changes), self.proposal.changes)
    (Draft, "examples") => (Some(Examples), self.proposal.examples)
    (Draft, "questions") => (Some(Questions), self.proposal.questions)
    (Scope, "purpose") if self.row is Some({ product: None, .. }) =>
      (Some(Purpose), self.intent.purpose)
    (Scope, "scope") if self.row is Some({ product: None, .. }) =>
      (Some(Scope), self.intent.scope)
    _ => (None, "")
  }
  Some({
    field,
    original,
    source: row.evidence,
    text: row.text,
    picked: field is Some(_) && original.is_empty(),
  })
}

///|
fn IssueAssist::restart(self : IssueAssist) -> IssueAssist {
  match self {
    Consent(offer) | External(offer, _, _) | Suggestions(offer, _, _) =>
      Choosing(offer.choice)
    _ => self
  }
}

///|
fn IssuePlan::draft_binding(self : IssuePlan) -> String {
  ToJson::to_json((self.proposal, self.intent, self.evidence, self.checks)).stringify()
}

///|
fn IssueConsent::current(
  self : IssueConsent,
  context : @app.IssueContext,
  stamp : String,
  reply : @app.IssuePlanReply,
) -> Bool {
  context == self.context &&
  stamp == self.stamp &&
  reply.stamp == stamp &&
  reply.notice is None &&
  reply.usage == self.offer.usage &&
  self.offer.notice is None &&
  self.offer.usage is Some(_) &&
  reply.guided == self.offer.guided &&
  reply.host == self.offer.host &&
  reply.sources == self.sources
}

///|
fn Model::issue_assist_reply(
  self : Model,
  plan : IssuePlan,
  action : @app.IssuePlanAction,
  reply : @app.IssuePlanReply,
) -> (Model, Array[Effect]) {
  let refuse = () => {
    self.show_issue({
      ..plan,
      assist: Closed,
      problem: Some(
        reply.notice.unwrap_or(
          "The sources changed. Review the selection again.",
        ),
      ),
    })
  }
  match (plan.assist, action) {
    (Choosing(choice), Sources(_, context)) => {
      if reply.usage is Some(_) &&
        reply.notice is None &&
        (reply.stamp.is_empty() || reply.sources.is_empty()) {
        return refuse()
      }
      let offer : IssueConsent = {
        choice,
        context,
        sources: reply.sources,
        stamp: reply.stamp,
        offer: reply,
      }
      self.show_issue({ ..plan, assist: Consent(offer), })
    }
    (Consent(offer), Recheck(_, context, stamp)) if offer.offer.guided &&
      offer.current(context, stamp, reply) => {
      let packet = @app.issue_handoff(
        offer.offer,
        offer.choice.decision,
        plan.draft_binding(),
      ) catch {
        _ => return refuse()
      }
      self.show_issue({ ..plan, assist: External(offer, packet, ""), })
    }
    (External(offer, _, response), Recheck(id, context, stamp)) if offer.offer.guided &&
      offer.current(context, stamp, reply) => {
      let reviewed = @app.issue_return(
        offer.offer,
        offer.choice.decision,
        plan.draft_binding(),
        response,
      ) catch {
        _ =>
          return self.show_issue({
            ..plan,
            problem: Some(
              "The response does not match this request. Check the complete JSON and its source references.",
            ),
          })
      }
      self.issue_assist_reply(
        { ..plan, assist: Consent(offer), },
        Suggest(id, offer.context, stamp),
        reviewed,
      )
    }
    (Consent(offer), Suggest(_, context, stamp)) if offer.current(
        context, stamp, reply,
      ) => {
      let rows = []
      for row in reply.suggestions {
        guard plan.advice(offer, row) is Some(advice) else { return refuse() }
        rows.push(advice)
      }
      guard !rows.is_empty() else { return refuse() }
      self.show_issue({
        ..plan,
        assist: Suggestions(offer, ReadOnlyArray::from_array(rows), ""),
        notice: reply.notice,
      })
    }
    (Suggestions(offer, rows, _), Recheck(_, context, stamp)) if offer.current(
        context, stamp, reply,
      ) => {
      let mut edited = plan
      for row in rows {
        if row.picked && row.field is Some(field) {
          edited = edited.edit(field, row.text)
        }
      }
      self.show_issue({
        ..edited,
        assist: Closed,
        notice: Some("Applied to your draft. Review the text before saving."),
      })
    }
    _ => refuse()
  }
}

///|
fn Model::step_issue_assist(
  self : Model,
  plan : IssuePlan,
  event : IssueEvent,
) -> (Model, Array[Effect]) {
  guard plan.row is Some({ work: { id: Some(id), .. }, .. }) else {
    return (self, [])
  }
  let set = (assist : IssueAssist, focus : Bool) => {
    self.show_issue({ ..plan, assist, problem: None, notice: None, }, focus~)
  }
  match (plan.assist, event) {
    (Closed, Assist(decision)) =>
      set(Choosing({ decision, excerpt: "", include_text: false, }), true)
    (Choosing(choice), Edit(Candidate, value)) if plan.candidates.contains(
        value,
      ) =>
      self.show_issue(
        { ..plan, candidate: value, assist: Choosing(choice), },
        focus=false,
      )
    (Choosing(choice), Edit(Excerpt, text)) =>
      set(Choosing({ ..choice, excerpt: text, }), false)
    (Choosing(choice), ChooseExcerpt) =>
      set(Choosing({ ..choice, include_text: !choice.include_text, }), false)
    (Choosing(choice), ShowSources) => {
      let context : @app.IssueContext = {
        decision: choice.decision,
        candidate: if choice.decision is Related {
          plan.candidate
        } else {
          ""
        },
        excerpt: if choice.decision is (Draft | Scope) && choice.include_text {
          choice.excerpt
        } else {
          ""
        },
      }
      self.ask_issue(plan, Sources(id, context))
    }
    (External(offer, packet, _), Returned(text)) =>
      set(External(offer, packet, text), false)
    (External(offer, _, _), ReadReturn) =>
      self.ask_issue(plan, Recheck(id, offer.context, offer.stamp))
    (Consent(offer), Back)
    | (External(offer, _, _), Back)
    | (Suggestions(offer, _, _), Back) => set(Choosing(offer.choice), true)
    (Consent(offer), Ask) if offer.offer.usage
      is Some(Subscription | ExistingConnection) &&
      offer.offer.guided &&
      offer.offer.notice is None =>
      self.ask_issue(plan, Recheck(id, offer.context, offer.stamp))
    (Consent(offer), Ask) if offer.offer.usage
      is Some(ApiKey | ExistingConnection) &&
      !offer.offer.guided &&
      offer.offer.notice is None =>
      self.ask_issue(plan, Suggest(id, offer.context, offer.stamp))
    (Suggestions(offer, rows, _), Edit(Answer, text)) =>
      set(Suggestions(offer, rows, text), false)
    (
      Suggestions({ choice: { decision: Related, .. }, .. }, _, _),
      Existing(true),
    ) =>
      self.show_issue({
        ..plan,
        assist: Closed,
        existing: true,
        page: Proposal,
      })
    (Suggestions(offer, rows, answer), Select(_) | Revise(_, _) | AnswerScope) => {
      let changed = []
      for index, row in rows {
        let revised = match event {
          Select(i) if i == index && row.field is Some(_) =>
            { ..row, picked: !row.picked, }
          Revise(i, text) if i == index && row.field is Some(_) =>
            { ..row, text, }
          AnswerScope if row.field is (Some(Changes) | Some(Scope)) &&
            !answer.trim().is_empty() =>
            { ..row, text: row.text + "\n" + answer.trim().to_owned(), }
          _ => row
        }
        changed.push(revised)
      }
      set(
        Suggestions(
          offer,
          ReadOnlyArray::from_array(changed),
          if event is AnswerScope {
            ""
          } else {
            answer
          },
        ),
        false,
      )
    }
    (Suggestions(offer, rows, _), Apply) => {
      guard rows.iter().any(row => row.picked) &&
        !rows.iter().any(row => row.picked && row.text.trim().is_empty()) else {
        return self.show_issue({
          ..plan,
          problem: Some(
            "Select at least one field. Enter text or clear its checkbox.",
          ),
        })
      }
      self.ask_issue(plan, Recheck(id, offer.context, offer.stamp))
    }
    _ => (self, [])
  }
}
