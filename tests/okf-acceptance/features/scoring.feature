Feature: Scoring resources and containers from facts
  Scoring computes exact decimal scores and grades for parts, resources, and
  containers from the findings and selections of weighted rules in a rule plan.

  Scenario: Worked example for change add-status
    Given the worked example change "add-status" with team weight "0.5" raised from "0.25"
    When the change "add-status" is scored
    Then the spec part "Requirement: Show status" has score "100"
    And the spec part "Requirement: Hide status" has score "92"
    And the spec part "Requirement: Refresh status" has score "99.5"
    And the document "spec.md" has score "97.17" and grade "A"
    And the document "proposal.md" has score "85" and grade "B"
    And the document "design.md" has score "100" and grade "A"
    And the document "tasks.md" has score "100" and grade "A"
    And the container "add-status" has score "95.54" and grade "A"
    And the container "add-status" has lowest member "openspec/changes/add-status/proposal.md" with score "85"
    And the container "add-status" has 4 scored members and 1 error findings
    And the rubric lists "requirement-scenario-limit" with weight "0.5" and default weight "0.25"

  Scenario: Bundle pack with only a vocabulary does not raise a policy-root rule score
    Given a bundle "team-x" with a vocabulary-only pack defining "audience" and root weight "8" on "frontmatter-unknown-key"
    When the document "guide.md" of bundle "team-x" is scored
    Then the scored document has score "92" and grade "A"
