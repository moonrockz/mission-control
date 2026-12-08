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
    Given the file "mission-control.yaml":
      """
      kb:
        use: [./rules/decisions.yaml]
        overridable: [decision-needs-owner]
      """
    And the file "docs/index.md":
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
    When I run "mission-control kb rules show design-decision-needs-owner docs"
    Then the exit code is 0
    And standard output has the line "  replaces: decision-needs-owner"

  Scenario: Refused replacement
    Given the file "mission-control.yaml":
      """
      kb:
        use: [./rules/decisions.yaml]
      """
    And the file "docs/index.md":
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
    When I run "mission-control kb rules show design-decision-needs-owner docs"
    Then the exit code is 0
    And standard output does not mention "replaces:"

  Scenario: Replacement of a rule of the same bundle layer
    Given the file "docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      x-mission-control:
        use: [.rules/dates.yaml, .rules/iso-dates.yaml]
      ---
      """
    And the file "docs/.rules/dates.yaml":
      """
      pack: dates
      rules:
        - name: decision-needs-date
          select: { type: Decision }
          require: { fields: [date] }
      """
    And the file "docs/.rules/iso-dates.yaml":
      """
      pack: iso-dates
      rules:
        - name: decision-needs-iso-date
          replaces: decision-needs-date
          select: { type: Decision }
          require: { fields: [iso-date] }
      """
    When I run "mission-control kb rules show decision-needs-iso-date docs"
    Then the exit code is 0
    And standard output has the line "  replaces: decision-needs-date"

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

  Scenario: Valid Rego policy
    Given the file "rules/decisions.rego":
      """
      package okf.decisions

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-owner
      #     severity: error
      deny contains {"path": doc.path, "message": "missing owner"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    When I run "mission-control kb rules check rules/decisions.rego"
    Then the exit code is 0
    And standard output is empty

  Scenario: Invalid Rego policy
    Given the file "rules/bad.rego":
      """
      package okf.bad

      # METADATA
      # custom:
      #   okf:
      #     rule: Bad_Name
      #     severity: error
      deny contains "x" if { true }
      """
    When I run "mission-control kb rules check rules/bad.rego --format jsonl"
    Then the findings are "error rule-pack-invalid rules/bad.rego"
    And the exit code is 1

  Scenario: Standalone Rego policy with only classifiers
    Given the file "rules/risk.rego":
      """
      package okf.risk

      # METADATA
      # custom:
      #   okf:
      #     classifier: decision-risk
      facts contains {"part": p.key, "key": "type", "value": "Risk"} if {
        some p in input.parts
        p.kind == "quote"
      }
      """
    When I run "mission-control kb rules check rules/risk.rego"
    Then the exit code is 0
    And standard output is empty

  Scenario: Check and classifier on one rule
    Given the file "rules/mixed.rego":
      """
      package okf.mixed

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-owner
      #     classifier: decision-risk
      deny contains "x" if { true }
      """
    When I run "mission-control kb rules check rules/mixed.rego --format jsonl"
    Then the findings are "error rule-pack-invalid rules/mixed.rego"
    And standard output mentions "custom.okf.classifier"
    And the exit code is 1

  Scenario: Standalone Rego policy tests
    Given the file "rules/decisions.rego":
      """
      package okf.decisions

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-owner
      #     severity: error
      deny contains {"path": doc.path, "message": "missing owner"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    And the file "rules/decisions_test.rego":
      """
      package okf.decisions_test

      import data.okf.decisions

      test_missing_owner_reported if {
        results := decisions.deny with input as {
          "documents": [{"path": "/a.md", "type": "Decision", "fields": {}}],
        }
        count(results) == 1
      }

      todo_test_pending_case if {
        false
      }
      """
    When I run "mission-control kb rules test rules/decisions.rego"
    Then the exit code is 0
    And standard output has the line "pass rules/decisions.rego data.okf.decisions_test.test_missing_owner_reported"
    And standard output has the line "skip rules/decisions.rego data.okf.decisions_test.todo_test_pending_case"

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
    Then the exit code is 1
    And standard error mentions "nope"
