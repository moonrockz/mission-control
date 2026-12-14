Feature: Inspect workflow triggers
  A person and a script can identify the same pinned rule.

  Scenario: Read the selected rule in text
    Given the server replies to "read_triggers" with:
      """
      {"schema_version":1,"entries":[{"project":"urn:mc:proj:docs","run":"review","rule":"build/scan","revision":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","detail":{"Definition":{"workflow":"build","paused":false,"definition":"check saved reports"}}}]}
      """
    When I run "mission-control trigger show build/scan --run review"
    Then the exit code is 0
    And standard output mentions "build/scan"
    And standard output mentions "check saved reports"

  Scenario: Read a rejection from another client
    Given the server replies to "read_triggers" with:
      """
      {"schema_version":1,"entries":[{"project":"urn:mc:proj:docs","run":"review","rule":"build/scan","revision":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","detail":{"Activity":{"request":"trigger-1-0","at":"20000","status":"denied","reason":"approval_rejected"}}}]}
      """
    When I run "mission-control trigger history --run review --format jsonl"
    Then the exit code is 0
    And each line has the key v and one record key
    And standard output has 1 "trigger.entry" records
    And the "trigger.entry" records have the version "0.1.0"
    And standard output mentions "approval_rejected"

  Scenario: An older server has no trigger operations
    When I run "mission-control trigger list --format jsonl"
    Then the exit code is 1
    And the last line is a "error" record
    And standard error mentions "unknown call"
