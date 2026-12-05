# rego/prepared-policy Specification

## Purpose
Compile a Rego policy one time, with named entrypoints and host builtins, and evaluate it many times with an explicit input, data document and step budget. A MoonBit program uses a prepared policy directly, and a policy module uses it behind the Open Policy Agent (OPA) Wasm ABI.

```rego
package demo

default allow := false

allow if input.user == "alice"

page := http.send({"method": "GET", "url": input.url})
```

With the entrypoints `demo/allow` and `demo/page` and the host builtin `http.send` with 1 argument, `demo/allow` has the ID 0 and `demo/page` has the ID 1.

## Requirements

### Requirement: Prepared entrypoints
WHEN a caller prepares policy sources with a list of entrypoints, the library SHALL compile the sources one time and return an immutable prepared policy that gives each different entrypoint an ID, in the order of the list from 0.

#### Scenario: Entrypoint IDs
- **WHEN** a caller prepares the example policy with `demo/page`, `demo/allow` and `demo/page`
- **THEN** `demo/page` has the ID 0, `demo/allow` has the ID 1, and no other ID exists

#### Scenario: Package and path below a rule
- **WHEN** a caller prepares a policy that has `echo := input` in `package demo`, with the entrypoints `demo` and `demo/echo/a`
- **THEN** the library accepts both, and `demo/echo/a` with the input `{"a": 5}` gives `5`

### Requirement: Rejected entrypoints
IF the list of entrypoints is empty, or an entrypoint names a function, or an entrypoint refers to no package, no rule and no path below a rule, THEN the library SHALL raise a typed error that gives the reason and the entrypoint.

#### Scenario: Missing rule
- **WHEN** a caller prepares the example policy with the entrypoint `demo/missing`
- **THEN** the library raises an error that names `demo/missing` and says that it refers to no rule or package

#### Scenario: Function
- **WHEN** a caller prepares a policy that has `f(x) := x` in `package demo`, with the entrypoint `demo/f`
- **THEN** the library raises an error that names `demo/f` and says that it is a function

#### Scenario: No entrypoint
- **WHEN** a caller prepares a policy with an empty list of entrypoints
- **THEN** the library raises an error that says that a policy needs one entrypoint or more

### Requirement: Host builtin declaration
WHEN a caller declares a host builtin, the library SHALL require a builtin name and a number of arguments from 0 to 4, and SHALL raise a typed error that names the builtin for other values.

#### Scenario: Limits of the number of arguments
- **WHEN** a caller declares `net.lookup` with 0, 4 and 5 arguments
- **THEN** the library accepts 0 and 4, and raises an error for 5

#### Scenario: Duplicate name
- **WHEN** a caller prepares a policy with two host builtins that have the name `net.lookup`
- **THEN** the library raises an error that names `net.lookup`

### Requirement: Undeclared builtin
IF a policy calls a function that is not a rule, a standard builtin or a declared host builtin, THEN the library SHALL raise the compile error for an undefined function and return no prepared policy.

#### Scenario: Builtin without a declaration
- **WHEN** a caller prepares the example policy without the host builtin `http.send`
- **THEN** the library raises a compile error that names `http.send`

### Requirement: Host builtin in place of a standard builtin
WHERE a host builtin has the name and the number of arguments of a standard builtin, the prepared policy SHALL call the host builtin.

#### Scenario: Clock of the host
- **WHEN** a caller declares the host builtin `time.now_ns` with 0 arguments that returns `42`, and evaluates a rule with the value `time.now_ns()`
- **THEN** the result is `42`

#### Scenario: Other number of arguments
- **WHEN** a caller declares the host builtin `time.now_ns` with 1 argument
- **THEN** the library raises an error that names `time.now_ns`

### Requirement: Host builtin in place of a part of the language
IF a host builtin has the name `walk`, THEN the library SHALL raise a typed error that names `walk`, because the engine evaluates `walk` itself.

#### Scenario: Walk
- **WHEN** a caller prepares a policy with the host builtin `walk` with 1 argument
- **THEN** the library raises an error that names `walk`

### Requirement: Used host builtins
The prepared policy SHALL list the host builtins that the policy uses, each with an ID, in the order of their names from 0.

#### Scenario: Unused host builtin
- **WHEN** a caller declares the host builtins `z.unused`, `http.send` and `a.first`, and the policy calls only `http.send` and `a.first`
- **THEN** the list is `a.first` with the ID 0 and `http.send` with the ID 1

#### Scenario: Call in a nested body
- **WHEN** the only call of `http.send` is in a comprehension in the `else` branch of a rule
- **THEN** the list has `http.send`

### Requirement: Evaluation of an entrypoint
WHEN a caller evaluates an entrypoint of a prepared policy with an optional input and a data document, the prepared policy SHALL return the value of the entrypoint, or undefined, and SHALL keep no state for the next evaluation.

#### Scenario: Two evaluations
- **WHEN** a caller evaluates `demo/allow` with the input `{"user": "alice"}` and then with `{"user": "bob"}`
- **THEN** the results are `true` and `false`

#### Scenario: Undefined entrypoint
- **WHEN** a caller evaluates `demo/echo` of a policy with `echo := input` and gives no input
- **THEN** the result is undefined

### Requirement: Result of a host builtin
WHEN a host builtin returns undefined or fails, the prepared policy SHALL make the expression that calls it undefined.

#### Scenario: Host builtin without a value
- **WHEN** the host builtin `http.send` returns undefined, and a caller evaluates `demo/page`
- **THEN** the result is undefined and no error occurs

### Requirement: Step budget of each evaluation
WHILE a prepared policy evaluates an entrypoint, the library SHALL count the steps of this evaluation only and SHALL raise the error for an exhausted budget when the count is above the step budget of the prepared policy.

#### Scenario: Budget for each call
- **WHEN** one evaluation of an entrypoint uses 60 steps, the budget is 100, and a caller evaluates the entrypoint two times
- **THEN** both evaluations succeed

#### Scenario: Largest budget
- **WHEN** the budget is 2,147,483,647 steps and an evaluation uses more steps
- **THEN** the evaluation stops with the error for an exhausted budget
