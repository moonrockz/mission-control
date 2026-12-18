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

  Scenario: An offline owner keeps an earlier setup file
    Given the environment variable "HTTPS_PROXY" is "http://127.0.0.1:9"
    And the folder "/code/research"
    And the file "/base/instances/review-42/setup.json" with the lines:
      """
      {"version":2,"persona":"architect","products":[],"skipped":[],"account":{"person":{"kind":"Individual","name":"Sam"},"identities":[{"id":"7","login":"sam"}]},"records":[{"party":{"kind":"Team","name":"Research"}},{"party":{"kind":"Individual","name":"Sam"},"relation":{"MemberOf":{"kind":"Team","name":"Research"}}}]}
      """
    When a user runs "mission-control setup --status" in "/code/research"
    Then the command exits with 0
    And standard output has "Home · Today · architect"
    And standard output has "Account · Individual · Sam"
    And nothing is at "/base/instances/review-42/setup.before-version-4.json"
    When a user runs "mission-control setup" in "/code/research" with standard input:
      """
      1
      1

      """
    Then the command exits with 0
    When a user runs "mission-control stop"
    And a user runs "mission-control setup --status" in "/code/research"
    Then the command exits with 0
    And standard output has "Home · Today · engineer"
    And standard output has "Account · Individual · Sam"
    And standard output has "GitHub · @sam · ID 7"
    And standard output has "Sam belongs to Research"

  Scenario: An Individual without GitHub stays after a restart
    Given the environment variable "HTTPS_PROXY" is "http://127.0.0.1:9"
    And the folder "/code/research"
    When a user runs "mission-control setup" in "/code/research" with standard input:
      """
      1
      6
      6
      1
      Sam

      y

      """
    Then the command exits with 0
    When a user runs "mission-control stop"
    And a user runs "mission-control setup --status" in "/code/research"
    Then the command exits with 0
    And standard output has "Home · Today · engineer"
    And standard output has "Account · Individual · Sam"
    And standard output does not have "GitHub · @"
