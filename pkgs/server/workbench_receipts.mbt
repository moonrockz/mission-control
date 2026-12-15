///|
/// Keep only a stable result reference. The journal must not copy feedback,
/// agent text, workflow source or other potentially restricted content.
fn WorkbenchCall::expected(self : WorkbenchCall) -> String? raise {
  let input = self.input
  let key = @evidence.Reference(input.request)
  let project = input.project
  let actor = self.actor
  match input.operation {
    Defer => input.get("learning")
    AuthorizeHandoff => input.get("preview")
    AssignFeedback
    | GroupFeedback
    | LinkIntent
    | PreviewHandoff
    | RecordDelivery
    | CheckOutcome => None
    Feedback =>
      Some(
        observation_id({
          project,
          source: Person(actor),
          subject: self.target(),
          occurrence: key,
        }),
      )
    Detect => Some(self.receipt_key(input.request).text)
    Assist | Suggest => {
      let origin : @improvements.Origin = if input.operation == Assist {
        Assisted
      } else {
        Person
      }
      Some(improvement_id(ToJson::to_json((project, actor, origin, key))).text)
    }
    Draft | AssistDraft =>
      Some(
        plan_key(
          project,
          actor,
          if input.operation == Draft {
            Manual
          } else {
            Assisted
          },
          key,
        ).text,
      )
    Combine | Refine => {
      let action : @improvements.Review = if input.operation == Combine {
        Merge(self.reference("peer"), self.reference("claim"))
      } else {
        Refine(self.reference("claim"))
      }
      Some(
        improvement_id(
          ToJson::to_json((project, self.reference("learning"), action, actor)),
        ).text,
      )
    }
    Accept | Dismiss => input.get("learning")
    ApproveTrial | ApprovePromotion | Adopt => input.get("preview")
    CancelTrial => input.get("trial")
    Submit => input.get("plan")
    ApproveClosure | CloseIssue | DeclineClosure => input.get("attempt")
    Reconcile => input.get("decision")
    Prepare => input.get("promotion")
    Overview | PreviewTrial | PreviewPromotion | PreviewAdoption | History =>
      None
  }
}

///|
/// Only the freshly authorized projection may supply evidence of an
/// interrupted operation. Matching state does not prove who wrote it.
fn WorkbenchReceipt::matches(
  self : WorkbenchReceipt,
  row : @app.ImprovementItem,
) -> Bool {
  guard Some(row.id) == self.expected else { return false }
  match self.operation {
    "feedback" => row.kind == Evidence
    "detect" => row.kind == Receipt
    "assist" | "suggest" | "combine" | "refine" => row.kind == Learning
    "accept" => row.kind == Learning && row.state == Some("Accepted")
    "defer" => row.kind == Learning && row.state == Some("Deferred")
    "dismiss" => row.kind == Learning && row.state == Some("Dismissed")
    "draft" | "assist-draft" => row.kind == Plan
    "submit" =>
      row.kind == Plan &&
      row.state
      is Some("trial-decision" | "trial-evaluation" | "promotion-decision")
    "approve-trial" => row.kind == Trial
    "cancel-trial" => row.kind == Trial && row.state == Some("cancelled")
    "approve-promotion" | "adopt" => row.kind == Promotion
    "reconcile" => row.kind == Outcome
    "approve-closure" => row.kind == Effect && row.state == Some("approved")
    "decline-closure" => row.kind == Effect && row.state == Some("declined")
    "close-issue" => row.kind == Effect && row.state == Some("closed")
    _ => false
  }
}

///|
async fn WorkbenchCall::history(self : WorkbenchCall) -> Unit {
  let lookup = self.field("lookup")
  let key = self.receipt_key(lookup)
  let book = self.service.trials.improvements.book(self.input.project, _ => None)
  guard book.receipts.get(key) is Some(r) && r.actor == self.actor else {
    raise Denied
  }
  let result = self.rows.iter().find_first(row => r.matches(row))
  let authorization = book.feedback.authorizations.get(key)
  let handoff = self.feedback
    .iter()
    .find_first(row => {
      row.kind == Handoff && authorization is Some(id) && row.id == id.text
    })
  let outcome = if r.operation == "authorize-handoff" && handoff is Some(row) {
    " · " + row.state + " · " + row.id
  } else if r.operation == "authorize-handoff" && book.completed.contains(key) {
    " · authorization recorded · delivery details unavailable"
  } else if book.completed.contains(key) {
    " confirmed"
  } else if book.refused.contains(key) {
    " refused · refresh before a new decision"
  } else if result is Some(_) {
    " · matching result recorded · review before retrying"
  } else {
    " unconfirmed · check history before retrying"
  }
  let detail = r.at.iso8601() + result.map(row => " · " + row.id).unwrap_or("")
  self.rows.insert(0, {
    kind: Receipt,
    id: lookup,
    title: r.operation + outcome,
    detail,
    waiting: false,
    run: None,
    version: None,
    state: None,
    parent: None,
    trial: None,
    next: None,
  })
}
