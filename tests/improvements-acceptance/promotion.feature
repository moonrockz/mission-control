Feature: Promotion after a reviewed merge

  Scenario: A squash reaches the authoritative branch
    Given the owner has prepared a change for two participants
    When a person reviews the patch and the repository squashes it
    Then only active participants move and new starts use the synchronized workflow
