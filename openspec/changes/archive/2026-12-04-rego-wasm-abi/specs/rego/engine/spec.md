# Spec Delta

## MODIFIED Requirements

### Requirement: Pure four-target publication
The `moonrockz/rego` module SHALL perform zero I/O across all packages except the package that holds the imports and exports of the policy module, SHALL pass all unit tests and property laws of the other packages on `wasm`, `wasm-gc`, `js` and `native`, and SHALL be listed in `publish_list` in both `scripts/publish.mbtx` and `scripts/release.mbtx`.

#### Scenario: Publish list consistency and four-target green check
- **WHEN** the test runner executes `mise run check` and `moonx scripts/test-scripts.mbtx`
- **THEN** `publish_list` matches between `scripts/publish.mbtx` and `scripts/release.mbtx`, and all four targets pass every test and build

#### Scenario: Package of the policy module
- **WHEN** the test runner builds the package that holds the imports and exports of the policy module
- **THEN** it builds for `wasm-gc` only, and its `moon.pkg` file gives the reason
