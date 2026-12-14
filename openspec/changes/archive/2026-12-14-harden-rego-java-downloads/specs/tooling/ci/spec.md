# Spec Delta

## ADDED Requirements

### Requirement: Rego Java SDK dependency caching
WHEN the CI workflow runs `test-rego-wasm`, the CI workflow SHALL restore and save `_build/rego-wasm/jars` before running `mise run test:rego-wasm`, using a versioned cache key derived from the hash of `tests/rego-wasm-sdk/jars.sha256` so that a complete, checksum-valid cache reuses local JARs without requesting Maven Central.

#### Scenario: Complete valid cache hit in test-rego-wasm
- **WHEN** `test-rego-wasm` restores a complete, checksum-valid `_build/rego-wasm/jars` directory for an unchanged `tests/rego-wasm-sdk/jars.sha256`
- **THEN** `fetch-jars.mjs` verifies all 16 local SHA-256 digests and issues zero HTTP requests

#### Scenario: Damaged or missing cached entry recovers cleanly
- **WHEN** `_build/rego-wasm/jars` contains 15 valid JARs and 1 missing or checksum-mismatched JAR
- **THEN** `fetch-jars.mjs` downloads and verifies only the missing or damaged JAR and leaves the other 15 untouched

#### Scenario: Lockfile update invalidates cache
- **WHEN** a contributor updates a JAR version or checksum in `tests/rego-wasm-sdk/jars.sha256`
- **THEN** the cache key hash changes and `fetch-jars.mjs` downloads and verifies the updated JARs

### Requirement: Bounded retry for Rego Java SDK downloads
IF a pinned JAR download in `tests/rego-wasm-sdk/fetch-jars.mjs` receives HTTP `429`, HTTP `408`, HTTP `5xx`, or a transient network error, THEN the downloader SHALL retry with bounded exponential backoff honoring any `Retry-After` header within a shared total download deadline. IF a download receives a non-retryable `4xx` status, fails SHA-256 verification, or exhausts the attempt or deadline budget, THEN the downloader SHALL fail immediately and SHALL NOT write an invalid file to disk.

#### Scenario: Transient HTTP 429 honors Retry-After above default backoff
- **WHEN** Maven Central responds with HTTP `429` and `Retry-After: 8` on the first attempt and HTTP `200` with valid bytes on the second attempt
- **THEN** `fetch-jars.mjs` sleeps `8000` ms (rather than the `1000` ms initial exponential delay), retries the request, verifies the SHA-256 digest, and writes the JAR

#### Scenario: Shared total download deadline prevents job timeout
- **WHEN** repeated `429` or `503` responses with large `Retry-After` headers across one or more JARs would exceed the shared download deadline
- **THEN** `fetch-jars.mjs` stops before exceeding the deadline without starting another sleep or request and exits non-zero naming the failing JAR path and budget exhaustion

#### Scenario: Permanent 404 fails immediately without retry
- **WHEN** the server returns HTTP `404` for a JAR path
- **THEN** `fetch-jars.mjs` makes no second attempt and exits non-zero immediately

#### Scenario: Checksum mismatch leaves no corrupted file on disk
- **WHEN** the server returns HTTP `200` with bytes whose SHA-256 digest does not match `tests/rego-wasm-sdk/jars.sha256`
- **THEN** `fetch-jars.mjs` fails immediately without retrying and writes no JAR file to `_build/rego-wasm/jars`
