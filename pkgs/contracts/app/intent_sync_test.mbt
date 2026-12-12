// JSON round-trip and constructor-wrapper union encoding tests for intent sync
// wire DTOs (`pkgs/contracts/app/intent_sync.mbt`) across all four targets.

///|
fn assert_no_legacy_discriminator(json : Json) -> Unit raise {
  match json {
    Object(map) => {
      assert_false(map.contains("kind"), msg="found legacy kind field")
      assert_false(map.contains("type"), msg="found legacy type field")
      for _, v in map {
        assert_no_legacy_discriminator(v)
      }
    }
    Array(items) =>
      for item in items {
        assert_no_legacy_discriminator(item)
      }
    _ => ()
  }
}

///|
test "intent sync wire DTOs round-trip through JSON with constructor-wrapper unions" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:billing-12345678")
  let link : @app.WireSyncLink = {
    product_urn: "urn:mc:product:billing",
    intent_id: "billing-alerts",
    product_path: "kb/billing/alerts.md",
    portable_uri: "mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md",
    framework: @app.AdapterId::openspec(),
    target_workspace: "billing-service",
    origin_path: "openspec/changes/add-billing-alerts",
    product_fingerprint: "fnv1a64:0123456789abcdef",
    framework_fingerprint: "fnv1a64:fedcba9876543210",
  }
  let status_reply : @app.IntentSyncStatusReply = Status(workspace=ws_id, items=[
    {
      link,
      drift: InSync,
      current_product_fingerprint: Some("fnv1a64:0123456789abcdef"),
      current_framework_fingerprint: Some("fnv1a64:fedcba9876543210"),
      product_exact_digest: Some("fnv1a64:0123456789abcdef:120"),
      framework_exact_digest: Some("fnv1a64:fedcba9876543210:340"),
      relocated_product_path: None,
      relocation_candidate: None,
    },
    {
      link,
      drift: PeerWorkspaceUnavailable(
        uri=link.portable_uri,
        reason="workspace offline",
      ),
      current_product_fingerprint: None,
      current_framework_fingerprint: None,
      product_exact_digest: None,
      framework_exact_digest: None,
      relocated_product_path: None,
      relocation_candidate: None,
    },
  ])
  let status_json = status_reply.to_json()
  assert_no_legacy_discriminator(status_json)
  let decoded_status : @app.IntentSyncStatusReply = @json.from_json(status_json)
  assert_eq(decoded_status, status_reply)

  let adopt_reply : @app.AdoptIntentReply = Planned(
    link~,
    writes=[
      {
        workspace_role: ProductWorkspace,
        path: "kb/billing/alerts.md",
        write_kind: CreateFile,
        content: "# Billing Alerts\n",
      },
    ],
    expected_tokens=[
      {
        workspace_role: ProductWorkspace,
        path: "kb/billing/alerts.md",
        expected_digest: None,
      },
    ],
  )
  let adopt_json = adopt_reply.to_json()
  assert_no_legacy_discriminator(adopt_json)
  let decoded_adopt : @app.AdoptIntentReply = @json.from_json(adopt_json)
  assert_eq(decoded_adopt, adopt_reply)

  let mat_reply : @app.MaterializeIntentReply = PartialSyncFailure({
    succeeded_files: ["openspec/changes/add-billing-alerts/proposal.md"],
    rolled_back_files: ["openspec/changes/add-billing-alerts/proposal.md"],
    remaining_files: ["kb/billing/alerts.md"],
    reason: "injected disk error",
    recovery_action: "mission-control intent reconcile kb/billing/alerts.md",
  })
  let mat_json = mat_reply.to_json()
  assert_no_legacy_discriminator(mat_json)
  let decoded_mat : @app.MaterializeIntentReply = @json.from_json(mat_json)
  assert_eq(decoded_mat, mat_reply)

  let draft_reply : @app.IntentReconcileDraftReply = Draft(
    link~,
    drift=BothChanged,
    draft_digest="fnv1a64:1111222233334444:256",
    current_product_fingerprint=Some("fnv1a64:aaaa1111bbbb2222"),
    current_framework_fingerprint=Some("fnv1a64:cccc3333dddd4444"),
    product_exact_digest=Some("fnv1a64:aaaa1111bbbb2222:140"),
    framework_exact_digest=Some("fnv1a64:cccc3333dddd4444:380"),
    conflicts=[
      {
        section: Scope,
        summary: "Scope changed on both sides.",
        product_excerpt: "Product scope",
        framework_excerpt: "Framework scope",
      },
    ],
    resolutions=[{ section: Scope, resolution: KeepProductScope, }],
    writes=[],
    expected_tokens=[],
    approval_required=true,
  )
  let draft_json = draft_reply.to_json()
  assert_no_legacy_discriminator(draft_json)
  let decoded_draft : @app.IntentReconcileDraftReply = @json.from_json(
    draft_json,
  )
  assert_eq(decoded_draft, draft_reply)

  let apply_replies : Array[@app.ApplyIntentReconcileReply] = [
    Applied(
      link~,
      written_files=["kb/billing/alerts.md"],
      draft_digest="fnv1a64:1111222233334444:256",
    ),
    UnauthorizedWorkspace(
      workspace="billing-service",
      permission="write",
      reason="write denied",
    ),
    ApprovalRequired(reason="requires --approve"),
    StaleInput(
      path="kb/billing/alerts.md",
      expected_digest=Some("fnv1a64:0123456789abcdef:100"),
      current_digest=Some("fnv1a64:0123456789abcdef:101"),
      reason="stale bytes",
    ),
    DraftDigestMismatch(
      expected_digest="fnv1a64:1111222233334444:256",
      actual_digest="fnv1a64:5555666677778888:260",
      reason="draft mismatch",
    ),
  ]
  for r in apply_replies {
    let j = r.to_json()
    assert_no_legacy_discriminator(j)
    let dec : @app.ApplyIntentReconcileReply = @json.from_json(j)
    assert_eq(dec, r)
  }
}
