# okf/rego-rules Specification

## Purpose

Let OKF policy authors write custom validation rules in OPA Rego v1—either embedded inline inside YAML rule packs or as standalone `.rego` policy files annotated with `# METADATA`—and run them purely without I/O across all four targets under the same stricter-only layer model as YAML rule packs.

```rego
package okf.decisions

# METADATA
# title: Decision needs owner
# custom:
#   okf:
#     rule: decision-needs-owner
#     severity: error
deny contains finding if {
  some doc in input.documents
  doc.type == "Decision"
  not doc.fields.owner
  finding := {
    "bundle": doc.bundle,
    "path": doc.path,
    "message": "decision has no owner",
  }
}
```

## Requirements

### Requirement: Deterministic OKF knowledge projection to Rego input
The library SHALL project `ValidationContext` (`knowledge`, `graph`, and `now`) into an immutable, deterministic Rego `Value` containing sorted `documents`, `bundles`, and `links` arrays, and SHALL inject `ctx.now` into `@rego.Clock` without reading any host wall clock or performing I/O.

#### Scenario: Document metadata, headings and outbound links are projected
- **WHEN** a Rego rule evaluates against a bundle containing a `Decision` document with frontmatter fields, headings, and an outbound link
- **THEN** `input.documents` contains that document with its `bundle`, `path`, `type`, `status`, `tags`, `fields`, `headings`, `body`, and `links`

#### Scenario: Injected validation instant controls time.now_ns
- **WHEN** validation runs with a fixed `Instant` and a Rego rule calls `time.now_ns()`
- **THEN** `time.now_ns()` returns the exact nanosecond timestamp of `ctx.now` identically across all four targets

### Requirement: Embedded Rego check in YAML rule packs
WHEN a YAML rule pack defines a rule with a `rego` key (either an inline Rego source string or a mapping with `module`, optional `rule` defaulting to `"deny"`, and optional positive `budget`), the library SHALL parse and compile the Rego module once during `RulePack` parsing, SHALL reject rules that combine `rego` with another check, and SHALL evaluate the compiled rule for each selected document.

#### Scenario: Inline Rego string shorthand reports document findings
- **WHEN** a YAML rule pack rule has `select: { type: Decision }` and a `rego:` module whose `deny` rule emits a violation message for decisions without a valid semver `version` field
- **THEN** validation reports one finding with the pack rule name and severity for each matching decision whose `version` is invalid

#### Scenario: Rego check combined with another check fails parse
- **WHEN** a YAML rule pack rule specifies both `rego` and `require`
- **THEN** `RulePack` parsing raises `PackError` with `SeveralChecks` naming the rule

### Requirement: Compile-time validation of embedded Rego checks
IF an embedded `rego` check fails Rego parsing, AST lowering, compilation, or does not define its target rule name, THEN the library SHALL raise a typed `PackError` during `RulePack` parsing naming the rule, the line, and the Rego diagnostic.

#### Scenario: Syntax error in embedded Rego module
- **WHEN** a YAML rule pack contains an embedded `rego:` module with invalid Rego v1 syntax
- **THEN** `RulePack` parsing raises `PackError` with `InvalidRego` and the line of the `rego` key

#### Scenario: Missing target rule in embedded Rego module
- **WHEN** a YAML rule pack specifies `rego: { module: "package p\nhelper := 1\n", rule: "deny" }`
- **THEN** `RulePack` parsing raises `PackError` naming the missing target rule `deny`

### Requirement: Standalone Rego policy rule source via METADATA
The library SHALL provide opaque immutable `RegoPolicy` and `RegoPolicyLoad` types and a `RuleSource::RegoSource(RegoPolicyLoad)` variant that compiles a standalone `.rego` module once, discovers every exported rule from rule-scope `# METADATA` (`custom.okf.rule`, optional `severity`, `overridable`, `replaces`, `budget`, and `title`/`description`), and extracts package vocabulary keys from package-scope `# METADATA` (`custom.okf.vocabulary`).

#### Scenario: Standalone Rego policy exports rules and vocabulary
- **WHEN** a caller loads a `.rego` module with package-scope `custom.okf.vocabulary` defining `owner` and a rule-scope `# METADATA` block declaring `custom.okf.rule: decision-needs-owner` and `custom.okf.severity: error`
- **THEN** `RegoPolicy` exposes the rule `decision-needs-owner` at severity `error` and registers `owner` in its profile vocabulary

#### Scenario: Standalone Rego policy with no exported rules fails parse
- **WHEN** a caller parses a `.rego` file that has no rule annotated with `custom.okf.rule`
- **THEN** `RegoPolicy` construction raises a typed `PackError` reporting that the policy exports no OKF rules

### Requirement: Layer merge and stricter-only enforcement for Rego policies
The library SHALL merge `RuleSource::RegoSource` through `RulePlan::merge` under the same stricter-only layer rules as `RuleSource::PackSource`, supporting `replaces`, `overridable`, severity overrides, bundle scoping, and deterministic merge output.

#### Scenario: Bundle layer cannot disable a non-overridable Rego rule
- **WHEN** the policy root loads a standalone `.rego` rule without `overridable: true` and a bundle layer disables that rule
- **THEN** `RulePlan::merge` keeps the rule active and reports a `rule-override-refused` finding

#### Scenario: Rego rule replaces an inherited rule
- **WHEN** a standalone `.rego` rule declares `custom.okf.replaces: decision-needs-owner`
- **THEN** `RulePlan::merge` disables `decision-needs-owner` in lower layers and runs the replacement Rego rule

### Requirement: Structured finding conversion from Rego outputs
WHEN an embedded or standalone Rego rule returns strings, structured finding objects (`message`, optional `bundle`, `path`, `line`, `hint`), or boolean `true`, the library SHALL convert each output into an `@okf.Issue` targeting the matched document or policy origin.

#### Scenario: Structured finding object populates path, line and hint
- **WHEN** a standalone Rego rule emits `{"bundle": "docs", "path": "/decisions/0001.md", "line": 4, "message": "missing owner", "hint": "Add owner."}`
- **THEN** validation emits a finding for document `/decisions/0001.md` in bundle `docs` at line 4 with message `"missing owner"` and hint `"Add owner."`

### Requirement: Safe runtime error handling and step budgets
IF evaluating an embedded or standalone Rego rule raises `EvalError` (`BudgetExceeded`, `Conflict`, or `BuiltinFailure`), THEN the library SHALL report an error finding attributed to the pack or policy origin and SHALL continue running all remaining rules.

#### Scenario: Runaway Rego rule hits StepBudget cleanly
- **WHEN** a Rego rule exceeds its configured `StepBudget` during validation
- **THEN** validation records a finding explaining the exceeded budget on the rule origin and still reports findings from other rules
