Feature: Peer workspace discovery and reconciliation
  Projects own zero or more peer workspaces through open-closed VCS backends
  answered by the host Machine boundary.

  Scenario: Plain folder always exposes exactly one unversioned workspace
    Given a plain folder "/code/notes"
    When the folder "/code/notes" is added as a project
    Then the project list has 1 project with backend "folder" and title "notes"
    When workspaces are observed for project "notes"
    Then the project has 1 populated workspace with position "unversioned"

  Scenario: Multi-worktree Git repository resolves subfolders and derives remote caption
    Given a Git repository at "/code/payments" with store "/code/payments/.git" and remote "git@github.com:acme/payments.git"
    And the Git repository "/code/payments/.git" has linked worktree "/worktrees/payments-billing" on detached revision "1111111111111111111111111111111111111111"
    And the Git repository "/code/payments/.git" has main worktree "/code/payments" on branch "main" at "1111111111111111111111111111111111111111"
    When the folder "/code/payments/services/api" is added as a project
    Then the project list has 1 project with backend "git" and title "payments"
    And the project "payments" has derived caption "acme/payments"
    When workspaces are observed for project "payments"
    Then the project has 1 populated workspace with position "on_line"
    When the folder "/worktrees/payments-billing" is added as a project
    Then the project list still has 1 project
    When workspaces are observed for project "payments"
    Then the project has 2 populated workspaces
    And opening the workspace at "/worktrees/payments-billing" makes it the default workspace

  Scenario: Switching branch preserves the workspace URN identifier
    Given a Git repository at "/code/payments" with store "/code/payments/.git" and remote ""
    And the Git repository "/code/payments/.git" has main worktree "/code/payments" on branch "main" at "1111111111111111111111111111111111111111"
    When the folder "/code/payments" is added as a project
    And workspaces are observed for project "payments"
    And the main worktree "/code/payments" switches to unborn branch "feat/new-ui"
    And workspaces are observed for project "payments"
    Then the workspace URN for "/code/payments" is unchanged and its position is "unborn"

  Scenario: Bare Git repository with zero worktrees reconciles to Empty
    Given a bare Git repository at "/code/archive.git"
    When the folder "/code/archive.git" is added as a project
    Then the project list has 1 project with backend "git" and title "archive"
    When workspaces are observed for project "archive"
    Then the project workspaces state is "empty"

  Scenario: Git submodule resolves as a distinct Git repository project
    Given a Git repository at "/code/payments" with store "/code/payments/.git" and remote ""
    And a Git submodule at "/code/payments/vendor/shared-lib" with store "/code/payments/.git/modules/vendor/shared-lib"
    When the folder "/code/payments" is added as a project
    And the folder "/code/payments/vendor/shared-lib" is added as a project
    Then the project list has 2 projects
    And resolving current folder "/code/payments/vendor/shared-lib/src" selects project "shared-lib"

  Scenario: Unavailable repository store preserves remembered workspaces
    Given a Git repository at "/code/payments" with store "/code/payments/.git" and remote ""
    And the Git repository "/code/payments/.git" has main worktree "/code/payments" on branch "main" at "1111111111111111111111111111111111111111"
    When the folder "/code/payments" is added as a project
    And the repository store "/code/payments/.git" becomes missing
    And workspaces are observed for project "payments"
    Then the project workspaces state is "unavailable" with 1 remembered workspace
