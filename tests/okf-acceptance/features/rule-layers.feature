Feature: Rule layers
  The configuration is the policy root. A bundle layer and the command line can
  add rules, raise severities and replace rules. They can lower a severity or
  turn off a rule only when the configuration marks the rule as overridable.

  Background:
    Given the file "index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      ---
      # Use YAML
      """
    And the "configuration" layer uses the rule pack "rules/house.yaml":
      """
      pack: house
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
        - name: decision-needs-context
          select: { type: Decision }
          section: Context
      """

  Scenario: A bundle raises a severity
    Given the "bundle" layer sets "decision-needs-context" to "error"
    When the knowledge at "" is validated with the rule layers
    Then the effective severity of "decision-needs-context" is "error"
    And the findings include "error decision-needs-context /decisions/0001.md"

  Scenario: A bundle cannot lower a rule that is not overridable
    Given the "bundle" layer sets "decision-needs-owner" to "info"
    When the knowledge at "" is validated with the rule layers
    Then the effective severity of "decision-needs-owner" is "error"
    And the rule "rule-override-refused" reports "the bundle . cannot lower `decision-needs-owner` from error to info: the configuration does not mark it as overridable"

  Scenario: A bundle cannot turn off a rule that is not overridable
    Given the "bundle" layer turns off "decision-needs-owner"
    When the knowledge at "" is validated with the rule layers
    Then the rule "decision-needs-owner" runs
    And the findings include "error decision-needs-owner /decisions/0001.md"
    And the rule "rule-override-refused" reports "the bundle . cannot turn off `decision-needs-owner`: the configuration does not mark it as overridable"

  Scenario: A bundle turns off an overridable rule
    Given the configuration marks "decision-needs-owner" as overridable
    And the "bundle" layer turns off "decision-needs-owner"
    When the knowledge at "" is validated with the rule layers
    Then the rule "decision-needs-owner" does not run
    And the rule "rule-disabled" reports "the bundle . turns off `decision-needs-owner`"

  Scenario: The command line follows the same policy
    Given the "command line" layer turns off "decision-needs-context"
    And the "command line" layer turns off "link-broken"
    When the knowledge at "" is validated with the rule layers
    Then the rule "decision-needs-context" runs
    And the rule "link-broken" does not run

  Scenario: A bundle replaces an inherited rule
    Given the configuration marks "decision-needs-owner" as overridable
    And the "bundle" layer uses the rule pack ".rules/decisions.yaml":
      """
      pack: design
      rules:
        - name: design-decision-needs-owner
          replaces: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner, reviewer] }
      """
    When the knowledge at "" is validated with the rule layers
    Then the rule "decision-needs-owner" does not run
    And the rule "design-decision-needs-owner" replaces "decision-needs-owner"
    And the findings of the rule "design-decision-needs-owner" are "/decisions/0001.md, /decisions/0001.md"

  Scenario: A bundle cannot hide its refusals
    Given the "bundle" layer turns off "rule-override-refused"
    When the knowledge at "" is validated with the rule layers
    Then the rule "rule-override-refused" reports "the bundle . cannot turn off `rule-override-refused`; only the configuration can"

  Scenario: The same layers give the same plan
    Given the "bundle" layer sets "decision-needs-context" to "error"
    When the knowledge at "" is validated with the rule layers
    Then merging the same layers again gives the same rules
