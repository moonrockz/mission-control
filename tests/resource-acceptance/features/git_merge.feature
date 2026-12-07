Feature: Workspace notes merge in Git

  Scenario: Divergent note appends merge and stay LF with core.autocrlf=true
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the workspace is a Git repository
    And core.autocrlf is true
    And the proposal and its document note "Base note" are committed on main
    When branch "review-a" adds the note "Ana's review"
    And branch "review-b" adds the note "Ben's review"
    And Git merges "review-a" into "review-b"
    Then Git has a merge commit and no unmerged paths
    And a fresh checkout of the note log has only LF line endings
    When the workspace notes are listed
    Then the only noted document is "openspec/changes/add-thing/proposal.md"
    And the server folds "Base note", "Ana's review", and "Ben's review"
