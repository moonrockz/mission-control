# rego/wasm-bundle Specification

## Purpose
Make one `policy.wasm` file from Rego sources and the prebuilt engine module, so a host that knows the Open Policy Agent (OPA) Wasm ABI can load the policy without a MoonBit toolchain.

```text
policy sources  ─┐
entrypoints     ─┤
host builtins   ─┼─► bundler ─► policy.wasm
step budget     ─┤
engine module   ─┘
```

## Requirements

### Requirement: Policy module from sources
WHEN a caller gives the bundler policy sources, entrypoints, host builtins, a step budget and the bytes of an engine module, the bundler SHALL return the bytes of one policy module that contains all of them.

#### Scenario: Bundle and load
- **WHEN** a caller bundles `package demo` with `allow if input.user == "alice"` and the entrypoint `demo/allow`, and a host loads the result
- **THEN** the host evaluates `demo/allow` with `{"user": "alice"}` and gets `true`, with no other file

### Requirement: Policy errors at the time of bundling
IF the library cannot prepare the policy, THEN the bundler SHALL raise the error of the prepared policy and return no module.

#### Scenario: Syntax error
- **WHEN** a caller bundles a source with a syntax error
- **THEN** the bundler raises an error with the position of the syntax error

#### Scenario: Unknown entrypoint
- **WHEN** a caller bundles a policy with the entrypoint `demo/missing`, and the policy has no such rule or package
- **THEN** the bundler raises an error that names `demo/missing`

### Requirement: Engine module check
IF the given bytes are not an engine module of the payload version that the bundler writes, THEN the bundler SHALL raise a typed error that says what is wrong and return no module.

#### Scenario: Other Wasm module
- **WHEN** a caller gives a Wasm module of `opa build` as the engine module
- **THEN** the bundler raises an error that says that the module is not an engine module

#### Scenario: Damaged file
- **WHEN** a caller gives an engine module without its last 100 bytes
- **THEN** the bundler raises an error that says that the module is not complete

#### Scenario: Other payload version
- **WHEN** a caller gives an engine module with payload version 2 to a bundler that writes payload version 1
- **THEN** the bundler raises an error that names both versions

### Requirement: Reproducible output
WHEN a caller bundles the same arguments two times, the bundler SHALL return the same bytes on `wasm`, `wasm-gc`, `js` and `native`.

#### Scenario: Two targets
- **WHEN** the same policy and engine module are bundled on `js` and on `native`
- **THEN** the two modules have the same bytes

### Requirement: Initial memory of a policy module
The bundler SHALL set the smallest memory of the policy module to the pages that the policy needs at the start, with 2 pages or more, and SHALL set no largest memory.

#### Scenario: Small policy
- **WHEN** a caller bundles a policy with 1 KB of sources
- **THEN** the module needs a memory of 2 pages, and a host can give it a memory of 5 pages without a limit

#### Scenario: Large policy
- **WHEN** a caller bundles a policy with 400 KB of sources
- **THEN** the module declares a smallest memory that holds these sources

### Requirement: Default step budget of a policy module
WHERE a caller gives no step budget, the bundler SHALL use a budget of 10,000,000 steps for each evaluation.

#### Scenario: Budget that is larger than the library default
- **WHEN** a caller bundles `n := count(numbers.range(1, 200000))` without a step budget
- **THEN** the evaluation gives `200000`

### Requirement: Engine module in a release
WHEN a release of Mission Control is published, the release SHALL contain the engine module that was built from the sources of that release, with its checksum.

#### Scenario: Engine of a release
- **WHEN** a user downloads the engine module of a release and bundles a policy with `moonrockz/rego` of the same version
- **THEN** the bundler accepts the engine module
