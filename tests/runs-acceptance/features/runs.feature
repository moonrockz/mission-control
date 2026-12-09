Feature: Runs of a project
  The server derives the runs of a project from a real Git repository: its
  branches, its OpenSpec changes and its base. It changes nothing in the
  repository. Most scenarios use no GitHub source, so the pull request
  state is Unknown. The scenarios of parked runs use a fake GitHub source
  with merged pull requests.

  Background:
    Given a repository with a commit on "main"
    And the remote default branch is "origin/main"

  Scenario: Requirements after the last delivery
    Given branch "feat/a" adds 40 lines to "src/a.mbt"
    And branch "feat/a" adds 150 lines to "openspec/changes/add-a/proposal.md"
    And branch "feat/a" adds 150 lines to "openspec/changes/add-a/design.md"
    When the server lists the runs
    Then the reply names "origin/main" as the base
    And the reply has a run "add-a" of the kind "Change"
    And the run "add-a" has 3 commits, 300 requirement lines and 40 delivery lines
    And the run "add-a" has 2 commits and 300 requirement lines after its last delivery commit
    And the pull request state is Unknown

  Scenario: Branch without a merge base
    Given an orphan branch "evidence/screens" adds 10 lines to "shot.txt"
    When the server lists the runs
    Then the reply has no run "evidence/screens"
    And the reply has 0 runs

  Scenario: Local branch and its remote copy
    Given branch "fix/b" adds 5 lines to "src/b.mbt"
    And the remote branch "origin/fix/b" has one more commit than "fix/b"
    When the server lists the runs
    Then the reply has 1 runs
    And the reply has a run "fix/b" of the kind "Branch"
    And the run "fix/b" has 2 commits, 0 requirement lines and 8 delivery lines

  Scenario: Change on the base with no branch
    Given the base has the tasks of "add-docx-format-adapter" with 1 ticked and 2 open tasks
    And the remote default branch is "origin/main"
    When the server lists the runs
    Then the reply has a run "add-docx-format-adapter" of the kind "Change"
    And the run "add-docx-format-adapter" has no branch
    And the run "add-docx-format-adapter" has 1 of 3 tasks of "add-docx-format-adapter"

  Scenario: Change with no tasks file
    Given branch "feat/y" adds 20 lines to "openspec/changes/add-y/proposal.md"
    When the server lists the runs
    Then the reply has a run "add-y" of the kind "Change"
    And the run "add-y" has 0 of 0 tasks of "add-y"

  Scenario: Archive of a change
    Given the base adds 250 lines to "openspec/changes/add-x/design.md"
    And the remote default branch is "origin/main"
    And branch "chore/archive" moves "openspec/changes/add-x" to "openspec/changes/archive/2026-12-09-add-x"
    When the server lists the runs
    Then the reply has 1 runs
    And the run "add-x" has 1 commits, 0 requirement lines and 250 delivery lines
    And the run "add-x" names the changes "add-x"

  Scenario: Base reference updated after its tip commit
    Given the base adds 3 lines to "README.md"
    And "origin/main" moves to the tip of "main" at the time 1796900000
    When the server lists the runs
    Then the base time comes from the reflog at the time 1796900000

  Scenario: Settings of the repository do not change the counts
    Given the repository setting "log.showSignature" is "true"
    And the repository setting "color.ui" is "always"
    And the repository setting "diff.renames" is "copies"
    And branch "feat/c" adds 12 lines to "src/c.mbt"
    And branch "feat/c" adds 30 lines to "openspec/changes/add-c/tasks.md"
    When the server lists the runs
    Then the run "add-c" has 2 commits, 30 requirement lines and 12 delivery lines

  Scenario: Squash-merged branch
    Given branch "feat/old" adds 12 lines to "src/old.mbt"
    And branch "feat/new" adds 3 lines to "src/new.mbt"
    And the pull request #96 with the head "feat/old" merged on GitHub
    When the server lists the runs
    Then the reply has a parked run "feat/old" with the reason "merged #96"
    And the reply has no run "feat/old"
    And the reply has 1 runs
    And the reply has a run "feat/new" of the kind "Branch"

  Scenario: Old branch
    Given branch "feat/slow" adds 4 lines to "src/slow.mbt"
    And 5 days pass
    When the server lists the runs
    Then the reply has a parked run "feat/slow" with the reason "idle"
    And the reply has 0 runs

  Scenario: Folder is not a repository
    Given a folder that is not a Git repository
    When the server lists the runs
    Then the reply is unavailable with a reason that has "not a Git repository"

  Scenario: No change to the repository
    Given branch "feat/d" adds 5 lines to "src/d.mbt"
    And an orphan branch "evidence/d" adds 1 lines to "shot.txt"
    When the server lists the runs
    Then the references and the settings of the repository are the same as before the call

  Scenario: Reply time with 60 branches
    Given 60 branches each add a file, and each third branch adds a change
    When the server lists the runs
    Then the reply has 60 runs
    And the reply came in less than 2000 milliseconds on Linux
