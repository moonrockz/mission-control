Feature: Return to a delivered journey

  Scenario: Check outcomes individually
    Given two reviewers can inspect the same report
    When one reviewer takes responsibility and two intents share a build
    Then only the responsible reviewer sees actions and a retry retains the failure

  Scenario: Recover a missing receipt
    Given two reviewers can inspect the same report
    When the provider accepts the packet but its receipt is lost
    Then restart and retry cannot produce a second packet
