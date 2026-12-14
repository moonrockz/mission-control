# Tasks

## 1. Harden JAR downloader with bounded retry, shared deadline, and unit tests

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 1.1 Refactor `tests/rego-wasm-sdk/fetch-jars.mjs` to export pure retry/backoff/header helpers (`parseRetryAfterMs`, `computeBackoffMs`, `isRetryableStatus`) and an injectable `fetchJars` function with a shared total download deadline (`180_000` ms default), bounded exponential backoff, numeric and HTTP-date `Retry-After` handling (capped at `60_000` ms), per-request timeout bounded by remaining budget, immediate failure on non-retryable `4xx` or SHA-256 mismatch, and atomic temp-file writes. Verify with `node --test tests/rego-wasm-sdk/fetch-jars.test.mjs`.
- [ ] 1.2 Add `tests/rego-wasm-sdk/fetch-jars.test.mjs` with a deterministic fake clock covering: (a) complete valid cache hit (zero fetch calls), (b) single damaged cached file replaced while valid entries stay untouched, (c) `429` with `Retry-After: 8` (proving `8000` ms sleep rather than `1000` ms default backoff), HTTP-date `Retry-After` 8s ahead, and oversized `Retry-After: 3600` capped at `60_000` ms, (d) `5xx` and network error recovery and attempt exhaustion, (e) consecutive multi-JAR recoveries and shared total deadline exhaustion stopping before exceeding budget with a diagnostic naming the failing path, (f) immediate failure on `404` with zero retries, and (g) SHA-256 mismatch leaving no file on disk.
- [ ] 1.3 Wire `node --test tests/rego-wasm-sdk/fetch-jars.test.mjs` into the shared `Suites` branch of `scripts/rego-wasm.mbtx` so default, `node`, and `java` runs execute it exactly once (excluding `modules` and `engine`). Verify with `mise run test:rego-wasm -- node`, `mise run test:rego-wasm -- java`, and `mise run test:scripts`.

## 2. Cache Rego Java SDK JARs in CI

Tracking: [#226](https://github.com/moonrockz/mission-control/issues/226)

- [ ] 2.1 Add an `actions/cache@v4` step for `_build/rego-wasm/jars` keyed on `rego-java-jars-v1-${{ hashFiles('tests/rego-wasm-sdk/jars.sha256') }}` **before** `Run the policy modules in the OPA SDKs` in `test-rego-wasm` of `.github/workflows/ci.yml`. Verify step ordering, path, and hash expression directly, run `mise run lint` and `mise run validate:factory`, and verify cold save + warm restore with zero JAR downloads in CI on the final PR.

## Workflow follow-up

- Follow AGENTS.md for code review, squash wave gate, Strict gate, archive wave, and final pull request.
