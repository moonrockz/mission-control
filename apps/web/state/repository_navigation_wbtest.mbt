///|
test "contextual setup inspects without status or reconciliation and delivers a delayed apply reply" {
  let initial = { ..connected_view().model, strip: Intent, }
  let target : @app.RepositoryTarget = Registered(id(2), None)
  let (start, effects) = step(
    initial,
    RepositoryChanged(Begin(target, "intent")),
  )
  for effect in effects {
    guard effect is (Call(RepositorySetup(_, _)) | FocusElementId(_)) else {
      fail("Unexpected request during setup inspection")
    }
  }
  let preview = sample_repository_report()
  let (inspected, _) = step(
    start,
    RepositoryChanged(Reply(start.repository_epoch, Ok(preview))),
  )
  let (pending, _) = step(inspected, RepositoryChanged(Preview))
  let (ready, _) = step(
    pending,
    RepositoryChanged(Reply(pending.repository_epoch, Ok(preview))),
  )
  let (applying, _) = step(ready, RepositoryChanged(Apply))
  let (waiting, _) = step(applying, ActionChosen(SelectStripItem(Delivery)))
  let (failed, _) = step(
    waiting,
    RepositoryChanged(
      Reply(applying.repository_epoch, Err("Review partial additions")),
    ),
  )
  let (completed, calls) = step(
    waiting,
    RepositoryChanged(
      Reply(applying.repository_epoch, Ok({ ..preview, applied: true, })),
    ),
  )
  @expect.expect_all(s => {
    s.expect(waiting.strip).to_equal(Home)
    s.expect(waiting.repository.map(d => d.phase)).to_equal(Some(Applying))
    s
    .expect(failed.repository.map(d => d.phase))
    .to_equal(Some(Failed("Review partial additions")))
    s.expect(completed.repository).to_equal(None)
    s.expect(calls.contains(Call(ReadProjects))).to_equal(true)
  })
}
