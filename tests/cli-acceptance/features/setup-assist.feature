Feature: Assist setup in the terminal

  Scenario: Inspect the Moonbase charter and choose a component without saving
    Given a Moonbase setup session
    When I edit the component and defer the owner
    Then the reviewed draft reuses the Studio document
    And the instance has received no setup writes

  Scenario: Save the link before a separate owner review
    Given a Moonbase setup session
    When I apply both choices and confirm only the product link
    Then the next status shows the link and no directory change

  Scenario: Review the organization alone
    Given a Moonbase setup session
    When I dismiss the link and review the organization
    Then I can reuse the matching directory record
    And the instance has received no setup writes
