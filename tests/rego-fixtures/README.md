# Rego Fixtures

This directory holds reference fixtures for `moonrockz/rego` syntax and engine conformance tests.

## Upstream OPA v1.23.0 Corpus (`opa-v1/`)

- **Source:** `https://github.com/open-policy-agent/opa`
- **Tag:** `v1.23.0`
- **Commit:** `7c0ba9de299900febb624e46c8255fdf97847b12`
- **Path:** `v1/test/cases/testdata/v1/`
- **License:** Apache-2.0 (same license as Mission Control)

### Strict Rego v1 Exclusion Manifest

Upstream files that intentionally test Rego v2 preview syntax (`import rego.v2` or `import future.keywords.{and,or,not}`) are excluded from strict Rego v1 conformance:

- `logic_operators/` — tests Rego v2 preview logical operators (`and` / `or`).
- `negation/test-not-body.yaml` and `negation/test-not-body-rego-v2.yaml` — test Rego v2 preview negated braced bodies (`not { ... }`).

All other directories and files in `opa-v1/` (1,185 YAML files) are parsed in full by `tests/rego-acceptance`.

## Negative Syntax Fixtures (`negative/`)

Each `.rego` file under `negative/` is verified to fail under `opa parse --compatible v1` via `mise run rego:oracle -- verify-negative`.
