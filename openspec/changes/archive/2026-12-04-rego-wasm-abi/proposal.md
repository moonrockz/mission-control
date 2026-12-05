# Proposal

## Why

A team that writes Rego policies with `moonrockz/rego` can run them only from MoonBit. OPA has a Wasm ABI, and SDKs for Node.js, browsers and the JVM load a `policy.wasm` through it. When our engine gives a module with the same exports, these SDKs run our policies without a new client library.

```js
import { readFile } from "node:fs/promises";
import { loadPolicy } from "@open-policy-agent/opa-wasm";

// policy.wasm has the engine of moonrockz/rego and the sources of the policy.
const policy = await loadPolicy(await readFile("policy.wasm"));
policy.setData({});
policy.evaluate({ user: "alice" }, "demo/allow"); // [{ result: true }]
```

## What Changes

- A caller can prepare a policy one time, with its entrypoints and host builtins, and then evaluate it many times with one call. MoonBit callers use this directly, and the Wasm module uses it too.
- A caller can declare a host builtin with a name and 0 to 4 arguments. The engine calls the host when a policy uses it.
- A bundler makes a `policy.wasm` from policy sources, entrypoints, host builtins, a step budget and the engine module. The ABI has no function that loads a policy, so the module must contain it.
- The module has all 23 functions of the OPA Wasm ABI 1.3, the exported `memory` and the two version globals. It needs a host with WasmGC.
- Each release has the engine module as a file that the bundler reads.
- The npm SDK `@open-policy-agent/opa-wasm` and the Java SDK `opa-java-wasm` run the same cases against our module and against the module of `opa build` 1.23.0.
- The current public functions and types of `moonrockz/rego` stay as they are.

The first task group is a trial with a stop point. When the module does not run in the hosts or is too large, the work stops and the design changes.

### Out of scope

- The Go SDK of OPA. Its Wasm runtime, wazero, has no WasmGC, and the SDK copies the raw bytes of values between modules.
- A Wasm code generator that compiles the plan of one policy. The module has the complete engine.
- A module without WasmGC, for hosts that have only linear memory.
- The bundle file of OPA (`bundle.tar.gz`), with its manifest, data and signatures.
- A CLI command that makes a `policy.wasm`.
- Implementations of host builtins such as `http.send`.

## Capabilities

### New Capabilities

- `rego/prepared-policy`: a compiled policy with resolved entrypoints and host builtins, and its evaluation with one call.
- `rego/wasm-abi`: the behavior of a policy module for a host that uses the OPA Wasm ABI 1.3.
- `rego/wasm-bundle`: how a policy and the engine module become a policy module, and where the engine module comes from.

### Modified Capabilities

- `rego/engine`: the requirement `Pure four-target publication` says that all packages have no I/O and pass on four targets. The package with the Wasm imports and exports is an exception.

## Tracking

The beads epic is `moonbase-dei`. It has one issue for each task group, and `tasks.md` names them.

## Impact

- `moonrockz/rego`: new packages `policy`, `abi`, `bundle` and `wasm`. The packages `compile` and `vm` get no new public requirement. Two errors that exist now are corrected: a step budget of 2,147,483,647 never stops an evaluation, and the JSON and Rego texts of a value lose each character above U+FFFF.
- `moonrockz/okf` and `moonrockz/mission-control-cli`: they use `moonrockz/rego` and need no change.
- Dependencies: Binaryen (`wasm-merge`, `wasm-opt`) for the build of the engine module, and a JDK for the Java SDK tests, both pinned with mise. `moonbit-community/yaml` 0.0.10 prints to the console in two places, which adds an import that no OPA SDK supplies.
- Release: `.github/workflows/release.yml` and `scripts/release.mbtx` get the engine module as one more file.
- Tests: new suites under `tests/` and a new task that runs the two SDKs.
