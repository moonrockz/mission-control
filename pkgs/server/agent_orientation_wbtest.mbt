///|
test "hosted orientation quotes launch data and fits exact UTF-8 boundaries" {
  let orientation : AgentOrientation = {
    workspace: "世界",
    project: Some("Example"),
    branch: Some("feat/example"),
    workflow: Some("example"),
    view: Some("Intent\n\"example\""),
    advisory: [],
  }
  fn packet(prompt : String) -> @agents_core.ContextPacket raise {
    @agents_core.ContextPacket(
      action_id=@agents_core.ActionId::general(),
      target=DocumentPath(workspace_id="ws", path="docs/intro.md"),
      prompt=@agents_core.PromptText(prompt),
      system_context="必",
      output_schema=Some(Json::object({})),
      omitted_sections=["outline"],
    )
  }
  let base = packet("世界")
  let first = orientation.packet(base, WorkspaceWrite, ManagedMcp)
  assert_eq(first, orientation.packet(base, WorkspaceWrite, ManagedMcp))
  for
    text in [
      "Workspace write", "feat/example", "docs/intro.md", "Intent\\n\\\"example\\\"",
      "mcp__mission-control__*",
    ] {
    assert_true(first.system_context().contains(text), msg=text)
  }
  assert_eq(first.omitted_sections(), ["outline"])
  assert_eq(first.output_schema(), base.output_schema())
  assert_eq(
    first.serialized_bytes(),
    @utf8.encode(first.system_context()).length() + 6,
  )
  let remaining = @agents_core.ByteBudget::default().to_int() -
    first.serialized_bytes()
  let exact = packet("世界" + "x".repeat(remaining))
  let full = orientation.packet(exact, WorkspaceWrite, ManagedMcp)
  assert_eq(full.serialized_bytes(), 65536)
  assert_eq(full.system_context(), first.system_context())
  let over = packet(exact.prompt().as_string() + "x")
  let reduced = orientation.packet(over, WorkspaceWrite, ManagedMcp)
  assert_true(reduced.serialized_bytes() <= 65536)
  assert_eq(reduced.omitted_sections(), ["outline", "guidance"])
  assert_eq(reduced.prompt(), over.prompt())
  assert_true(reduced.system_context().has_suffix("必"))
  let large = { ..orientation, view: Some("世".repeat(400)), }
  let limited = large.packet(base, ReadOnly, HostedCatalog)
  assert_true(limited.omitted_sections().contains("launch view"))
  assert_false(limited.system_context().contains("Launch view:"))
  let follow = { ..orientation, view: None, }
  assert_false(
    follow
    .packet(base, ReadOnly, HostedCatalog)
    .system_context()
    .contains("Launch view:"),
  )
}
