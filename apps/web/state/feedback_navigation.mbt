///|
/// Keep only the identifiers needed to reopen a fresh report. The target
/// project may still be resolving its default workspace when Plan opens.
#derive(Eq, Debug)
pub struct FeedbackReturn {
  source : @app.ProjectId
  target : @app.ProjectId
  outcome : String
  key : String
}

///|
// A portable URI points to the product document, while origin_path belongs
// to the framework. Match the complete back-link, including product and path.
fn feedback_matches_intent(item : @app.WireIntentItem, key : String) -> Bool {
  if !key.has_prefix("mc-intent:") {
    return item.id == key || item.slug == key
  }
  item.packet.documents
  .iter()
  .any(doc => {
    doc.source_lines
    .iter()
    .any(line => {
      line.contains("mc-intent:") &&
      @intent.extract_portable_intent_uris(line)
      .iter()
      .any(uri => uri.as_str() == key)
    })
  })
}

///|
fn FeedbackReturn::resolve(
  self : FeedbackReturn,
  intent : @app.WorkspaceIntent,
) -> @app.WireIntentItem? {
  let matches = intent.items.filter(item => {
    feedback_matches_intent(item, self.key)
  })
  if matches.length() == 1 {
    matches.get(0)
  } else {
    None
  }
}

///|
/// Keep the subject project fixed as the search moves through journals.
#derive(Eq, Debug)
pub struct FeedbackLookup {
  scope : @app.ProjectId
  target : String
  item : @app.WireIntentItem?
  remaining : ReadOnlyArray[@app.ProjectId]
}

///|
fn Model::feedback_lookup(
  self : Model,
  scope : @app.ProjectId,
  target : String,
) -> FeedbackLookup {
  let item = self
    .active_live_intent()
    .bind(intent => {
      intent.items
      .iter()
      .find_first(i => {
        target == "intent:" + i.id || target == "intent:" + i.slug
      })
    })
  {
    scope,
    target,
    item,
    remaining: self.projects
    .unwrap_or([])
    .filter(p => p.id != scope)
    .map(p => p.id),
  }
}

///|
fn FeedbackLookup::matches(
  self : FeedbackLookup,
  row : @app.FeedbackRow,
) -> Bool {
  guard row.get("scope") == Some(self.scope.to_string()) else { return false }
  if row.get("target") == Some(self.target) {
    return true
  }
  guard self.item is Some(item) else { return false }
  if row.get("target") == Some("intent:" + item.id) {
    return true
  }
  guard row.kind == IntentLink && row.get("intent") is Some(key) else {
    return false
  }
  feedback_matches_intent(item, key)
}

///|
/// An explicit related-record request checks the local journal first. Stop
/// at the first authorized match and never display another journal's errors.
fn Workbench::lookup_next(
  self : Workbench,
  lookup : FeedbackLookup,
  project : @app.ProjectId,
  nonce : String,
  effects : Array[Effect],
) -> Workbench {
  if self.report(project) is Some(report) &&
    report.feedback.iter().find_first(row => lookup.matches(row)) is Some(row) {
    return {
      ..self,
      project: Some(project),
      reports: [report],
      related: None,
      selected: Some(row.id),
      stage: feedback_stage(row),
      notice: None,
    }
  }
  let scoped = {
    ..self,
    reports: self.reports.filter(r => r.project == lookup.scope),
  }
  if lookup.remaining.get(0) is Some(next) {
    let request = scoped.issue(nonce, next, Overview, [], effects)
    return {
      ..request,
      related: Some({
        ..lookup,
        remaining: lookup.remaining.filter(p => p != next),
      }),
    }
  }
  {
    ..scoped,
    related: None,
    notice: Some("No accessible feedback linked to " + lookup.target + "."),
  }
}
