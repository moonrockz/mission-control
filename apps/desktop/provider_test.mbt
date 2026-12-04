///|
test "only a machine without the engine gets it from the source" {
  let files = files(WindowsX64, engine="cef-2")
  let id = @desktop.EngineId("cef-2")
  assert_eq(@desktop.InstallPlan(files, Some(id)), AppOnly(app=files.app, id))
  // No app, an app that does not say its engine, and an app with another engine.
  for here in [None, Some(@desktop.EngineId("cef-1"))] {
    assert_eq(
      @desktop.InstallPlan(files, here),
      AppAndEngine(app=files.app, engine=files.engine, id),
    )
  }
}

///|
test "a failure says what a person can do" {
  let source = "https://example.com"
  let version = @contracts.Version::Version("0.6.0")
  assert_eq(
    @desktop.SourceError::NoRelease(Exact(version), source~).message(),
    "https://example.com has no desktop app of the version 0.6.0.",
  )
  let newer = @desktop.SourceError::BadRelease(NewerFormat(2), source~).message()
  assert_true(newer.contains("A newer mission-control is necessary"), msg=newer)
  assert_true(newer.contains(@contracts.version().to_string()), msg=newer)
  let machine = @desktop.ProviderError::NoAppForMachine("linux-arm64").message()
  assert_true(machine.contains("linux-arm64"), msg=machine)
  assert_true(machine.contains("mission-control web"), msg=machine)
  let folder = @core.FolderPath("/b/desktop/dev", Linux)
  let runs = @desktop.ProviderError::AppRuns(folder~).message()
  for
    part in ["/b/desktop/dev", "mission-control status", "mission-control stop"] {
    assert_true(runs.contains(part), msg=runs)
  }
}
