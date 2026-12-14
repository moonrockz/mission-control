///|
test "artifact navigation requires an exact readable packet in the active project" {
  let intent = example_intent()
  let workspace : @app.WorkspaceRef = {
    project: make_id(1),
    workspace: intent.workspace,
  }
  let target : @app.TriggerDocument = {
    workspace,
    item: intent.items[0].id,
    path_digest: @app.TriggerDocument::digest_path(example_proposal),
    step: 1,
    role: Proposal,
  }
  assert_eq(
    packet_destination(workspace, intent, target),
    Some((target.item, 0, example_proposal)),
  )
  assert_eq(
    packet_destination({ ..workspace, project: make_id(2), }, intent, target),
    None,
  )
  assert_eq(
    packet_destination(
      workspace,
      { ..intent, workspace: make_ws_id(2), },
      target,
    ),
    None,
  )
  assert_eq(
    packet_destination(workspace, intent, { ..target, role: Design, }),
    None,
  )
  assert_eq(packet_destination(workspace, intent, { ..target, step: 2, }), None)
  let item = intent.items[0]
  let doc = item.packet.documents[0]
  let replacement = { ..doc, path: "openspec/changes/other/proposal.md", }
  let changed = { ..item, packet: { documents: [replacement], }, }
  assert_eq(
    packet_destination(workspace, { ..intent, items: [changed], }, target),
    None,
  )
  let duplicate = { ..item, packet: { documents: [doc, doc], }, }
  assert_eq(
    packet_destination(workspace, { ..intent, items: [duplicate], }, target),
    None,
  )
}
