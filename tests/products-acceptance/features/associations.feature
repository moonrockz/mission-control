Feature: Project associations follow the current Studio documents
  Scenario: Review several paths and reopen after a membership change
    Given a registered Project with a custom Suite and Component
    When I confirm the Suite, its Component and a member Product
    Then two Products have five paths and a broken member is visible
    When I keep only the Suite and Component and remove all members
    Then setup reopens with both links and no resolved Product
