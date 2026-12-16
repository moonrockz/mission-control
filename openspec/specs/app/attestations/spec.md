# app/attestations Specification

## Purpose

Provide first-class, typed, immutable, commit- and artifact-digest-bound Attestations with deterministic canonical signing, SSH signature and per-job CI verification, private local-first authoring, opt-in publication to `attest/` on `__mission-control__`, CLI commands, and a Web UI authoring and inspection surface.

## Requirements

### Requirement: Typed immutable attestation model and canonical digest
The attestation service SHALL parse and store each attestation as an immutable record with typed identifier, lowercase-normalized actor principal, authority role, target (`Commit`, `Release`, or `Artifact`), scope, disposition (`Verified`, `Waived`, `Approved`, or `Revoked`), policy context (`Pre1_0` or `Production`), rationale, `Int64String` timestamps, optional expiry, and domain-separated SHA-256 `canonical_digest` (`mc-attest-v1`) over sorted-key canonical JSON.

#### Scenario: Golden canonical digest agrees across all four targets
- **WHEN** an identical attestation body is hashed on `wasm`, `wasm-gc`, `js`, and `native`
- **THEN** all four targets compute the exact same `canonical_digest`

#### Scenario: Expiry before issuance is rejected
- **WHEN** a caller submits an attestation whose `expires_at_ms` is less than or equal to `issued_at_ms`
- **THEN** parsing fails with a typed validation error and stores no record

### Requirement: Forward-compatible unknown variant handling
WHEN an older reader decodes an attestation stream containing an unknown `AttestationSignature` or `AttestationScope` variant, the attestation service SHALL decode that record as `UnrecognizedSignature` or `UnrecognizedScope` without failing the rest of the stream and SHALL never allow an unrecognized record to satisfy any gate.

#### Scenario: Future signature variant does not break older gate readers
- **WHEN** `attest/2026` contains one valid `SshSig` attestation and one future `SigstoreV2` attestation
- **THEN** an older reader decodes the stream cleanly, evaluates the `SshSig` attestation normally, and treats the future record as failing closed for every gate

### Requirement: Cryptographic SSH signing and per-job CI verification
WHERE an attestation gates a release, channel promotion, `mooncakes.io` publish, or `Production` feature flag, the attestation service SHALL require either a valid detached SSH signature (`ssh-keygen -Y`, namespace `mission-control-attestation`) over `mc-attest-v1:<canonical_digest>` verified against `origin/main:.config/mission-control-signers`, or a `CiRunJobRef` verified by GitHub Actions API to have matching `head_sha`, workflow path, platform job name, and job `conclusion == "success"`.

#### Scenario: Forged unsigned or unknown-key attestation is rejected
- **WHEN** a writer pushes an unsigned attestation or an attestation signed by a key absent from `origin/main:.config/mission-control-signers` claiming `actor: "github:admin"`
- **THEN** verification fails closed with `UnsignedAttestationRefused` or `UntrustedSigner`

#### Scenario: Skipped CI job cannot satisfy a CiRunJobRef attestation
- **WHEN** a workflow run concluded `success` overall but its `verify-macos` job had `conclusion: "skipped"`
- **THEN** verifying a `CiRunJobRef` claiming `smoke:macos` fails closed with `CiJobNotSucceeded`

#### Scenario: Case-different GitHub login matches lowercase principal
- **WHEN** `.config/mission-control-signers` lists `github:damian` and a user supplies actor `github:Damian`
- **THEN** actor normalization lowercases the principal to `github:damian` and SSH verification succeeds consistently across platforms

### Requirement: Append-only revocation and expiry enforcement
The attestation service SHALL never mutate or delete a recorded attestation. WHEN an authorized actor revokes an attestation, the service SHALL append a `Revoked` attestation referencing the target `attestation_id`. WHEN evaluating attestations at `now_ms`, the service SHALL treat revoked or expired attestations as inactive.

#### Scenario: Revoked attestation cannot satisfy a gate
- **WHEN** attestation `att-1` is recorded as valid and a subsequent valid `Revoked(replaces: att-1)` attestation is appended
- **THEN** gate evaluation rejects `att-1` as `Revoked` while keeping both records visible in audit history

#### Scenario: Expired waiver fails closed at evaluation time
- **WHEN** a `Waived` attestation has `expires_at_ms = 2000` and evaluation runs at `now_ms = 2000`
- **THEN** evaluation marks the attestation `Expired` and refuses to satisfy the gate

### Requirement: Private path scrubbing before publication
WHEN an attestation is prepared for publication to `attest/<YYYY>` on `__mission-control__`, the attestation service SHALL reject any `evidence_refs` or fields containing local private filesystem paths so host paths never enter Git history.

#### Scenario: Local filesystem path blocked from publication
- **WHEN** a local attestation cites `/Users/damian/private/smoke.log` in `evidence_refs` and the user runs `mission-control attest publish preview`
- **THEN** the preview excludes the attestation with `PrivatePath` and writes nothing to Git

### Requirement: Unified CLI and Web UI attestation surface
The CLI (`mission-control attest`) and the Web UI SHALL invoke the same server operations to record, list, inspect, verify, revoke, and publish attestations in text and versioned JSONL formats. WHEN the Web UI requests signing, the server SHALL sign on the host after explicit digest confirmation and SHALL never expose private keys to browser memory.

#### Scenario: CLI and Web UI enforce identical verification rules
- **WHEN** a user submits an attestation with an empty rationale from the Web UI and then from `mission-control attest record`
- **THEN** both surfaces return the same typed refusal error without writing state

#### Scenario: Web UI authoring signs via host RPC without exposing keys
- **WHEN** an owner confirms an attestation digest in the Web UI and clicks sign
- **THEN** the browser sends only the confirmation command over the connection boundary, the server signs locally on the host, and no private key bytes enter browser state
