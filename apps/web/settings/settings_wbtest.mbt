///|
test "MountRefusalReason::summary and source_problem_summary describe every refusal and problem kind" {
  let origin = @app.ConfigOrigin("/code/payments/mission-control.toml")
  assert_eq(
    @app.MountRefusalReason::InvalidPath(
      InvalidTreePath(text="../secrets", rule=PathTraversal),
    ).summary(),
    "InvalidPath(PathTraversal)",
  )
  assert_eq(
    @app.MountRefusalReason::EscapesWorkspace.summary(),
    "EscapesWorkspace",
  )
  assert_eq(
    @app.MountRefusalReason::WriteAccessNotAllowed.summary(),
    "WriteAccessNotAllowed",
  )
  assert_eq(
    @app.MountRefusalReason::ShadowsTrustedMount.summary(),
    "ShadowsTrustedMount",
  )
  assert_eq(
    @app.MountRefusalReason::UnknownMountKind(@app.MountKind("s3")).summary(),
    "UnknownMountKind(s3)",
  )
  let (p_origin, p_detail) = source_problem_summary(
    ConfigParseFailed(origin~, reason="bad toml"),
  )
  assert_eq(p_origin, "/code/payments/mission-control.toml")
  assert_true(p_detail.contains("bad toml"))
  let (_, big_detail) = source_problem_summary(ConfigTooLarge(origin~))
  assert_true(big_detail.contains("1 MiB"))
  let (_, name_detail) = source_problem_summary(
    InvalidMountName(origin~, name="Bad Name", rule=InvalidStart),
  )
  assert_true(name_detail.contains("Bad Name"))
}

///|
test "Appearance settings emits PickBrandImageRequested instead of calling FFI directly" {
  let base = Model::Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let mut saw_pick = false
  overlay(
    base,
    Appearance,
    @cmd.Emit(msg => {
      if msg is PickBrandImageRequested {
        saw_pick = true
      }
      @cmd.none
    }),
  )
  |> ignore
  assert_true(saw_pick)
}
