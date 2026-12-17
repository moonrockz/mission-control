# Design

## Context

Wave 1 ([#254](https://github.com/moonrockz/mission-control/pull/254)) introduced personal GitHub linking, protected token input, and setup version 3. However, linking currently assumes the owner selects a directory `Individual` first, there is no first-class way to start an Account with an OS login, an email address, or an external system login and link other accounts from there, and a browser or desktop window has no way to sign out without stopping the whole server.

During Wave 2 alignment, the owner simplified the Account model:
- Focus Wave 2 on **one-user personal instances**.
- **No invite flow** and **no local passwords**.
- A user starts with an **OS login**, a **specific email address**, or a **login to an external system such as GitHub**, and operates from the context of linking other accounts to that Account.
- Multi-user shared instances and the verified multi-OS-user local launch spike ([#271](https://github.com/moonrockz/mission-control/issues/271)) are deferred to [#255](https://github.com/moonrockz/mission-control/issues/255) / Wave 3.

## Goals / Non-Goals

**Goals**

- Let a user start a personal Account from an OS login (offline default), a specific email address (no password), or an external system login (GitHub first, open-closed for future providers), and link or unlink additional accounts cleanly.
- Let an Account hold an email and linked external accounts without requiring a directory `Individual` first.
- Preserve offline setup versions 1–3 with atomic upgrade-on-write to a lean version 4 envelope and a `setup.before-version-4.json` backup.
- Authorize every server operation against the caller's `Account` via Moon-Lander (`pkgs/server/access`, `pkgs/server/authority.mbt`) and support **Sign out** of one browser or desktop window (`POST /session/end`).

**Non-goals**

- Multi-user shared instances on one computer, verified OS-channel launch proxies ([#271](https://github.com/moonrockz/mission-control/issues/271)), invitation flows, local passwords (`mooncrypt`/Argon2id), outbound email verification, remote access ([#255](https://github.com/moonrockz/mission-control/issues/255)), and repository credentials ([#126](https://github.com/moonrockz/mission-control/issues/126)).

## Decisions

### ACC-1. Account starting identities and linked accounts

Keep the dictionary meanings of `Account`, `Individual`, `Principal`, `verified external identity` and `default persona`. Do not add `Invitation` to the dictionary or intrinsic Knowledge.

A personal instance owns one stable `Account` with a typed `AccountId` and an explicit `StartingIdentity`:

- `OsLogin(OsUsername)` — derived from the local OS session; works offline immediately with no prompt.
- `Email(EmailAddress)` — a parsed, normalized ASCII/UTF-8 email address (`local@domain` with no whitespace or control characters, stored lowercase). Because Mission Control has no outbound email delivery, an email address is explicitly represented as an unverified local Account email identifier and requires no password.
- `ExternalAccount(ExternalAccountRef)` — an external system identity (`provider`, `subject_id`, `login`). Wave 2 implements `GitHub` (verified via device approval, PAT, or active `gh` CLI login) behind a provider-extensible representation so additional external systems plug in without changing the `Account` envelope.

From any starting identity, the user can link or remove additional accounts on the same `Account`:
- Attach or update a local `EmailAddress` (at most one primary email per Account, optional).
- Link or unlink one or more verified external accounts (each `(provider, subject_id)` appears at most once in the instance, with monotonically increasing generation on change so stale reviews or approvals cannot replay after unlink/relink).
- Optionally associate an `Individual` from the directory by explicit review and confirmation (never guessed from a name, login, or email). Starting with OS login, email, or GitHub does not require creating or choosing an `Individual` first; associating or changing an `Individual` updates only that optional link and preserves all linked accounts.

### ACC-2. Lean `setup.json` version 4 envelope and offline migration

The pure package `pkgs/server/accounts` owns the typed records, invariants, and transitions with zero I/O and zero clock reads. Wire DTOs and persisted envelopes stay distinct from core domain types.

Version 4 of `setup.json` holds three sections:
1. `instance` — stable `InstanceId`, the owner `Account` record (stable `AccountId`, `starting_identity`, optional `email`, linked external subjects with generations, optional `individual` ref + revision), and private `history` events.
2. `directory` — shared products, parties, and permanent references for directory `Individual`s.
3. `profile` — persona, skipped setup steps, last opened project, GitHub link details/history, and secure credential references.

Version 4 intentionally excludes password verifiers, invitation records, and shared-registration policies.

Migration and safety rules:
- **Read-only status never writes.** Opening a version 1, 2, or 3 `setup.json` offline reads cleanly without modifying disk.
- **Upgrade on first write.** Before writing version 4, the server saves the exact previous bytes to `setup.before-version-4.json` and refuses the save if that backup fails.
- **Fail closed on corruption or unknown fields.** Version 4 rejects unknown JSON fields and inconsistent cross-references (such as a missing `Individual` ref or mismatched subject list) and leaves the file untouched on disk.
- **Private history.** Account mutations (starting identity changed, email set/cleared, external account linked/unlinked, `Individual` associated) append a sanitized history event (`time`, `actor`, `action`, `result`) containing no tokens, device codes, session keys, or raw provider replies.
- **Backward safety.** Earlier releases (`0.18.0` and older) refuse version 4 without modifying the file.

### SES-1. Per-caller Moon-Lander authorization and Sign out

Keep the existing loopback listener, `Host`/`Origin` checks, `HttpOnly` + `SameSite=Strict` session cookie, and origin-bound view key.

- **User sessions (`pkgs/server/user_sessions.mbt`):** Each opened link or access code binds one client identifier (a digest of its view key) to the owner's `Account` session in memory.
- **Authorization at use (`pkgs/server/access`, `pkgs/server/authority.mbt`):** Derive every operation's scope and effect from the tool registry (unclassified operations fail closed). Check Moon-Lander `Allow` before executing hub RPCs, control calls, HTTP/file/document routes, tool calls, setup assistance, private GitHub requests, and agent streams, and recheck session validity before delivering replies or stream chunks. If `setup.json` cannot be read, fail closed on protected commands while keeping status/repair/stop available to the operator.
- **Sign out (`POST /session/end`):** Requires both the browser's session cookie and its view key (so another local port reading only the cookie cannot sign the user out). Signing out ends that browser's session group (including earlier sessions linked via the same browser cookie), stops its hub subscriptions and pending reviews, and retires outstanding launch links so the next person at that browser cannot reopen a 10-minute link from history. Other browsers, desktop windows, CLI commands, and running agent sessions continue unaffected. The view clears its view key and drafts, navigates to `/?signed_out=browser` or `/?signed_out=desktop`, and does not auto-reconnect.

### UI-1. Starting, linking, and Sign out in Web UI, Desktop, and CLI

- **Web & Desktop (`apps/web`, `apps/desktop`):**
  - Account menu and guided setup let the user see their current starting identity, switch or start with **OS login**, **Email address** (no password field), or **GitHub** (device approval, PAT, or `gh` CLI), link or disconnect additional accounts without needing an `Individual` first, and optionally associate an `Individual`.
  - Keep **Sign out** in the Account menu with a clear confirmation dialog and signed-out state (verified across Chromium, Firefox, and WebKit, including single-Escape close and focus return).
- **CLI (`apps/cli`):**
  - `mission-control setup` and `mission-control setup --status` reflect the Account's starting identity (OS login, email, or GitHub), optional email, linked external accounts, and optional `Individual`, and let the user set/change them interactively without passwords or invitations.
  - Preserve protected terminal input for GitHub PAT entry (never accepting tokens in command arguments, URLs, or ordinary logs).
- **Docs & screenshots:** Update `docs/guides/web-ui.md`, `docs/guides/desktop.md`, and CLI docs/screenshots with synthetic people (`Sam`, `Lee`).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An email address is unverified without an email server | Store and label it explicitly as a local Account email identifier; never claim email verification or use it to auto-match a directory `Individual`. |
| Unpushed password/invitation code left dead surface on disk | Prune `pkgs/server/passwords`, `mooncrypt`, `Invitation` vocabulary/records, and shared-registration fields before shipping `setup.json` v4. |
| A stale browser link could reopen after Sign out | `POST /session/end` ends the browser's session group and retires outstanding launch links; the user runs `mission-control web` for a fresh link. |
| Future external systems beyond GitHub | Represent external accounts with a typed `(provider, subject_id, login)` abstraction so new providers plug in without changing Account storage. |

## Migration Plan

1. Preserve read-only access to `setup.json` versions 1, 2, and 3 offline without rewriting on status reads.
2. On the first confirmed write, copy the exact prior file to `setup.before-version-4.json` and atomically write the lean version 4 envelope preserving the Account ID, directory records, GitHub links, link history, credential references, and pending cleanup.
3. For rollback, stop the server and restore `setup.before-version-4.json` over `setup.json`.
