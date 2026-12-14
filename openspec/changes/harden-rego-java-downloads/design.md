# Design

## Context

`scripts/rego-wasm.mbtx` invokes `node tests/rego-wasm-sdk/fetch-jars.mjs` before compiling and running `JavaSdk.java`. `tests/rego-wasm-sdk/jars.sha256` pins 16 exact Maven Central JAR paths and their SHA-256 digests (`opa-java-wasm 2.1.1` and its runtime dependencies). `fetch-jars.mjs` already checks `existsSync(file) && sha256(readFileSync(file)) === checksum` before downloading, so it safely skips already-cached valid files. However, `.github/workflows/ci.yml` does not cache `_build/rego-wasm/jars`, and `fetch-jars.mjs` executes a single bare `fetch()` with no timeout, no retry, no shared deadline, and no `Retry-After` handling.

## Goals / Non-Goals

**Goals:**
- Eliminate Maven Central network traffic on warm, checksum-valid CI runs of `test-rego-wasm`.
- Recover automatically in-job from transient HTTP `429` / `408` / `5xx` and network errors within a bounded shared deadline that always leaves headroom inside the 20-minute `test-rego-wasm` timeout.
- Keep SHA-256 integrity checks strict and deterministic across Linux, macOS, and Windows (x64 and ARM64).

**Non-Goals:**
- Introducing a JVM/Scala dependency resolver into `test:rego-wasm`.
- Caching `bun` packages or changing non-Rego workflows.

## Decisions

### REG-1. Keep `fetch-jars.mjs` + versioned checksum-keyed `actions/cache@v4` instead of Coursier

We evaluated using Scala's Coursier (`cs` / `scala-cli`) for fetching the 16 JARs.

- **Observed constraints:**
  - `tests/rego-wasm-sdk/jars.sha256` already pins the exact 16 JAR URLs and SHA-256 digests; no POM graph resolution is required.
  - `[tasks."test:rego-wasm"].tools` in `.config/mise/config.toml` pins only `binaryen` and `java` (plus workspace `node`), not `scala-cli` or `coursier`. Adding Coursier to `test:rego-wasm` would add a new cross-platform tool requirement across all six developer OS/arch pairs (including Windows ARM64, per `CODING_STANDARDS.md` section 6) for local runs.
  - On a complete, valid CI cache hit, `fetch-jars.mjs` hashes 16 local files in Node.js with zero network requests and zero JVM/CLI startup overhead while enforcing exact SHA-256 verification.
  - On a cold miss, Coursier still downloads from `repo1.maven.org/maven2` and would still face Maven Central rate limits, whereas `fetch-jars.mjs` gives explicit, unit-testable `Retry-After`, exponential backoff, and total-deadline control with zero external dependencies.
- **Decision:** Keep `fetch-jars.mjs` and place an `actions/cache@v4` step in `.github/workflows/ci.yml` (`test-rego-wasm`) **before** `Run the policy modules in the OPA SDKs`, caching `_build/rego-wasm/jars` under key `rego-java-jars-v1-${{ hashFiles('tests/rego-wasm-sdk/jars.sha256') }}` (platform-independent, because JAR bytes are identical across OSes; the `v1` prefix allows explicit manual invalidation if an immutable GitHub Actions cache entry ever becomes damaged).

### REG-2. Bounded exponential backoff with `Retry-After`, shared total deadline, and atomic writes

- **Retry and deadline policy:**
  - Shared total download deadline across all 16 JARs: `180_000` ms (3 minutes), leaving at least 17 minutes of the 20-minute `test-rego-wasm` job timeout for compilation, npm tests, and Java SDK tests.
  - Maximum attempts per JAR: `5` (1 initial + 4 retries).
  - Per-request timeout: `min(30_000, remainingBudgetMs)` ms via `AbortSignal.timeout(...)`. If `remainingBudgetMs <= 0`, abort immediately with a clear deadline-exhaustion diagnostic naming the JAR path.
  - Retryable conditions: HTTP `408`, `429`, `500..599`, or thrown network/timeout errors (`fetch` rejection or body read failure).
  - Non-retryable conditions: other `4xx` responses (e.g. `400`, `401`, `403`, `404`) and SHA-256 checksum mismatches fail immediately without retrying.
  - Backoff schedule: base delay `1_000 * 2^(attempt - 1)` ms (`1s, 2s, 4s, 8s`) capped at `30_000` ms, with `+0..25%` jitter (`base + Math.floor(base * 0.25 * random())`). When a `Retry-After` header is present (integer seconds or HTTP-date), honor `min(60_000, max(retryAfterMs, computedDelayMs))`.
  - Deadline check before sleeping: if the required retry sleep equals or exceeds `remainingBudgetMs` (leaving no time for the retry request itself), fail immediately without sleeping and report the JAR path, last status/error, and exhausted download budget.
  - Keep downloads sequential (not parallel bursts) so cold misses do not trigger Maven Central burst rate limits.
  - Verify SHA-256 in memory, write to a temporary file in `_build/rego-wasm/jars`, and rename into place (removing the temporary file on error) so an interrupted write never leaves a partial JAR.
- **Testability and invocation coverage:**
  - Export `parseRetryAfterMs`, `computeBackoffMs`, `isRetryableStatus`, and `fetchJars` (accepting injectable `fetchImpl`, `sleepImpl`, `randomImpl`, `nowImpl`, `maxAttempts`, `requestTimeoutMs`, `totalBudgetMs`, and `maxRetryAfterMs`) while keeping CLI execution guarded by entry-point check.
  - Add `tests/rego-wasm-sdk/fetch-jars.test.mjs` using `node:test` with a deterministic fake clock (`nowImpl` + `sleepImpl`).
  - Run `node --test tests/rego-wasm-sdk/fetch-jars.test.mjs` **once** in the shared `Suites` branch of `scripts/rego-wasm.mbtx` before suite dispatch so default, `node`, and `java` runs all execute it exactly once. (`modules` and `engine <file>` modes do not run the Java downloader and intentionally skip it.)

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Sustained Maven Central outage or repeated `Retry-After: 60` across multiple JARs | Shared `180_000` ms total download deadline caps worst-case wait at 3 minutes across all 16 JARs and exits with a clear diagnostic well before the 20-minute CI timeout; warm CI runs skip downloads entirely via `actions/cache@v4`. |
| Damaged immutable cache entry in GitHub Actions | `fetch-jars.mjs` always verifies SHA-256 of every cached file before skipping and re-downloads any mismatched entry; bumping the `v1` cache key prefix invalidates a persistently damaged cache entry. |
| Oversized `Retry-After` header from upstream (e.g. `3600` s) | Cap parsed `Retry-After` at `60_000` ms and refuse sleeps that exceed the remaining shared download deadline. |
