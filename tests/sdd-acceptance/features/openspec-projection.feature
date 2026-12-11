Feature: Canonical intent projection of the OpenSpec fixture
  The OpenSpec adapter is the only SDD adapter today. Its projection of the
  OpenSpec fixture is the reference for the projection targets of the other
  frameworks (expected-projection.md). The names are the names of the canonical
  model: the specification of a change is a requirements specification with
  the baseline proposed, and a main specification of OpenSpec is one with the
  baseline current.

  Scenario: Live change
    Given the fixture "openspec"
    When the OpenSpec adapter projects the fixture
    Then the projection has 1 items
    And the item "add-bookmark-removal" has the stage "implement" and the status "Active"
    And the item "add-bookmark-removal" has 2 of 4 tasks done
    And the reading packet of "add-bookmark-removal" has the documents:
      """
      Proposal openspec/changes/add-bookmark-removal/proposal.md
      Design openspec/changes/add-bookmark-removal/design.md
      Proposed requirements specification openspec/changes/add-bookmark-removal/specs/bookmarks/spec.md
      Tasks openspec/changes/add-bookmark-removal/tasks.md
      """
    And the requirements of the document "openspec/changes/add-bookmark-removal/specs/bookmarks/spec.md" of "add-bookmark-removal" are:
      """
      Added Remove a bookmark
      """
    And the projection has no diagnostic

  Scenario: Main specification
    Given the fixture "openspec"
    When the OpenSpec adapter projects the fixture
    Then the projection has 1 main specification
    And the main specification "openspec/specs/bookmarks/spec.md" has the requirements:
      """
      Save a bookmark
      Refuse a duplicate bookmark
      List bookmarks
      """
