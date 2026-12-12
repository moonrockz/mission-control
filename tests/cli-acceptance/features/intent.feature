Feature: Intent synchronization CLI commands
  Users, scripts, and agents inspect intent synchronization status, adopt
  framework artifacts, materialize Ready product intent items, and review or
  apply digest-bound reconciles through the shared server contract commands.

  Scenario: Intent noun without a verb prints usage and exits with 2
    When I run "mission-control intent"
    Then the exit code is 2
    And standard error mentions "Usage: mission-control intent <command>"
    And standard error mentions "intent status"
    And standard error mentions "intent adopt"
    And standard error mentions "intent materialize"
    And standard error mentions "intent reconcile"

  Scenario: Status lists synced, drifted, and unavailable-peer items
    Given the server replies to "intent_sync_status" with:
      """
      {"Status":{"workspace":"$WS_ID","items":[
        {"link":{"product_urn":"urn:mc:product:billing","intent_id":"alerts","product_path":"kb/billing/alerts.md","portable_uri":"mc-intent:urn:mc:product:billing/alerts?path=kb%2Fbilling%2Falerts.md","framework":"openspec","target_workspace":"billing-service","origin_path":"openspec/changes/add-billing-alerts","product_fingerprint":"fnv1a64:0123456789abcdef","framework_fingerprint":"fnv1a64:fedcba9876543210"},"drift":"InSync"},
        {"link":{"product_urn":"urn:mc:product:bookmarks","intent_id":"removal","product_path":"kb/bookmarks/removal.md","portable_uri":"mc-intent:urn:mc:product:bookmarks/removal?path=kb%2Fbookmarks%2Fremoval.md","framework":"superpowers","target_workspace":"bookmarks-web","origin_path":"docs/superpowers/specs/2026-12-10-bookmark-removal-design.md","product_fingerprint":"fnv1a64:1111111111111111","framework_fingerprint":"fnv1a64:2222222222222222"},"drift":"BothChanged"},
        {"link":{"product_urn":"urn:mc:product:payments","intent_id":"payouts","product_path":"kb/payments/payouts.md","portable_uri":"mc-intent:urn:mc:product:payments/payouts?path=kb%2Fpayments%2Fpayouts.md","framework":"openspec","target_workspace":"payments-api","origin_path":"openspec/changes/add-payouts","product_fingerprint":"fnv1a64:3333333333333333","framework_fingerprint":"fnv1a64:4444444444444444"},"drift":{"PeerWorkspaceUnavailable":{"uri":"mc-intent:urn:mc:product:payments/payouts?path=kb%2Fpayments%2Fpayouts.md","reason":"target workspace is not checked out"}}}
      ]}}
      """
    When I run "mission-control intent status"
    Then the exit code is 0
    And standard output mentions "ITEM"
    And standard output mentions "kb/billing/alerts.md"
    And standard output mentions "in-sync"
    And standard output mentions "kb/bookmarks/removal.md"
    And standard output mentions "both-changed"
    And standard output mentions "peer-workspace-unavailable"
    And standard output mentions "mc-intent:urn:mc:product:payments/payouts?path=kb%2Fpayments%2Fpayouts.md"

  Scenario: Status with check flag fails on drift or unavailable peer
    Given the server replies to "intent_sync_status" with:
      """
      {"Status":{"workspace":"$WS_ID","items":[
        {"link":{"product_urn":"urn:mc:product:payments","intent_id":"payouts","product_path":"kb/payments/payouts.md","portable_uri":"mc-intent:urn:mc:product:payments/payouts?path=kb%2Fpayments%2Fpayouts.md","framework":"openspec","target_workspace":"payments-api","origin_path":"openspec/changes/add-payouts","product_fingerprint":"fnv1a64:3333333333333333","framework_fingerprint":"fnv1a64:4444444444444444"},"drift":{"PeerWorkspaceUnavailable":{"uri":"mc-intent:urn:mc:product:payments/payouts?path=kb%2Fpayments%2Fpayouts.md","reason":"target workspace is not checked out"}}}
      ]}}
      """
    When I run "mission-control intent status --check"
    Then the exit code is 1
    And standard output mentions "peer-workspace-unavailable"

  Scenario: Adopt OpenSpec change with dry-run
    Given the server replies to "adopt_intent" with:
      """
      {"Planned":{"link":{"product_urn":"urn:mc:product:bookmarks","intent_id":"add-bookmark-removal","product_path":"kb/bookmarks/add-bookmark-removal.md","portable_uri":"mc-intent:urn:mc:product:bookmarks/add-bookmark-removal?path=kb%2Fbookmarks%2Fadd-bookmark-removal.md","framework":"openspec","target_workspace":"bookmarks-web","origin_path":"openspec/changes/add-bookmark-removal","product_fingerprint":"fnv1a64:aaaa1111bbbb2222","framework_fingerprint":"fnv1a64:cccc3333dddd4444"},"writes":[{"workspace_role":"ProductWorkspace","path":"kb/bookmarks/add-bookmark-removal.md","write_kind":"CreateFile","content":"# Bookmark Removal\n"}],"expected_tokens":[]}}
      """
    When I run "mission-control intent adopt openspec/changes/add-bookmark-removal --bundle kb/bookmarks --framework openspec --dry-run"
    Then the exit code is 0
    And standard output mentions "dry-run  adopt  openspec"
    And standard output mentions "kb/bookmarks/add-bookmark-removal.md"
    And standard output mentions "fnv1a64:aaaa1111bbbb2222"

  Scenario: Adopt already-linked artifact fails
    Given the server replies to "adopt_intent" with:
      """
      {"AlreadyLinked":{"existing":"kb/bookmarks/add-bookmark-removal.md","reason":"framework artifact is already linked"}}
      """
    When I run "mission-control intent adopt openspec/changes/add-bookmark-removal --bundle kb/bookmarks --framework openspec"
    Then the exit code is 1
    And standard error mentions "kb/bookmarks/add-bookmark-removal.md"

  Scenario: Materialize Draft product intent refused
    Given the server replies to "materialize_intent" with:
      """
      {"NotReady":{"reason":"product intent item must have status Ready before materialization"}}
      """
    When I run "mission-control intent materialize kb/billing/draft.md --framework superpowers --slug billing-alerts --date 2026-12-10"
    Then the exit code is 1
    And standard error mentions "must have status Ready"

  Scenario: Reconcile draft in JSONL format emits conflict and plan records without error
    Given the server replies to "plan_intent_reconcile" with:
      """
      {"Draft":{"link":{"product_urn":"urn:mc:product:bookmarks","intent_id":"removal","product_path":"kb/bookmarks/removal.md","portable_uri":"mc-intent:urn:mc:product:bookmarks/removal?path=kb%2Fbookmarks%2Fremoval.md","framework":"superpowers","target_workspace":"bookmarks-web","origin_path":"docs/superpowers/specs/2026-12-10-bookmark-removal-design.md","product_fingerprint":"fnv1a64:1111111111111111","framework_fingerprint":"fnv1a64:2222222222222222"},"drift":"BothChanged","draft_digest":"fnv1a64:7b2e19c4081a3d55:412","product_exact_digest":"fnv1a64:0123456789abcdef:240","framework_exact_digest":"fnv1a64:fedcba9876543210:518","conflicts":[{"section":"Scope","summary":"Both sides changed scope","product_excerpt":"prod","framework_excerpt":"fw"}],"resolutions":[],"writes":[{"workspace_role":"FrameworkWorkspace","path":"docs/superpowers/specs/2026-12-10-bookmark-removal-design.md","write_kind":"UpdateFile","content":"# Updated\n"}],"expected_tokens":[{"workspace_role":"ProductWorkspace","path":"kb/bookmarks/removal.md","expected_digest":"fnv1a64:0123456789abcdef:240"}],"approval_required":true}}
      """
    When I run "mission-control intent reconcile kb/bookmarks/removal.md --format jsonl"
    Then the exit code is 0
    And standard output has 1 "intent.sync.conflict" records
    And standard output has 1 "intent.sync.plan" records
    And standard output has 0 "error" records
    And each line has the key v and one record key
    And the "intent.sync.conflict" records have the version "0.1.0"
    And the "intent.sync.plan" records have the version "0.1.0"
    And standard output mentions "fnv1a64:7b2e19c4081a3d55:412"
    And standard output mentions "fnv1a64:0123456789abcdef:240"

  Scenario: Reconcile approve without draft digest exits with 2
    When I run "mission-control intent reconcile kb/bookmarks/removal.md --approve"
    Then the exit code is 2
    And standard output is empty
    And standard error mentions "--draft-digest"

  Scenario: Approved reconcile applies edits and emits intent.sync.result
    Given the server replies to "apply_intent_reconcile" with:
      """
      {"Applied":{"link":{"product_urn":"urn:mc:product:bookmarks","intent_id":"removal","product_path":"kb/bookmarks/removal.md","portable_uri":"mc-intent:urn:mc:product:bookmarks/removal?path=kb%2Fbookmarks%2Fremoval.md","framework":"superpowers","target_workspace":"bookmarks-web","origin_path":"docs/superpowers/specs/2026-12-10-bookmark-removal-design.md","product_fingerprint":"fnv1a64:aaaa1111bbbb2222","framework_fingerprint":"fnv1a64:cccc3333dddd4444"},"written_files":["docs/superpowers/specs/2026-12-10-bookmark-removal-design.md","kb/bookmarks/removal.md"],"draft_digest":"fnv1a64:7b2e19c4081a3d55:412"}}
      """
    When I run "mission-control intent reconcile kb/bookmarks/removal.md --approve --draft-digest fnv1a64:7b2e19c4081a3d55:412 --expected-product-digest fnv1a64:0123456789abcdef:240 --expected-framework-digest fnv1a64:fedcba9876543210:518 --resolve keep-product --format jsonl"
    Then the exit code is 0
    And standard output has 1 "intent.sync.result" records
    And the "intent.sync.result" records have the version "0.1.0"
    And standard output mentions "fnv1a64:7b2e19c4081a3d55:412"

  Scenario: PartialSyncFailure emits structured error record in JSONL
    Given the server replies to "materialize_intent" with:
      """
      {"PartialSyncFailure":{"succeeded_files":["openspec/changes/add-alerts/design.md"],"rolled_back_files":["openspec/changes/add-alerts/design.md"],"remaining_files":["openspec/changes/add-alerts/proposal.md"],"reason":"injected write failure","recovery_action":"re-run intent materialize after inspecting target workspace"}}
      """
    When I run "mission-control intent materialize kb/billing/alerts.md --framework openspec --slug add-alerts --format jsonl"
    Then the exit code is 1
    And standard output has 1 "error" records
    And standard output mentions "\"partial_sync_failure\":"
    And standard output mentions "rolled_back_files"
    And standard error mentions "recovery:"
