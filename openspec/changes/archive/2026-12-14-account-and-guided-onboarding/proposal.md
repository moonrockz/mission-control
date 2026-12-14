# Proposal

## Why

After #205 a new user must find setup. A product entered there can be missing from Studio. A colleague and the person at the keyboard can share a name. The current display profile cannot establish who controls a GitHub identity.

## What Changes

- Guide first use from Home and resume work between the terminal and browser.
- Verify the current GitHub user before linking a personal directory entry. Keep display profiles and the default persona separate.
- Review Studio files and repository links. Edit memberships from either end and review direct ownership separately.

Follow the approved [Account and setup](mockups/account-onboarding-v3.html), [Product catalog](mockups/product-setup-v2.html), [People and teams](mockups/people-teams-v2.html) and [handoff](mockups/account-onboarding-handoff.md). Preserve their layout, labels, focus order, keyboard actions and responsive flow in the real shell with semantic theme tokens. Omit example controls, simulated verification and sample records.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/home` covers first use, progress and the shared directory.
- `app/account` covers identity links and personal choices.
- `app/products` covers shared product identity and file review.

## Tracking

Follow [the implementation tasks](tasks.md) for the follow-up to #205.

## Impact

The affected modules are moonrockz/mission-control-contracts, moonrockz/mission-control-server, moonrockz/mission-control-web and moonrockz/mission-control-cli. Keep existing instance data. Exclude invitations, external approvals, provisioning, changes to access rights and automatic writes to a checkout.
