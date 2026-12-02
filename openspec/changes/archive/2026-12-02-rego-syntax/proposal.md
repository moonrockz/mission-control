# Proposal

## Why

Mission Control needs a general-purpose Open Policy Agent (OPA) Rego v1 engine library in pure MoonBit so that the CLI, the web UI and the desktop shell can evaluate custom validation rules on every target (`wasm`, `wasm-gc`, `js` and `native`) without an external `opa` binary. Today no MoonBit Rego parser, syntax tree or evaluator exists in the workspace or in the MoonBit package ecosystem.

Building the full Rego capability splits naturally into four phases: syntax (`rego-syntax`), core compiler and VM (`rego-engine`), extended built-in library (`rego-stdlib`), and Mission Control OKF validation integration (`okf-rego-validation`). This first change establishes the syntax foundation: a pure, self-contained `pkgs/rego` (`moonrockz/rego`) module with a strict Rego v1 lexer, a lossless error-recovering concrete syntax tree (CST), an immutable smart-constructed abstract syntax tree (AST), `# METADATA` annotation parsing, and an OPA `v1.23.0` oracle corpus that drives both the specification rules and syntax conformance tests.

For example, a caller can parse a Rego v1 module with `# METADATA` annotations and template strings, walk its lossless CST with exact source spans, round-trip the CST back to the exact original source text, and lower the CST to typed AST values:

```rego
package okf.decisions

# METADATA
# title: Decision needs owner
# custom:
#   rule: decision-needs-owner
deny contains msg if {
  some doc in input.documents
  doc.type == "Decision"
  not doc.fields.owner
  msg := $"decision {doc.path} has no owner"
}
```

## What Changes

- **New workspace module `pkgs/rego` (`moonrockz/rego`).** Adds a self-contained pure MoonBit module to `moon.work` with zero dependencies on `moonrockz/okf` or other Mission Control product packages, so that it can move to its own repository later. Builds and tests on `wasm`, `wasm-gc`, `js` and `native`.
- **Rego v1 lexer and lossless CST (`moonrockz/rego/syntax`).** Tokenizes strict Rego v1 source text—including double-quoted strings, raw backtick strings, v1.9+ template strings (`$"..."` and `` $`...` ``), numbers, comments and whitespace—into UTF-16 spanned tokens. Parses both full modules and standalone queries into an immutable green CST with error recovery (`SyntaxKind::Error`) and an immutable `SyntaxCursor` for tree navigation. Concatenating a CST node's tokens reproduces the original source text verbatim.
- **Immutable Rego v1 AST and `# METADATA` annotations (`moonrockz/rego/ast`).** Lowers a valid CST into smart-constructed, immutable domain types (`Module`, `PackagePath`, `Import`, `Rule`, `RuleHead`, `RuleBody`, `Expr`, `Term`, `Ref`, `Comprehension`, `Every`, `With`, `SomeDecl`, `TemplateString`, `Annotation` and `Query`) with exact source spans and typed parse/lowering diagnostics. Parses OPA `# METADATA` YAML comment blocks and attaches them to their declared scope (`rule`, `document`, `package` or `subpackages`).
- **OPA `v1.23.0` oracle and vendored corpus.** Pins the OPA `v1.23.0` CLI in `.config/mise/config.toml` as a development oracle for verifying grammar edge cases and refreshing fixtures, and vendors a commit-pinned snapshot of OPA's v1 compliance corpus (`v1/test/cases/testdata/v1/`, Apache-2.0) under `tests/rego-fixtures/opa-v1/`. Acceptance tests parse every module and query in the vendored corpus and verify byte-for-byte CST round-trip and negative parse fixtures without requiring the `opa` binary at test time.
- **Property laws (`tests/rego-laws/`).** Adds QuickCheck laws on all four targets for lossless CST round-trip, span monotonicity and containment, cursor navigation invariants, and deterministic parsing.

### Out of Scope

- Compiling Rego AST to HIR, safety analysis, stratification, dependency scheduling, or VM evaluation (Phase 2: `rego-engine`).
- Rego runtime `Value` representation, exact decimal arithmetic, built-in function implementations, and evaluation of the OPA compliance corpus (Phase 2: `rego-engine` and Phase 3: `rego-stdlib`).
- Legacy Rego v0 grammar or `import future.keywords.*` compatibility mode. Only strict Rego v1 (OPA 1.0+ default) is in scope.
- Code formatting (`rego fmt`) or Language Server Protocol (LSP) features, although the lossless CST is designed to enable them later.
- Integrating Rego validation into `moonrockz/okf`, YAML rule packs, or `apps/cli` (Phase 4: `okf-rego-validation`).
- Adding `moonrockz/rego` to `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx`. Publication waits until Phase 2 delivers a working engine.

## Capabilities

### New Capabilities

- `rego/syntax`: Strict Rego v1 lexical rules, lossless error-recovering CST, cursor navigation, `# METADATA` annotation parsing, immutable AST lowering, standalone query parsing, and OPA v1 corpus syntax conformance.

### Modified Capabilities

None.

## Tracking

Beads issues will be created when implementation begins; `tasks.md` groups the work into story-sized units ready for Beads tracking.

## Impact

- **Affected published modules:** None. `moonrockz/rego` is added to `moon.work` as an unpublished workspace member during Phase 1 and joins the publish list in Phase 2.
- **Unchanged published modules:** `moonrockz/mission-control-contracts`, `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/okf`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-web`, `moonrockz/mission-control-desktop`, `moonrockz/openspec-ext`, and `moonrockz/mission-control-tools`.
- **Dependencies:** `pkgs/rego` imports `moonbit-community/yaml` (already used in the workspace) for parsing `# METADATA` YAML blocks, and otherwise uses only `moonbitlang/core`.
- **Tooling:** `.config/mise/config.toml` pins `opa` `1.23.0` as a dev/oracle tool; `mise run test` remains 100% offline using the vendored corpus.
- **Tests:** New `tests/rego-fixtures/opa-v1/` corpus snapshot, `tests/rego-acceptance/` (`js+native`), and `tests/rego-laws/` (`wasm`, `wasm-gc`, `js`, `native`).
