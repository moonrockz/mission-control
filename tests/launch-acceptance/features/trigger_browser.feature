Feature: Answer a branch budget question in Automation

  Scenario: The command reads the owner's browser response
    Given a running server with a verified budget review session
    When the owner previews the budget crossing and evaluates it twice
    Then the command reports one stored verdict and one question
    When the owner reviews and confirms the response in Automation
    Then the answer appears once in history and leaves the inbox
    And the owner edits, adopts, pauses, resumes, grants and revokes the rule
