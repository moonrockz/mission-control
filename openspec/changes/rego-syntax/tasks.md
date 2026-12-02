# Tasks

## 1. Module scaffold and OPA v1.23.0 oracle setup

- [x] 1.1 Create `pkgs/rego` (`moonrockz/rego`, version matching root `moon.mod`) with `syntax/`, `ast/` and root packages, add `"./pkgs/rego"` to `moon.work` (keeping it out of `publish_list`), and verify `mise run validate` and `moon check --deny-warn` pass on all four targets (`wasm`, `wasm-gc`, `js`, `native`).
- [x] 1.2 Pin `opa` `1.23.0` in `.config/mise/config.toml` and write `scripts/rego-oracle.mbtx` (with its mise task) to check grammar snippets against `opa parse --rego-version 1` and sync/verify the vendored corpus; verify `mise exec -- opa version` prints `1.23.0` and `moonx scripts/test-scripts.mbtx` passes.
- [x] 1.3 Vendor OPA `v1.23.0`'s `v1/test/cases/testdata/v1/` YAML corpus under `tests/rego-fixtures/opa-v1/` with `tests/rego-fixtures/README.md` naming the upstream tag, commit SHA, Apache-2.0 license and the `logic_operators/` v2-preview exclusion manifest, plus oracle-verified negative Rego v1 parse fixtures under `tests/rego-fixtures/negative/`; verify every negative fixture fails under `opa parse --rego-version 1`.

## 2. UTF-16 spans and strict Rego v1 lexer

- [x] 2.1 Implement smart-constructed `TextPosition`, `SourceSpan`, `TokenKind`, `SyntaxToken` and `LexDiagnostic` in `pkgs/rego/syntax` with private fields, verifying boundary conditions (invalid positions, inverted spans) in unit tests on all four targets.
- [x] 2.2 Implement the Rego v1 lexer covering keywords (keeping `and`/`or` as `Ident`), identifiers, numbers, double-quoted strings, raw backtick strings, operators, punctuation, whitespace, newlines, comments, and the nested template-string mode stack (`$"..."`, `` $`...` ``, escaped `\{`, nested `{expr}`), with recovery via `Illegal` tokens; verify unit tests cover every token kind, escape edge case and contiguous UTF-16 span round-trip.

## 3. Lossless green CST and SyntaxCursor

- [x] 3.1 Implement immutable `SyntaxKind`, `SyntaxElement`, `SyntaxNode` (with `to_source()`), `SyntaxDiagnostic`, `ParseResult`, and the event-driven CST tree builder in `pkgs/rego/syntax`; verify unit tests confirm immutability and exact `to_source()` reconstruction.
- [x] 3.2 Implement immutable `SyntaxCursor` (`parent`, `first_child`, `last_child`, `next_sibling`, `prev_sibling`, `node`, `span`, ancestor path) in `pkgs/rego/syntax`; verify cursor navigation and immutability in unit tests on all four targets.

## 4. Recursive descent + Pratt Rego v1 parser and recovery

- [x] 4.1 Implement the Pratt expression and term parser in `pkgs/rego/syntax` matching OPA `v1.23.0` precedence (`:=`/`=`, `in` with list-context `k, v in` guard, relations, `|`, `&`, `+`/`-`, `*`/`/`/`%`, unary `-`), postfix refs (including dot-chained keywords and composite bases), collections, `set()`, comprehensions, template strings, `not`, `some`, `every` and `with` modifiers; verify unit tests cover every precedence level and term form.
- [x] 4.2 Implement the module and standalone query parsers (`parse_module_cst`, `parse_query_cst`) covering `package`, `import` (with `as`), complete rules, single-expression `if` bodies, partial set (`contains`), partial object, general ref heads, functions, `default`, `else` chains, strict-v1 rejection diagnostics (missing `if` or `contains`, reserved keywords as variables), and `SyntaxKind::Error` recovery across broken rules; verify unit tests confirm recovery and lossless `to_source()` on both valid and malformed inputs.

## 5. Immutable smart-constructed AST and `# METADATA` annotations

- [ ] 5.1 Implement immutable smart-constructed AST domain types (`Ident`, `PackagePath`, `NumberLiteral`, `Import`, `Rule`, `RuleHead`, `RuleBody`, `ElseBranch`, `Expr`, `Term`, `Ref`, `RefSegment`, `Comprehension`, `TemplateString`, `SomeDecl`, `Every`, `WithModifier`, `Module`, `Query`) and typed `LowerError` in `pkgs/rego/ast`, verifying every smart constructor's boundary rules in unit tests.
- [ ] 5.2 Implement `# METADATA` comment block extraction and YAML parsing (`Annotation`, `AnnotationScope`, default scope inference for `package` and `rule`, standard OPA `v1.23.0` fields including author and related-resource shorthand, and typed `AnnotationError` on invalid YAML or unknown scope) in `pkgs/rego/ast`; verify unit tests cover all four scopes, custom fields and malformed blocks.
- [ ] 5.3 Implement CST-to-AST lowering (`lower_module`, `lower_query`) and the root `moonrockz/rego` facade (`parse_module`, `parse_query`, `parse_module_cst`, `parse_query_cst`), write `pkgs/rego/README.md` with `mbt check` examples, and verify all unit tests and doctests pass on all four targets.

## 6. OPA v1.23.0 corpus conformance, acceptance suite and property laws

- [ ] 6.1 Create `tests/rego-acceptance/` (`supported_targets = "js+native"`) with Moonspec Gherkin scenarios covering strict Rego v1 modules, template strings, `# METADATA` annotations, standalone queries, strict v1 rejections, CST error recovery, and full corpus conformance parsing every strict v1 module and query in `tests/rego-fixtures/opa-v1/` (checking zero diagnostics, AST lowering, and `cst.to_source() == original`) plus all negative fixtures; verify `moon test tests/rego-acceptance` passes on `js` and `native`.
- [ ] 6.2 Create `tests/rego-laws/` (all four targets) with QuickCheck property tests (explicit seeds, case counts, size limits and validity-preserving shrinkers) verifying lossless CST round-trip, token span contiguity and containment, cursor navigation round-trip, and deterministic parsing/lowering; verify `moon test tests/rego-laws` passes on `wasm`, `wasm-gc`, `js` and `native`.
- [ ] 6.3 Update `tests/README.md` to document `rego-acceptance`, `rego-laws` and `rego-fixtures`, and run `mise run check` and `openspec validate --all --strict` to confirm every workspace target, lint, format, script test and spec check passes cleanly.

## Workflow follow-up

- Run the `code-review` skill against the implementation diff before opening a pull request.
- Archive the `rego-syntax` change with `openspec-archive-change` after review and merge requirements are satisfied.
