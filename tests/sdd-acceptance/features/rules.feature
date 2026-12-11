Feature: Profiles, findings and scores of SDD framework fixtures
  The server gives the OpenSpec profile, its findings and its scores only to
  an OpenSpec tree. A Spec Kit file with the path specs/<name>/spec.md is not
  an OpenSpec specification. The workspace-root scenarios call the profile gate
  bundle_uses_openspec_profile, not the private loader of an overlay
  verification. The regression test of that loader is
  pkgs/server/core/agent_verify_wbtest.mbt. These scenarios record the current
  behavior.

  Scenario: The OpenSpec fixture passes the OpenSpec checks
    Given the fixture "openspec"
    When the server scores the OpenSpec documents of the fixture
    Then no document has a finding with the severity error
    And the scored documents are:
      """
      openspec/changes/add-bookmark-removal/design.md
      openspec/changes/add-bookmark-removal/proposal.md
      openspec/changes/add-bookmark-removal/specs/bookmarks/spec.md
      openspec/changes/add-bookmark-removal/tasks.md
      openspec/specs/bookmarks/spec.md
      """
    And the findings are:
      """
      openspec/changes/add-bookmark-removal/tasks.md openspec-document-no-summary warning
      """

  Scenario: Spec Kit fixture as a workspace-root bundle
    Given the fixture "spec-kit"
    When the suite loads the fixture as one bundle at the workspace root with the profile gate of the server
    Then the profile gate does not give the OpenSpec profile
    And the document "specs/001-bookmarks/spec.md" has no type

  Scenario: A workspace-root bundle that uses the OpenSpec profile
    Given the fixture "spec-kit"
    And the root index of the fixture is:
      """
      ---
      okf_version: "0.3"
      x-mission-control:
        use:
          - openspec
      ---
      # Root
      """
    When the suite loads the fixture as one bundle at the workspace root with the profile gate of the server
    Then the profile gate gives the OpenSpec profile
    And the document "specs/001-bookmarks/spec.md" has the type "Requirements Specification"

  Scenario: The view of a Spec Kit specification has no type
    Given the fixture "spec-kit"
    When the server makes the resource view of "specs/001-bookmarks/spec.md"
    Then the view has no type

  Scenario: The view of an OpenSpec main specification has its type
    Given the fixture "openspec"
    When the server makes the resource view of "openspec/specs/bookmarks/spec.md"
    Then the view has the type "Requirements Specification"
