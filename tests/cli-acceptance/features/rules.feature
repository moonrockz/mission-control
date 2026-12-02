Feature: kb rules and kb profiles
  The rule commands show which rules are active and where they come from, and
  check and test rule packs before kb validate runs them.

  Background:
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      """
    And the file "docs/decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      ---
      """
    And the file "rules/decisions.yaml":
      """
      pack: decisions
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          require: { fields: [owner] }
      tests:
        - fixture: fixtures/a
          expect:
            - { rule: decision-needs-owner, path: /a.md }
      """
    And the file "rules/fixtures/a/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "rules/fixtures/a/a.md":
      """
      ---
      type: Decision
      ---
      """

  Scenario: Built-in and pack rules
    When I run "mission-control kb rules list docs --use rules/decisions.yaml"
    Then standard output has the line "concept-missing-title  warn  okf-advisory  (default)"
    And standard output has the line "decision-needs-owner  error  rules/decisions.yaml  (default)"

  Scenario: Rule list as JSONL
    When I run "mission-control kb rules list docs --format jsonl"
    Then each line has the key v and one record key
    And the "rule" records have the version "0.1.0"

  Scenario: Replaced rule
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        use: [.rules/design.yaml]
      ---
      """
    And the file "docs/.rules/design.yaml":
      """
      pack: design
      rules:
        - name: design-decision-needs-owner
          replaces: decision-needs-owner
          select: { type: Decision }
          require: { fields: [owner, reviewer] }
      """
    When I run "mission-control kb rules show design-decision-needs-owner docs --use rules/decisions.yaml"
    Then the exit code is 0
    And standard output has the line "  replaces: decision-needs-owner"

  Scenario: Unknown rule
    When I run "mission-control kb rules show no-such-rule docs"
    Then the exit code is 1
    And standard error mentions "no-such-rule"

  Scenario: Valid pack
    When I run "mission-control kb rules check rules/decisions.yaml"
    Then the exit code is 0
    And standard output is empty

  Scenario: Rule name not in kebab case
    Given the file "rules/bad.yaml":
      """
      pack: bad
      rules:
        - name: Decision_Owner
          section: Context
      """
    When I run "mission-control kb rules check rules/bad.yaml --format jsonl"
    Then the findings are "error rule-pack-invalid rules/bad.yaml"
    And the exit code is 1

  Scenario: Passing test case
    When I run "mission-control kb rules test rules/decisions.yaml"
    Then the exit code is 0
    And standard output has the line "pass rules/decisions.yaml fixtures/a"

  Scenario: Unexpected finding
    Given the file "rules/fixtures/a/b.md":
      """
      ---
      type: Decision
      ---
      """
    When I run "mission-control kb rules test rules/decisions.yaml"
    Then the exit code is 1
    And standard output has the line "fail rules/decisions.yaml fixtures/a"
    And standard output has the line "  unexpected: decision-needs-owner /b.md"

  Scenario: OpenSpec profile
    When I run "mission-control kb profiles list"
    Then standard output has the line "openspec  OpenSpec trees: specs, changes, requirements and the EARS check"

  Scenario: Unknown profile
    When I run "mission-control kb profiles show nope"
    Then the exit code is 2
    And standard error mentions "nope"
