Feature: Recover run observations
  Scenario: A restart interrupts admission after the checkpoint is durable
    Given a run with a complete stream of supported records
    When the first delivery receives no acknowledgement
    Then restart presents the same first occurrence and all later occurrences in order
