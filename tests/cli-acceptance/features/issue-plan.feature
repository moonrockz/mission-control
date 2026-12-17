Feature: Plan a GitHub issue in the terminal

  Scenario: Track a verified issue and preview a manual proposal
    Given a Calendar issue in one workspace
    When I track it and preview a new proposal without saving
    Then only the verified issue is saved

  Scenario: Choose an existing change
    Given a Calendar issue in one workspace
    When I link a proposal after reading its preview
    Then the link uses the reviewed proposal stamp

  Scenario: Edit a suggestion without replacing my own rationale
    Given a Calendar issue in one workspace
    When I request title-only suggestions and edit just the scope
    Then the preview keeps my rationale and my edit without saving
