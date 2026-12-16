# Design

## Context

The private loopback Account review already verifies a credential, holds it behind a client-bound handle and retires it on cancellation. A completed link has consumed its handle.

## Goals / Non-Goals

**Goals** Give Sam independent list evidence while keeping the original work selected.

**Non-goals** Proving access to a particular item, changing permissions, storing evidence or using the host login.

## Decisions

### GH-1. Consume a fresh verified review

Sam chooses a linked login, a repository and two lists. Verify via the protected token field, device approval or saved credential. Show the verified subject and selection before the final check. Bind the numeric subject, repository, exact selection and method to a dedicated read-only phase before device polling or review. Accept a fieldless confirmation once. Reject link writes, replacement fields and replay. Reject CLI proofs. Reverify the subject, account and link revision and check liveness, subject revision and saved entry around each request and before returning. Cancel or return without writing setup.

### GH-2. Isolate the lists

Send separate bounded GitHub [GraphQL repository queries](https://docs.github.com/en/graphql/reference/repos) with fixed fields, variables and rename following disabled. Request the relevant feature flag, visibility, name and first node ID. Discard the ID. Distinguish public successes, disabled features and failures. Keep all three rows in the initiating view only.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A slow or failed list hides another result | Allow four seconds per list after credential retrieval and verification inside the 30 second client deadline. Treat throttling headers on forbidden replies as operational failures. |
| Hidden repository disclosure | Collapse missing and denied into unconfirmed. Never relay raw errors. |
| Old evidence survives navigation | Retire the handle and ignore stale epochs. |
