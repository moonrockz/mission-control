Feature: Outlines of SDD framework documents
  The Markdown structure provider gives the same kind of outline for each
  framework. A YAML or TypeScript file gets an outline with no parts, because
  Mission Control has no structure provider for it. These scenarios record the
  current behavior.

  Scenario: OpenSpec main specification
    Given the fixture "openspec"
    When the server makes the resource view of "openspec/specs/bookmarks/spec.md"
    Then the sections are:
      """
      1 bookmarks Specification
      2 Purpose
      2 Requirements
      3 Requirement: Save a bookmark
      4 Scenario: New address
      3 Requirement: Refuse a duplicate bookmark
      4 Scenario: Same address again
      3 Requirement: List bookmarks
      4 Scenario: Two bookmarks
      """

  Scenario: BMAD PRD
    Given the fixture "bmad-v6"
    When the server makes the resource view of "_bmad-output/planning-artifacts/prd.md"
    Then the sections are:
      """
      1 Product Requirements Document - bookmarks
      2 Executive Summary
      2 Success Criteria
      2 Product Scope
      2 User Journeys
      3 Keep a useful page
      2 Functional Requirements
      3 Bookmark Management
      2 Non-Functional Requirements
      3 Performance
      """
    And the outline has 7 parts of the kind "list item"

  Scenario: BMAD story
    Given the fixture "bmad-v6"
    When the server makes the resource view of "_bmad-output/implementation-artifacts/1-3-remove-a-bookmark.md"
    Then the sections are:
      """
      1 Story 1.3: Remove a bookmark
      2 Story
      2 Acceptance Criteria
      2 Tasks / Subtasks
      2 Dev Notes
      2 Dev Agent Record
      3 Completion Notes List
      3 File List
      """

  Scenario: LID specs
    Given the fixture "lid"
    When the server makes the resource view of "docs/intent/bookmarks/bookmarks-specs.md"
    Then the sections are:
      """
      1 Bookmarks Specs
      2 Save
      2 List
      2 Remove
      """
    And the outline has 6 parts of the kind "list item"

  Scenario: Spec Kit feature specification
    Given the fixture "spec-kit"
    When the server makes the resource view of "specs/001-bookmarks/spec.md"
    Then the sections are:
      """
      1 Feature Specification: Bookmarks
      2 User Scenarios & Testing
      3 User Story 1 - Save a bookmark (Priority: P1)
      3 User Story 2 - List bookmarks (Priority: P2)
      3 Edge Cases
      2 Requirements
      3 Functional Requirements
      3 Key Entities
      2 Success Criteria
      3 Measurable Outcomes
      2 Assumptions
      """

  Scenario: BMAD sprint status
    Given the fixture "bmad-v6"
    When the server makes the resource view of "_bmad-output/implementation-artifacts/sprint-status.yaml"
    Then the outline has no parts

  Scenario: LID arrows index
    Given the fixture "lid"
    When the server makes the resource view of "docs/arrows/index.yaml"
    Then the outline has no parts

  Scenario: LID source file
    Given the fixture "lid"
    When the server makes the resource view of "src/bookmarks.ts"
    Then the outline has no parts
