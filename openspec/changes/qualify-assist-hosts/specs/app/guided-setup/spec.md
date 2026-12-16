# Spec Delta

## ADDED Requirements

### Requirement: Qualify the local assistance host

WHEN a person requests setup or issue assistance in the web UI or interactive CLI, the system SHALL permit a qualifying native provider on Windows, WSL, macOS and Linux only after it verifies trusted policy, source isolation, disabled tools, disabled discovery and disabled session storage.

#### Scenario: Isolated native request
- **WHEN** the person confirms selected synthetic sources on an eligible host
- **THEN** only the reviewed data goes to the local provider and each accepted suggestion stays in the draft until saved

#### Scenario: Uncertain policy
- **WHEN** the provider is in WSL and the host policy cannot be checked or native Windows has a managed policy
- **THEN** the client explains why assistance is unavailable and keeps manual edits without making a provider request

#### Scenario: Interrupted turn
- **WHEN** the person cancels or the provider times out or fails
- **THEN** the client keeps the draft, ignores late results and offers manual editing without retry or fallback

#### Scenario: No environment markers
- **WHEN** a Linux process has no WSL environment variables or interop registration
- **THEN** the host check uses independent kernel evidence and refuses an unknown host before any provider launch
