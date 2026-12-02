Feature: Rule packs
  A rule pack is a YAML file that defines validation rules as data. The library
  parses it into typed rules and runs it as a profile.

  Background:
    Given the file "index.md":
      """
      ---
      okf_version: "0.3"
      ---
      # Decisions
      """
    And the file "intents/0004.md":
      """
      ---
      type: Intent
      title: Faster checks
      ---
      """
    And the file "decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      status: accepted
      ---
      # Use YAML

      See [the intent](/intents/0004.md).

      ## Consequences

      None.
      """
    And the file "decisions/0002.md":
      """
      ---
      type: Decision
      title: Use YAML
      status: rejected
      owner: platform
      ---
      # Use YAML again
      """

  Scenario: A pack parses into rules and test cases
    Given the rule pack "rules/decisions.yaml":
      """
      pack: team-decisions
      vocabulary:
        - key: owner
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
        - name: unique-decision-titles
          select: { type: Decision }
          unique: title
      tests:
        - fixture: fixtures/missing-owner
          expect:
            - { rule: decision-needs-owner, path: /decisions/0001.md }
      """
    Then the rule pack "rules/decisions.yaml" has 2 rules and 1 test cases

  Scenario: An unknown key in a rule is refused with its line
    Given the rule pack "rules/bad.yaml":
      """
      pack: bad
      rules:
        - name: decision-needs-owner
          requires: { fields: [owner] }
      """
    Then the rule pack "rules/bad.yaml" is refused on line 4 because "the key `requires` is not part of the rule pack format"

  Scenario: A rule name must be kebab case and unique
    Given the rule pack "rules/names.yaml":
      """
      pack: names
      rules:
        - name: owner
          section: Context
        - name: owner
          section: Context
      """
    Then the rule pack "rules/names.yaml" is refused on line 5 because "the rule `owner` is defined two times"

  Scenario: A rule has exactly one check
    Given the rule pack "rules/two.yaml":
      """
      pack: two
      rules:
        - name: two-checks
          require: { fields: [owner] }
          unique: title
      """
    Then the rule pack "rules/two.yaml" is refused on line 3 because "the rule `two-checks` has more than one check: require, unique"

  Scenario: Required fields, with the default severity
    Given the rule pack "rules/owner.yaml":
      """
      pack: owner
      rules:
        - name: decision-needs-owner
          select: { type: Decision }
          require: { fields: [owner] }
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings include "warning decision-needs-owner /decisions/0001.md"
    And the findings of the rule "decision-needs-owner" are "/decisions/0001.md"

  Scenario: Selectors match every key
    Given the rule pack "rules/accepted.yaml":
      """
      pack: accepted
      rules:
        - name: accepted-needs-consequences
          severity: error
          select: { type: Decision, status: accepted }
          section: Consequences
        - name: rejected-needs-consequences
          severity: error
          select: { type: Decision, status: rejected }
          section: Consequences
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings of the rule "accepted-needs-consequences" are ""
    And the findings of the rule "rejected-needs-consequences" are "/decisions/0002.md"

  Scenario: Allowed values ignore letter case
    Given the rule pack "rules/status.yaml":
      """
      pack: status
      rules:
        - name: decision-status-known
          select: { type: Decision }
          field: status
          one-of: [Proposed, ACCEPTED]
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings of the rule "decision-status-known" are "/decisions/0002.md"

  Scenario: Required links
    Given the rule pack "rules/links.yaml":
      """
      pack: links
      rules:
        - name: decision-cites-intent
          select: { type: Decision }
          links: { to: { type: Intent } }
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings of the rule "decision-cites-intent" are "/decisions/0002.md"

  Scenario: Unique values
    Given the rule pack "rules/unique.yaml":
      """
      pack: unique
      rules:
        - name: unique-decision-titles
          select: { type: Decision }
          unique: title
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings of the rule "unique-decision-titles" are "/decisions/0001.md, /decisions/0002.md"

  Scenario: A pack adds its keys to the vocabulary
    Given the rule pack "rules/vocabulary.yaml":
      """
      pack: vocabulary
      vocabulary:
        - key: owner
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings of the rule "frontmatter-unknown-key" are ""

  Scenario: An invalid pack does not stop the other packs
    Given the rule pack "rules/bad.yaml":
      """
      pack: bad
      rules:
        - name: Bad_Name
          section: Context
      """
    And the rule pack "rules/good.yaml":
      """
      pack: good
      rules:
        - name: decision-needs-context
          select: { type: Decision }
          section: Context
      """
    When the knowledge at "" is validated with the rule packs
    Then the findings include "error rule-pack-invalid rules/bad.yaml"
    And the findings of the rule "decision-needs-context" are "/decisions/0001.md, /decisions/0002.md"

  Scenario: A test case lists the findings it misses
    Given the rule pack "rules/tested.yaml":
      """
      pack: tested
      rules:
        - name: decision-needs-owner
          select: { type: Decision }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/a
          expect:
            - { rule: decision-needs-owner, path: /decisions/0001.md }
        - fixture: fixtures/b
          expect:
            - { rule: decision-needs-owner, path: /decisions/0001.md }
            - { rule: decision-needs-owner, path: /decisions/0002.md }
      """
    When the knowledge at "" is validated with the rule packs
    Then the test case 1 of the rule pack "rules/tested.yaml" passes
    And the test case 2 of the rule pack "rules/tested.yaml" misses "/decisions/0002.md"
