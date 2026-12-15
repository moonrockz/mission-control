# Proposal

## Why

A person who uses GitHub in a browser must also install and sign in to the GitHub CLI to link an identity today. Let that person use the Mission Control GitHub App. Keep personal use available offline.

## What Changes

- Keep the Account item and setup command. Offer a GitHub device code first, a personal access token (PAT) and the active GitHub CLI login.
- Show the verified user and the target Individual before saving. Check the same GitHub user again on confirmation. Keep existing links and let a person disconnect one link at a time.
- Give the personal Account a stable reference within its instance. Distinguish it from a display profile, a directory entry and an actor with permissions.
- Keep verification temporary by default. Offer secure reuse only when the user selects it and a credential store is available.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/account` covers the instance Account, GitHub verification, confirmation and credential handling on both surfaces.

## Tracking

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125), landing wave 1. See [tasks](tasks.md).

## Impact

This affects `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli` and `moonrockz/mission-control-web`. The integration needs published Moon-Lander support for device authorization and credential storage.

Shared sign-in, registration, administration and instance conversion belong to later waves. Repository access belongs to [#126](https://github.com/moonrockz/mission-control/issues/126). This change does not grant permissions, change authorship, synchronize directories or add other forges.
