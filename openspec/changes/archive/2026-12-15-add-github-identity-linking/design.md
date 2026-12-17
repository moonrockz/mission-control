# Design

## Context

Sam uses a personal instance. Today `App::guided_setup` calls `gh` for verification and again when Sam saves. The server reads versions 1 and 2 of `setup.json`. It reads the current data again under the configuration write lock. The existing Account menu and CLI share these records. See the [proposal](proposal.md) and [account requirements](specs/app/account/spec.md).

## Goals / Non-Goals

Keep Sam's local access when GitHub or a credential store is unavailable. Bind each review to one user action and one instance. Keep external verification separate from the local login and from repository operations. This wave adds no shared sessions or permission grants.

## Decisions

### ACC-1. Keep one Account on this instance

The current dictionary calls Account a personal view. Refine it to the record of access to one instance. Keep Account as the name on the menu. Sam's Account can exist before Sam selects an Individual. An Individual is a person in the directory. A verified external identity uses the provider and stable subject. A Principal is the actor that Moon-Lander evaluates. Keep the current local actor. Neither GitHub verification nor a persona selects a different Principal.

Give the Account an opaque instance-local ID on its first durable save. For GitHub use the pair of github.com and the positive numeric user ID in canonical decimal form. Treat the login as a label. Sam can link two GitHub IDs to one Individual. A second instance makes its own link decision. Do not use a login, email, Git configuration or a display profile as a key.

### GH-1. Let Sam choose a verification method

Show device authorization first in Account and CLI setup. Use the public client ID of the [Mission Control app](https://github.com/apps/moonrockz-mission-control) on github.com. The owner enabled Device Flow. No app private key or client secret is needed. Use the [GitHub device flow](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app#using-the-device-flow-to-generate-a-user-access-token) through a published Moon-Lander client. Keep the device code on the server. Show the short user code, the fixed GitHub verification address and remaining time only to Sam. Never open a URL from an unchecked response. Honor pending approval and add five seconds to the interval on each slow-down reply. Bound each call by the remaining lifetime. Stop on refusal or expiry.

Sam can also enter a PAT in a masked field or a terminal with echo off. Refuse input if the terminal cannot hide it. Clear the field on submission or exit. Keep the input outside saved form state, command arguments, general setup requests and trace output. Offer the current `gh` method separately. Keep its fixed command and refusal of automation overrides. Never import a token from `gh`.

Use [the authenticated user](https://docs.github.com/en/rest/users/users#get-the-authenticated-user) for each check. For device and PAT use a fixed HTTPS destination and reject redirects. Accept only a valid user ID and login. The current `gh` query returns ID text. For REST, read the original JSON integer exactly and convert it to canonical decimal text before the shared check. Require 1 to 20 digits with no leading zero and reject duplicates, decimal fractions and exponents. Never round through a floating point value. For example, `{"id":9007199254740993,"login":"sam"}` must give `9007199254740993` on every target. Discard extra fields and raw errors. Do not request repository data or use GitHub credentials as a Mission Control login.

### SRV-1. Give the initiating client one review

Use a dedicated local operation for start, status, target review, confirmation and cancellation. Ordinary setup reports can show saved links only. Validate the loopback host and site. Require the browser's session cookie and matching view key or the CLI program credential. Bind the operation to the instance, authenticated client context and a fresh private handle held in memory by the initiating view or CLI. Refuse tool tokens. Enforce these checks before reading a PAT. Exclude these requests and replies from body logging, caching, generic tool discovery and replay. A shared program credential alone cannot resume a review.

The [verification states](#verification-states) belong to the server. Keep one live attempt per initiating client. Limit total attempts, request sizes and wait times. A fresh attempt replaces an earlier one for that client. Keep cancellation available during a provider call. Check the attempt and session again when each call returns. Discard credentials and handles on terminal results, restart or session loss. Use a short server deadline for review after verification. A pending device grant also has the GitHub deadline.

#### Verification states

```mermaid
stateDiagram-v2
    [*] --> Verifying
    Verifying --> Verifying: Pending or slow down
    Verifying --> Review: GitHub user verified
    Review --> Checking: Sam confirms the reviewed target
    Checking --> Saved: Same subject and current review
    Verifying --> Ended: Refusal, cancel or expiry
    Review --> Ended: Cancel or expiry
    Checking --> Ended: Changed, failed, cancelled or expired
    Saved --> [*]
    Ended --> [*]
```

### SRV-2. Confirm the exact link once

Show Sam the login and ID. Show each candidate Individual with identifiers and relationships. For an existing Individual require a separate personal confirmation. Prepare the review from current server data. Bind the selected method, subject, Account, target, choice of new or existing, relationships and storage choice to it. Bind every create, update and removal to the reviewed link generation, or to absence and the last change number for that subject. Keep the number after deletion. Advance it on each mutation, including a change of the storage choice. A change of target requires a new review.

Claim the review once. Repeat verification with the same method outside the write lock. Under the lock read the latest setup and check the active attempt, deadline, caller and reviewed facts again. Compare presence and generation under the lock even if the subject and Individual still match. Refuse a conflicting binding or changed review. If another client disconnects and recreates Sam's link, keep that newer link and storage choice. Merge unrelated edits. Commit the link and audit together. A cancel that wins before commit prevents the save. After commit show the saved result. A repeated confirmation cannot make another change. Use the same checks on every path. Retire direct writes through the old link actions, with a safe request to reopen setup on an older client. Keep local setup and unrelated actions available.

### SEC-1. Make credential reuse optional

Keep tokens in memory until the attempt ends. Default to discarding them. For explicit reuse, use a published Moon-Lander store with Windows Credential Manager, macOS Keychain, Linux Secret Service or a configured managed store. Verify that the store is available. A keyring reference alone cannot save a credential. Use memory only if the store is absent or locked. Explain this before confirmation. Never use a plaintext fallback. Do not retain device grants, short user codes or refresh tokens.

Keep only a private opaque store reference scoped to the instance, Account, provider, subject and credential generation. For reuse, verify the stored credential again and require the same subject. Refuse expired or revoked credentials and offer verification again. Disconnect removes the local link. Explain that Sam manages any GitHub grant separately.

A store and a file cannot commit together. At commit, record the link and any pending store work with a fresh generation in one atomic file replacement. A pending entry cannot authorize reuse. Write the new credential outside the lock. Activate its reference only if the generation still matches. On replacement or unlink, retire the old generation in the file before deletion. Retain cleanup references until deletion succeeds. Reconcile unfinished operations on restart by deleting incomplete generations. Retry after a late store write. Never reactivate a retired reference. Report a saved link and a failed credential save separately. Retry a failed save with new verification. Keep deletion retries available after unlink.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The current Moon-Lander environment resolver cannot access a keyring. The device client and store are upstream dependencies. | Use fake providers for tests. Verify the released interfaces and pin published packages before integration. Exclude local paths and unreleased versions. |
| A stale client submits an old link, unlink or setup write. | Bind removals to the reviewed link generation and route all writes through the same locked reader and writer. Refuse obsolete mutations. |
| An interrupted write loses the review result. | Keep the prior complete file on failure. Reopen Account to see committed facts and pending cleanup. Never replay a grant. |

## Migration Plan

1. Read version 1 and 2 data locally. Preserve each existing GitHub ID, Individual, relationship, persona and project choice. Treat old links as verified at link time with no stored credentials. An offline read makes no write.
2. On the first change save a private version 3 envelope with the existing setup data, Account ID, link generations, last change numbers for removed links, audit and store work. Keep private metadata out of setup reports. Preserve the envelope on every later setup write. Reject unknown versions without writing. Record only actor, Account, provider, subject, action, time and outcome for link changes.
3. For rollback disable new verification first. Complete credential cleanup and preserve the version 3 data. An old binary refuses version 3. Use a compatible reader or restore a verified pre-upgrade backup after reviewing later changes. Never silently downgrade the file.
