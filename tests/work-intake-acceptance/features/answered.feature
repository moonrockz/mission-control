Feature: Follow a Discussion through review

  @discussion-delivery.review @D73
  Scenario: An answer does not authorize delivery
    Given I tracked answered Discussion 73 from "example/calendar"
    And I promoted it to a Draft for quiet hours
    And I recorded the Draft as the current ledger revision 1
    When I materialize revision 1 for "quiet-hours" with capability "calendar/reminders" and required check "test"
    Then the command requires a Ready revision and its verified handoff
    And no change files or publication link exist
    And the work item has no verified delivery
