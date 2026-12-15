Feature: Personal Account
  A personal instance keeps local setup available when verification is unavailable.

  Scenario: Refuse a redirected personal access token and resume locally
    Given the folder "/code/research"
    When a user runs "mission-control setup" in "/code/research" with standard input:
      """
      1
      6
      2

      synthetic-input-only-125
      """
    Then the command exits with 0
    And standard output has "interactive terminal"
    And standard output does not have "synthetic-input-only-125"
    When a user runs "mission-control setup --status" in "/code/research"
    Then the command exits with 0
    And standard output has "engineer"
    And standard output does not have "synthetic-input-only-125"
    And standard output does not have "Verified at link time"
