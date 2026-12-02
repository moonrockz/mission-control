# Rego Fixtures

This directory holds reference fixtures for `moonrockz/rego` syntax and engine conformance tests.

## Upstream OPA v1.23.0 Corpus (`opa-v1/`)

- **Source:** `https://github.com/open-policy-agent/opa`
- **Tag:** `v1.23.0`
- **Commit:** `7c0ba9de299900febb624e46c8255fdf97847b12`
- **Path:** `v1/test/cases/testdata/v1/`
- **License:** Apache-2.0 (same license as Mission Control)

### Strict Rego v1 Exclusion Manifest

Only one upstream directory is excluded from strict Rego v1 conformance:

- `logic_operators/` — tests Rego v2 preview logical operators (`and` / `or` via `import rego.v2` or `import future.keywords.and` / `or`), which are outside strict Rego v1.

All other directories in `opa-v1/` are parsed in full by `tests/rego-acceptance`.

## Negative Syntax Fixtures (`negative/`)

Each `.rego` file under `negative/` is verified to fail under `opa parse --rego-version 1` via `mise run rego:oracle -- verify-negative`.
