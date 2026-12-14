# Proposal

## Why

The `Test Rego policy modules` CI job downloads 16 pinned Java JARs from Maven Central on every run with no cache and no retry logic. During PR #224 (workflow run `49350527336`, job `151871751345`), Maven Central returned HTTP 429 on the first JAR (`annotations-1.2.0.jar`) 43 seconds into the job—26 minutes before the remaining Linux jobs finished and allowed a retry—turning a transient rate limit into an hour of wasted delivery time.

## What Changes

- Add an `actions/cache@v4` step to `test-rego-wasm` in `.github/workflows/ci.yml` that caches `_build/rego-wasm/jars` keyed on `tests/rego-wasm-sdk/jars.sha256`.
- Add bounded exponential backoff with `Retry-After` header support and jitter in `tests/rego-wasm-sdk/fetch-jars.mjs` for transient HTTP (`429`, `408`, `5xx`) and network/timeout failures, while failing immediately on permanent `4xx` responses and SHA-256 checksum mismatches.
- Add deterministic Node unit tests (`tests/rego-wasm-sdk/fetch-jars.test.mjs`) covering cache hits, `429` with `Retry-After`, `5xx` and network retries, attempt exhaustion, non-retryable `4xx`, and SHA-256 verification, and run them in `scripts/rego-wasm.mbtx`.

### Out of Scope

- Replacing `tests/rego-wasm-sdk/fetch-jars.mjs` with Coursier or `scala-cli` (evaluated in `design.md`).
- Changing the pinned OPA Java SDK version or JAR list in `tests/rego-wasm-sdk/jars.sha256`.
- Adding retry logic to `moon update` in `.github/actions/setup/action.yml` or other unrelated workflows.

## Capabilities

### New Capabilities

_(None.)_

### Modified Capabilities

- `tooling/ci`: Add requirements for checksum-keyed caching of Rego Java SDK JARs in CI and bounded retry/backoff behavior for transient JAR download failures.

## Tracking

- Campaign tracking issue: [#226](https://github.com/moonrockz/mission-control/issues/226)
- Observed incident: workflow run `49350527336` (job `151871751345`) on PR #224

## Impact

- **Published modules affected:** None.
- **Files affected:** `.github/workflows/ci.yml`, `tests/rego-wasm-sdk/fetch-jars.mjs`, `tests/rego-wasm-sdk/fetch-jars.test.mjs`, `scripts/rego-wasm.mbtx`.
