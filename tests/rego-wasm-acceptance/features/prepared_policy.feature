Feature: Prepared Rego policy

  Background:
    Given the Rego policy:
      """rego
      package demo

      default allow := false

      allow if input.user == "alice"

      page := http.send({"method": "GET", "url": input.url})
      """

  Scenario: Entrypoint IDs
    Given the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints "demo/page demo/allow demo/page"
    Then the entrypoints are "demo/page demo/allow"

  Scenario: Package and path below a rule
    Given the Rego policy:
      """rego
      package demo

      echo := input
      """
    When the policy is prepared with the entrypoints "demo demo/echo/a"
    And the entrypoint "demo/echo/a" is evaluated with the input:
      """json
      {"a": 5}
      """
    Then the value is:
      """json
      5
      """
    When the entrypoint "demo" is evaluated with the input:
      """json
      {"a": 5}
      """
    Then the value is:
      """json
      {"echo": {"a": 5}}
      """

  Scenario: Missing rule
    Given the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints "demo/missing"
    Then the preparation fails with "entrypoint `demo/missing` refers to no rule or package"

  Scenario: Function
    Given the Rego policy:
      """rego
      package demo

      f(x) := x
      """
    When the policy is prepared with the entrypoints "demo/f"
    Then the preparation fails with "entrypoint `demo/f` is a function"

  Scenario: No entrypoint
    Given the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints ""
    Then the preparation fails with "a prepared policy needs one entrypoint or more"

  Scenario: Limits of the number of arguments
    Then a host builtin with 0 arguments is possible
    And a host builtin with 4 arguments is possible
    And a host builtin with 5 arguments fails with "a host builtin has 0 to 4 arguments, and not 5"

  Scenario: Duplicate name
    Given the host builtin "http.send" with 1 argument
    And the host builtin "net.lookup" with 1 argument
    And the host builtin "net.lookup" with 2 arguments
    When the policy is prepared with the entrypoints "demo/allow"
    Then the preparation fails with "host builtin `net.lookup` is declared two times"

  Scenario: Builtin without a declaration
    When the policy is prepared with the entrypoints "demo/allow"
    Then the preparation fails with a message that has "http.send"

  Scenario: Clock of the host
    Given the Rego policy:
      """rego
      package demo

      now := time.now_ns()
      """
    And the host builtin "time.now_ns" with 0 arguments that returns "42"
    When the policy is prepared with the entrypoints "demo/now"
    And the entrypoint "demo/now" is evaluated without an input
    Then the value is:
      """json
      42
      """

  Scenario: Other number of arguments
    Given the host builtin "http.send" with 1 argument
    And the host builtin "time.now_ns" with 1 argument
    When the policy is prepared with the entrypoints "demo/allow"
    Then the preparation fails with a message that has "time.now_ns"

  Scenario: Walk
    Given the host builtin "http.send" with 1 argument
    And the host builtin "walk" with 1 argument
    When the policy is prepared with the entrypoints "demo/allow"
    Then the preparation fails with "a host builtin cannot replace `walk`"

  Scenario: Unused host builtin
    Given the Rego policy:
      """rego
      package demo

      page := http.send(a.first(1))
      """
    And the host builtin "z.unused" with 1 argument
    And the host builtin "http.send" with 1 argument
    And the host builtin "a.first" with 1 argument
    When the policy is prepared with the entrypoints "demo/page"
    Then the used host builtins are "a.first http.send"

  Scenario: Call in a nested body
    Given the Rego policy:
      """rego
      package demo

      page := 1 if {
        input.known
      } else := [answer |
        some url in input.urls
        answer := http.send(url)
      ]
      """
    And the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints "demo/page"
    Then the used host builtins are "http.send"

  Scenario: Two evaluations
    Given the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints "demo/allow"
    And the entrypoint "demo/allow" is evaluated with the input:
      """json
      {"user": "alice"}
      """
    Then the value is:
      """json
      true
      """
    When the entrypoint "demo/allow" is evaluated with the input:
      """json
      {"user": "bob"}
      """
    Then the value is:
      """json
      false
      """

  Scenario: Undefined entrypoint
    Given the Rego policy:
      """rego
      package demo

      echo := input
      """
    When the policy is prepared with the entrypoints "demo/echo"
    And the entrypoint "demo/echo" is evaluated without an input
    Then the value is undefined

  Scenario: Host builtin without a value
    Given the host builtin "http.send" with 1 argument
    When the policy is prepared with the entrypoints "demo/page"
    And the entrypoint "demo/page" is evaluated with the input:
      """json
      {"url": "https://example.com"}
      """
    Then the value is undefined

  Scenario: Data document
    Given the Rego policy:
      """rego
      package demo

      role := data.roles[input.user]
      """
    And the data document:
      """json
      {"roles": {"alice": "admin"}}
      """
    When the policy is prepared with the entrypoints "demo/role"
    And the entrypoint "demo/role" is evaluated with the input:
      """json
      {"user": "alice"}
      """
    Then the value is:
      """json
      "admin"
      """

  Scenario: Budget for each call
    Given the Rego policy:
      """rego
      package demo

      total := sum([x | some x in [1, 2, 3, 4, 5, 6, 7, 8]])
      """
    Then two evaluations of "demo/total" succeed with a budget for one evaluation
    And an evaluation of "demo/total" with a smaller budget fails with the error for an exhausted budget
