Feature: Workspace commands
  A person, a script or an agent lists and inspects peer workspaces from the command line.

  Scenario: List Git worktrees for current project and linked worktree
    Given the git repository "/code/payments"
    And the git worktree "/worktrees/payments-billing" for "/code/payments" on branch "feat/billing"
    When a user runs "mission-control project add /code/payments"
    And a user runs "mission-control workspace list payments --format jsonl"
    Then standard output has 1 lines, and each is a "workspace" record
    When a user runs "mission-control workspace add payments /worktrees/payments-billing"
    Then the command exits with 0
    When a user runs "mission-control workspace list" in "/code/payments"
    Then the command exits with 0
    And standard output has "main"
    And standard output has "/code/payments"
    And standard output has "feat/billing"
    And standard output has "/worktrees/payments-billing"
    When a user runs "mission-control workspace list" in "/worktrees/payments-billing"
    Then the command exits with 0
    And standard output has "/code/payments"
    And standard output has "/worktrees/payments-billing"

  Scenario: List workspaces as JSONL
    Given the git repository "/code/payments"
    And the git worktree "/worktrees/payments-billing" for "/code/payments" on branch "feat/billing"
    When a user runs "mission-control project add /code/payments"
    And a user runs "mission-control workspace list payments --format jsonl"
    Then standard output has 1 lines, and each is a "workspace" record
    When a user runs "mission-control workspace add payments /worktrees/payments-billing"
    And a user runs "mission-control workspace list payments --format jsonl"
    Then the command exits with 0
    And standard output has 2 lines, and each is a "workspace" record
    When a user runs "mission-control workspace forget payments/payments-billing --format jsonl"
    Then the command exits with 0
    When a user runs "mission-control workspace list payments --format jsonl"
    Then standard output has 1 lines, and each is a "workspace" record

  Scenario: Show current workspace and cross-project workspace
    Given the git repository "/code/payments"
    And the git worktree "/worktrees/payments-billing" for "/code/payments" on branch "feat/billing"
    When a user runs "mission-control project add /code/payments"
    And a user runs "mission-control workspace list payments --format jsonl"
    Then standard output has 1 lines, and each is a "workspace" record
    When a user runs "mission-control workspace add payments /worktrees/payments-billing"
    And a user runs "mission-control workspace show" in "/worktrees/payments-billing"
    Then the command exits with 0
    And standard output has "urn:mc:ws:"
    And standard output has "feat/billing"
    And standard output has "/worktrees/payments-billing"
    When a user runs "mission-control workspace show payments/payments-billing"
    Then the command exits with 0
    And standard output has "urn:mc:ws:"
    And standard output has "/worktrees/payments-billing"

  Scenario: Bare Git repository with zero workspaces
    Given the bare git repository "/code/bare.git"
    When a user runs "mission-control project add /code/bare.git"
    Then the command exits with 0
    When a user runs "mission-control workspace list bare"
    Then the command exits with 0
    And standard output is empty
    And standard error has "No workspaces"

  Scenario: A legacy registration can be confirmed and the backup restored
    Given the git repository "/code/payments"
    And a format one registration for "/code/payments"
    When a user runs "mission-control workspace add payments /code/payments"
    Then the command exits with 0
    And the backup matches the old registration for "/code/payments"
    When a user runs "mission-control stop"
    Then the command exits with 0
    When the owner restores the project list backup
    Then the project list is "/code/payments"
