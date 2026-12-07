Feature: Conversion of a v0.9.0 notes log

  Scenario: Conversion keeps the identifiers and the thread state
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the proposal has Ana's resolved thread in a v0.9.0 notes log
    When the notes log is converted
    Then the comment log has Ana's comment and Ben's state with their old identifiers
    And the notes log is removed
    And the reply shows Ana's resolved thread with no problem

  Scenario: A repeated conversion appends nothing that is there
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the proposal has Ana's resolved thread in a v0.9.0 notes log
    And the comment log already has the converted lines
    When the notes log is converted
    Then the comment log has Ana's comment and Ben's state with their old identifiers
    And the notes log is removed

  Scenario: Conversion without an old log is refused
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    When the notes log is converted
    Then the conversion is refused and no file is written

  Scenario: Modify and delete conflict keeps the old log
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the workspace is a Git repository
    And the proposal has Ana's resolved thread in a v0.9.0 notes log
    And the proposal and the notes log are committed on main
    When branch "review-a" converts the notes log
    And branch "review-b" appends Ben's v0.9.0 reply to the notes log
    And Git merges "review-b" into "review-a" with a modify and delete conflict on the notes log
    And the merge keeps the notes log of "review-b"
    And the workspace comments are listed
    Then the reply has an old notes log to convert
    When the notes log is converted
    Then the reply shows Ana's thread with Ben's reply once and no problem

  Scenario: Rename merge puts a v0.9.0 line into the comment log
    Given a proposal at "openspec/changes/add-thing/proposal.md"
    And the workspace is a Git repository
    And the proposal has Ana's resolved thread in a v0.9.0 notes log
    And the notes log also has 12 lines that the conversion does not change
    And the proposal and the notes log are committed on main
    When branch "review-a" converts the notes log
    And branch "review-b" appends Ben's v0.9.0 reply to the notes log
    And Git merges "review-b" into "review-a"
    Then Git has a merge commit and no unmerged paths
    And the comment log has Ben's v0.9.0 reply unchanged
    When the workspace comments are listed
    Then the reply shows Ana's thread with Ben's reply once and no problem
