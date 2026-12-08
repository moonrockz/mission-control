Feature: Rego validation rules
  Knowledge teams can write custom OKF validation rules either as embedded
  `rego:` checks inside YAML rule packs or as standalone `.rego` policies
  whose exported rules and vocabulary are declared with `# METADATA`
  annotations. Both participate in the stricter-only layer model and run
  inside a bounded, pure Rego evaluator.

  Background:
    Given the file "/docs/index.md":
      """
      ---
      okf_version: "0.3"
      title: Design
      description: Decisions
      ---
      * [Use YAML](/decisions/0001.md) - Use YAML
      * [Use TOML](/decisions/0002.md) - Use TOML
      """
    And the file "/docs/decisions/0001.md":
      """
      ---
      type: Decision
      title: Use YAML
      description: Use YAML
      owner: alice
      ---
      """
    And the file "/docs/decisions/0002.md":
      """
      ---
      type: Decision
      title: Use TOML
      description: Use TOML
      ---
      """

  Scenario: Embedded YAML rego shorthand check
    Given the rule pack "rules/decisions.yaml":
      """
      pack: decisions
      rules:
        - name: decision-needs-owner
          severity: error
          select: { type: Decision }
          rego: |
            package check
            deny contains msg if {
              not input.document.fields.owner
              msg := sprintf("missing owner on %s", [input.document.path])
            }
      """
    When the knowledge at "/docs" is validated with the rule packs
    Then the findings of the rule "decision-needs-owner" are "/decisions/0002.md"
    And the rule "decision-needs-owner" reports "missing owner on /decisions/0002.md"

  Scenario: Embedded YAML rego mapping form with custom rule and budget
    Given the rule pack "rules/decisions-mapping.yaml":
      """
      pack: decisions-mapping
      rules:
        - name: decision-needs-owner-custom
          severity: warn
          select: { type: Decision }
          rego:
            rule: violation
            budget: 50000
            module: |
              package custom
              violation contains {"message": "add an owner field"} if {
                not input.document.fields.owner
              }
      """
    When the knowledge at "/docs" is validated with the rule packs
    Then the findings of the rule "decision-needs-owner-custom" are "/decisions/0002.md"
    And the rule "decision-needs-owner-custom" reports "add an owner field"

  Scenario: Standalone Rego policy via METADATA annotations
    Given the "configuration" layer uses the Rego policy "rules/decisions.rego":
      """
      # METADATA
      # scope: package
      # custom:
      #   okf:
      #     vocabulary:
      #       - key: owner
      #         description: Responsible owner
      package okf.decisions

      # METADATA
      # title: Decision owner required
      # description: Every Decision document must declare an owner.
      # custom:
      #   okf:
      #     rule: decision-needs-owner
      #     severity: error
      deny_missing_owner contains {"path": doc.path, "message": "decision needs owner"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the effective severity of "decision-needs-owner" is "error"
    And the findings of the rule "decision-needs-owner" are "/decisions/0002.md"
    And the rule "decision-needs-owner" reports "decision needs owner"
    And merging the same layers again gives the same rules

  Scenario: Lower layer cannot weaken or disable a policy root Rego rule
    Given the "configuration" layer uses the Rego policy "rules/root.rego":
      """
      package okf.root

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-owner
      #     severity: error
      deny_owner contains {"path": doc.path, "message": "owner required"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }

      # METADATA
      # custom:
      #   okf:
      #     rule: decision-needs-tag
      #     severity: warn
      #     overridable: true
      deny_tag contains {"path": doc.path, "message": "tag recommended"} if {
        some doc in input.documents
        doc.type == "Decision"
        count(doc.tags) == 0
      }
      """
    And the "bundle" layer sets "decision-needs-owner" to "warn"
    And the "bundle" layer turns off "decision-needs-tag"
    When the knowledge at "/docs" is validated with the rule layers
    Then the effective severity of "decision-needs-owner" is "error"
    And the rule "decision-needs-owner" runs
    And the rule "decision-needs-tag" does not run
    And the rule "rule-override-refused" reports a finding mentioning "decision-needs-owner"

  Scenario: Standalone Rego rule replaces an earlier rule
    Given the configuration marks "decision-needs-owner" as overridable
    And the "configuration" layer uses the rule pack "rules/base.yaml":
      """
      pack: base
      rules:
        - name: decision-needs-owner
          severity: warn
          select: { type: Decision }
          require: { fields: [owner] }
      """
    And the "bundle" layer uses the Rego policy "rules/strict.rego":
      """
      package okf.strict

      # METADATA
      # custom:
      #   okf:
      #     rule: strict-decision-owner
      #     severity: error
      #     replaces: decision-needs-owner
      deny_strict contains {"path": doc.path, "message": "strict owner check"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "decision-needs-owner" does not run
    And the rule "strict-decision-owner" replaces "decision-needs-owner"
    And the findings of the rule "strict-decision-owner" are "/decisions/0002.md"

  Scenario: Standalone Rego rule cannot replace a non-overridable rule
    Given the "configuration" layer uses the rule pack "rules/base.yaml":
      """
      pack: base
      rules:
        - name: decision-needs-owner
          severity: warn
          select: { type: Decision }
          require: { fields: [owner] }
      """
    And the "bundle" layer uses the Rego policy "rules/strict.rego":
      """
      package okf.strict

      # METADATA
      # custom:
      #   okf:
      #     rule: strict-decision-owner
      #     severity: error
      #     replaces: decision-needs-owner
      deny_strict contains {"path": doc.path, "message": "strict owner check"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "decision-needs-owner" runs
    And the rule "strict-decision-owner" runs
    And the rule "rule-override-refused" reports a finding mentioning "decision-needs-owner"

  Scenario: StepBudget exhaustion is contained as an error finding
    Given the "configuration" layer uses the Rego policy "rules/runaway.rego":
      """
      package okf.runaway

      # METADATA
      # custom:
      #   okf:
      #     rule: runaway-check
      #     severity: warn
      #     budget: 5
      deny_runaway contains {"path": doc.path, "message": "unreachable"} if {
        some doc in input.documents
        some x in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
        x > 0
      }

      # METADATA
      # custom:
      #   okf:
      #     rule: healthy-check
      #     severity: error
      deny_healthy contains {"path": doc.path, "message": "still runs"} if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
      }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "runaway-check" reports an "error" finding mentioning "budget"
    And the rule "healthy-check" reports "still runs"
