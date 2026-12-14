# Design

## Context

Mission Control profiles change presentation. They cannot prove an owner's identity. Moon-Lander proposes a shared decision function in its add-authorization design, JOB-1. See the [proposal](proposal.md) and [requirements](specs/app/trigger-authorization/spec.md).

## Goals / Non-Goals

**Goals**

Bind a decision to a verified person, service or agent, a named operation and the actual resource. An owner approval is a decision on one request. Pre-authorization is a revocable grant with a limited scope.

**Non-Goals**

Mission Control does not infer authority from a local display name, a workspace file or a running workflow. This change excludes new authentication protocols.

## Decisions

### AUT-1. Establish the integration boundary

Use the proposed `moonrockz/moon-lander-core/authorization` package for grants, entitlement implications, resource inheritance and evidence. The proposal is pending approval. Before integration, record the upstream merge and released package version on [#118](https://github.com/moonrockz/mission-control/issues/118). Resolve the dependency graph and run the JOB-1 consumer cases with that release. A local copy of its decision logic would create two policies to maintain.

Use the trusted host identity provider for the local owner and verified service identities for workers. Bind the configured owner to a host-verified subject under an owner-controlled policy outside workspace overrides. Install no implicit grants for profiles, Git names, sign-in alone or a shared browser link. If the host cannot verify a caller for an operation, make it unavailable. Use explicit operation rights for inspect, edit, adopt, evaluate, delegate, approve, respond, read audit, pause, resume, observe, disclose and each effect. Check project, run, trigger and destination independently where necessary.

### AUT-2. Check the worker again

An owner grants the budget-review worker permission to request a read-only verdict in this project. The grant bounds the role, allowed parameters, target, trigger revision and validity. Only the verified owner with the delegation right can issue or extend a grant. Limit it to the owner's allowed operations, resources and validity. Recheck the owner's authority at use. Recipients cannot delegate. A grant must cover the complete request. Restrict it further by owner policy, workflow, model policy and workspace limits. A content or scope change invalidates a one-use approval. A new trigger revision must match a current grant.

Default trusted read-only checks, local items and budget-limited read-only delivery verdicts to automatic. Notify the owner about other permitted read-only reviews. Require approval for issue creation and workspace writes unless the owner issued an exact exception. Explicit prohibitions, undeclared commands and unapproved roots cannot be overridden. Check a folder permit before observation and a separate right before disclosing content.

### AUT-3. Decide at the point of use

The [dispatch sequence](#dispatch-sequence) covers a queued check after restart. Load current authority at the serialized start boundary. Bind authorization to the current policy revision, recheck it on change and consume a matching approval once with the start record. An unavailable decision prevents the effect. A grant to start work does not authorize later independent effects.

#### Dispatch sequence

```mermaid
sequenceDiagram
    participant W as Worker
    participant H as Host
    participant D as Decision function
    participant L as Run history
    W->>H: Resolve actor and current grants
    H->>D: Actor, operation, resource, grants, time
    D-->>H: Outcome and evidence
    H->>L: Persist decision and conditional start
    L-->>W: Confirm start or refuse
```

Record safe opaque references for actor, grantor, grant, operation, resource, policy version and reason. Keep denial distinct from unavailable authority. Restrict evidence to authorized readers. Store approval, rejection, grant and revocation history outside Git and derive pending items from it.

### TST-1. Verification choice

Use scope and grant laws plus the released JOB-1 fixture. A local proof of a second evaluator would say nothing about the installed provider or dispatch-time revocation.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The upstream package or a trusted host identity may be absent. | Block production effects. Keep deterministic test providers confined to tests. Show why authorization is unavailable. |

## Migration Plan

Enable the adapter only after the consumer checks pass. Disable dispatch before rollback and retain grants, revocations and audit records without treating cached decisions as authority.
