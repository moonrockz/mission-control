Feature: Rego v1 HIR compiler and Plan VM evaluation

  Scenario: Evaluate a policy with exact decimals and template strings
    Given the Rego v1 policy module:
      """rego
      package okf.decisions

      # METADATA
      # title: Check owner
      deny contains msg if {
        some doc in input.documents
        doc.type == "Decision"
        not doc.fields.owner
        msg := $"decision {doc.path} has no owner (missing={doc.fields.missing})"
      }

      exact_sum := 0.1 + 0.2 == 0.3
      """
    And the JSON input document:
      """json
      {
        "documents": [
          {"path": "adr-1.md", "type": "Decision", "fields": {}},
          {"path": "adr-2.md", "type": "Decision", "fields": {"owner": "alice"}}
        ]
      }
      """
    When the query "data.okf.decisions.deny" is evaluated
    Then the first result JSON equals "[\"decision adr-1.md has no owner (missing=<undefined>)\"]"
    When the query "data.okf.decisions.exact_sum" is evaluated
    Then the first result JSON equals "true"

  Scenario: Reordered unification, backtracking and scoped with override
    Given the Rego v1 policy module:
      """rego
      package demo

      is_admin if { input.admin }

      mock_count(_) := 99

      summary := {
        "reordered": [x, y],
        "matched": v,
        "mocked_count": n,
        "override_then_real": [a, b],
      } if {
        x == 2
        x = y
        y = 2
        some pair in [[1, 10], [2, 20]]
        [2, v] = pair
        n := count([1, 2]) with count as mock_count
        a := is_admin with input.admin as true
        not is_admin
        b := true
      }
      """
    And the JSON input document:
      """json
      {"admin": false}
      """
    When the query "data.demo.summary" is evaluated
    Then the first result JSON equals "{\"matched\":20,\"mocked_count\":99,\"override_then_real\":[true,true],\"reordered\":[2,2]}"

  Scenario: Complete rule conflict raises eval conflict error
    Given the Rego v1 policy module:
      """rego
      package conflict

      p := 1 if { true }
      p := 2 if { true }
      """
    When evaluating the query "data.conflict.p" expecting an evaluation error
    Then the evaluation error kind is "conflict"

  Scenario: Tight StepBudget aborts runaway comprehension deterministically
    Given the Rego v1 policy module:
      """rego
      package budget

      big := [x | some x in numbers.range(1, 100)]
      """
    When evaluating the query "data.budget.big" with step budget 5 expecting an evaluation error
    Then the evaluation error kind is "budget_exceeded"
