Feature: Log of an installation
  The command keeps a log of what it did to the machine.

  Scenario: Failed installation
    When a user runs "mission-control desktop install --from /release"
    Then the command exits with 1
    And standard error has "The log is in /base/logs"
    And the log has "[INF] mission-control VERSION runs 'desktop install' for the instance review-42"
    And the log has "[INF] The source of the app is /release"
    And the log has "[ERR]"

  Scenario: Two runs
    When a user runs "mission-control desktop install --from /release"
    And a user runs "mission-control desktop install --from /other"
    Then the log has "The source of the app is /release"
    And the log has "The source of the app is /other"

  Scenario: Only failures
    Given the file "/base/mission-control.yaml" with the text "logging: { level: critical }"
    When a user runs "mission-control desktop install --from /release"
    Then the command exits with 1
    And the log is empty

  Scenario: Search for a problem
    When a user runs "mission-control desktop install --from /release --verbose --format jsonl"
    Then standard error has "INF] The source of the app is /release"
    And standard output has 1 lines, and each is a "error" record

  Scenario: Log that cannot be written
    Given the file "/base/logs" with the text "a file"
    When a user runs "mission-control desktop install --from /release"
    Then the command exits with 1
    And standard error has "Warning: The log in /base/logs does not have all steps."

  @unix
  Scenario: Rights of the log
    When a user runs "mission-control desktop install --from /release"
    Then the rights of "/base/logs" are "rwx------"
