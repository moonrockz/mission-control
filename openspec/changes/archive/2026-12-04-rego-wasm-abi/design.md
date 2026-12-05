# Design

## Context

The engine of `moonrockz/rego` compiles Rego sources to a `CompiledPolicy` and evaluates it on a VM in memory. It has no Wasm module of its own, no serialized form of a compiled policy, and no list of the builtins that a policy uses. See [proposal.md](proposal.md) for the motivation.

Two sources gave the facts in this document. The first is the code of this repository at 0.5.0, OPA 1.23.0, the npm SDK 1.10.0 and the Java SDK 2.1.1 with Endive. The second is a set of trials on one computer (macOS arm64, Node.js 24.14.1, Java 25, `moonc` 1.0.0-rc1+3c0520448). The trial code is not in the repository. A statement that starts with "Observed" comes from one of them. Each other statement about the new packages is a proposal.

### Observed: the engine

| Fact | Effect on the design |
| --- | --- |
| The VM calls only the registry that compiled the policy. `EngineOptions::with_builtins` has no effect on an evaluation. | The host builtins must be in the registry before the compilation (POL-2). |
| A call of an unknown builtin is the compile error `UndefinedFunction`. | The bundler must know the names and the numbers of arguments of the host builtins. |
| A caller can read the plan types of `compile`, but no function lists the builtins of a policy. | A walk of the plan can find them without a change of `compile` (POL-3). |
| `StepBudget::default()` is 100,000 steps, and `numbers.range` uses one step for each item. A rule that counts the multiples of 3 up to 300,000 needs between 1,500,000 and 2,000,000 steps. | The default of the library is too small for a module that takes the place of an OPA module (POL-4). |
| `StepCounter` adds 1 and then compares. With a limit of 2,147,483,647 the counter overflows, and the evaluation never stops. | This change corrects it (POL-4). |
| `eval_rule` gives undefined for the path of a function, and static data for a path without a rule. | The preparation must check the entrypoints, as `opa build` does (POL-1). |
| `Value` has no function that changes a path in a document. | `abi` has its own (ABI-6). |
| OPA writes the items of a set, and the keys of `json.marshal`, in the order of its hash table. Our engine writes them in sorted order. | Tests name the paths that are sets. |
| The text of a number is canonical: `1.0` becomes `1`. OPA keeps the text of the source. | Tests compare values, not texts. |
| `to_json_string` and `format_rego` write a string one UTF-16 unit at a time, so they drop each character above U+FFFF. `"a😀b"` becomes `"ab"` on all four targets. | This change corrects it in `value` (ABI-5). |
| An object key that is not a string becomes Rego text in `to_json_string`: `[1, 2]`. OPA gives compact JSON: `[1,2]`. | `abi` has its own JSON writer (ABI-5). |

### Observed: the Wasm toolchain

| Trial | Result |
| --- | --- |
| `pkgtype(kind: "foreign_library")`, `#export_name`, `import-memory` and `export-memory-name` on `wasm-gc` | Works. The module imports `env.memory` and exports it as `memory`. |
| Inline `extern "wasm"` functions with load, store, `memory.size` and `memory.grow` | Works. The module reads and writes the memory of the host. |
| `fn init` | It is in the Wasm start function, and it can read an active data segment, because the host writes the segments first. |
| `memory-limits` with a `max` | Node.js refuses the memory of the npm SDK: `memory import has no maximum limit`. Without `memory-limits`, the import has a minimum of 1 and no maximum, and Node.js accepts it. |
| A global that the module exports | MoonBit has no documented way. The trial bundler adds both globals and the payload to the sections of the module. |
| Imports of the engine | `spectest.print_char` is there, because `moonbit-community/yaml` 0.0.10 calls `println` in two places. No OPA SDK gives this import. `wasm-merge` with a small module that has an empty `print_char` removes it. |
| Exports after the bundler | The 26 names and kinds and the types of the 23 functions are equal to those of a module of `opa build`. |

### Observed: the module with all exports

The trial of task group 1 made the engine module with the 23 functions, the arena, the texts and the host builtins.

| File | Size | With gzip |
| --- | --- | --- |
| Engine module of `moonc` | 617 KB | 226 KB |
| After `wasm-merge` and `wasm-opt -Oz` | 463 KB | 172 KB |
| The example policy as a policy module | 464 KB | not measured |
| The same policy from `opa build` | 136 KB | not measured |

The released SDKs loaded the same file and gave the correct results for `demo/allow`, a host builtin, two calls of the clock, data and, in Node.js and in Java, text with characters above U+FFFF. In Node.js, all results were equal to those of the OPA module. `evaluate()` of the Java SDK without an input works, with data and without data. After an exhausted budget or a full stack of the host, the next evaluation works.

| Host | One small evaluation | 10,000,000 steps | Longest chain of rules that works | Deepest JSON array that works |
| --- | --- | --- | --- | --- |
| Node.js 24.14.1 | 2 to 3 µs | 0.6 s | 500 | 2,000 |
| Chromium 156 | 6 µs | 0.5 s | 500 | 2,000 |
| Firefox 157 | 5 µs | 0.9 s | 1,000 | 4,000 |
| WebKit 27.2 | 5 µs | 0.4 s | 1,000 | 4,000 |
| Java SDK 2.1.1, compiler of Endive 1.2.0 and 1.3.0 | 15 µs | 5.6 s | 500 | 2,000 |
| Java SDK 2.1.1, interpreter of Endive 1.3.0 | 250 µs | 119 s | 2,000 | 2,000 |

The depths are the last values that worked in a list with large steps: 500, 1,000 and 2,000 rules, and 2,000, 4,000 and 8,000 arrays. The list ended at 2,000 rules for the interpreter. The OPA module works with a chain of 4,000 rules in Node.js, and has the same limit as our module for the JSON array. Its small evaluation takes 0.7 µs.

Node.js 22 loads the module. Node.js 20 refuses it, because it has no WasmGC. Endive needs 0.8 s to load the module with its compiler. It also prints a warning that it interprets the start function, because this function is too large for a JVM method. The function runs one time.

The interpreter of Endive 1.3.0 refused the module of `moonc` with `null structure reference`. The cause is in Endive: a jump back to a loop with two or more parameters damages a reference on the stack of the caller. This module shows it, and it works in Node.js and in the compiler of Endive:

```wat
(module
  (import "env" "memory" (memory 1))
  (type $s (struct (field i32)))
  (start $m)
  (func $l (result i32) (local i32 i64)
    i64.const 2
    i32.const 0
    loop (param i64 i32) (result i32)
      local.set 0
      local.tee 1
      i64.const 0
      i64.gt_u
      if (result i32)
        local.get 1
        i64.const 1
        i64.sub
        local.get 0
        i32.const 1
        i32.add
        br 1
      else
        local.get 0
      end
    end)
  (func $m
    (struct.new $s (i32.const 7))
    call $l
    drop
    struct.get $s 0
    drop))
```

Binaryen writes such a loop without parameters. So each module that goes through `wasm-merge` or `wasm-opt` works in the interpreter.

## Goals / Non-Goals

**Goals:**

- The ABI code only translates addresses and IDs. The policy code knows no addresses.
- Every rule of the ABI has a test on four targets, without a Wasm host.
- The current public API of `moonrockz/rego` stays compatible.

**Non-Goals:**

- A copy of the memory format of OPA values. No SDK in scope reads it.
- The speed of the Wasm code that OPA generates.
- The behavior of OPA for a wrong use that damages its memory.

## Decisions

Ana has this policy. She wants to run it in a Node.js service with the npm SDK.

```rego
package demo

default allow := false

allow if input.user == "alice"

page := http.send({"method": "GET", "url": input.url})
```

```mermaid
flowchart LR
  S[Policy sources] --> B[bundle]
  E[Engine module<br/>package wasm] --> B
  B --> M[policy.wasm]
  M --> H[Host with an OPA SDK]
  subgraph in the module
    W[wasm: imports and exports] --> A[abi: addresses and IDs]
    A --> P[policy: PreparedPolicy]
    P --> V[compile, vm]
  end
  H --> W
  D[MoonBit program] --> P
```

| Package | Targets | Contents |
| --- | --- | --- |
| `policy` | all four | `PreparedPolicy`, entrypoints, host builtins |
| `abi` | all four | Arena, value addresses, contexts, texts, error codes |
| `bundle` | all four | Payload, Wasm sections, `policy.wasm` |
| `wasm` | `wasm-gc` | `env` imports, exports, start function |

The engine objects of `wasm-gc` are outside the linear memory. So the host and the module can share the linear memory with the rules of OPA. On the `wasm` target, the allocator of MoonBit and the heap of the ABI would use the same memory, and a host that sets the heap pointer would damage the engine. That target is therefore no alternative.

### POL-1. A prepared policy resolves names one time

Ana names the entrypoints `demo/allow` and `demo/page`. The type `Entrypoint` parses this text to path parts. `PreparedPolicy` compiles the sources and checks each entrypoint against the rule tree. It gives an `EntrypointId` to each one, in the order of the list.

```moonbit
let policy = PreparedPolicy(
  sources=[demo],
  entrypoints=[Entrypoint("demo/allow"), Entrypoint("demo/page")],
  host_builtins=[
    HostBuiltin(HostSignature(BuiltinName("http.send"), HostArity(1)), send),
  ],
  step_budget=StepBudget(10_000_000),
)
guard policy.entrypoint_id(Entrypoint("demo/allow")) is Some(allow)
policy.evaluate(allow, input=alice, data=RegoObject::empty())
```

`evaluate` takes only an ID that the policy gave. So it cannot fail because of a wrong name. An ID from another policy is still possible, and `evaluate` raises an error for it.

Observed: `opa build` accepts packages and paths below a rule, and it rejects functions, missing paths and `data`. The preparation has the same rules.

The alternative was to add this check to `eval_rule`. `pkgs/okf/packs` uses `eval_rule` with a path that can be absent, so the change would break it.

### POL-2. A host builtin is an entry in the registry

`HostBuiltin` has a name, a `HostArity` of 0 to 4 and a function from values to a value or undefined. The ABI has `opa_builtin0` to `opa_builtin4` only, so a larger arity cannot exist. The preparation puts the host builtins into a copy of the standard registry with `BuiltinRegistry::with_builtin` and compiles with it. This replaces an entry with the same name, and the VM needs no change. A mock with `with http.send as ...` also works, because the VM looks at mocks first.

The compiler writes `walk` as a scan of the VM and does not look in the registry. So a host builtin with this name would never run, and the preparation rejects it.

`HostSignature` is the name and the arity without the function. The bundler has only signatures. `ModuleDefinition` joins the sources, the entrypoints, the signatures and the budget. The bundler prepares it with functions that have no value, and the module prepares it with functions that call the host.

A host function that is an argument of `evaluate` was the alternative. The VM gives a builtin no way to reach such an argument, so the change would go through the VM.

### POL-3. A walk of the plan finds the used host builtins

`builtins()` must list what the host must supply. The Java SDK and the npm SDK look up these names. A list of all declared names would ask Ana's host for functions that her policy never calls. The walk reads each clause, default, `else` branch, nested body, replacement in `with`, and template part. A builtin that is only the target of `with` is not a call. It is an exhaustive pattern match, so a new plan type stops the compilation of the walk.

OPA lists only the builtins that the entrypoints reach. The walk reads the complete policy, so it can list more. It cannot list less.

### POL-4. The budget is part of the prepared policy

The ABI has no place for a budget, so it is fixed when the module is made. OPA has no limit. A module without a limit can block a host thread, so the limit stays. The default for a module is 10,000,000 steps. Observed: this is less than 1 s in Node.js and the browsers, 5.6 s in Endive with its compiler, and 2 minutes in its interpreter. A caller that uses the interpreter must give a smaller budget.

`StepBudget::default()` stays 100,000 for the current callers. The counter compares before it adds, which makes the largest budget safe.

### ABI-1. The ABI is a pure layer with two traits

`abi` has one opaque type for the state of a module. It uses the trait `LinearMemory` (read and write a range of bytes, number of pages, grow) and the trait `Host` (`abort`, call a builtin). The engine prints nothing, so it does not use `opa_println`. `wasm` gives both traits with Wasm instructions and `env` imports. A test gives them with an array and a list of calls. So Ana's complete session is a test on four targets.

The state changes in place, because each call of the host changes it. It does not leave the package. The rules for addresses, texts and paths are functions from values to values.

### ABI-2. A value address is a cell in an arena

The host sees an address as an opaque number. `abi` takes 8 bytes of the linear memory for each value that the host can see, and a table maps the address of the cell to the immutable `Value`.

```text
0        1,024                    base                      top
| abort  | payload of the policy  | cells, texts, contexts  | free
  text                              ^ opa_heap_ptr_get at the start
```

The text of `opa_abort` is at address 8 and has at most 1,000 bytes. So an abort works also when the memory cannot grow.

`opa_malloc` moves `top` up to a multiple of 8 and grows the memory when it must. The address 0 is never a cell, because it means "no value". Addresses only go up between two resets. So the table is a sorted array, a lookup is a binary search, and `opa_heap_ptr_set(p)` removes the end of the array.

There is no list of free blocks. `opa_value_free` removes the value from the table, so the garbage collector of the host can use its memory. `opa_free` does nothing, because an allocation of 0 bytes has the same address as the next value. The linear memory comes back only with `opa_heap_ptr_set`, which both SDKs call for each new input. The three stash functions hide and show the free blocks of OPA, so here they do nothing.

The alternative was to write values in the memory format of OPA. Only the Go SDK reads it, and then the module would need two copies of each value.

### ABI-3. A context is 16 bytes in the memory, and `eval` reads it first

The fields are the input, the data, the result and the entrypoint, with 4 bytes for each one, as in OPA.

Observed: `evaluate()` of the Java SDK makes the context before it loads a missing input or data, and this load resets the heap pointer. When the policy has only data, the context is then at or above the new heap pointer. OPA does not show a problem in this flow, because the context is in a free block or its bytes stay in the memory. The trial module uses the rule below, and the flow works. A table entry for the context would be gone, and the rule of ABI-4 would stop a correct host.

Therefore a context has no table entry. `eval` reads all four fields before its first allocation, and writes the result field after its last one. The new values can use the bytes of the context, but the SDK reads only the result field after that. A cell has 8 bytes, the result field is at byte 8, and `eval` writes nothing into a cell. So the result field stays correct until the next allocation.

### ABI-4. An address without a value stops the call

A function that needs a value calls `opa_abort` for an address that is not in the table. OPA would read the bytes there and give a wrong result or a trap. Zero is allowed where OPA allows it.

`opa_heap_ptr_set` does not find all old values. Observed: the npm SDK writes the input at its saved heap pointer and calls `opa_eval` with a heap pointer after the input. Cells of the last evaluation are in the range of the input, and this is below the new pointer. `opa_eval` therefore also removes the values in the range of the input.

One wrong use stays invisible. When a host keeps an address after a reset and a new value gets the same address, the module returns the new value. OPA does the same.

### ABI-5. The texts have their own parser and writer

| Function | Text | Source |
| --- | --- | --- |
| `opa_json_parse` | One JSON value | `Value::from_json_string` |
| `opa_value_parse`, input of `opa_eval` | JSON, sets, keys of each type | New small parser in `abi` |
| `opa_json_dump` | Compact JSON | New writer in `abi`, because of the keys |
| `opa_value_dump` | Rego | `Value::format_rego` |

Observed: `opa_value_parse` is the JSON parser of OPA with `{1, 2}`, `set()` and more key types. It does not read Rego terms such as raw strings. So the parser of `moonrockz/rego` for terms is neither necessary nor correct here.

Observed: `opa_json_parse` of OPA ignores text after the value and accepts `[1,]`. The module returns 0 for these texts. Both SDKs send the output of a JSON library, so they do not depend on it.

The writer of `value` must write characters above U+FFFF, which it does not do now. This is a correction in `moonrockz/rego` for all callers, and not only for the module. The texts have no zero byte inside, because the writers escape it. A `String` of MoonBit can have half of a surrogate pair. The UTF-8 writer gives U+FFFD for it. OPA calls `opa_abort` for such a JSON text, and `JSON.stringify` can write one. The guide lists this difference. The abort texts are ASCII, because the npm SDK decodes them byte by byte.

### ABI-6. A path change replaces the value of the address

`opa_value_add_path(d, path, v)` makes a new document with shared parts and puts it in the table at the address `d`. The host sees a document that changes, and the engine sees immutable values. The error codes are 0 for success, 1 for an internal error, 2 for a wrong type and 3 for a wrong path.

Observed differences from OPA 1.23.0:

| Case | OPA | Policy module |
| --- | --- | --- |
| The last part of the path is not a string, add | 0, and the document gets a damaged key | 3 |
| The last part of the path is not a string, remove | 0, no change | 3 |
| Remove through a number | Trap | 0, no change |
| The document is 0, remove | Trap | 2 |
| The value is 0, add | 0, and the document gets a damaged value | `opa_abort` |
| Change of `v` after it was added to `d` | Also changes `d` | Changes only `v` |

The last case is a consequence of immutable values. No SDK in scope calls the two functions in its normal flow.

### ABI-7. The host can call the module during a builtin

Observed: both SDKs answer `opa_builtin1` with calls of `opa_json_dump`, `opa_malloc` and `opa_json_parse`. `abi` puts the arguments in cells, calls the host, and then looks up the result address. It keeps no reference to the table or the top of the arena across the call. The host must not set the heap pointer during `eval`. When it does, the result address has no value, and ABI-4 applies.

An exception of the host goes through the Wasm code, and `eval` does not end. The state of one evaluation is only in the call, so the next evaluation after a reset starts clean.

The builtins `time.now_ns`, `rand.intn` and `uuid.rfc4122` are always host builtins in a module. The engine defaults are a clock at 1970 and a fixed seed, which are wrong answers in a service. The host gives each value, also for equal arguments in one evaluation. Observed: OPA does the same.

### WSM-1. The package `wasm` has no rules

`wasm` is a `foreign_library` for `wasm-gc` with the inline memory functions, the `env` imports, 23 exported functions of one line, and an `init` that reads the payload. Its `moon.pkg` gives the reason for the target limit. It does not set `memory-limits`.

The module also exports the function `rego_engine_payload_1`. The bundler looks for this name to know an engine module and its payload version, and removes it from the result.

### WSM-2. Binaryen completes the engine module

`mise run rego:engine` builds `wasm`, removes `spectest.print_char` with `wasm-merge`, makes the module smaller with `wasm-opt -Oz`, and checks the imports and the exports. The feature flags are a fixed list. Observed: with all features on, `wasm-opt` 126 writes a type that Node.js 24 refuses.

This costs one more tool, for a person who builds the engine. It gives a module with 25% less size, without the loops that the interpreter of Endive cannot run. A correction in `moonbit-community/yaml` can remove the `wasm-merge` step later.

### BND-1. The bundler adds data to a finished module

The bundler first prepares the policy with the same code as the module, so an error in the policy appears at Ana's desk and not at the start of her service. Then it writes a binary payload with a version, the sources, the entrypoints, the host builtins and the budget. It changes these sections of the engine module:

| Section | Change |
| --- | --- |
| Import | The minimum of `env.memory` holds the payload, with 2 pages or more |
| Global | Two `i32` constants, 1 and 3 |
| Export | The 23 functions, `memory` and the two globals, and nothing else |
| Data count, data | One more active segment with the payload at 1,024 |

It copies all other bytes. The start function reads the payload and prepares the policy again. This costs time at the start, but a compiled policy has no serialized form. A serialized plan can come later behind a new payload version.

A large policy needs more than the 5 pages that the npm SDK gives. Ana then gives `loadPolicy` a larger memory, as with a large OPA module.

### BND-2. The caller gives the engine module to the bundler

The bundler takes the bytes of the engine as an argument and does no I/O. Each release has the file `rego-engine-vX.Y.Z.wasm`, which comes from the sources of the release.

The alternative was to commit the bytes as MoonBit source, as `pkgs/server/ui/bundle.mbt` does for the page. Each change of the engine, of the compiler version or of Binaryen would then change a generated file of more than 800 KB, and each user of `moonrockz/rego` would download it. The release file has one weakness: the bundler and the engine can come from different versions. The payload version finds an incompatible format. It does not find a policy that only one of the two versions accepts, so the guide says to use the same version.

### TST-1. One list of cases for two modules and two SDKs

The cases are files with sources, entrypoints, data, input and answers of the host builtins. The task `mise run test:rego-wasm` makes two modules for each case, one with the bundler and one with the pinned `opa build`. It runs both in the npm SDK, and in the Java SDK with its compiler and with its interpreter. The versions of the SDKs are pinned with checksums. The Java SDK 2.1.1 names Endive 1.2.0, and the task uses this version.

The task compares values, because the order of set elements and the text of numbers are different. JSON has no sets, so each case names the paths of the result that are sets, and the comparison sorts them. A second harness without an SDK calls the functions that the SDKs do not use, and compares them with the OPA module, with the known differences in a list.

`abi`, `policy` and `bundle` also have Gherkin scenarios in `tests/rego-wasm-acceptance/`, on `js` and `native`, because moonspec reads the feature files only there. Their unit tests and the laws in `tests/rego-wasm-laws/` run on four targets.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The engine grows and becomes too large for a page. | The trial module has 463 KB after `wasm-opt`, and the engine module of this change has about 490 KB. `mise run rego:engine` stops above 600 KB. |
| A host without WasmGC cannot load the module. | The guide names the necessary versions. Node.js needs version 22 or later. |
| The interpreter of Endive has an error for loops with parameters. | Binaryen removes these loops, and the test runs both modes. The small example can go to the Endive project. |
| A Java service that calls `evaluate()` again and again without a new input never resets the heap pointer, so the linear memory grows with each result. | The guide says to give the input to each call. OPA also keeps the context of each call, but it uses the memory of the results again. |
| Rules, functions and comprehensions use the stack of the host. A chain of 1,000 rules fails in Node.js, Chromium and Endive with its compiler, and the OPA module runs it. | A policy of this depth is unusual. The next evaluation after a reset works, and a test shows this. The depth that works in each host is in the guide. |
| The set of builtins is different from OPA. `net.cidr_contains`, `net.cidr_intersects` and `net.cidr_overlap` are in the OPA module but not in our engine. | They are host builtins, and the SDKs do not supply them. The guide lists them. |
| A number above the exponent 32,768 works in OPA and not in our engine. Strings with characters above U+FFFF have another order. | Both differences exist before this change. The guide lists them. |
| A new version of `moonc` changes the module format. | `mise run rego:engine` checks the imports and the exports, and CI runs the SDK tests. |

## Migration Plan

No current caller changes. The new packages go out with the next release of `moonrockz/rego`. A release without the engine file does not block the MoonBit packages. To go back, remove the file and the packages in a later release. A `policy.wasm` that exists continues to work, because it needs no other file.

## Open Questions

- Does a later CLI command make the `policy.wasm`? It would only read files, call the bundler and write one file, so it can come later without a change of these packages.
- Does `moonbit-community/yaml` accept a change that removes the two `println` calls? The answer only removes a build step.
