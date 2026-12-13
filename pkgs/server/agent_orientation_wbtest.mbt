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

///|
test "assist-form orientation omits general exploration across transports and respects UTF-8 budgets" {
  let orientation : AgentOrientation = {
    workspace: "世界-ws",
    project: Some("Alpha Project"),
    branch: Some("feat/form-assist"),
    workflow: Some("standard-flow"),
    view: Some("Products Studio"),
    advisory: [@core.FolderPath("/tmp/docs/advisory", Linux)],
  }
  fn assist_packet(prompt : String) -> @agents_core.ContextPacket raise {
    @agents_core.ContextPacket(
      action_id=@agents_core.ActionId("assist-form"),
      target=Workspace(workspace_id="urn:mc:ws:1"),
      prompt=@agents_core.PromptText(prompt),
      system_context="STATIC_SYSTEM_PROMPT",
      output_schema=Some(Json::object({})),
    )
  }
  let base = assist_packet("USER_FORM_EVIDENCE_世界")

  // Unattached: compact launch metadata on stdin, static system_context unchanged, no tool hint, no general exploration.
  let unattached = orientation.packet(base, ReadOnly, Unattached)
  assert_eq(unattached.system_context(), "STATIC_SYSTEM_PROMPT")
  for
    keep in [
      "assist-form", "Read-only", "世界-ws", "Alpha Project", "feat/form-assist",
      "Products Studio",
    ] {
    assert_true(unattached.prompt().as_string().contains(keep), msg=keep)
  }
  for
    omit in [
      "Effective workflow:", "AGENTS.md", ".agents/skills/", "scorecards", "Workspace advisory path:",
      "No Mission Control workspace tools attached.",
    ] {
    assert_false(unattached.prompt().as_string().contains(omit), msg=omit)
  }

  // ManagedMcp and HostedCatalog: concise form-assist hint only, and fallback from base never inherits MCP.
  let mcp = orientation.packet(base, ReadOnly, ManagedMcp)
  assert_true(mcp.prompt().as_string().contains("mcp__mission-control__*"))
  assert_false(mcp.prompt().as_string().contains("AGENTS.md"))
  assert_false(mcp.prompt().as_string().contains("Effective workflow:"))
  let catalog = orientation.packet(base, ReadOnly, HostedCatalog)
  assert_true(catalog.prompt().as_string().contains("tool_calls"))
  assert_false(catalog.prompt().as_string().contains("mcp__mission-control__*"))
  assert_false(catalog.prompt().as_string().contains("AGENTS.md"))

  // Exact full budget (65,536) includes the tool hint; 1 byte short omits only the tool hint cleanly without truncating prompt or splitting Unicode.
  let rem = @agents_core.ByteBudget::default().to_int() - mcp.serialized_bytes()
  let exact_base = assist_packet("USER_FORM_EVIDENCE_世界" + "a".repeat(rem))
  let exact_mcp = orientation.packet(exact_base, ReadOnly, ManagedMcp)
  assert_eq(exact_mcp.serialized_bytes(), 65536)
  assert_true(
    exact_mcp.prompt().as_string().contains("mcp__mission-control__*"),
  )
  assert_eq(exact_mcp.omitted_sections(), [])

  let tight_base = assist_packet(exact_base.prompt().as_string() + "a")
  let tight_mcp = orientation.packet(tight_base, ReadOnly, ManagedMcp)
  assert_true(tight_mcp.serialized_bytes() <= 65536)
  assert_true(tight_mcp.omitted_sections().contains("tools"))
  assert_false(
    tight_mcp.prompt().as_string().contains("mcp__mission-control__*"),
  )
  assert_true(
    tight_mcp.prompt().as_string().has_suffix(tight_base.prompt().as_string()),
  )
}
