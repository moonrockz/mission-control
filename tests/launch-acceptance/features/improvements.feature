Feature: Review improvement work across clients

  Scenario: A reviewer shares evidence and makes a scoped trial decision
    Given an isolated project with a verified improvement owner
    When the reviewer accepts a cited learning and drafts both kinds of plan
    Then the workbench requires a fresh selection and reports the owner's cancellation
