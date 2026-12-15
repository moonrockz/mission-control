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
