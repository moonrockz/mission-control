# Proposal

## Why

A personal Mission Control instance currently binds GitHub links only after choosing a directory Individual and offers no clear way to start an Account with an OS login, an email address, or an external system login like GitHub and then link other accounts to it, nor to sign out a single browser or desktop window.

## What Changes

- Simplify Wave 2 of Accounts to **one-user personal instances** centered on starting an Account and linking other accounts to it — with **no invite flow, no local passwords, and no shared multi-user instances**.
- Let a user start a personal Account with one of three identities:
  1. **OS login** (offline default, no extra setup)
  2. **Specific email address** (stored as an unverified local Account email identifier, with no password required)
  3. **Username (login) to an external system such as GitHub** (verified via GitHub device approval, PAT, or `gh` CLI; structured open-closed so other external systems can plug in later)
- Let a personal Account hold linked external accounts (such as GitHub) and an optional email without requiring a directory `Individual` first, and associate or update an `Individual` explicitly at any time.
- Upgrade `setup.json` versions 1–3 to version 4, which has the same parts and an optional `Individual`, on write while preserving offline continuity, Account history, existing links, and a `setup.before-version-4.json` backup.
- Check every protected server operation against the caller's `Account` through Moon-Lander and support **Sign out** of a single browser or desktop window (`POST /session/end`) without stopping the server or affecting other browsers, the CLI, or running agents.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/account` covers starting an Account with an OS login, email address, or external system login (such as GitHub), linking additional accounts without requiring an `Individual` first, version 1–3 to version 4 offline continuity, and showing the Account summary and **Sign out** in the Account menu.
- `app/access` covers per-caller Moon-Lander authorization across server paths and **Sign out** of a single browser or desktop window while keeping other clients running. It also changes when a link and a session end.
- `app/data-dictionary` covers documents of a declared type, which Knowledge finds by the declared type and by its built-in type.

## Tracking

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125), landing wave 2. Depends on [wave 1](https://github.com/moonrockz/mission-control/pull/254). See [tasks](tasks.md).

## Impact

Affected published modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli`, `moonrockz/mission-control-web` and `moonrockz/mission-control-desktop`. Reuse `Account`, `Individual`, `Principal`, `verified external identity` and `default persona` from the dictionary and intrinsic Knowledge. No `Invitation` concept and no password verifier dependency are added.

Out of scope are multi-user shared instances, verified multi-OS-user launch ([#271](https://github.com/moonrockz/mission-control/issues/271), deferred), invitation flows, local passwords, [remote access (#255)](https://github.com/moonrockz/mission-control/issues/255), repository credentials ([#126](https://github.com/moonrockz/mission-control/issues/126)), email delivery, and multi-user administration (Wave 3).
