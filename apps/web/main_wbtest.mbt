///|
test "the server marks the page of a desktop window" {
  assert_eq(["desktop", "", "browser", "Desktop"].map(surface_of_mark), [
    @app.Surface::Desktop,
    Browser,
    Browser,
    Browser,
  ])
}

///|
test "the server names the instance in the page" {
  assert_eq(["nightly", "stable", "", "No name"].map(instance_of_mark), [
    @app.InstanceName("nightly"),
    @app.InstanceName("stable"),
    @app.InstanceName("stable"),
    @app.InstanceName("stable"),
  ])
}

///|
/// The states of the connection of a page whose server does not answer.
async fn first_states(key : String) -> Array[@state.ConnectionState] {
  let connection = page_connection("http://127.0.0.1:1", key)
  let states = []
  @async.with_timeout_opt(50, () => {
    (connection.run)(state => states.push(state))
  })
  |> ignore
  states
}

///|
async test "a page with no valid key asks the user to open it again" {
  for key in ["", "not a key", "a".repeat(16385)] {
    assert_eq(first_states(key), [Restarted])
  }
}

///|
async test "a page with a key connects" {
  assert_eq(first_states("abc-_123")[0], Connecting)
}

///|
test "top-level perspective composition wires Review Concept Peek and Knowledge navigation messages" {
  let p1 : @app.Project = {
    id: @app.ProjectId("urn:mc:proj:p-00000001"),
    path: "/code/research",
    name: "research",
    demo: false,
    registration: None,
    parent: Some("/code"),
    title: @app.ProjectTitle("research"),
    caption: None,
    backend: @app.BackendId::folder(),
    folder: Present,
    added: @app.UnixMillis(1L),
    opened: None,
  }
  let info : @app.AppInfo = {
    version: @contracts.Version::Version("0.5.0"),
    instance: @app.InstanceName::of_channel(Stable),
    workflow_contract_version: Some(@app.workflow_contract_version),
  }
  let mut model = @state.Model(
    surface=Browser,
    instance=@app.InstanceName::of_channel(Stable),
    primary_sidebar=Shown,
    window=Wide,
  )
  for
    msg in (
      [
        ConnectionChanged(Connected),
        InfoRead(info),
        ProjectsListed([p1]),
        HashChanged(ProjectRoute(p1.id)),
        ActionChosen(SetPerspective(Review)),
      ] : Array[@state.Msg]) {
    model = @state.step(model, msg).0
  }
  let host = @diagrams.DiagramHost::noop()
  let mut review_open_dict = 0
  perspective_view(
    p1,
    model,
    @cmd.Emit(msg => {
      if msg is OpenConceptInDictionary(_) {
        review_open_dict += 1
      }
      @cmd.none
    }),
    host,
  )
  |> ignore
  assert_true(review_open_dict > 0)

  model = @state.step(model, ActionChosen(SetPerspective(Knowledge))).0
  let mut dict_submit = 0
  let mut dict_audit = 0
  let mut dict_backlink = 0
  perspective_view(
    p1,
    model,
    @cmd.Emit(msg => {
      match msg {
        DictConceptSubmitted => dict_submit += 1
        TermAuditResolved(_) => dict_audit += 1
        OpenBacklinkInReview(_, _) => dict_backlink += 1
        _ => ()
      }
      @cmd.none
    }),
    host,
  )
  |> ignore
  assert_eq(dict_submit, 1)
  assert_true(dict_audit >= 3)
  assert_true(dict_backlink > 0)

  model = @state.step(model, ActionChosen(SetKnowledgeView(KnowledgeBase))).0
  let mut kb_term_jump = 0
  let mut kb_doc_select = 0
  perspective_view(
    p1,
    model,
    @cmd.Emit(msg => {
      match msg {
        OpenConceptInDictionary(_) => kb_term_jump += 1
        KbDocChosen(_) => kb_doc_select += 1
        _ => ()
      }
      @cmd.none
    }),
    host,
  )
  |> ignore
  assert_true(kb_term_jump > 0)
  assert_true(kb_doc_select > 0)
}
