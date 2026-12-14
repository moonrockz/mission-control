# app/trigger-authorization Specification

## Purpose

Let the owner delegate specific work while keeping final authority over what each person, agent or service can do.

## Requirements

### Requirement: Independent rights
The server SHALL require current permission for each operation on its exact resource, including inspection, editing, adoption, evaluation, delegation, approval, audit access, pause and resume. The server SHALL apply explicit inheritance only and distinguish the actor from the grantor.

#### Scenario: Editor cannot adopt
- **WHEN** an editor with no activation right selects a live run
- **THEN** the server refuses adoption even if the editor wrote the rule

#### Scenario: Separate grants
- **WHEN** a worker can open issues in one project and read runs in another
- **THEN** the worker cannot use those grants together to open an issue in the second project

#### Scenario: File event
- **WHEN** a worker can observe a folder but cannot send its contents to an agent
- **THEN** the server refuses the transfer before the agent receives data

### Requirement: Owner scope for grants
The server SHALL permit only the verified owner with delegation rights to issue a grant within the owner's permitted operations, resources and validity period. The server SHALL refuse further delegation by a recipient.

#### Scenario: Limited grant
- **WHEN** an authorized owner grants a worker permission to run a budget review for one project until Friday within the owner's authority
- **THEN** that grant can take effect and a grant for a project outside that authority is refused

#### Scenario: No delegation by a recipient
- **WHEN** a worker that can request a review tries to grant that right to another worker
- **THEN** the server refuses to issue the grant

### Requirement: Execution policy
The server SHALL apply `automatic`, `notify`, `approval_required` or `prohibited` under owner limits. The server SHALL require a current scoped pre-authorization or a matching one-use approval for restricted work. The server SHALL enforce prohibitions and stricter local restrictions even with an approval.

#### Scenario: One exception
- **WHEN** an owner permits a specific quality rule to open issues in one repository
- **THEN** an unrelated rule still needs approval and neither rule can run an undeclared command

#### Scenario: Notification
- **WHEN** a permitted read-only review uses notify
- **THEN** the review starts and the owner receives a notice without a pending approval

#### Scenario: No exception
- **WHEN** a workspace requests automatic writes against an owner restriction
- **THEN** the server retains the owner restriction

### Requirement: Exact approval and current authority
WHEN an action reaches dispatch, the server SHALL verify the actor, current grants, policy, run, revision, operation, target, input digest and validity of any approval. The server SHALL execute only on explicit allow and refuse stale, rejected, expired, revoked or already consumed approvals.

#### Scenario: Revoke and restart
- **WHEN** a user grants permission, queues work, revokes it and restarts a worker on an old workflow
- **THEN** the worker records refusal before any protected effect

#### Scenario: Changed payload
- **WHEN** an approved issue body changes before dispatch
- **THEN** the earlier approval cannot authorize the new body

#### Scenario: Unavailable authority
- **WHEN** a worker cannot read the current grants
- **THEN** the result is indeterminate and the worker does no protected work

#### Scenario: Two decisions
- **WHEN** different clients decide the same pending request concurrently
- **THEN** only the first valid decision changes its state

### Requirement: Action audit
The server SHALL keep ordered records outside Git for trigger decisions, grants, revocations, approvals, rejections, control changes, attempts and outcomes. The server SHALL record time, run, operation, revision, actor, available grantor and grant references, policy revision and safe reasons without credentials, raw claims or file contents.

#### Scenario: Evidence unavailable
- **WHEN** the server cannot persist the required decision record
- **THEN** the action stays blocked and the server reports the problem

#### Scenario: Denied operation
- **WHEN** the owner inspects a denied attempt
- **THEN** the entry identifies the reason and the target by authorized reference without disclosing protected data
