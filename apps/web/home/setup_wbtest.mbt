// View tests for the Account page of Setup.

///|
/// The text of the Account page for an Account with one linked identity.
fn account_text(person : @app.Party?) -> String {
  let start = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  let report : @app.SetupReport = {
    data: {
      ..@app.SetupData::empty(),
      persona: Some("engineer"),
      account: Some({ person, identities: [{ id: "7", login: "sam", }], }),
    },
    first_use: false,
    verified: None,
    creation: None,
    project: None,
    workspace: None,
    notice: None,
    overviews: [],
    catalog: [],
    repo_setup: None,
    factory_preview: None,
    associations: @app.AssociationCatalog::empty(),
    discovery: "",
  }
  let (model, _) = @state.step(
    start,
    SetupChanged(Loaded(start.setup.epoch, Status, Ok(report))),
    now=None,
  )
  let fields = profile_fields(model, model.setup.draft, report, _ => @cmd.none)
  text_of(@html.div(fields).render_to_string())
}

///|
test "an Account without an Individual can still change its persona" {
  let alone = account_text(None)
  assert_true(alone.contains("GitHub · @sam"))
  assert_true(alone.contains("Choose your Individual"))
  assert_true(alone.contains("Default persona"))
  // Responsibilities and teams need a directory record.
  assert_false(alone.contains("Direct responsibilities"))
  assert_false(alone.contains("My teams"))
  let sam : @app.Party = { kind: Individual, name: "Sam", identifier: None, }
  let chosen = account_text(Some(sam))
  assert_true(chosen.contains("Default persona"))
  assert_true(chosen.contains("Direct responsibilities"))
  assert_true(chosen.contains("My teams"))
}
