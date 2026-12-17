///|
/// Independent drafts name a product or work item. A child pins the parent version.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum PlanStart {
  Product(@app.RunProductRef)
  Work(@app.WorkItemRef)
  Child(@app.LiveRunId, Int64)
}

///|
/// Each producer can supply only draft content and a selection of revisions.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DraftContent {
  change : @evidence.Reference
  measure : @evidence.Reference
}

///|
/// Durable cause for a draft, independent of the human review decision.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum DraftOrigin {
  Manual
  Assisted
  Trigger(@app.LiveRunId)
}

///|
#derive(ToJson, FromJson)
priv struct PlanRecord {
  key : @evidence.Reference
  run : @app.LiveRunId
  actor : @evidence.Author
  origin : DraftOrigin
  request : @evidence.Reference
  start : PlanStart
  revisions : Array[@evidence.Reference]
  content : DraftContent
}
