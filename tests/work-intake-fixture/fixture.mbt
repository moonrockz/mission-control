///|
pub let url = "https://github.com/example/calendar/issues/42"

///|
pub(all) struct Fixture {
  mut online : Bool
  mut node : String
}

///|
pub impl @core.IssueSource for Fixture with fn issue(self, _, locator) {
  if !self.online {
    return Done(Err(Unavailable(NotInstalled)))
  }
  Done(
    Ok({
      url: locator.url(),
      node_id: self.node,
      title: if self.node == "I_long" {
        "x".repeat(161)
      } else {
        "Missing reminder"
      },
      state: "open",
    }),
  )
}

///|
pub async fn serve_once(
  home : @core.InstanceFolder,
  fixture : Fixture,
  actions~ : Attempts = Attempts::{ calls: 0, page: None, },
  boards~ : Boards = Boards::{ calls: 0, page: None, },
  run : async (@server.RunningServer) -> Unit,
) -> Unit {
  let ready = @aqueue.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        { folder: home, port: Free, version: @contracts.version(), },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
        issue_source=fixture,
        discussion_source=fixture,
        project_item_source=boards,
        action_source=actions,
      )
    })
    let server = ready.get()
    run(server)
    server.stop()
    serving.wait()
  })
}

///|
pub impl @core.DiscussionSource for Fixture with fn discussion(self, _, locator) {
  if !self.online {
    return Done(Err(NotInstalled))
  }
  Done(
    Ok({
      url: locator.url(),
      node_id: self.node,
      title: if self.node == "D_long" {
        "x".repeat(161)
      } else {
        "Silence reminders at night"
      },
      answered: true,
    }),
  )
}

///|
/// A provider page that goes offline when the test removes it.
pub(all) struct Boards {
  mut calls : Int32
  mut page : String?
}

///|
pub impl @core.ProjectItemSource for Boards with fn project_items(
  self,
  _,
  lookup,
) {
  self.calls += 1
  guard self.page is Some(page) else { return Done(Err(NotInstalled)) }
  let result : Result[
    ReadOnlyArray[@app.ProjectObservation],
    @core.GitHubFailure,
  ] = Ok(lookup.decode(page)) catch { _ => Err(Failed("invalid fixture")) }
  Done(result)
}

///|
/// One membership for the P42 fixture. Two boards can share a title.
pub fn board(
  n : Int32,
  status : String,
  item~ : String = "",
  title~ : String = "Calendar",
) -> String {
  let id = if item.is_empty() { "IT_\{n}" } else { item }
  let field = if status.is_empty() {
    "null"
  } else {
    "{\"__typename\":\"ProjectV2ItemFieldSingleSelectValue\",\"name\":\"\{status}\"}"
  }
  "{\"id\":\"\{id}\",\"isArchived\":false,\"content\":{\"__typename\":\"Issue\",\"id\":\"I_42\"},\"project\":{\"id\":\"P_\{n}\",\"url\":\"https://github.com/orgs/example/projects/\{n}\",\"title\":\"\{title}\"},\"status\":" +
  field +
  "}"
}

///|
/// Make a complete page for calendar issue 42.
pub fn page(rows : Array[String]) -> String {
  "{\"data\":{\"node\":{\"__typename\":\"Issue\",\"id\":\"I_42\",\"projectItems\":{\"pageInfo\":{\"hasNextPage\":false},\"nodes\":[" +
  rows.join(",") +
  "]}}}}"
}

///|
pub(all) struct Attempts {
  mut calls : Int32
  mut page : String?
}

///|
pub impl @core.ActionSource for Attempts with fn failed_attempt(
  self,
  _,
  locator,
) {
  self.calls += 1
  guard self.page is Some(text) else { return Done(Err(NotInstalled)) }
  Done(Ok(locator.decode(text)) catch { _ => Err(Failed("invalid attempt")) })
}

///|
pub let failed_check =
  #|{"html_url":"https://github.com/example/calendar/actions/runs/9001","repository":{"full_name":"example/calendar","id":9007199254740993},"id":9001,"run_attempt":1,"workflow_id":8,"name":"Calendar","head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","status":"completed","conclusion":"failure","node_id":"old"}
