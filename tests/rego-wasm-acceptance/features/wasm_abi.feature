Feature: OPA Wasm ABI of a policy module

  Background:
    Given the policy of the module:
      """rego
      package demo

      default allow := false

      allow if input.user == "alice"

      page := http.send({"method": "GET", "url": input.url})

      echo := input

      size := count(input)

      known := data.known

      conflict := 1

      conflict := input.other
      """
    And the module has the entrypoints "demo/allow demo/page demo/echo demo/known demo/conflict demo/size"
    And the module can call "http.send" with 1 argument
    And the module is loaded

  Scenario: Tables of a policy
    Then the entrypoint table is '{"demo/allow":0,"demo/conflict":4,"demo/echo":2,"demo/known":3,"demo/page":1,"demo/size":5}'
    And the builtin table is '{"http.send":0}'

  Scenario: No host builtin
    Given the policy of the module:
      """rego
      package demo

      total := count([1, 2])
      """
    And the module has the entrypoints "demo/total"
    And the module is loaded
    Then the builtin table is "{}"

  Scenario: Defined entrypoint
    When the host evaluates "demo/allow" with the input '{"user": "alice"}'
    Then the JSON result is '[{"result":true}]'
    And the Rego result is '{{"result": true}}'

  Scenario: Undefined entrypoint
    When the host evaluates "demo/page" with the input '{"url": "x"}'
    Then the JSON result is "[]"
    And the Rego result is "set()"

  Scenario: New context
    When the host makes a context
    Then the context has no result
    When the host evaluates the context
    Then the JSON result is '[{"result":false}]'

  Scenario: Evaluation without input in the Java SDK
    Given the data '{"known": "yes"}'
    When the host makes a context
    And the host sets the heap pointer to the address of the context
    And the host allocates 0 bytes
    And the host sets the data of the context and the entrypoint "demo/known"
    And the host evaluates the context
    Then the JSON result is '[{"result":"yes"}]'

  Scenario: JSON result of one call
    When the host evaluates "demo/allow" with one call, the input '{"user": "alice"}' and the format 0
    Then the text of the call is '[{"result":true}]'

  Scenario: Rego result of one call
    When the host evaluates "demo/allow" with one call, the input '{"user": "alice"}' and the format 1
    Then the text of the call is '{{"result": true}}'

  Scenario: Input below the new heap pointer
    Given the value '"old value"' with the name "old"
    When the host evaluates "demo/allow" with one call over the value "old"
    Then the text of the call is '[{"result":true}]'
    And the value "old" is gone

  Scenario Outline: Input that does not parse
    When the host evaluates "demo/echo" with one call, the input '<text>' and the format 0
    Then the text of the call is "[]"

    Examples:
      | text |
      |      |
      | {bad |

  Scenario: Input with a set
    When the host evaluates "demo/size" with one call, the input '{1, 2, 2}' and the format 0
    Then the text of the call is '[{"result":2}]'

  Scenario: Reserved argument
    When the host evaluates "demo/allow" with one call and the reserved argument 1
    Then the module aborts with "invalid reserved argument"

  Scenario: Valid and invalid JSON
    Then the JSON text ' {"a": [1, null]} ' gives an address
    And the JSON text "" gives 0
    And the JSON text '{"a":1,}' gives 0
    And the JSON text ".5" gives 0

  Scenario: Stricter than OPA
    Then the JSON text "1 2" gives 0
    And the JSON text "[1,]" gives 0
    And the JSON text "{1:2}" gives 0

  Scenario: Wrong bytes
    When the host parses a byte that is not UTF-8
    Then the module aborts with "illegal utf-8"

  Scenario: Sets and keys
    Then the value text '{1, "a"}' has the Rego text '{1, "a"}'
    And the value text "set()" has the Rego text "set()"
    And the value text "{[1]: {2}}" has the Rego text "{[1]: {2}}"

  Scenario: Other Rego terms
    Then the value text "x" gives 0
    And the value text "f(1)" gives 0
    And the value text "# comment" gives 0
    And the value text "`raw`" gives 0

  Scenario: Set and object in JSON
    Then the value text '{"b", "a"}' has the JSON text '["a","b"]'
    And the value text "{[1, 2]: 3}" has the JSON text '{"[1,2]":3}'

  Scenario: Character above U+FFFF
    Then the value text '"a😀b"' has the JSON text '"a😀b"'
    And the value text '"a😀b"' has the Rego text '"a😀b"'

  Scenario: Number text
    Then the value text "1.0" has the JSON text "1"
    And the value text "1e3" has the JSON text "1000"

  Scenario: Null address
    Then the dumps of the address 0 are 0
    And a free of the address 0 changes nothing

  Scenario: New parent
    Given the value "{}" with the name "doc"
    When the host adds "1" to "doc" at the path '["a", "b"]'
    Then the status is 0
    And the value "doc" has the JSON text '{"a":{"b":1}}'

  Scenario: Change of the added value
    Given the value "{}" with the name "doc"
    And the value '{"x": 1}' with the name "part"
    When the host adds the value "part" to "doc" at the path '["a"]'
    And the host adds "2" to "part" at the path '["x"]'
    Then the status is 0
    And the value "part" has the JSON text '{"x":2}'
    And the value "doc" has the JSON text '{"a":{"x":1}}'

  Scenario Outline: Wrong paths
    Given the value '{"a": 1}' with the name "doc"
    When the host adds "2" to "doc" at the path '<path>'
    Then the status is 3
    And the value "doc" has the JSON text '{"a":1}'
    When the host removes the path '<path>' from "doc"
    Then the status is 3
    And the value "doc" has the JSON text '{"a":1}'

    Examples:
      | path     |
      |          |
      | []       |
      | "a"      |
      | [1, "b"] |
      | ["a", 1] |

  Scenario: Array as a parent
    Given the value '{"a": [1]}' with the name "doc"
    When the host adds "2" to "doc" at the path '["a", "b"]'
    Then the status is 2
    And the value "doc" has the JSON text '{"a":[1]}'

  Scenario: Key that exists
    Given the value '{"a": {"b": 1, "c": 2}}' with the name "doc"
    When the host removes the path '["a", "b"]' from "doc"
    Then the status is 0
    And the value "doc" has the JSON text '{"a":{"c":2}}'

  Scenario Outline: Nothing to remove
    Given the value '<document>' with the name "doc"
    When the host removes the path '<path>' from "doc"
    Then the status is 0
    And the value "doc" has the JSON text '<document>'

    Examples:
      | document | path       |
      | {}       | ["x", "y"] |
      | {"a":1}  | ["a", "b"] |

  Scenario: Reset between evaluations
    Given the data '{"known": "yes"}'
    When the host evaluates "demo/known" 10000 times with the input '{"user": "alice"}'
    Then each result is '[{"result":"yes"}]'
    And the memory did not grow

  Scenario: Memory that can grow
    When the host allocates 400000 bytes
    Then the memory has 7 pages

  Scenario: Full memory
    Given the memory has at most 6 pages
    And the module is loaded
    When the host allocates 400000 bytes
    Then the module aborts with "opa_malloc: failed"

  Scenario: Value after a reset
    Given the value '{"a": 1}' with the name "old"
    When the host sets the heap pointer to the value "old"
    Then the value "old" is gone

  Scenario: Freed result
    Given the value '{"a": 1}' with the name "old"
    When the host frees the value "old"
    Then the value "old" is gone

  Scenario: Host builtin with one argument
    Given the host answers "200"
    When the host evaluates "demo/page" with the input '{"url": "https://example.com"}'
    Then the JSON result is '[{"result":200}]'
    And the host got 1 call of the builtin 0 with '{"method":"GET","url":"https://example.com"}'

  Scenario: Host builtin that fails
    Given the host fails with "no connection"
    When the host evaluates "demo/page" with the input '{"url": "x"}'
    Then the evaluation ends with the error of the host "no connection"

  Scenario: Clock
    Given the policy of the module:
      """rego
      package demo

      now := [time.now_ns(), time.now_ns()]
      """
    And the module has the entrypoints "demo/now"
    And the host answers "1000"
    And the host answers "1001"
    And the module is loaded
    Then the builtin table is '{"time.now_ns":0}'
    When the host evaluates "demo/now" without an input
    Then the JSON result is '[{"result":[1000,1001]}]'

  Scenario: Conflict
    When the host evaluates "demo/conflict" with the input '{"other": 2}'
    Then the module aborts with a message that has "conflict"
    And the module aborts with a message that has "demo"

  Scenario: Exhausted budget
    Given the policy of the module:
      """rego
      package demo

      n := count(numbers.range(1, 1000))
      """
    And the module has the entrypoints "demo/n"
    And the budget of the module is 100 steps
    And the module is loaded
    When the host evaluates "demo/n" without an input
    Then the module aborts with a message that has "step budget of 100"

  Scenario: Unknown entrypoint ID
    When the host evaluates the entrypoint 99
    Then the module aborts with "internal: illegal entrypoint id"

  Scenario: Good input after a conflict
    When the host evaluates "demo/conflict" with the input '{"other": 2}'
    Then the module aborts with a message that has "conflict"
    When the host evaluates "demo/conflict" with the input '{"other": 1}'
    Then the JSON result is '[{"result":1}]'
