Feature: Agent CLI providers
  Planted CLI providers work end-to-end through the real Mission Control CLI and background server.

  Scenario: Planted Claude CLI provider streams multi-turn JSONL sessions through the real background launcher
    Given the folder "/code/ws"
    And a planted "claude" provider in "/bin" with mode "completing"
    When a user runs "mission-control agent providers --format jsonl"
    Then the command exits with 0
    And standard output has "\"record\":\"agent.provider\""
    And standard output has "\"Available\""
    When a user runs "mission-control agent start --provider claude --workspace /code/ws --format jsonl \"First turn\""
    Then the command exits with 0
    And standard output has "\"record\":\"agent.event\""
    And standard output has "\"record\":\"agent.turn.result\""
    And standard output has "\"Completed\""
    When a user sends follow-up turn "Second turn" to the last agent session
    Then the command exits with 0
    And standard output has "\"record\":\"agent.turn.result\""
    And standard output has "\"Completed\""
    When a user runs "mission-control agent sessions --format jsonl"
    Then the command exits with 0
    And standard output has "\"record\":\"agent.session\""

  @unix
  Scenario: Graceful cancellation retains late usage flushed on SIGTERM through the real background launcher
    Given the folder "/code/ws"
    And a planted "claude" provider in "/bin" with mode "grace-usage"
    And the instance "review-42" runs
    When a user starts agent turn "Hold for grace cancel" in "/code/ws" and cancels it after the first event
    Then the started agent turn exited with 130
    And the started agent turn output has "\"Cancelled\""
    And the started agent turn output has "\"input_tokens\":\"11\""

  @unix
  Scenario: Cancelling a signal-ignoring child with a helper holding stdout terminates the entire process tree
    Given the folder "/code/ws"
    And a planted "claude" provider in "/bin" with mode "ignore-with-helper"
    And the instance "review-42" runs
    When a user starts agent turn "Hold and ignore" in "/code/ws" and cancels it after the first event
    Then the started agent turn exited with 130
    And the started agent turn output has "\"Cancelled\""
    And the planted helper process in "/bin/helper.pid" has exited
