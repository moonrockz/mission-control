Feature: Workflow ledger discovery through ready intent handoff
  Private typed workflow ledger facts trace a product idea from initial
  discovery through refinement, deferral, withdrawal, and verified Ready
  intent handoff without requiring a branch or live run or publishing
  implicitly.

  Scenario: Deferred idea without a Git branch, change, or live run
    Given a registered project folder without Git
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Field engineers lose signal underground"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger defer offline-search --producer pm:alex --rationale "Defer until local index storage budget lands"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger show offline-search --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "Discovery: offline-search (Offline Search)"
    And CLI stdout contains "Deferred by pm:alex"
    And CLI stdout contains "publication=LocalOnly"
    And CLI stdout contains "journal=disabled"
    When I run CLI:
      """
      ledger show offline-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL ledger record for "offline-search" has lifecycle "Deferred", 0 revisions, 0 handoffs, and 2 decisions
    And the project has 0 live runs
    And the project folder contains no ledger files

  Scenario: Offline search reaches Ready revision 3 handoff and revision 4 preserves revision 3 intact
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Draft
      ---

      # Offline Search

      ## Purpose

      Allow field engineers to search cached docs offline.
      """
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Field engineers lose signal underground"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Initial offline search draft"
      """
    Then the CLI exits with 0
    Given the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Draft
      ---

      # Offline Search

      ## Purpose

      Allow field engineers to search cached docs offline with bounded disk footprint.
      """
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Refined storage footprint"
      """
    Then the CLI exits with 0
    Given the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Ready
      ---

      # Offline Search

      ## Purpose

      Allow field engineers to search cached docs offline across library and CLI.

      ## Supporting Artifacts

      - [Design](offline-search-design.md)
      - [Spec](offline-search-spec.md)
      - [Tasks](offline-search-tasks.md)
      - [Review](offline-search-review.md)
      """
    And the workspace has complete refine artifacts for "offline-search" under "kb/search"
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Ready for library and CLI delivery"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger handoff offline-search --revision 3 --producer pm:alex --rationale "Offer revision 3 for delivery"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger show offline-search --format text
      """
    Then the CLI exits with 0
    And CLI stdout contains "r3 [Ready] (supersedes r2) [handed off:"
    And CLI stdout contains "gate=ready workflow=product-lifecycle-v1"
    And CLI stdout contains "mc-intent:urn:mc:product:search/offline-search?path=kb%2Fsearch%2Foffline-search.md"
    When I run CLI:
      """
      ledger list --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL ledger list contains "offline-search" with current revision 3 and latest handoff revision 3
    Given the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Ready
      ---

      # Offline Search

      ## Purpose

      Allow field engineers to search cached docs offline with result ranking.

      ## Supporting Artifacts

      - [Design](offline-search-design.md)
      - [Spec](offline-search-spec.md)
      - [Tasks](offline-search-tasks.md)
      - [Review](offline-search-review.md)
      """
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Add result ranking in revision 4"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger show offline-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL ledger record for "offline-search" has revision 3 handed off intact and revision 4 superseding 3 without a handoff
    When I run CLI:
      """
      ledger handoff offline-search --revision 3 --producer pm:alex --rationale "Attempt stale handoff for revision 3 after revision 4"
      """
    Then the CLI exits with 1
    And CLI stderr contains "StaleRevision"
    And Git references and live runs remain unchanged

  Scenario: Failed workflow ready gate refuses handoff with unmet condition
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Ready
      x-ready-artifacts: [design, requirements-specification, task-list, review-verdict]
      ---

      # Offline Search

      ## Purpose

      Ready document missing actual refine stage artifacts.
      """
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Offline search idea"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Ready draft without gate artifacts"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger handoff offline-search --revision 1 --producer pm:alex --rationale "Attempt handoff without gate evidence"
      """
    Then the CLI exits with 1
    And CLI stderr contains "GateNotSatisfied"
    And CLI stderr contains "design"
    When I run CLI:
      """
      ledger show offline-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL ledger record for "offline-search" has lifecycle "Active", 1 revisions, 0 handoffs, and 2 decisions

  Scenario: Stale source digest after editing file on disk refuses handoff
    Given a registered Git project configured with product-lifecycle-v1
    And the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Ready
      ---

      # Offline Search

      ## Purpose

      Initial ready specification for offline search.

      ## Supporting Artifacts

      - [Design](offline-search-design.md)
      - [Spec](offline-search-spec.md)
      - [Tasks](offline-search-tasks.md)
      - [Review](offline-search-review.md)
      """
    And the workspace has complete refine artifacts for "offline-search" under "kb/search"
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Offline search idea"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Ready revision 1"
      """
    Then the CLI exits with 0
    Given the workspace has file "kb/search/offline-search.md":
      """
      ---
      type: Product Intent
      id: offline-search
      product_urn: "urn:mc:product:search"
      title: "Offline Search"
      status: Ready
      ---

      # Offline Search

      ## Purpose

      Edited on disk after revision 1 was recorded!

      ## Supporting Artifacts

      - [Design](offline-search-design.md)
      - [Spec](offline-search-spec.md)
      - [Tasks](offline-search-tasks.md)
      - [Review](offline-search-review.md)
      """
    When I run CLI:
      """
      ledger handoff offline-search --revision 1 --producer pm:alex --rationale "Attempt handoff against modified file"
      """
    Then the CLI exits with 1
    And CLI stderr contains "StaleSourceDigest"
    When I run CLI:
      """
      ledger show offline-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL ledger record for "offline-search" has lifecycle "Active", 1 revisions, 0 handoffs, and 2 decisions
