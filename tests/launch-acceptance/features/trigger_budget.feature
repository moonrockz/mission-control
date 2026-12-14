Feature: Review a branch that crosses its commit budget

  Scenario: One crossing produces one owner question
    Given a running server with a verified budget review session
    When the owner previews the budget crossing and evaluates it twice
    Then the command reports one stored verdict and one question
    When the owner retries the same response after losing the reply
    Then the answer appears once in history and leaves the inbox
