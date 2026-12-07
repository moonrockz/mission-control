Feature: Notes follow their workspace documents

  Background:
    Given a proposal at "openspec/changes/add-thing/proposal.md"

  Scenario Outline: A resolved range thread follows an edited proposal into the archive
    Given the workspace is a Git repository
    And the proposal has a binding dated "<binding time>"
    When "ana@example.org" notes "Is this floor too strict?" on the sentence "The score of a proposal SHALL be at least 80."
    And "ben@example.org" replies "The floor keeps weak proposals out." and resolves the thread
    And the proposal heading changes to "# Add thing with a scoring gate"
    And the change folder moves to "openspec/changes/archive/2026-12-06-add-thing"
    And the workspace notes are listed
    Then the only noted document is "openspec/changes/archive/2026-12-06-add-thing/proposal.md"
    And the resolved thread keeps Ana's note and Ben's reply
    And the saved range locates "The score of a proposal SHALL be at least 80." in the edited document
    And listing leaves both logs unchanged

    Examples:
      | binding time             |
      | 2026-12-06T14:03:11.250Z |
      | 2026-12-07T04:36:00.000Z |

  Scenario: A new change at the old path does not inherit the notes
    Given the proposal has a binding dated "2026-12-06T14:03:11.250Z"
    And the proposal has a document note "On the first change"
    When the change folder moves to "openspec/changes/archive/2026-12-06-add-thing"
    And a different proposal takes the original path
    And the workspace notes are listed
    Then no document has notes
    And the thread is detached with the old and archived paths as candidates

  Scenario: A copy does not take the original document's notes
    Given the proposal has a document note "On the first change"
    When the proposal is copied to "openspec/changes/add-other/proposal.md"
    And the proposal heading changes to "# Add thing with a scoring gate"
    And the workspace notes are listed
    Then the only noted document is "openspec/changes/add-thing/proposal.md"
    And it keeps the note "On the first change"

  Scenario: A Git identity with an invalid email falls back to the local actor
    Given the workspace is a Git repository
    And its Git user.email is "Ana <ana@example.org>"
    When a document note "On the proposal" is added
    And the workspace notes are listed
    Then the only noted document is "openspec/changes/add-thing/proposal.md"
    And the note author is "human:local"
