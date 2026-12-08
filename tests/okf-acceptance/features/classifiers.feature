Feature: Classifier rules, part selectors, parts check, and layer trust

  Scenario: Runbook pack classifies steps and commands and checks step count
    Given the file "ops/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "ops/restart.md":
      """
      ---
      type: Runbook
      ---
      # Restart service

      ## Step 1: Drain traffic

      ```sh
      drain-node
      ```

      ## Step 2: Restart daemon
      """
    And the file "ops/empty-runbook.md":
      """
      ---
      type: Runbook
      ---
      # Notes only

      No steps yet.
      """
    And the "configuration" layer uses the rule pack "team-runbooks.yaml":
      """
      pack: team-runbooks
      classify:
        - name: runbook-step
          in: { type: Runbook }
          match: { kind: section, level: 2, title: "Step {number}: {name}" }
          assert: { type: Step, number: "{number}", name: "{name}" }
        - name: runbook-command
          match: { kind: code-block, inside: { type: Step } }
          assert: { type: Command }
      rules:
        - name: runbook-needs-step
          severity: error
          select: { type: Runbook }
          parts: { of: { type: Step }, min: 1 }
        - name: step-needs-command
          severity: warn
          select: { type: Runbook, part: { type: Step } }
          parts: { of: { type: Command }, min: 1 }
      """
    When the knowledge at "ops" is validated with the rule layers
    Then the rule "runbook-needs-step" reports an "error" finding mentioning "0 matching parts"
    And the rule "step-needs-command" reports a finding mentioning "Restart daemon"

  Scenario: Requirement without a scenario is reported by requirement-needs-scenario
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the "configuration" layer uses the rule pack "root.yaml":
      """
      pack: root
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the "bundle" layer uses the rule pack "team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      rules:
        - name: team-x-checks-lists
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    When the knowledge at "team-x" is validated with the rule layers
    Then the rule "requirement-needs-scenario" reports an "error" finding mentioning "Score floor"
    And the rule "team-x-checks-lists" reports no finding

  Scenario: Pack permit lets configuration rule count bundle classifier facts
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the "configuration" layer uses the rule pack "root.yaml":
      """
      pack: root
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          trust-lower-facts: true
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the "bundle" layer uses the rule pack "team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      """
    When the knowledge at "team-x" is validated with the rule layers
    Then the rule "requirement-needs-scenario" reports no finding

  Scenario: Configuration permit list lets configuration rule count bundle classifier facts
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the "configuration" layer uses the rule pack "root.yaml":
      """
      pack: root
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the configuration trusts lower facts for "requirement-needs-scenario"
    And the "bundle" layer uses the rule pack "team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      """
    When the knowledge at "team-x" is validated with the rule layers
    Then the rule "requirement-needs-scenario" reports no finding

  Scenario: Untrusted facts note appears only when a lower-layer classifier named matching parts
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the "configuration" layer uses the rule pack "root.yaml":
      """
      pack: root
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    And the "bundle" layer uses the rule pack "team-x.yaml":
      """
      pack: team-x
      classify:
        - name: each-list-is-a-scenario
          match: { kind: list, inside: { type: Requirement } }
          assert: { type: Scenario }
      """
    When the knowledge at "team-x" is validated with the rule layers
    Then the rule "requirement-needs-scenario" reports an "error" finding mentioning "1 more part"
    And the rule "requirement-needs-scenario" reports a finding mentioning "the bundle team-x"
    And the rule "requirement-needs-scenario" reports a finding mentioning "does not trust"

  Scenario: Finding has no untrusted facts note without the lower-layer classifier
    Given the file "team-x/index.md":
      """
      ---
      okf_version: "0.3"
      ---
      """
    And the file "team-x/spec.md":
      """
      ---
      type: Spec
      ---
      ### Requirement: Score floor
      The gate SHALL fail.

      - a bullet list
      """
    And the "configuration" layer uses the rule pack "root.yaml":
      """
      pack: root
      classify:
        - name: req
          match: { kind: section, level: 3, title: "Requirement:{name}" }
          assert: { type: Requirement, name: "{name}" }
      rules:
        - name: requirement-needs-scenario
          severity: error
          select: { part: { type: Requirement } }
          parts: { of: { type: Scenario }, min: 1 }
      """
    When the knowledge at "team-x" is validated with the rule layers
    Then the rule "requirement-needs-scenario" reports an "error" finding mentioning "Score floor"
    And the rule "requirement-needs-scenario" reports a finding not mentioning "does not trust"
