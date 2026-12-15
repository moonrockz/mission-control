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

  Scenario: Offline search connects two runs, two repositories, overlapping campaign work, and release feedback while keeping unknown outcomes unknown
    Given a registered Git project configured with product-lifecycle-v1
    When I run CLI:
      """
      ledger effort epic-search --effort-kind epic --title "Offline Search Epic" --producer pm:alex --rationale "Group multi-quarter offline search work"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort sprint-14 --effort-kind sprint --title "Sprint 14" --producer pm:alex --rationale "Current sprint commitment"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort spree-mobile --effort-kind spree --title "Mobile Spree" --producer pm:alex --rationale "Mobile focus spree"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort push-q3 --effort-kind feature-push --title "Q3 Offline Feature Push" --producer pm:alex --rationale "Q3 launch push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort camp-offline --effort-kind campaign --title "Offline Search Campaign" --producer pm:alex --rationale "Shared campaign across library and CLI"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-camp-epic --from effort:campaign:camp-offline --to effort:epic:epic-search --relation contributes-to --producer pm:alex --rationale "Campaign belongs to search epic"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-camp-sprint --from effort:campaign:camp-offline --to effort:sprint:sprint-14 --relation contributes-to --producer pm:alex --rationale "Campaign active in Sprint 14"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-camp-spree --from effort:campaign:camp-offline --to effort:spree:spree-mobile --relation contributes-to --producer pm:alex --rationale "Campaign temporarily included in mobile spree"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-epic-push --from effort:epic:epic-search --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "Epic feeds Q3 push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-sprint-push --from effort:sprint:sprint-14 --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "Sprint 14 feeds Q3 push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-run1-camp --from run:run-1 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "First live run attempt for search-lib"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-run2-camp --from run:run-2 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "Second live run attempt for search-cli"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-run1-pr --from run:run-1 --to pr:github.com/acme/search-lib#12 --relation produces-artifact --producer ci:github --source github.com --rationale "Library PR #12"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-run2-pr --from run:run-2 --to pr:github.com/acme/search-cli#12 --relation produces-artifact --producer ci:github --source github.com --rationale "CLI PR #12"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation pr --pr pr:github.com/acme/search-lib#12 --state merged --authoritative --producer forge:github --source github.com --rationale "Merged search-lib PR #12"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation pr --pr pr:github.com/acme/search-lib#12 --state merged --authoritative --producer forge:github --source github.com --rationale "Duplicate webhook delivery for PR #12"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger unlink l-camp-spree --producer pm:alex --rationale "Move campaign out of mobile spree while keeping history"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation release --release release:github.com/acme/search-cli@v1.4.0 --delivered discovery:offline-search@r3 --producer release:bot --source github.com --rationale "Published v1.4.0 delivering offline-search r3"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation feedback --release release:github.com/acme/search-cli@v1.4.0 --origin-discovery offline-search --origin-revision 3 --followup-discovery battery-indexing --summary "Field engineers report battery drain during background indexing" --producer support:pat --source support-desk --rationale "Link post-release battery feedback back to v1.4.0 and r3"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger links --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL links record for effort "push-q3" has 2 distinct runs, 2 distinct PRs, and 1 merged PRs
    And the JSONL links record for effort "spree-mobile" has 0 distinct runs, 0 distinct PRs, and 0 merged PRs
    And the JSONL links record preserves removed link "l-camp-spree" and has 8 active links
    And the JSONL links record shows release "v1.4.0" with outcome "Unknown" and feedback discovery "battery-indexing"
    And Git references and live runs remain unchanged

  Scenario: Disputed pull request merge claim exposes discrepancy without altering forge state and cannot authorize a Ready handoff gate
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

      Allow field engineers to search cached docs offline.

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
      ledger revise offline-search --source kb/search/offline-search.md --producer pm:alex --rationale "Ready specification"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation pr --pr pr:github.com/acme/search-lib#12 --state open --authoritative --producer forge:github --source github.com --rationale "GitHub reports PR #12 is still open"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation pr --pr pr:github.com/acme/search-lib#12 --state merged --claim --producer agent:worker-1 --source agent-note --rationale "Agent prematurely claimed PR #12 merged" --format jsonl
      """
    Then the CLI exits with 0
    When I attempt a Ready handoff for "offline-search" revision 1 citing the disputed claim fact as evidence
    Then the CLI exits with 1
    And CLI stderr contains "GateNotSatisfied"
    And CLI stderr contains "disputed"

  Scenario: Opt-in publication excludes private canaries, refuses changed selections, isolates clone conflicts, and keeps reads side-effect free
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Field engineers lose signal underground"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:10 --status draft --producer pm:alex --rationale "CANARY_SECRET_DRAFT private scratchpad"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source /Users/alice/private/secret.md --source-digest fnv1a64:0123456789abcdef:11 --status ready --producer pm:alex --rationale "CANARY_SECRET_PATH local path"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:12 --status ready --producer pm:alex --rationale "Ready for shared publication"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger publish preview --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL publication preview excludes 2 facts, leaks no "CANARY_SECRET_", and saves the confirmation digest
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:13 --status draft --producer pm:alex --rationale "CANARY_SECRET_STALE_CHANGE"
      """
    Then the CLI exits with 0
    When I confirm publication with the saved preview digest
    Then the CLI exits with 1
    And CLI stderr contains "SelectionDigestMismatch"
    When I run CLI:
      """
      ledger publish preview --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL publication preview excludes 3 facts, leaks no "CANARY_SECRET_", and saves the confirmation digest
    When I confirm publication with the saved preview digest
    Then the CLI exits with 0
    And the JSONL publication status is "Published" with at least 2 published fact
    And the shared origin workflow-ledger branch contains no "CANARY_SECRET_" and leaves factory-ledger, main, and issues unchanged
    And read-only ledger queries leave origin refs, factory-ledger, and issues unchanged
    And a second isolated clone publishes an independent discovery while keeping its conflicting withdrawal out of origin

  Scenario: Local SQLite and portable reports verify ready backlog, deduplicated overlapping efforts, unknown outcomes, published scope isolation, and verified index rebuild
    Given a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch
    When I run CLI:
      """
      ledger discover offline-search --title "Offline Search" --producer researcher:maya --source notes/offline-search.md --rationale "Field engineers lose signal underground"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:10 --status draft --producer pm:alex --rationale "PRIVATE_CANARY_REPORT_DRAFT internal draft"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:30 --status ready --producer pm:alex --rationale "Ready revision 2 for delivery"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger revise offline-search --source kb/search/offline-search.md --source-digest fnv1a64:0123456789abcdef:40 --status ready --producer pm:alex --rationale "Ready revision 3 follow-up"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort push-q3 --effort-kind feature-push --title "Q3 Offline Search Push" --producer pm:alex --rationale "Top-level feature push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort camp-lib --effort-kind campaign --title "Library Campaign" --producer pm:alex --rationale "Library delivery campaign"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort camp-cli --effort-kind campaign --title "CLI Campaign" --producer pm:alex --rationale "CLI delivery campaign"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-lib-push --from effort:campaign:camp-lib --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "Library campaign contributes to push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-cli-push --from effort:campaign:camp-cli --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "CLI campaign contributes to push"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-pr-lib --from pr:github.com/acme/search-lib#12 --to effort:campaign:camp-lib --relation contributes-to --producer eng:lin --rationale "Shared PR in library campaign"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-pr-cli --from pr:github.com/acme/search-lib#12 --to effort:campaign:camp-cli --relation contributes-to --producer eng:lin --rationale "Shared PR also in CLI campaign"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-push-r2 --from effort:feature-push:push-q3 --to discovery:offline-search@r2 --relation delivers-revision --producer pm:alex --rationale "Push delivers revision 2"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation release --release release:github.com/acme/search-cli@v1.0.0 --delivered discovery:offline-search@r2 --producer release:bot --source github.com --rationale "Published search-cli v1.0.0"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation feedback --release release:github.com/acme/search-cli@v1.0.0 --origin-discovery offline-search --origin-revision 2 --followup-discovery battery-indexing --summary "Field users requested lower battery usage" --producer researcher:maya --source field-notes --rationale "Post-release field feedback"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger report handoffs --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL handoffs report shows ready backlog revision 3 on backend "Sqlite" with coverage "Complete"
    When I run CLI:
      """
      ledger report progress --effort push-q3 --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL progress report for "push-q3" shows 1 distinct PR with 2 attribution paths
    When I run CLI:
      """
      ledger report outcomes --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL outcomes report shows release "v1.0.0" with status "Unknown", missing evidence, and followup "battery-indexing"
    When I run CLI:
      """
      ledger report history --discovery offline-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL history report for "offline-search" has timeline entries and backend "Sqlite"
    When I run CLI:
      """
      ledger report rebuild-index --scope private --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL report index status shows rebuilt on backend "Sqlite" with coverage "Complete"
    When I run CLI:
      """
      ledger publish preview --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL publication preview excludes 1 facts, leaks no "PRIVATE_CANARY_REPORT_DRAFT", and saves the confirmation digest
    When I confirm publication with the saved preview digest
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger report history --scope published --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL published history report leaks no "PRIVATE_CANARY_REPORT_DRAFT" and has coverage "Complete"
    And read-only ledger report queries leave origin refs, factory-ledger, and issues unchanged

  Scenario: Archive eligible campaign, compact local detail, survive index deletion, restore detail, and overlay late correction
    Given a registered project folder without Git
    When I run CLI:
      """
      ledger discover abandoned-voice --title "Voice Search" --producer researcher:maya --source notes/voice.md --rationale "Explore voice dictation"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger withdraw abandoned-voice --producer pm:alex --rationale "Battery budget exceeded"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger effort camp-search --effort-kind campaign --title "Offline Search Campaign" --producer pm:alex --rationale "Deliver offline search"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-camp-pr --from effort:campaign:camp-search --to pr:github.com/acme/search#12 --relation produces-artifact --producer ci:github --rationale "Produced PR 12"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger link l-camp-run --from run:run-search-1 --to effort:campaign:camp-search --relation executes-for --producer runner:local --rationale "Executed run-search-1"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation pr --pr pr:github.com/acme/search#12 --state merged --authoritative --producer forge:github --source github.com --rationale "PR 12 merged"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger observe --observation run --run run-search-1 --state succeeded --producer runner:local --source mission-control --rationale "Run succeeded"
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger archive complete --effort camp-search --disposition delivered --producer pm:alex --rationale "Campaign delivered" --format jsonl
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger archive preview --effort camp-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL archive preview shows policy_configured false and blocker "NoPolicy" for "effort:camp-search"
    Given the workspace has file "mission-control.toml":
      """
      [workflow_ledger.retention]
      allow_archive = true
      allow_local_compaction = true
      allow_withdrawn_without_delivery = true
      min_completed_age_ms = 0
      scopes = ["private"]
      detail_classes = ["summary-only", "local-attempt-detail"]
      """
    When I run CLI:
      """
      ledger archive hold place hold-audit --effort camp-search --producer legal:pat --rationale "Quarterly audit hold" --format jsonl
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger archive preview --effort camp-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL archive preview shows policy_configured true and blocker "ActiveHold" for "effort:camp-search"
    When I run CLI:
      """
      ledger archive hold release hold-audit --effort camp-search --producer legal:pat --rationale "Audit complete" --format jsonl
      """
    Then the CLI exits with 0
    When I run CLI:
      """
      ledger archive preview --effort camp-search --detail-class local-attempt-detail --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL archive preview is eligible for "effort:camp-search" and saves the archive preview digest
    When I confirm archiving effort "camp-search" with the saved preview digest and retained snapshot
    Then the CLI exits with 0
    And the JSONL archive summary saves the archive id, digest, and first decision fact id with 1 PR and 1 run
    When I run CLI:
      """
      ledger archive preview --effort camp-search --detail-class local-attempt-detail --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL archive preview is compaction-eligible for "effort:camp-search" and saves the archive preview digest
    When I compact the saved archive with the saved preview digest
    Then the CLI exits with 0
    And the JSONL archive compaction reports remote_storage_reclaimed false and trial_rebuild_verified true
    When I show the saved archive with attempts
    Then the CLI exits with 0
    And the JSONL archive detail has stage "LocallyCompacted", unchanged summary digest, and unavailable attempts
    When I remove the local SQLite report index for this project
    And I run CLI:
      """
      ledger report progress --effort camp-search --format jsonl
      """
    Then the CLI exits with 0
    And the JSONL progress report for "camp-search" shows 1 distinct PR with 1 attribution paths
    When I restore the saved archive detail
    Then the CLI exits with 0
    When I show the saved archive with attempts
    Then the CLI exits with 0
    And the JSONL archive detail has 1 available attempt
    When I record a late correction against the saved decision fact id
    Then the CLI exits with 0
    When I show the saved archive without attempts
    Then the CLI exits with 0
    And the JSONL archive detail has unchanged summary digest and 1 late correction
