Feature: Durable actions for a run
  Background:
    Given a private project journal

  Scenario: A shared crossing reaches two rules
    When two workers report the same crossing and stop after one reservation
    Then a new worker completes both rules once

  Scenario: Uncertain issue creation
    When an issue provider loses its reply
    Then recovery waits for evidence and rechecks permission before a retry

  Scenario: Pause during execution
    When an owner pauses during the first check
    Then the running check finishes and the stale queue closes on resume

  Scenario: Review a branch at six commits
    When the delivery manager reviews four crossings
    Then the run has three verdicts and an invalid response

  Scenario: Adopt for selected runs
    When the second selected run changes after the preview
    Then only the first run adopts and its old queue closes
