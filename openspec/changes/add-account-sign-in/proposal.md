# Proposal

## Why

Sam can link GitHub to a personal Account today. A browser link admits a view, but it cannot tell Sam from Lee when they use the same instance. Each needs an independent sign-in, scope and way to leave.

## What Changes

- Keep personal use available offline by default. Let the owner require explicit sign-in after verifying an alternative.
- Create a new shared instance with a named first administrator. Require authenticated access for each user. Keep the current loopback listener.
- Support a trusted operating system session, a local password and interactive GitHub device approval. Keep personal access tokens, saved GitHub credentials and the GitHub CLI for link verification only.
- Create Accounts on first personal use, by invitation, by enabled self-registration or on an eligible first provider sign-in. Start shared registration with invitations only.
- Bind each client to its own Account. Evaluate the Principal with Moon-Lander. Keep directory choices, display profiles and links separate from permissions. Provide sign-out, expiry, recovery from interrupted enrollment and safe audit evidence.

## Capabilities

### New Capabilities

- `app/account-enrollment` covers initial ownership, registration policy, invitations and creation on provider sign-in.

### Modified Capabilities

- `app/account` covers continuity, scoped links, verification choices and the last usable sign-in method.
- `app/access` covers connection and sign-in, protected operations, session lifetime and client behavior.
- `app/server` and `cli/launch` cover compatible startup, verified shared attachment and folder authorization.
- `app/diagnostics` and `app/ui` restrict host controls and diagnostic streams to personal operators.

## Tracking

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125), landing wave 2. Depends on [wave 1](https://github.com/moonrockz/mission-control/pull/254). See [tasks](tasks.md).

## Impact

Affected published modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-web` and `moonrockz/mission-control-desktop`. Reuse Moon-Lander device and authorization support. Local passwords need a reviewed password verifier. See [design](design.md) for storage and upgrade details.

Reuse Account, Individual, Principal and verified external identity. An invitation offers access to one instance. It can refer to an Individual. It grants no authority. A workspace can specialize the invitation concept in RDF and use its inherited meaning in Knowledge queries. Only the private instance service can issue or accept an invitation.

Out of scope are [remote access (#255)](https://github.com/moonrockz/mission-control/issues/255), additional identity providers, repository credentials (#126), email delivery, recovery by administrators, approval queues, suspension, transfer and conversion. Wave 3 owns account administration and conversion.
