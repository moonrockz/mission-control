# rego/syntax Specification

## Purpose

Parse strict Open Policy Agent (OPA) Rego v1 modules, standalone queries and `# METADATA` comment annotations into a lossless error-recovering concrete syntax tree (CST) and an immutable smart-constructed abstract syntax tree (AST), verified against the OPA `v1.23.0` oracle and compliance corpus.

```rego
package okf.decisions

# METADATA
# title: Decision needs owner
deny contains msg if {
  some doc in input.documents
  not doc.fields.owner
  msg := $"decision {doc.path} has no owner"
}
```

## Requirements

### Requirement: Strict Rego v1 lexical tokens
The lexer SHALL tokenize Rego v1 source text into UTF-16 spanned tokens that include keywords, identifiers, numbers, double-quoted strings, raw backtick strings, operators, punctuation, whitespace and line comments. The lexer SHALL treat `and` and `or` as normal identifiers in Rego v1.

#### Scenario: Standard Rego v1 tokens and trivia
- **WHEN** the caller lexes `package demo\n# note\nallow := true\n`
- **THEN** the token stream contains `package`, whitespace, `demo`, newline, comment `# note`, newline, `allow`, whitespace, `:=`, whitespace, `true` and newline with contiguous UTF-16 spans

#### Scenario: Rego v2 keywords remain identifiers in v1
- **WHEN** the caller lexes `q := or if { or := and }`
- **THEN** the lexer emits `Ident` tokens for both `or` and `and`, and emits `If` for `if`

#### Scenario: Raw backtick string and number literals
- **WHEN** the caller lexes `` `a\nb` 42 13.37 1e-5 ``
- **THEN** the lexer preserves raw backtick escapes verbatim and emits `Number` tokens with exact source slices

### Requirement: Template string lexing and parsing
WHEN the source contains a double-quoted template string (`$"..."`) or a raw template string (`` $`...` ``), the parser SHALL parse alternating literal segments and braced `{expr}` interpolation expressions, including nested strings, collections and comprehensions. The lexer SHALL treat `\{` inside a double-quoted template string as a literal `{` character.

#### Scenario: Escaped brace and primitive interpolation
- **WHEN** the caller parses `p := $"\{42} and {input.user}"`
- **THEN** the template string AST contains the literal segment `"{42} and "` followed by the interpolated reference `input.user`

#### Scenario: Nested collection and comprehension interpolation
- **WHEN** the caller parses `p := $"{[x | some x in a]} and {{42}}"`
- **THEN** the parser parses the array comprehension `[x | some x in a]` and the set literal `{42}` as template expressions without error

#### Scenario: Raw multiline template string
- **WHEN** the caller parses a backtick template string spanning two lines with `{name}`
- **THEN** the parser preserves raw newlines and backslashes in literal segments and parses `name` as an interpolated expression

### Requirement: Lossless concrete syntax tree
The library SHALL represent every parsed module and query as an immutable green concrete syntax tree (`SyntaxNode` and `SyntaxToken`) that preserves all tokens and trivia. The CST SHALL reproduce the original input text verbatim when concatenating the text of all tokens in its root.

#### Scenario: Byte-for-byte source round-trip
- **WHEN** the caller parses a Rego v1 module that contains comments, blank lines, tabs and CRLF line endings
- **THEN** `cst.to_source()` equals the exact input string

#### Scenario: Immutability of CST nodes
- **WHEN** a caller inspects children of a `SyntaxNode`
- **THEN** the library exposes only immutable values or read-only views and provides no method that mutates the tree

### Requirement: CST cursor navigation
The library SHALL provide an immutable `SyntaxCursor` over a CST root that navigates to parent, child, previous sibling and next sibling nodes and reports each node's UTF-16 `SourceSpan` and ancestor path.

#### Scenario: Parent and sibling round-trip
- **WHEN** a caller moves a cursor to a child node, moves to its next sibling, and then moves back to the previous sibling and parent
- **THEN** the cursor returns to the original node and original span

#### Scenario: Saved cursor stays fixed
- **WHEN** a caller derives a child cursor from a parent cursor
- **THEN** the parent cursor continues to point at the parent node and span

### Requirement: Error recovery in the CST
WHEN the input contains syntax errors, the parser SHALL wrap unexpected tokens in `SyntaxKind::Error` nodes, record typed syntax diagnostics with UTF-16 spans, continue parsing subsequent declarations or expressions, and preserve the full original source text in the CST.

#### Scenario: Recovery across rules
- **WHEN** the caller parses a module whose first rule has a missing closing brace and whose second rule is valid
- **THEN** the parse result contains a syntax diagnostic pointing at the first rule, a parsed CST node for the second rule, and `cst.to_source()` equals the original input

#### Scenario: Unterminated string literal
- **WHEN** the caller parses `p := "unterminated`
- **THEN** the lexer and parser record an unterminated-string diagnostic with its span and preserve the raw characters in the CST

### Requirement: Module structure and strict v1 rules
The parser SHALL parse Rego v1 modules containing a `package` declaration, zero or more `import` declarations (`import data...`, `import input...`, `import rego.v1`, optional `as` alias) and strict v1 rules: complete rules, single-expression `if` rules without braces, partial set rules (`contains`), partial object rules, general ref-head rules (`a.b[c].d := v`), functions, `default` rules and `else` chains.

#### Scenario: General ref head and single-expression if
- **WHEN** the caller parses `package test\np.q[s] := 2 if s := "s"\n`
- **THEN** the AST represents a rule with ref head `p.q[s]`, value `2`, and a single-expression body `s := "s"`

#### Scenario: Partial set rule with else chain
- **WHEN** the caller parses a module with `deny contains msg if { cond }` and a complete rule with `allow := true if { a } else := false if { b } else := false`
- **THEN** the AST represents the partial set head and the complete rule with its ordered `else` chain

#### Scenario: Default rule and function definition
- **WHEN** the caller parses `default allow := false` and `f(x, y) := z if { z := x + y }`
- **THEN** the AST represents a `Default` rule with value `false` and a `Function` rule with two parameters and return value `z`

### Requirement: Strict v1 syntax rejection
The parser SHALL reject Rego v0 rule bodies that omit `if`, Rego v0 partial set rules that omit `contains`, and reserved v1 keywords (`if`, `in`, `every`) used as unquoted variable names. The parser SHALL allow `contains` as a contextual keyword/identifier and SHALL allow keywords as dot-chained reference keys after `.`.

#### Scenario: Rule body without if is rejected
- **WHEN** the caller parses `package test\nallow { input.admin }\n`
- **THEN** the parser reports a strict Rego v1 syntax diagnostic that names the missing `if` keyword

#### Scenario: Partial set without contains is rejected
- **WHEN** the caller parses `package test\ndeny[msg] { msg := "bad" }\n`
- **THEN** the parser reports a strict Rego v1 syntax diagnostic for the v0 partial set syntax

#### Scenario: Keywords allowed after dot in references
- **WHEN** the caller parses `package test\np := obj.default.if.in.contains if { obj := input }\n`
- **THEN** the parser accepts the dot-chained reference keys without error

### Requirement: Expressions, precedence and modifiers
The parser SHALL parse Rego v1 expressions with OPA `v1.23.0` operator precedence (lowest to highest: `:=`/`=`, `in`, relations `==`/`!=`/`<`/`>`/`<=`/`>=`, `|`, `&`, `+`/`-`, `*`/`/`/`%`, prefix unary `-`), along with prefix `not`, `some` declarations (`some x, y` and `some k, v in expr`), `every` quantifiers and `with` modifiers.

#### Scenario: Operator precedence matches OPA v1.23.0
- **WHEN** the caller parses `x := a + b * c == d | e & f`
- **THEN** the AST groups `b * c` inside `a + (b * c)`, groups `e & f` inside `d | (e & f)`, and compares them with `==` under `:=`

#### Scenario: Two-variable membership outside list contexts
- **WHEN** the caller parses `k, v in obj` as an expression and `[a, b in obj]` as an array literal
- **THEN** the expression parses as a three-operand `in` (`k, v in obj`), while the array literal parses as two elements `a` and `b in obj`

#### Scenario: Every quantifier and with modifiers
- **WHEN** the caller parses `every k, v in obj { v > 0 } with input.x as 1`
- **THEN** the AST represents the `every` key-value binding, its body, and the attached `with` modifier

### Requirement: Terms, references and comprehensions
The parser SHALL parse all Rego v1 terms: `null`, `true`, `false`, numbers, strings, template strings, arrays, objects, sets (`set()` and `{a, b}`), array/object/set comprehensions, calls, parenthesized terms and references including composite base dereferences (`[1, 2][i]`, `f()[x]`).

#### Scenario: Empty set vs empty object
- **WHEN** the caller parses `a := {}` and `b := set()`
- **THEN** the AST represents `a` as an empty object literal and `b` as an empty set term

#### Scenario: Array, set and object comprehensions
- **WHEN** the caller parses `[x | some x in xs]`, `{x | some x in xs}` and `{k: v | some k, v in obj}`
- **THEN** the AST represents distinct `ArrayComprehension`, `SetComprehension` and `ObjectComprehension` terms

#### Scenario: Composite base dereference
- **WHEN** the caller parses `v := f(x).items[0].name`
- **THEN** the AST represents a reference chain whose base is the call `f(x)` followed by `.items`, `[0]` and `.name`

### Requirement: Standalone query parsing
The library SHALL parse standalone Rego v1 query text without a `package` header into both a lossless CST and an immutable `Query` AST consisting of one or more expressions separated by semicolons or newlines.

#### Scenario: Multi-expression standalone query
- **WHEN** the caller parses `x := data.test.p; x > 0` with `parse_query`
- **THEN** the library returns a lossless CST and a `Query` AST with two expressions

#### Scenario: Package header rejected in query mode
- **WHEN** the caller passes `package test` to `parse_query`
- **THEN** the parser reports a syntax diagnostic at the `package` token

### Requirement: METADATA comment annotations
WHEN a module contains `# METADATA` comment blocks, the library SHALL parse each block's YAML payload into an immutable `Annotation` value with its scope (`rule`, `document`, `package` or `subpackages`) and OPA `v1.23.0` fields (`title`, `description`, `entrypoint`, `organizations`, `authors`, `related_resources`, `schemas`, `compile`, `custom` and `labels`), inferring scope `package` before a `package` header and `rule` before a rule.

#### Scenario: Default scope inference and structured fields
- **WHEN** the caller parses a module with a `# METADATA` block before `package testing` and a second `# METADATA` block with `title`, `authors` and `custom` before rule `p`
- **THEN** the AST attaches a `Package`-scoped annotation to the package and a `Rule`-scoped annotation with parsed fields to rule `p`

#### Scenario: Malformed METADATA YAML reports typed diagnostic
- **WHEN** a `# METADATA` block contains invalid YAML or an unknown `scope` value
- **THEN** lowering reports a typed annotation diagnostic with the source span of the broken metadata block

### Requirement: Immutable smart-constructed AST
The library SHALL construct AST domain values (`Ident`, `PackagePath`, `AnnotationScope`, `SourceSpan`, `Module`, `Rule`, `Query`) through smart constructors with private fields that prevent invalid states, and SHALL raise a typed lowering error when a caller lowers a CST that contains syntax errors.

#### Scenario: Invalid domain values rejected at construction
- **WHEN** a caller constructs an `Ident` with an empty string or a `SourceSpan` whose start offset exceeds its end offset
- **THEN** the smart constructor raises a typed error that names the broken rule

#### Scenario: Lowering rejects CST with syntax errors
- **WHEN** a caller calls `lower_module` on a CST produced from malformed Rego text
- **THEN** lowering raises a typed error containing the syntax diagnostics instead of returning a partial AST

### Requirement: OPA v1.23.0 corpus syntax conformance
The test suite SHALL vendor a pinned snapshot of OPA `v1.23.0`'s v1 compliance corpus under `tests/rego-fixtures/opa-v1/`. Every strict Rego v1 module and query in that corpus SHALL parse without syntax errors and SHALL round-trip verbatim through `cst.to_source()`, while oracle-verified negative syntax fixtures SHALL fail parsing with diagnostics.

#### Scenario: Vendored OPA v1.23.0 positive corpus
- **WHEN** the acceptance suite parses every Rego v1 module and query in `tests/rego-fixtures/opa-v1/` (excluding explicitly manifested Rego v2 preview fixtures in `logic_operators/` and `negation/test-not-body*.yaml`)
- **THEN** every module and query parses with zero diagnostics, lowers to an AST without error, and satisfies `cst.to_source() == original`

#### Scenario: Oracle-verified negative syntax fixtures
- **WHEN** the acceptance suite parses each negative fixture confirmed to fail under `opa parse --compatible v1`
- **THEN** the parser reports at least one syntax diagnostic and still satisfies `cst.to_source() == original`

### Requirement: Pure multi-target library
The `pkgs/rego` library SHALL perform zero I/O, SHALL depend on no Mission Control application or `moonrockz/okf` packages, and SHALL build and pass its unit tests and property laws on `wasm`, `wasm-gc`, `js` and `native`.

#### Scenario: Four-target build and law execution
- **WHEN** the build and test runner checks `pkgs/rego` and `tests/rego-laws` on `wasm`, `wasm-gc`, `js` and `native`
- **THEN** all four targets build with `--deny-warn` and pass every unit test and property law
