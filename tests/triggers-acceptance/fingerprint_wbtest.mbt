///|
test "restart preserves each file fingerprint without another read" {
  let filter = @sources.Filter(Worktree, ["**"], [], 0)
  let sub = subscription(Files(filter))
  let now = @app.UnixMillis::zero()
  let before = @sources.Snapshot(filter, {
    "old": "rename",
    "edit": "before",
    "gone": "removed",
  })
  let files : Map[String, String] = {
    "new": "rename",
    "edit": "after",
    "add": "created",
  }
  let baseline = @sources.Checkpoint(sub).advance(sub, Complete(before), now)
  let pending = baseline.advance(
    sub,
    Complete(@sources.Snapshot(filter, files)),
    now,
  )
  files.clear()
  let damaged = pending
    .encode()
    .replace(old="\"fingerprint\":\"after\"", new="\"fingerprint\":null")
  @expect.expect(refuses_checkpoint(sub, damaged)).to_equal(true)
  let mut resumed = @sources.Checkpoint::restore(sub, pending.encode())
  let events = []
  while resumed.pending() is Some(item) {
    guard item.observation.event is FileChanged(Worktree, change) else {
      fail("expected file event")
    }
    events.push((change, item.observation.fingerprint))
    resumed = @sources.Checkpoint::restore(sub, resumed.ack(item).encode())
  }
  @expect.expect(events).to_equal([
    (Modified("edit"), Some("after")),
    (Deleted("gone"), Some("deleted")),
    (Renamed("old", "new"), Some("rename")),
    (Created("add"), Some("created")),
  ])
}
