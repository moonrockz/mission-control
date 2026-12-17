///|
/// Search and filtering never choose a namesake or confer write authority.
/// A second toggle of a source reverses only that change.
test "law: direct links survive arbitrary catalog filters and toggles are reversible by source" {
  let (model, _, pid, work) = home_work_sample(None)
  let project = model.projects.unwrap()[0]
  let ws : @app.Workspace = {
    id: work.workspace,
    name: @app.WorkspaceName("main"),
    path: project.path,
    backend: project.backend,
    folder: Present,
    position: Unversioned,
    opened: None,
  }
  let target : @app.WorkspaceRef = { project: pid, workspace: ws.id, }
  let kinds : ReadOnlyArray[@app.ProductResourceKind] = [
    Suite,
    Product,
    Component,
  ]
  let nodes : ReadOnlyArray[@app.AssociationNode] = kinds.map(kind => {
    let source : @app.CatalogSource = {
      target,
      bundle: "kb",
      document: "/" + kind.wire_name() + ".md",
    }
    {
      item: { name: "Atlas", source: Some(source), },
      kind,
      targets: [],
      problems: [],
      revision: "1",
    }
  })
  let report : @app.SetupReport = {
    data: @app.SetupData::empty(),
    first_use: false,
    verified: None,
    creation: None,
    project: Some(project),
    workspace: Some(ws),
    associations: { nodes, writable: false, unavailable: [], },
    catalog: nodes.map(n => n.item),
    overviews: [],
    repo_setup: None,
    factory_preview: None,
    notice: None,
    discovery: "",
  }
  let started = @state.step(model, SetupChanged(Begin(Catalog))).0
  let ready = @state.step(
      started,
      SetupChanged(Loaded(started.setup.epoch, Status, Ok(report))),
    ).0
  @expect.for_all(
    (input : (UInt32, UInt32)) => {
      let first = nodes[pick(input.0, nodes.length())].item
      let second = nodes[pick(input.1, nodes.length())].item
      let chosen = @state.step(ready, SetupChanged(Association(Toggle(first)))).0
      let filter = kinds[pick(input.0 ^ input.1, kinds.length())]
      let filtered = @state.step(
          chosen,
          SetupChanged(Association(Filter(filter))),
        ).0
      let searched = @state.step(filtered, SetupChanged(Edit(Search("Atlas")))).0
      let changed = @state.step(
          searched,
          SetupChanged(Association(Toggle(second))),
        ).0
      let restored = @state.step(
          changed,
          SetupChanged(Association(Toggle(second))),
        ).0
      let (idle, effects) = @state.step(
        restored,
        SetupChanged(Association(SaveLinks)),
      )
      @expect.expect_all(s => {
        s.expect(ready.setup.draft.association.links.is_empty()).to_be_true()
        s.expect(searched.setup.draft.association.links).to_equal([first])
        s
        .expect(changed.setup.draft.association.links.length())
        .to_equal(if first == second { 0 } else { 2 })
        s.expect(restored.setup.draft.association.links).to_equal([first])
        s.expect(idle.setup.pending).to_be_false()
        s.expect(effects.is_empty()).to_be_true()
      })
    },
    count=64U,
    max_size=32U,
    seed=0x6173736f63UL,
  )
}
