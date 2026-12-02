# rego/stdlib Specification

## Purpose

Provide Tier-2 pure Open Policy Agent (OPA) Rego v1 standard library built-ins (`base64.*`, `base64url.*`, `hex.*`, `urlquery.*`, `uri.*`, `semver.*`, `units.*`, `regex.*`, `glob.*`, `time.*` with injected `Clock`, deterministic `rand.intn` and `uuid.*` with injected `RandomSeed`, `strings.render_template`, and `rego.parse_module`) plus a pure `test_*` policy test runner across all four targets, verified against the vendored OPA `v1.23.0` compliance corpus.

```rego
package okf.decisions_test

test_policy_helpers if {
  semver.compare("1.10.0", "1.2.0") > 0
  regex.match(`^ADR-[0-9]{4}$`, "ADR-0042")
  glob.match("docs/**/*.md", ["/"], "docs/adr/0042.md")
  units.parse_bytes("2KiB") == 2048
}
```

## Requirements

### Requirement: Standard built-in registry profile
The library SHALL provide `BuiltinRegistry::standard()` combining all Tier-1 and Tier-2 pure built-ins while preserving `BuiltinRegistry::tier1()` unchanged, and SHALL default `EngineOptions::default()` and `compile` to `BuiltinRegistry::standard()`.

#### Scenario: Standard profile includes Tier-1 and Tier-2 built-ins
- **WHEN** a caller constructs `BuiltinRegistry::standard()`
- **THEN** the registry contains both Tier-1 built-ins such as `count` and Tier-2 built-ins such as `regex.match`, `semver.compare`, `units.parse_bytes`, and `time.now_ns`

#### Scenario: Minimal Tier-1 profile stays isolated
- **WHEN** a caller constructs `BuiltinRegistry::tier1()`
- **THEN** the registry does not include Tier-2 built-ins such as `regex.match` or `time.now_ns`

### Requirement: Encoding and URI built-ins
The library SHALL implement deterministic pure `base64.encode`, `base64.decode`, `base64.is_valid`, `base64url.encode`, `base64url.encode_no_pad`, `base64url.decode`, `hex.encode`, `hex.decode`, `urlquery.encode`, `urlquery.encode_object`, `urlquery.decode`, `urlquery.decode_object`, `uri.parse`, and `uri.is_valid` matching OPA `v1.23.0`.

#### Scenario: Base64 and hex round-trip
- **WHEN** the engine evaluates `base64.decode(base64.encode("hello"))` and `hex.decode(hex.encode("ok"))`
- **THEN** the first query returns `"hello"` and the second returns `"ok"`

#### Scenario: URL query and URI parsing
- **WHEN** the engine evaluates `urlquery.decode_object("a=1&a=2&b=hello+world")` and `uri.parse("https://example.com:8443/p?q=1#f")`
- **THEN** `urlquery.decode_object` returns `{"a": ["1", "2"], "b": ["hello world"]}` and `uri.parse` returns an object with `scheme: "https"`, `hostname: "example.com"`, `port: "8443"`, `path: "/p"`, `raw_path: "/p"`, `raw_query: "q=1"`, and `fragment: "f"`

### Requirement: Semantic versioning and unit conversion built-ins
The library SHALL implement `semver.is_valid`, `semver.compare`, `units.parse`, and `units.parse_bytes` matching OPA `v1.23.0` exact arithmetic and precedence rules.

#### Scenario: Semver prerelease precedence
- **WHEN** the engine evaluates `semver.compare("1.0.0-alpha.1", "1.0.0-alpha.beta")` and `semver.compare("1.0.0-rc.1", "1.0.0")`
- **THEN** both comparisons return `-1`

#### Scenario: SI and IEC byte unit parsing
- **WHEN** the engine evaluates `units.parse("10K")` and `units.parse_bytes("10Ki")`
- **THEN** `units.parse("10K")` returns `10000` and `units.parse_bytes("10Ki")` returns `10240`

### Requirement: Linear-time RE2-compatible regular expression built-ins
The library SHALL implement a pure linear-time NFA regular expression engine supporting `regex.is_valid`, `regex.match`, `regex.find_n`, `regex.find_all_string_submatch_n`, `regex.replace`, `regex.split`, `regex.template_match`, and `regex.globs_match` matching OPA `v1.23.0`.

#### Scenario: Submatch extraction and replacement
- **WHEN** the engine evaluates `regex.find_all_string_submatch_n("([a-z]+)=([0-9]+)", "a=1 b=2", -1)` and `regex.replace("a1b2", "[0-9]", "X")`
- **THEN** the first returns `[["a=1", "a", "1"], ["b=2", "b", "2"]]` and the second returns `"aXbX"`

#### Scenario: Invalid regex fails softly or raises strict error
- **WHEN** the engine evaluates `regex.is_valid("[unclosed")` and `regex.match("[unclosed", "abc")`
- **THEN** `regex.is_valid` returns `false` and `regex.match` returns undefined in default mode or raises `EvalError::BuiltinFailure` under strict built-in errors

### Requirement: Glob matching built-ins
The library SHALL implement `glob.match` and `glob.quote_meta` supporting custom delimiter lists, single-level `*`, recursive `**`, character classes `[...]`, single-character `?`, and `{a,b}` alternatives matching OPA `v1.23.0`.

#### Scenario: Path glob with super-wildcard and alternatives
- **WHEN** the engine evaluates `glob.match("docs/**/*.{md,yaml}", ["/"], "docs/adr/001.md")`
- **THEN** the query returns `true`

#### Scenario: Quote glob metacharacters
- **WHEN** the engine evaluates `glob.quote_meta("a*.[b]{c}")`
- **THEN** the result escapes every glob metacharacter so `glob.match` treats the pattern literally

### Requirement: Pure time built-ins with injected Clock
The library SHALL provide an explicit immutable `Clock` (`UnixNanos`) value injected via `EngineOptions` and `BuiltinContext` without reading any host wall clock, and SHALL implement `time.now_ns`, `time.parse_ns`, `time.parse_rfc3339_ns`, `time.parse_duration_ns`, `time.date`, `time.clock`, `time.weekday`, `time.add_date`, `time.diff`, and `time.format` matching OPA `v1.23.0`.

#### Scenario: Injected Clock controls time.now_ns deterministically
- **WHEN** a caller evaluates `time.now_ns()` with `Clock::from_unix_nanos(1700000000000000000)`
- **THEN** the query returns `1700000000000000000` identically across all four targets

#### Scenario: Calendar arithmetic and RFC 3339 parsing
- **WHEN** the engine evaluates `time.date(time.add_date(time.parse_rfc3339_ns("2024-01-31T12:00:00Z"), 0, 1, 0))`
- **THEN** the query returns `[2024, 3, 2]` matching Go and OPA calendar normalization

### Requirement: Deterministic randomness, UUIDs, template rendering and AST reflection
The library SHALL provide an explicit immutable `RandomSeed` value injected via `EngineOptions` and `BuiltinContext` without reading host entropy, and SHALL implement `rand.intn`, `uuid.parse`, `uuid.rfc4122`, `strings.render_template`, and `rego.parse_module` matching OPA `v1.23.0`.

#### Scenario: Deterministic memoized rand.intn and uuid.rfc4122
- **WHEN** a policy calls `rand.intn("k", 100)` twice and `uuid.rfc4122("k")` twice within one evaluation under the same `RandomSeed`
- **THEN** repeated calls with the same key return identical values and replaying with the same seed reproduces the exact outputs

#### Scenario: Render template and parse module reflection
- **WHEN** the engine evaluates `strings.render_template("hello {{.name}}", {"name": "world"})` and `rego.parse_module("x.rego", "package p\na := 1\n")`
- **THEN** `strings.render_template` returns `"hello world"` and `rego.parse_module` returns the parsed module AST object

### Requirement: Pure Rego test_* unit test runner
The library SHALL provide a pure `run_tests` runner that discovers `test_*` and `todo_test_*` rules in a `CompiledPolicy`, evaluates each test under its own isolated `StepBudget` and `EngineOptions`, supports optional name-prefix filtering, and returns an immutable `TestReport` classifying each test as `Pass`, `Fail`, `Skip`, or `Error`.

#### Scenario: Running passing, failing, skipped and budgeted Rego tests
- **WHEN** a caller runs `run_tests` on a policy containing `test_ok if { 1 + 1 == 2 }`, `test_bad if { 1 == 2 }`, and `todo_test_later if { false }`
- **THEN** `TestReport` reports `test_ok` as `Pass`, `test_bad` as `Fail`, and `todo_test_later` as `Skip` with zero I/O

#### Scenario: Prefix filter selects matching test rules
- **WHEN** a caller runs `run_tests` with a filter matching `"data.auth.test_admin"`
- **THEN** `TestReport` includes only test rules whose qualified path matches the filter

### Requirement: OPA v1.23.0 Tier-2 evaluation compliance and four-target laws
The acceptance suite SHALL activate all 23 Phase 3 OPA `v1.23.0` compliance suites (403 cases) and the 15 previously deferred Tier-1 cases in `tests/rego-acceptance/eval_corpus_wbtest.mbt` on `js` and `native`, and `tests/rego-laws/` SHALL pass QuickCheck laws for encoding round-trips, semver ordering, deterministic `Clock`/`RandomSeed` replay, and linear-time regex safety on `wasm`, `wasm-gc`, `js`, and `native`.

#### Scenario: Active Tier-1 and Tier-2 OPA v1.23.0 corpus passes
- **WHEN** the test runner executes `moon test tests/rego-acceptance` on `js` and `native` and `moon test tests/rego-laws` on all four targets
- **THEN** every active Tier-1 and Tier-2 OPA `v1.23.0` case and every QuickCheck law passes with zero warnings
