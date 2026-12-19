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

  Scenario: Two checks apply the same field rule to different questions
    Given the rule pack "rules/fields.yaml":
      """
      pack: fields
      rego-libraries:
        - |
          package lib.fields
          missing(fields, key) if { trim_space(object.get(fields, key, "")) == "" }
      rules:
        - name: owner-needed
          select: { type: Decision }
          rego: |
            package check
            import data.lib.fields
            deny contains "Choose an owner" if { fields.missing(input.document.fields, "owner") }
        - name: owner-named
          select: { type: Decision }
          rego:
            rule: notice
            module: |
              package check
              import data.lib.fields as f
              notice contains "Owner named" if { not f.missing(input.document.fields, "owner") }
      """
    When the knowledge at "/docs" is validated with the rule packs
    Then the findings of the rule "owner-needed" are "/decisions/0002.md"
    And the findings of the rule "owner-named" are "/decisions/0001.md"

  Scenario: A library call shares the check's evaluation budget
    Given the rule pack "rules/limited.yaml":
      """
      pack: limited
      rego-libraries:
        - |
          package lib.compute
          total(n) := sum([x | some x in numbers.range(1, n)])
      rules:
        - name: limited-check
          select: { type: Decision }
          rego:
            budget: 40
            module: |
              package check
              import data.lib.compute
              deny contains "unexpected" if { compute.total(500) > 0 }
      """
    When the knowledge at "/docs" is validated with the rule packs
    Then the rule "limited-check" reports an "error" finding mentioning "budget"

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

  Scenario: YAML rule pack with a Rego classifier
    Given the file "/docs/runbooks/restart.md":
      """
      ---
      type: Runbook
      title: Restart service
      ---
      # Restart

      > Warning: drain traffic first
      """
    And the "configuration" layer uses the rule pack "rules/runbooks.yaml":
      """
      pack: runbooks
      classify:
        - name: runbook-warning
          in: { type: Runbook }
          rego: |
            package runbook
            facts contains {"part": p.key, "key": "type", "value": "Warning"} if {
              some p in input.parts
              p.kind == "quote"
              some l in input.lines
              l.number == p.first_line
              startswith(l.text, "> Warning")
            }
      rules:
        - name: runbook-needs-warning
          severity: error
          select: { type: Runbook }
          parts: { of: { type: Warning }, min: 1 }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "runbook-needs-warning" reports no finding
    And the view of "/runbooks/restart.md" has 1 parts of type "Warning"

  Scenario: Standalone Rego policy with a classifier
    Given the file "/docs/decisions/0003.md":
      """
      ---
      type: Decision
      title: Risky move
      ---
      # Risky move

      > Risk: irreversible migration
      """
    And the "configuration" layer uses the Rego policy "rules/risk.rego":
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
    When the knowledge at "/docs" is validated with the rule layers
    Then the view of "/decisions/0003.md" has 1 parts of type "Risk"

  Scenario: Policy root parts check ignores bundle Rego classifier and changes only its note
    Given the file "/docs/runbooks/restart.md":
      """
      ---
      type: Runbook
      title: Restart service
      ---
      # Restart

      > Warning: drain traffic first
      """
    And the "configuration" layer uses the rule pack "rules/root.yaml":
      """
      pack: root
      rules:
        - name: runbook-needs-warning
          severity: error
          select: { type: Runbook }
          parts: { of: { type: Warning }, min: 1 }
      """
    And the "bundle" layer uses the rule pack "docs/.rules/bundle.yaml":
      """
      pack: bundle-runbooks
      classify:
        - name: bundle-warning
          in: { type: Runbook }
          rego: |
            package bwarn
            facts contains {"part": p.key, "key": "type", "value": "Warning"} if {
              some p in input.parts
              p.kind == "quote"
            }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "runbook-needs-warning" reports an "error" finding mentioning "which this rule does not trust"

  Scenario: Failed Rego classifier of a bundle layer and sequence with pattern classifier
    Given the file "/docs/runbooks/restart.md":
      """
      ---
      type: Runbook
      title: Restart service
      ---
      # Restart

      ## Step 1

      Do the work.
      """
    And the "bundle" layer uses the rule pack "docs/.rules/seq.yaml":
      """
      pack: seq
      classify:
        - name: broken-first
          in: { type: Runbook }
          rego: |
            package broken
            facts := 42
        - name: step-after
          in: { type: Runbook }
          match: { kind: section, level: 2, title: "Step {n}" }
          assert: { type: Step }
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "rego-classifier-failed" reports an "error" finding mentioning "broken-first in docs/.rules/seq.yaml:"
    And the view of "/runbooks/restart.md" has 1 parts of type "Step"

  Scenario: Rego classifier failing at a host step limit
    Given the host limit for one Rego classifier is 2 steps
    And the "configuration" layer uses the rule pack "rules/limited.yaml":
      """
      pack: limited
      classify:
        - name: heavy-classifier
          rego:
            budget: 100000
            module: |
              package heavy
              facts := [{"part": p.key, "key": "type", "value": "Tagged"} | some p in input.parts]
      """
    When the knowledge at "/docs" is validated with the rule layers
    Then the rule "rego-classifier-failed" reports an "error" finding mentioning "host limit of 2 steps for one classifier exceeded"
