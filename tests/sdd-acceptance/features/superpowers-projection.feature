Feature: Superpowers projection
  As a developer inspecting a Superpowers workspace
  I want Mission Control to project design specs and implementation plans into canonical intent items
  So that Superpowers work appears alongside OpenSpec without counting fenced code block examples

  Scenario: Superpowers reference fixture projects into one active intent item with non-fenced tasks
    Given the fixture "superpowers"
    When the Superpowers adapter projects the fixture
    Then the projection has 1 items
    And the projection has no diagnostic
    And the item "bookmark-removal" has the stage "implement" and the status "Active"
    And the item "bookmark-removal" has 3 of 4 tasks done
    And the reading packet of "bookmark-removal" has the documents:
      """
      Design docs/superpowers/specs/2026-12-10-bookmark-removal-design.md
      Tasks docs/superpowers/plans/2026-12-10-bookmark-removal.md
      """

  Scenario: Superpowers adapter emits zero items for an OpenSpec-only workspace
    Given the fixture "openspec"
    When the Superpowers adapter projects the fixture
    Then the projection has 0 items
    And the projection has no diagnostic

  Scenario: Default adapters compose OpenSpec and Superpowers deterministically
    Given the fixture "superpowers"
    When the default adapters project the fixture
    Then the projection has 1 items
    And the projection has no diagnostic
    And the item "bookmark-removal" has the stage "implement" and the status "Active"
