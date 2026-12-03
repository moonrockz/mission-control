Feature: Strict Rego v1 syntax, CST and AST

  Scenario: Parse a Rego v1 module with METADATA and template strings
    Given the Rego v1 module:
      """
      # METADATA
      # description: Decision validation rules
      package okf.decisions

      # METADATA
      # title: Decision needs owner
      # authors:
      #   - The OPA contributors
      # custom:
      #   rule: decision-needs-owner
      deny contains msg if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
        msg := $"decision {doc.path} has no owner"
      }
      """
    When the module is parsed
    Then the CST has 0 diagnostics and reproduces the exact source
    And the lowered module has package "okf.decisions" and 1 rule
    And rule 0 has 1 annotation with title "Decision needs owner"

  Scenario: Parse standalone Rego v1 query
    Given the Rego v1 query:
      """
      x := data.okf.decisions.deny; count(x) > 0
      """
    When the query is parsed
    Then the CST has 0 diagnostics and reproduces the exact source
    And the lowered query has 2 expressions

  Scenario: Reject Rego v0 rule body without if and recover losslessly
    Given the Rego v1 module:
      """
      package demo

      allow {
        input.admin
      }

      ok := true
      """
    When the module is parsed
    Then the CST has 1 diagnostics and reproduces the exact source
    And lowering the module fails with syntax errors

  Scenario: Reject Rego v0 partial set without contains
    Given the Rego v1 module:
      """
      package demo

      deny[msg] {
        msg := "missing"
      }
      """
    When the module is parsed
    Then the CST has 1 diagnostics and reproduces the exact source
    And lowering the module fails with syntax errors

  Scenario: Allow keywords as dot-chained keys and contains as variable
    Given the Rego v1 module:
      """
      package demo.if.contains

      p if {
        contains := input.default.if.in
        contains == 1
      }
      """
    When the module is parsed
    Then the CST has 0 diagnostics and reproduces the exact source
    And the lowered module has package "demo.if.contains" and 1 rule
