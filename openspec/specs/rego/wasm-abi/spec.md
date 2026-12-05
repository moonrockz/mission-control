# rego/wasm-abi Specification

## Purpose
Let a host that knows the Open Policy Agent (OPA) Wasm ABI 1.3 load and evaluate a policy that runs on the engine of `moonrockz/rego`. The reference for each behavior is the module that `opa build -t wasm` of OPA 1.23.0 makes, and the requirements name each known difference.

```text
host                                   policy module
  opa_heap_ptr_get()            ─────►  base of the heap
  opa_malloc, opa_json_parse    ─────►  address of the data
  opa_eval_ctx_new, set_...     ─────►  address of a context
  eval(context)                 ─────►  0
                                ◄─────  opa_builtin1(id, 0, argument)
  opa_eval_ctx_get_result       ─────►  address of the result set
  opa_json_dump(result)         ─────►  [{"result": true}]
  opa_heap_ptr_set(base)        ─────►  values above the base are gone
```

## Requirements

### Requirement: Exports of the policy module
The policy module SHALL export the memory `memory`, the globals `opa_wasm_abi_version` with the value 1 and `opa_wasm_abi_minor_version` with the value 3, the 23 functions that a module of OPA 1.23.0 exports, with the same names and types, and nothing else.

#### Scenario: Same exports as OPA
- **WHEN** a test reads the exports of a policy module and of a module that `opa build -t wasm` makes
- **THEN** both have the same 26 names, kinds and types

### Requirement: Imports of the policy module
The policy module SHALL import only names of the module `env` that the OPA Wasm ABI 1.3 defines, and SHALL accept an imported memory that has no largest size.

#### Scenario: Host of an SDK
- **WHEN** a host gives a memory of 5 pages without a limit and the functions `opa_abort`, `opa_println` and `opa_builtin0` to `opa_builtin4`
- **THEN** the module starts and needs no other import

### Requirement: Entrypoint and builtin tables
WHEN a host calls `entrypoints` or `builtins`, the policy module SHALL return the address of an object that maps each name to its ID.

#### Scenario: Tables of a policy
- **WHEN** a host dumps both tables of a module with the entrypoints `demo/allow` and `demo/page`, whose policy uses the host builtin `http.send`
- **THEN** the tables are `{"demo/allow":0,"demo/page":1}` and `{"http.send":0}`

#### Scenario: No host builtin
- **WHEN** a host dumps the result of `builtins` for a policy that uses only builtins of the engine
- **THEN** the table is `{}`

### Requirement: Evaluation with a context
WHEN a host calls `eval` with the address of an evaluation context, the policy module SHALL evaluate the entrypoint of the context with its data and input, put the address of the result set in the context, and return 0.

#### Scenario: Defined entrypoint
- **WHEN** a host sets the data, the input `{"user": "alice"}` and the entrypoint `demo/allow`, and calls `eval`
- **THEN** `opa_json_dump` of the result is `[{"result":true}]` and `opa_value_dump` of the result is `{{"result": true}}`

#### Scenario: Undefined entrypoint
- **WHEN** a host evaluates an entrypoint that is undefined
- **THEN** `eval` returns 0, `opa_json_dump` of the result is `[]` and `opa_value_dump` of the result is `set()`

#### Scenario: New context
- **WHEN** a host makes a context and sets no entrypoint, input or data
- **THEN** its result is 0 before `eval`, and `eval` uses the entrypoint 0 with an undefined input and no data

### Requirement: Context across a heap reset
WHILE the host has allocated no bytes since it reset the heap pointer, the policy module SHALL evaluate a context that the host made before the reset.

#### Scenario: Evaluation without input in the Java SDK
- **WHEN** a host makes a context, calls `opa_heap_ptr_set` with the address of this context, allocates 0 bytes, sets the input and the data of the context to 0, and calls `eval`
- **THEN** `eval` returns 0 and the context has the address of the result set

### Requirement: Evaluation with one call
WHEN a host calls `opa_eval` with an entrypoint, the address of the data, the bytes of the input, a heap pointer and a format, the policy module SHALL set the heap pointer, evaluate the entrypoint, and return the address of the result text, as JSON for format 0 and as Rego for other formats.

#### Scenario: JSON result
- **WHEN** a host calls `opa_eval` for `demo/allow` with the input text `{"user": "alice"}` and format 0
- **THEN** the text at the result address is `[{"result":true}]` and a zero byte follows it

#### Scenario: Input below the new heap pointer
- **WHEN** a host writes the input over the addresses of earlier values and calls `opa_eval` with the heap pointer after the input
- **THEN** the earlier values at these addresses are gone, and the evaluation uses the new input

#### Scenario: Input that does not parse
- **WHEN** the input text is empty or is `{bad`
- **THEN** the evaluation uses an undefined input

#### Scenario: Reserved argument
- **WHEN** the first argument of `opa_eval` is not 0
- **THEN** the module calls `opa_abort` with `invalid reserved argument`

### Requirement: JSON input
WHEN a host calls `opa_json_parse` with the address and the length of a text, the policy module SHALL return the address of the value, or 0 when the text is not one JSON value.

#### Scenario: Valid and invalid text
- **WHEN** a host parses ` {"a": [1, null]} `, an empty text, `{"a":1,}` and `.5`
- **THEN** the first text gives an address, and the other texts give 0

#### Scenario: Stricter than OPA
- **WHEN** a host parses `1 2`, `[1,]` or `{1:2}`, which OPA 1.23.0 accepts
- **THEN** the result is 0

#### Scenario: Wrong bytes
- **WHEN** the text has a byte that is not valid UTF-8
- **THEN** the module calls `opa_abort` with `illegal utf-8`

#### Scenario: Half of a surrogate pair
- **WHEN** a host parses `"a\ud83d"`, for which OPA 1.23.0 calls `opa_abort`, and dumps the value
- **THEN** the text has the character U+FFFD in the place of the half

### Requirement: Rego value input
WHEN a host calls `opa_value_parse` with the address and the length of a text, the policy module SHALL accept JSON, sets, and object keys of each type, and SHALL return 0 for other text.

#### Scenario: Sets and keys
- **WHEN** a host parses `{1, "a"}`, `set()` and `{[1]: {2}}`
- **THEN** `opa_value_dump` of the values gives `{1, "a"}`, `set()` and `{[1]: {2}}`

#### Scenario: Other Rego terms
- **WHEN** a host parses a variable, a call, a comment or a raw string
- **THEN** the result is 0

### Requirement: Value output
WHEN a host calls `opa_json_dump` or `opa_value_dump` with the address of a value, the policy module SHALL return the address of a UTF-8 text with a zero byte at its end that gives an equal value when a parser reads it.

#### Scenario: Set and object in JSON
- **WHEN** a host calls `opa_json_dump` for the value `{"b", "a"}` and for the value `{[1, 2]: 3}`
- **THEN** the texts are `["a","b"]` and `{"[1,2]":3}`

#### Scenario: Character above U+FFFF
- **WHEN** a host parses `"a😀b"` and dumps the value with `opa_json_dump` and with `opa_value_dump`
- **THEN** both texts are `"a😀b"`

#### Scenario: Number text
- **WHEN** a host parses `1.0` and `1e3` and dumps the values
- **THEN** the texts are `1` and `1000`, and OPA 1.23.0 gives `1.0` and `1e3`

#### Scenario: Null address
- **WHEN** a host calls `opa_json_dump` or `opa_value_dump` with the address 0
- **THEN** the result is 0

### Requirement: Add a value to a document
WHEN a host calls `opa_value_add_path` with a document, a path of strings and a value, the policy module SHALL put the value at the path, make missing parent objects, and return 0. The address of the document SHALL then refer to the changed document.

#### Scenario: New parent
- **WHEN** a host adds `1` to `{}` at the path `["a", "b"]`
- **THEN** the result is 0 and the document is `{"a": {"b": 1}}`

#### Scenario: Change of the added value
- **WHEN** a host adds a value to a document and then changes the added value with its own address
- **THEN** the document does not change, which is different from OPA 1.23.0

### Requirement: Rejected document paths
IF a path for `opa_value_add_path` or `opa_value_remove_path` is 0, empty, not an array, or has a part that is not a string, THEN the policy module SHALL return 3 and keep the document.

#### Scenario: Wrong paths
- **WHEN** a host uses the paths 0, `[]`, `"a"`, `[1, "b"]` and `["a", 1]`
- **THEN** each result is 3 and the document does not change

### Requirement: Change without a document
IF the address of the document for `opa_value_add_path` or `opa_value_remove_path` is 0 and the path is correct, THEN the policy module SHALL return 2.

#### Scenario: Address 0
- **WHEN** a host calls both functions with the document 0 and the path `["a"]`
- **THEN** each result is 2, and OPA 1.23.0 stops with a trap for `opa_value_remove_path`

### Requirement: Parent that is not an object
IF a parent on the path for `opa_value_add_path` is a value that is not an object, THEN the policy module SHALL return 2 and keep the document.

#### Scenario: Array as a parent
- **WHEN** a host adds a value to `{"a": [1]}` at the path `["a", "b"]`
- **THEN** the result is 2 and the document is `{"a": [1]}`

### Requirement: Remove a value from a document
WHEN a host calls `opa_value_remove_path` with a document and a path of strings, the policy module SHALL remove the key when it exists and return 0.

#### Scenario: Key that exists
- **WHEN** a host removes `["a", "b"]` from `{"a": {"b": 1, "c": 2}}`
- **THEN** the result is 0 and the document is `{"a": {"c": 2}}`

#### Scenario: Nothing to remove
- **WHEN** a host removes `["x", "y"]` from `{}`, or `["a", "b"]` from `{"a": 1}`
- **THEN** the result is 0 and the document does not change

### Requirement: Heap pointer
WHEN a host calls `opa_heap_ptr_set` with an address, the policy module SHALL drop each value at or above the address and use the address for the next allocation.

#### Scenario: Reset between evaluations
- **WHEN** a host loads data, reads the heap pointer, and then 10,000 times sets the heap pointer to this address, loads an input and evaluates
- **THEN** the data stays valid, and the memory does not grow after the first evaluation

#### Scenario: Full memory
- **WHEN** an allocation needs more memory than the module has
- **THEN** the module grows the memory, and calls `opa_abort` with `opa_malloc: failed` when the memory cannot grow

### Requirement: Address without a value
IF a host gives an address that has no value at this time to a function that needs a value, and the requirements give no result for this address, THEN the policy module SHALL call `opa_abort` with a message that has the name of the function and the address.

#### Scenario: Value after a reset
- **WHEN** a host loads a value, sets the heap pointer below it, and calls `opa_json_dump` with its address
- **THEN** the module calls `opa_abort`, and the message has `opa_json_dump` and the address

### Requirement: Context outside the memory
IF a part of the 16 bytes of a context is not in the memory, THEN the policy module SHALL call `opa_abort` with a message that has the name of the function and the address.

#### Scenario: Context at the last address
- **WHEN** a host calls `opa_eval_ctx_set_data` with the context address 4,294,967,292
- **THEN** the module calls `opa_abort` and writes nothing at the address 0

### Requirement: Free functions
WHEN a host calls `opa_value_free`, the policy module SHALL drop the value at the address when one exists. WHEN a host calls `opa_free`, the policy module SHALL keep all values. The policy module SHALL keep the memory in use until the host sets the heap pointer.

#### Scenario: Free of 0 bytes
- **WHEN** a host allocates 0 bytes, calls `entrypoints`, and frees the bytes with `opa_free`
- **THEN** the table of the entrypoints is still there, also when both have the same address

#### Scenario: Freed result
- **WHEN** a host frees a result set and dumps it after that
- **THEN** the module calls `opa_abort`

#### Scenario: Null address
- **WHEN** a host calls `opa_value_free` with the address 0
- **THEN** nothing changes

### Requirement: Stash functions
WHEN a host calls `opa_heap_blocks_stash`, `opa_heap_blocks_restore` or `opa_heap_stash_clear`, the policy module SHALL keep all values and the heap pointer as they are.

#### Scenario: Stash around an evaluation
- **WHEN** a host calls the stash function, evaluates an entrypoint, and calls the restore function
- **THEN** the data that the host loaded before the stash is valid

### Requirement: Call of a host builtin
WHEN a policy calls a host builtin with n arguments, the policy module SHALL call `opa_builtin` with the number n, the ID of the builtin, the context 0 and the address of each argument, and SHALL use the value at the returned address as the result.

#### Scenario: Host builtin with one argument
- **WHEN** a policy calls `http.send({"url": "https://example.com"})`, whose ID is 0
- **THEN** the host gets a call of `opa_builtin1` with 0, 0 and an address whose JSON text is `{"url":"https://example.com"}`

#### Scenario: No value
- **WHEN** the host returns the address 0
- **THEN** the expression that calls the builtin is undefined

#### Scenario: Calls into the module during an evaluation
- **WHEN** the host calls `opa_json_dump`, `opa_malloc` and `opa_json_parse` before it returns from `opa_builtin1`
- **THEN** the evaluation continues with the value that the host made

### Requirement: Time and random values from the host
The policy module SHALL get each result of `time.now_ns`, `rand.intn` and `uuid.rfc4122` from the host.

#### Scenario: Clock
- **WHEN** a policy has the value `[time.now_ns(), time.now_ns()]`, and the host returns 1000 and then 1001
- **THEN** `builtins` has `time.now_ns`, and the result is `[1000, 1001]`, as in OPA 1.23.0

### Requirement: Evaluation errors
IF an evaluation ends with an error or uses more than the step budget of the module, THEN the policy module SHALL call `opa_abort` with the address of an ASCII text that names the error.

#### Scenario: Conflict
- **WHEN** two definitions of a complete rule give different values
- **THEN** the module calls `opa_abort` with a text that names the conflict and the rule

#### Scenario: Exhausted budget
- **WHEN** a module with a budget of 100 steps evaluates `count(numbers.range(1, 1000))`
- **THEN** the module calls `opa_abort` with a text that names the budget of 100 steps

#### Scenario: Unknown entrypoint ID
- **WHEN** a host evaluates the entrypoint 99 of a module with two entrypoints
- **THEN** the module calls `opa_abort` with `internal: illegal entrypoint id`

### Requirement: Evaluation after an error
WHEN a host sets the heap pointer to its base after `opa_abort`, the policy module SHALL evaluate the next call with the same results as a new module.

#### Scenario: Good input after a conflict
- **WHEN** an evaluation ends with `opa_abort`, the host resets the heap pointer, and evaluates an input without an error
- **THEN** the result is the result of a new module

### Requirement: Same results as OPA in the SDKs
WHEN the npm SDK `@open-policy-agent/opa-wasm` or the Java SDK `opa-java-wasm` evaluates a policy that the engine and OPA 1.23.0 both support, the policy module SHALL give a result that is equal to the result of the module of `opa build`, with the order of set elements ignored.

#### Scenario: npm SDK in Node.js
- **WHEN** the npm SDK runs the shared cases with both modules in Node.js
- **THEN** each pair of results is equal

#### Scenario: npm SDK in a browser
- **WHEN** the npm SDK runs the shared cases with the policy module in Chromium, Firefox and WebKit
- **THEN** each result is equal to the result in Node.js

#### Scenario: Java SDK
- **WHEN** the Java SDK runs the shared cases with both modules, with its compiler and with its interpreter
- **THEN** each pair of results is equal
