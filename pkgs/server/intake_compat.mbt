///|
/// Schema 1 remains readable by previous releases, including reservations.
#derive(ToJson, FromJson)
priv struct IssueRecord {
  schema : Int32
  target : @app.WorkspaceRef
  id : @app.WorkItemRef
  issue : @app.IssueSnapshot
  observed_at : @app.UnixMillis
  promotion : Reservation[@app.IssueSnapshot]?
  delivery : Publication?
}

///|
fn[S, T] Reservation::with_observation(
  self : Reservation[S],
  observation : T,
) -> Reservation[T] {
  {
    input: self.input,
    discovery: self.discovery,
    uri: self.uri,
    observation,
    draft: self.draft,
    view: self.view,
  }
}

///|
fn decode_tracked(json : Json) -> Tracked raise {
  match json {
    { "schema": 1, .. } => {
      let old : IssueRecord = @json.from_json(json)
      {
        schema: 1,
        target: old.target,
        id: old.id,
        source: Issue(old.issue),
        observed_at: old.observed_at,
        promotion: old.promotion.map(p => {
          p.with_observation(@app.WorkSource::Issue(p.observation))
        }),
        delivery: old.delivery,
      }
    }
    { "schema": 2, .. } => {
      let row : Tracked = @json.from_json(json)
      guard row.source is Discussion(_) else {
        fail("Invalid Discussion record.")
      }
      row
    }
    { "schema": 3, .. } => {
      let row : Tracked = @json.from_json(json)
      guard row.source is Actions(a) &&
        a.confirmation is None &&
        row.observed_at.to_int64() >= 0L &&
        row.promotion.map(p => p.observation == row.source).unwrap_or(true) &&
        ToJson::to_json(row) == json else {
        fail("Invalid Actions record.")
      }
      row
    }
    _ => fail("Unknown work schema.")
  }
}

///|
fn encode_tracked(row : Tracked) -> Json raise {
  guard row.source is Issue(issue) else { return ToJson::to_json(row) }
  let promotion = match row.promotion {
    None => None
    Some(p) => {
      guard p.observation is Issue(snapshot) else {
        fail("Invalid issue reservation.")
      }
      Some(p.with_observation(snapshot))
    }
  }
  ToJson::to_json(IssueRecord::{
    schema: 1,
    target: row.target,
    id: row.id,
    issue,
    observed_at: row.observed_at,
    promotion,
    delivery: row.delivery,
  })
}

///|
fn discussion_id(id : @app.WorkItemRef) -> Bool {
  id.to_string().has_prefix("work-discussion-")
}

///|
fn source_id(
  target : @app.WorkspaceRef,
  source : @app.WorkSource,
) -> @app.WorkItemRef raise {
  match source {
    Issue(i) => @core.IssueKey(target, i.node_id).work_item()
    Actions(a) => @core.action_work_id(target, @core.FailedAttempt(a))
    Discussion(d) => {
      @core.check_discussion_snapshot(d)
      @core.DiscussionKey(target, d.node_id).work_item()
    }
  }
}

///|
fn issue_reply(reply : @app.WorkReply) -> @app.IntakeReply {
  match reply {
    Refused(reason) => Refused(reason)
    Items(rows) => {
      let result = []
      for row in rows {
        guard row.as_issue() is Some(issue) else {
          return Refused("Expected an issue.")
        }
        result.push(issue)
      }
      Items(result)
    }
  }
}

///|
/// Check the old contract before any source read or mutation.
async fn App::query_intake(
  self : App,
  req : @app.QueryIntake,
) -> @app.IntakeReply noraise {
  let allowed = match req.query {
    Inspect(url) => @core.IssueLocator::parse(url) is Some(_)
    Show(id) => !discussion_id(id)
    Preview(input) => !discussion_id(input.item)
    List => true
  }
  if !allowed {
    return Refused("Use a GitHub issue for this command.")
  }
  issue_reply(self.query_work(req, issues_only=true))
}

///|
async fn App::change_intake(
  self : App,
  req : @app.ChangeIntake,
) -> @app.IntakeReply noraise {
  let allowed = match req.change {
    Track(url, _) => @core.IssueLocator::parse(url) is Some(_)
    Promote(input, _) => !discussion_id(input.item)
    Materialize(input) => !discussion_id(input.item)
  }
  if !allowed {
    return Refused("Use a GitHub issue for this command.")
  }
  issue_reply(self.change_work(req))
}
