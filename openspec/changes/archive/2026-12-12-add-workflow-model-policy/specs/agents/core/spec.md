# Spec Delta

## MODIFIED Requirements

### Requirement: Validated agent domain identifiers and wrappers
The agent core SHALL validate `ProviderId` (non-empty lowercase ASCII letters, digits, and hyphens up to 64 characters), `ModelFamily`, `ModelVersion`, `SessionId`, `TurnId`, `ClientRequestId`, `TurnOwner`, `WorktreeBinding`, and `ExternalSessionHandle` through smart constructors, and SHALL reject empty or malformed inputs with typed errors.

#### Scenario: Valid provider identifier parses cleanly
- **WHEN** a caller constructs `ProviderId("claude")` or `ProviderId("github-copilot")`
- **THEN** construction succeeds and preserves the canonical identifier text

#### Scenario: Invalid provider identifier fails with a typed error
- **WHEN** a caller constructs `ProviderId("")` or `ProviderId("Claude Code!")`
- **THEN** construction raises a typed validation error

#### Scenario: Valid model family and version parse cleanly
- **WHEN** a caller constructs `ModelFamily("claude")` and `ModelVersion("4.6")`
- **THEN** construction succeeds and preserves the canonical family and version text

#### Scenario: Invalid model family or version fails with a typed error
- **WHEN** a caller constructs `ModelFamily("Claude Sonnet")` or `ModelVersion(" 4.6 ")`
- **THEN** construction raises a typed validation error

## ADDED Requirements

### Requirement: Structured model descriptor with raw identifier fallback
The agent core SHALL provide an immutable `ModelDescriptor` carrying `provider : ProviderId`, optional `family : ModelFamily?`, optional `version : ModelVersion?`, and `id : ModelName`. WHEN a custom or uncataloged model has only a provider and raw model identifier, the agent core SHALL construct a valid descriptor with `family = None` and `version = None` without synthesizing unverified metadata.

#### Scenario: Cataloged model carries structured provider, family, version, and identifier
- **WHEN** a trusted catalog constructs a `ModelDescriptor` with provider `claude`, family `claude`, version `4.6`, and identifier `claude-sonnet-4.6`
- **THEN** the descriptor exposes all four immutable fields and preserves equality across JSON round-trips

#### Scenario: Uncataloged custom model falls back to raw identifier
- **WHEN** a caller constructs a `ModelDescriptor` from provider `custom-local` and raw model identifier `my-finetuned-v1` without family or version metadata
- **THEN** construction succeeds with `family = None` and `version = None`, preserving `provider` and `id`
