Feature: Discovery of SDD framework fixtures
  These scenarios record what the server finds today in each fixture of
  tests/sdd-fixtures, with no adapter for BMAD, LID or Spec Kit. They are a
  record of the current behavior, not a target. The targets are in the
  expected-projection.md file of each fixture.

  Scenario: OpenSpec fixture without configuration
    Given the fixture "openspec"
    When the server composes the sources of the fixture
    Then the sources are:
      """
      in-tree openspec openspec
      """
    And discovery reports no problem

  Scenario: BMAD fixture without configuration
    Given the fixture "bmad-v6"
    When the server composes the sources of the fixture
    Then the fixture has no source
    And discovery reports no problem

  Scenario: LID fixture without configuration
    Given the fixture "lid"
    When the server composes the sources of the fixture
    Then the fixture has no source
    And discovery reports no problem

  Scenario: Spec Kit fixture without configuration
    Given the fixture "spec-kit"
    When the server composes the sources of the fixture
    Then the fixture has no source
    And discovery reports no problem

  Scenario: BMAD fixture with a declared bundle
    Given the fixture "bmad-v6"
    When the server composes the sources of the fixture with the declared bundle "_bmad-output"
    Then the sources are:
      """
      bundle _bmad-output folder found by declared
      """

  Scenario: LID fixture with a declared bundle
    Given the fixture "lid"
    When the server composes the sources of the fixture with the declared bundle "docs"
    Then the sources are:
      """
      bundle docs folder found by declared
      """

  Scenario: Spec Kit fixture with a declared bundle
    Given the fixture "spec-kit"
    When the server composes the sources of the fixture with the declared bundle "specs"
    Then the sources are:
      """
      bundle specs folder found by declared
      """
