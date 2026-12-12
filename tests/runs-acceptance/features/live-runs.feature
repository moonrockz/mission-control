Feature: Durable live workflow runs
  Durable live workflow runs persist outside Git repositories, bind Change 1
  EffectiveWorkflow packs with pinned digests, enforce hierarchy and Change 2
  model-policy narrowing authoritatively on the server, and enrich read-only
  list_runs without altering Git derivation.

  Scenario: Live run mutations persist outside Git and never write inside the repository
    Given a live-run workspace with workflow "standard-flow" and branch "feat/live-runs"
    When I start live run "lr-change-1" at level "change" on workflow "standard-flow" stage "propose" bound to branch "feat/live-runs"
    And I advance live run "lr-change-1" to stage "implement"
    Then the Git repository has no untracked files and unchanged HEAD
    And live run "lr-change-1" is active at stage "implement" with pinned digest

  Scenario: Multi-project isolation separates colliding hyphens and case variants
    Given two live-run workspaces "alpha" and "beta" with workflow "standard-flow"
    When I start live run "RunA" in project "alpha" bound to branch "main"
    And I start live run "runa" in project "alpha" bound to branch "main"
    And I start live run "RunA" in project "beta" bound to branch "main"
    Then live run "RunA" and "runa" are distinct streams in project "alpha"
    And project "beta" has only its own live run "RunA"

  Scenario: Workflow binding enforces gated transitions, invalid jumps, and declared sub-workflows
    Given a live-run workspace with workflow "gated-flow" and branch "feat/gated"
    When I start live run "lr-camp-1" at level "campaign" on workflow "gated-flow" stage "propose" bound to work item "issue:117"
    Then advancing "lr-camp-1" directly to stage "review" is refused with "InvalidStageTransition"
    And advancing "lr-camp-1" to stage "deliver" without a gate is refused with "GateNotSatisfied"
    When I advance live run "lr-camp-1" to stage "deliver" with gate "ready"
    Then starting undeclared sub-workflow "unknown-sub" under "lr-camp-1" stage "deliver" is refused with "UndeclaredSubWorkflow"
    And starting declared sub-workflow "standard-flow" under "lr-camp-1" stage "deliver" succeeds as "lr-sub-1"

  Scenario: Hierarchy blocks parent completion while child runs remain open
    Given a live-run workspace with workflow "standard-flow" and branch "feat/hier"
    When I start live run "lr-camp-h" at level "campaign" on workflow "standard-flow" stage "propose" bound to product "mission-control"
    And I start parent-only live run "lr-wave-h" at level "wave" under "lr-camp-h" on workflow "standard-flow" stage "propose"
    And I start parent-only live run "lr-chg-h" at level "change" under "lr-wave-h" on workflow "standard-flow" stage "propose"
    Then completing live run "lr-camp-h" is refused with "OpenChildrenRemain"
    And showing live run "lr-camp-h" includes nested child "lr-wave-h" and grandchild "lr-chg-h"
    When I complete live run "lr-chg-h"
    And I complete live run "lr-wave-h"
    And I complete live run "lr-camp-h"
    Then live run "lr-camp-h" has status "Completed"

  Scenario: Model policy glob exclusion, widening refusal, and dynamic parent narrowing propagation
    Given a live-run workspace with workflow "standard-flow", branch "feat/policy", and workspace preview exclusion
    When I start live run "lr-parent-p" at level "campaign" on workflow "standard-flow" stage "propose" bound to work item "issue:117" allowing provider "claude"
    Then starting child run "lr-bad-child" under "lr-parent-p" widening to provider "codex" is refused with "ModelPolicyWidening"
    When I start child run "lr-good-child" under "lr-parent-p" narrowing default to "claude/claude-sonnet-4.6"
    And I record stage "propose" step "design" on "lr-good-child" with available models "claude/claude-sonnet-4.6,codex/gpt-5-preview"
    Then live run "lr-good-child" has status "Active" and last selected model "claude/claude-sonnet-4.6"
    When I narrow live run "lr-parent-p" to exclude "claude-sonnet-4.6"
    And I record stage "propose" step "design" on "lr-good-child" with available models "claude/claude-sonnet-4.6"
    Then live run "lr-good-child" has status "Blocked" with open blocked count 1

  Scenario: Prior-step different-family-from, Rego deny, DefaultUnavailable fail-closed, and multi-block resolution
    Given a live-run workspace with workflow "review-flow", branch "feat/rego", and Rego deny for "gpt-4o"
    When I start live run "lr-sec-1" at level "change" on workflow "review-flow" stage "deliver" bound to branch "feat/rego" with default "claude/claude-sonnet-4.6"
    And I record stage "deliver" step "implement" on "lr-sec-1" with available models "claude/claude-sonnet-4.6,codex/gpt-5.4,codex/gpt-4o"
    Then live run "lr-sec-1" has status "Active" and last selected model "claude/claude-sonnet-4.6"
    When I record stage "deliver" step "review" on "lr-sec-1" with available models "claude/claude-sonnet-4.6"
    Then live run "lr-sec-1" has status "Blocked" with open blocked count 1
    When I record stage "deliver" step "rego-check" on "lr-sec-1" with available models "codex/gpt-4o"
    Then live run "lr-sec-1" has status "Blocked" with open blocked count 2
    When I resolve the first open blocked item on "lr-sec-1" with "Added codex/gpt-5.4"
    Then live run "lr-sec-1" has status "Blocked" with open blocked count 1
    When I resolve the first open blocked item on "lr-sec-1" with "Switched off gpt-4o"
    Then live run "lr-sec-1" has status "Active" with open blocked count 0
    And the audit trail of "lr-sec-1" has 6 entries in ascending sequence order

  Scenario: Read-only list_runs overlays branch runs, lists container campaigns, and degrades gracefully on schema_version 2
    Given a live-run workspace with workflow "standard-flow" and branch "feat/overlay"
    When I start live run "lr-ov-branch" at level "change" on workflow "standard-flow" stage "implement" bound to branch "feat/overlay"
    And I start live run "lr-ov-camp" at level "campaign" on workflow "standard-flow" stage "propose" bound to work item "issue:117"
    And I query list_runs for the project
    Then derived branch run "feat/overlay" carries live overlay "lr-ov-branch" on stage "implement"
    And list_runs reports 2 live runs including container campaign "lr-ov-camp"
    When a future schema_version 2 frame is appended to "lr-ov-branch"
    And I query list_runs for the project
    Then derived branch run "feat/overlay" is still returned and live_runs is Unavailable
    And the future schema_version 2 bytes remain untouched on disk
