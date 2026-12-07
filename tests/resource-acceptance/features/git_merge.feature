Feature: Workspace comments merge in Git

  Scenario: Divergent comment appends merge and stay LF with core.autocrlf=true
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the workspace is a Git repository
    And core.autocrlf is true
    And the proposal and its document comment "Base comment" are committed on main
    When branch "review-a" adds the comment "Ana's review"
    And branch "review-b" adds the comment "Ben's review"
    And Git merges "review-a" into "review-b"
    Then Git has a merge commit and no unmerged paths
    And a fresh checkout of the comment log has only LF line endings
    When the workspace comments are listed
    Then the only commented document is "openspec/changes/add-thing/proposal.md"
    And the server folds "Base comment", "Ana's review", and "Ben's review"
