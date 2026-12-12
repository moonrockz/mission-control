Feature: Product-to-framework intent synchronization
  Product intent items in OKF knowledge bundles synchronize cleanly with
  OpenSpec changes and Superpowers design specs and implementation plans
  across single-workspace and cross-workspace layouts.

  Scenario: Materialize Ready product intent into native OpenSpec passing strict validation and OKF round-trip
    Given the "product" workspace has file "kb/billing/alerts.md":
      """
      ---
      # Preserve this YAML comment
      type: Product Intent
      id: billing-alerts
      product_urn: "urn:mc:product:billing"
      title: "Billing Alerts"
      status: Ready
      x-owner-team: billing-core
      ---

      # Billing Alerts

      ## Purpose

      Notify operators when monthly spend crosses the configured threshold.

      ## Scope

      - Configure per-account spend thresholds.
      - Deliver alert notifications to billing operators.
      """
    And the "component" workspace has file "openspec/config.yaml":
      """
      schema: spec-driven
      """
    And the "product" workspace is registered
    And the "component" workspace is registered
    When I materialize "kb/billing/alerts.md" as "openspec" slug "add-billing-alerts" into the "component" workspace
    Then materialization succeeds
    And the "component" workspace OpenSpec change "add-billing-alerts" passes strict OpenSpec and OKF profile validation
    And the "component" file "openspec/changes/add-billing-alerts/proposal.md" contains "mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md"
    And the "product" file "kb/billing/alerts.md" contains "# Preserve this YAML comment"
    And the "product" file "kb/billing/alerts.md" contains "x-owner-team: billing-core"
    And the "product" file "kb/billing/alerts.md" contains "x-intent-sync:"
    And the "product" product bundle "kb/billing" passes OKF validation with zero unknown-key warnings
    When I check intent sync status
    Then the sync status reports drift "in-sync"

  Scenario: Materialize Draft product intent is refused
    Given the "product" workspace has file "kb/billing/draft.md":
      """
      ---
      type: Product Intent
      id: billing-draft
      product_urn: "urn:mc:product:billing"
      title: "Billing Draft"
      status: Draft
      ---

      # Billing Draft

      ## Purpose

      Early draft not yet ready for engineering.
      """
    And the "product" workspace is registered
    When I materialize "kb/billing/draft.md" as "openspec" slug "add-billing-draft" into the "product" workspace
    Then materialization is refused with "NotReady"

  Scenario: Adopt existing OpenSpec change and refuse duplicate adoption
    Given the "component" workspace has file "openspec/changes/add-bookmark-removal/proposal.md":
      """
      ## Why

      Users need a clear way to remove outdated bookmarks.

      ## What Changes

      - Remove bookmarks from the sidebar list.
      - Confirm deletion in the toolbar.
      """
    And the "component" workspace has file "openspec/changes/add-bookmark-removal/tasks.md":
      """
      ## 1. Implementation

      - [x] 1.1 Wire delete button
      - [ ] 1.2 Add confirmation toast
      """
    And the "product" workspace is registered
    And the "component" workspace is registered
    When I adopt "openspec/changes/add-bookmark-removal" from the "component" workspace into bundle "kb/bookmarks"
    Then adoption succeeds
    And the "product" file "kb/bookmarks/add-bookmark-removal.md" contains "x-intent-sync:"
    And the "product" file "kb/bookmarks/add-bookmark-removal.md" contains "origin_path: openspec/changes/add-bookmark-removal"
    And the "component" file "openspec/changes/add-bookmark-removal/proposal.md" contains "Users need a clear way to remove outdated bookmarks."
    When I adopt "openspec/changes/add-bookmark-removal" from the "component" workspace into bundle "kb/other"
    Then adoption is refused with "AlreadyLinked"

  Scenario: Drift detection and digest-bound human-approved reconcile for OpenSpec preserving component tasks
    Given the "product" workspace has file "kb/billing/alerts.md":
      """
      ---
      # Keep comment across reconcile
      type: Product Intent
      id: billing-alerts
      product_urn: "urn:mc:product:billing"
      title: "Billing Alerts"
      status: Ready
      x-custom: preserved
      ---

      # Billing Alerts

      ## Purpose

      Notify operators when monthly spend crosses the threshold.

      ## Scope

      - Configure per-account spend thresholds.
      """
    And the "product" workspace is registered
    When I materialize "kb/billing/alerts.md" as "openspec" slug "add-billing-alerts" into the "product" workspace
    Then materialization succeeds
    Given the "product" workspace has file "kb/billing/alerts.md":
      """
      ---
      # Keep comment across reconcile
      type: Product Intent
      id: billing-alerts
      product_urn: "urn:mc:product:billing"
      title: "Billing Alerts"
      status: Ready
      x-custom: preserved
      x-intent-sync:
        framework: openspec
        target_workspace: billing-product
        origin_path: openspec/changes/add-billing-alerts
        product_fingerprint: fnv1a64:0000000000000000
        framework_fingerprint: fnv1a64:0000000000000000
      ---

      # Billing Alerts

      ## Purpose

      Notify finance operators when monthly spend crosses 80% of budget.

      ## Scope

      - Configure per-account spend thresholds.
      - Send Slack and email alerts.
      """
    And the "product" workspace has file "openspec/changes/add-billing-alerts/proposal.md":
      """
      ## Why

      Engineering edited the proposal summary directly.

      ## What Changes

      - Add threshold evaluation worker.

      ## Tracking

      - Product intent: `mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md`
      """
    And the "product" workspace has file "openspec/changes/add-billing-alerts/tasks.md":
      """
      ## 1. Implementation

      - [x] 1.1 Wire component-owned alert worker
      - [ ] 1.2 Add unit tests
      """
    When I plan reconcile for "kb/billing/alerts.md" with resolution "keep-product"
    Then the reconcile draft has drift "both-changed"
    When I apply the reviewed reconcile for "kb/billing/alerts.md" with resolution "keep-product"
    Then reconcile apply succeeds
    And the "product" file "kb/billing/alerts.md" contains "# Keep comment across reconcile"
    And the "product" file "kb/billing/alerts.md" contains "x-custom: preserved"
    And the "product" file "openspec/changes/add-billing-alerts/proposal.md" contains "Send Slack and email alerts."
    And the "product" file "openspec/changes/add-billing-alerts/tasks.md" contains "Wire component-owned alert worker"
    When I check intent sync status
    Then the sync status reports drift "in-sync"

  Scenario: Materialize Ready product intent into Superpowers and reject invalid calendar date
    Given the "product" workspace has file "kb/bookmarks/removal.md":
      """
      ---
      type: Product Intent
      id: bookmark-removal
      product_urn: "urn:mc:product:bookmarks"
      title: "Bookmark Removal"
      status: Ready
      ---

      # Bookmark Removal

      ## Purpose

      Allow users to delete stale bookmarks safely.

      ## Scope

      - Remove bookmarks from the sidebar.
      """
    And the "product" workspace is registered
    When I materialize "kb/bookmarks/removal.md" as "superpowers" slug "bookmark-removal" with date "2026-02-30"
    Then materialization is refused with "Failed"
    When I materialize "kb/bookmarks/removal.md" as "superpowers" slug "bookmark-removal" with date "2026-12-10"
    Then materialization succeeds
    And the "product" file "docs/superpowers/specs/2026-12-10-bookmark-removal-design.md" contains "mc-intent:urn:mc:product:bookmarks/bookmark-removal?path=kb%2Fbookmarks%2Fremoval.md"
    And the "product" file "docs/superpowers/plans/2026-12-10-bookmark-removal.md" contains "mc-intent:urn:mc:product:bookmarks/bookmark-removal?path=kb%2Fbookmarks%2Fremoval.md"
    When I check intent sync status
    Then the sync status reports drift "in-sync"

  Scenario: Cross-workspace peer unavailability degrades cleanly with portable URI
    Given the "product" workspace has file "kb/billing/alerts.md":
      """
      ---
      type: Product Intent
      id: billing-alerts
      product_urn: "urn:mc:product:billing"
      title: "Billing Alerts"
      status: Ready
      ---

      # Billing Alerts

      ## Purpose

      Notify operators when spend crosses the threshold.
      """
    And the "product" workspace is registered
    And the "component" workspace is registered
    When I materialize "kb/billing/alerts.md" as "openspec" slug "add-billing-alerts" into the "component" workspace
    Then materialization succeeds
    When I unregister the "component" workspace
    And I check intent sync status
    Then the sync status reports drift "peer-workspace-unavailable"
