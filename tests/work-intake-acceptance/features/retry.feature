Feature: Track a GitHub issue

  @issue-delivery.track @R1
  Scenario: Retry after the first reply is lost
    Given I tracked issue 42 from "example/calendar" in this workspace
    And the reply was lost after the work item was saved
    When I track the same issue again
    Then I receive the original work item
    And exactly one work item tracks that issue in this workspace
