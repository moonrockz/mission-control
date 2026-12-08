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

  Scenario: An oversized product fails with DecimalLimit in the default mode
    Given an input field "n" with 10000000 digits of 9
    When evaluating the query "input.n * 2" expecting an evaluation error
    Then the decimal limit error names "mul" with exact 10000001 digits

  Scenario: An oversized quotient fails with DecimalLimit in the strict mode
    Given an input field "n" with 10000000 digits of 9
    When evaluating the query "input.n / 0.5" with strict built-in errors expecting an evaluation error
    Then the decimal limit error names "div" with exact 10000001 digits

  Scenario: Division by zero keeps its behavior in default and strict modes
    When the query "1 / 0" is evaluated
    Then the evaluation result is undefined
    When evaluating the query "1 / 0" with strict built-in errors expecting an evaluation error
    Then the built-in failure names "div"

  Scenario: A left shift above the digit limit is refused before shifting
    When evaluating the query "bits.lsh(1, 40000000)" expecting an evaluation error
    Then the decimal limit error names "bits.lsh" with at least 10000001 digits

  Scenario: A bitwise negation above the digit limit fails with DecimalLimit
    Given an input field "n" with 10000000 digits of 9
    When evaluating the query "bits.negate(input.n)" expecting an evaluation error
    Then the decimal limit error names "bits.negate" with exact 10000001 digits

  Scenario: A YAML real above the digit limit fails with TooManyDigits and no Double fallback
    When reading a YAML real with 0.5 followed by 9999998 zeros and 1
    Then the reader failed with TooManyDigits of 10000001 digits

  Scenario: A host passes a moonrockz/numerics decimal into a policy with no conversion
    Given a numerics decimal "95.67" in input field "score"
    When the query "input.score == 95.67" is evaluated
    Then the first result JSON equals "true"
