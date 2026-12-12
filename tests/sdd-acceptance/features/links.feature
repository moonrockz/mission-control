Feature: Link graphs of SDD framework fixtures
  The suite loads the intent folder of each fixture as one bundle. The link
  library reports an orphan only for a concept, and a document without a type
  is not a concept. So only the OpenSpec fixture, whose documents get types
  from the OpenSpec profile, has an orphan. The documents without a backlink
  are the same kind of fact for each framework. These scenarios record the
  current behavior.

  Scenario: OpenSpec fixture
    Given the fixture "openspec"
    When the suite builds the link graph of the bundle "openspec"
    Then the graph has no broken link
    And the orphans are:
      """
      changes/add-bookmark-removal/proposal.md
      """
    And the documents without a backlink are:
      """
      changes/add-bookmark-removal/proposal.md
      """
    And "specs/bookmarks/spec.md" has a backlink from "changes/add-bookmark-removal/specs/bookmarks/spec.md"

  Scenario: BMAD fixture
    Given the fixture "bmad-v6"
    When the suite builds the link graph of the bundle "_bmad-output"
    Then the graph has no broken link
    And the graph has no orphan
    And the documents without a backlink are:
      """
      implementation-artifacts/1-1-save-a-bookmark.md
      implementation-artifacts/1-2-list-bookmarks.md
      implementation-artifacts/1-3-remove-a-bookmark.md
      planning-artifacts/epics.md
      """
    And "planning-artifacts/prd.md" has a backlink from "implementation-artifacts/1-3-remove-a-bookmark.md"

  Scenario: LID fixture
    Given the fixture "lid"
    When the suite builds the link graph of the bundle "docs"
    Then the graph has no broken link
    And the graph has no orphan
    And the documents without a backlink are:
      """
      arrows/bookmarks.md
      high-level-design.md
      """
    And "intent/bookmarks/bookmarks-design.md" has a backlink from "high-level-design.md"
    And "intent/bookmarks/bookmarks-specs.md" has a backlink from "intent/bookmarks/bookmarks-design.md"

  Scenario: Spec Kit fixture
    Given the fixture "spec-kit"
    When the suite builds the link graph of the bundle "specs"
    Then the graph has no broken link
    And the graph has no orphan
    And the documents without a backlink are:
      """
      002-bookmark-removal/tasks.md
      001-bookmarks/tasks.md
      """
    And "001-bookmarks/spec.md" has a backlink from "001-bookmarks/plan.md"
