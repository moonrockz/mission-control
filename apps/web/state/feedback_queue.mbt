///|
/// Only the service decides whether a row needs this person's attention.
#derive(Eq, Debug)
pub(all) enum FeedbackStage {
  Collect
  ReviewOutcomes
  Dispatch
  Verify
  History
  Trials
}

///|
pub fn FeedbackStage::label(self : FeedbackStage) -> String {
  match self {
    Collect => "Collect"
    ReviewOutcomes => "Review"
    Dispatch => "Dispatch"
    Verify => "Verify"
    History => "History"
    Trials => "Evidence and trials"
  }
}

///|
pub fn feedback_stage(row : @app.FeedbackRow) -> FeedbackStage {
  match (row.kind, row.state) {
    (Observation, _) => Collect
    (Claim, "Pending" | "Deferred") => ReviewOutcomes
    (Claim, "Accepted")
    | (IntentLink, "Linked" | "Waiting")
    | (Handoff, "Prepared" | "Unconfirmed" | "Confirmed")
    | (Preview, _) => Dispatch
    (IntentLink, "Ready" | "Reopened") => Verify
    _ => History
  }
}

///|
/// Follow explicit links only. Free-form evidence references on an attempt
/// are not observation IDs, even when the two strings happen to match.
pub fn feedback_links(row : @app.FeedbackRow) -> Array[String] {
  let keys = match row.kind {
    Observation => []
    Claim => ["evidence", "predecessors"]
    Wave => ["evidence", "learnings"]
    IntentLink => ["learning", "handoff", "previous"]
    Preview | Handoff => ["outcomes"]
    Delivery =>
      if row.get("outcome") is Some(_) {
        ["outcome"]
      } else {
        ["handoff"]
      }
    Attempt => ["outcome", "previous"]
    Decision => ["learning", "successor", "peer"]
  }
  let ids = []
  for key in keys {
    if row.get(key) is Some(value) {
      for id in value.split(",") {
        ids.push(id.to_owned())
      }
    }
  }
  ids
}

///|
/// A named wave may have several membership records. Include downstream
/// evidence of delivery without pulling unrelated outcomes into the wave.
pub fn feedback_in_wave(
  rows : ReadOnlyArray[@app.FeedbackRow],
  wave : String,
) -> ReadOnlyArray[@app.FeedbackRow] {
  if wave.is_empty() {
    return rows
  }
  let members : Map[String, Bool] = Map([])
  for r in rows {
    if r.kind is Wave && r.get("wave") == Some(wave) {
      members[r.id] = true
      for id in feedback_links(r) {
        members[id] = true
      }
    }
  }
  for
    kind in [
      @app.FeedbackKind::Claim,
      IntentLink,
      Handoff,
      Delivery,
      Attempt,
      Decision,
    ] {
    for r in rows {
      if r.kind == kind &&
        feedback_links(r).iter().any(id => members.contains(id)) {
        members[r.id] = true
      }
    }
  }
  rows.filter(r => members.contains(r.id))
}

///|
fn Workbench::browse(
  self : Workbench,
  stage : FeedbackStage,
  selected : String?,
  wave : String,
) -> Workbench {
  {
    ..self.clear_impact(),
    stage,
    selected,
    wave,
    verb: Overview,
    fields: [],
    notice: None,
  }
}

///|
/// An overview can move responsibility without changing the visible stage.
fn Workbench::editor_available(
  self : Workbench,
  row : @app.FeedbackRow,
  report : @app.ImprovementReport,
) -> Bool {
  match self.verb {
    Accept | Dismiss | Refine | Defer | Combine => {
      guard row.get("can_review") == Some("true") else { return false }
      if self.verb == Defer {
        return row.state == "Pending"
      }
      let peer = self.value("peer")
      self.verb != Combine ||
      peer.is_empty() ||
      report.feedback
      .iter()
      .any(r => {
        r.id == peer &&
        r.kind == Claim &&
        r.state == "Pending" &&
        r.get("can_review") == Some("true")
      })
    }
    AssignFeedback =>
      if self.value("responsible") == "me" {
        row.get("can_assign") == Some("true")
      } else {
        row.get("can_release") == Some("true")
      }
    RecordDelivery | PreviewHandoff => row.get("can_dispatch") == Some("true")
    _ => true
  }
}

///|
/// Select a new record by identity from the acknowledgment. A missing
/// selection must never silently point a personal action to another row.
fn Workbench::after_report(
  self : Workbench,
  report : @app.ImprovementReport,
) -> Workbench {
  if self.stage is Trials || self.project != Some(report.project) {
    return self
  }
  if report.operation is Overview && self.selected is Some(id) {
    if report.feedback.iter().find_first(r => r.id == id) is Some(row) {
      let stage = feedback_stage(row)
      if self.verb != Overview &&
        (
          stage != self.stage ||
          !self.editor_available(row, report) ||
          (
            self.verb == CheckOutcome &&
            (
              row.action is None ||
              row.get("build") != Some(self.value("build")) ||
              row.get("revision") != Some(self.value("revision")) ||
              row.get("previous").unwrap_or("") != self.value("previous")
            )
          ) ||
          (
            self.verb == PreviewHandoff &&
            self
            .value("outcomes")
            .split(",")
            .any(key => {
              !report.feedback
              .iter()
              .any(link => {
                link.kind == IntentLink &&
                link.state == "Linked" &&
                link.id == key.to_owned()
              })
            })
          )
        ) {
        return {
          ..self,
          stage,
          verb: Overview,
          fields: [],
          notice: Some("This feedback changed. Review the current record."),
        }
      }
      return { ..self, stage, }
    }
    return {
      ..self,
      fields: [],
      verb: Overview,
      notice: Some("This feedback is no longer available."),
    }
  }
  let pick : @app.FeedbackKind? = match report.operation {
    Suggest | Combine | Refine => Some(Claim)
    LinkIntent => Some(IntentLink)
    PreviewHandoff => Some(Preview)
    AuthorizeHandoff => Some(Handoff)
    _ => None
  }
  let row = match pick {
    Some(kind) => {
      let prior = Set([])
      for id in self.prior {
        prior.insert(id)
      }
      let fresh = report.feedback.filter(r => {
        r.kind == kind && !prior.contains(r.id)
      })
      if fresh.length() == 1 {
        fresh.get(0)
      } else {
        None
      }
    }
    None => report.feedback.iter().find_first(r => Some(r.id) == self.selected)
  }
  if row is Some(r) {
    return {
      ..self,
      stage: feedback_stage(r),
      selected: Some(r.id),
      prior: [],
      wave: if r.kind is Preview {
        ""
      } else {
        self.wave
      },
    }
  }
  { ..self, prior: [], }
}
