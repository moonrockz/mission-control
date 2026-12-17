Feature: Follow an issue retry through a shared OpenSpec schema
  Scenario Outline: Review the path after a maintainer loses a reply
    Given the installed "<schema>" guidance
    When the author follows a retry through the change
    Then the proposal and design cover the goal, failure and recovery
    And the specification asks for both the original identity and the unchanged count
    And the tasks leave an unbound example unverified and plan its check
    And a property test can verify the rule directly
    And an earlier pass cannot verify this revision

    Examples:
      | schema           |
      | html-design      |
      | moonrockz-design |
