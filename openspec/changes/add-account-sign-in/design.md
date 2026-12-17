# Design

## Context

Wave 1 ([#254](https://github.com/moonrockz/mission-control/pull/254)) added personal GitHub links, protected token input and setup version 3. A link still needs a directory `Individual` first. A user has no clear way to start an Account with an OS login, an email address or a GitHub login. A browser or a desktop window cannot sign out without a stop of the server.

The owner made the Account model smaller on 2026-12-17:

- One user for each personal instance. Shared instances and the verified launch between OS users ([#271](https://github.com/moonrockz/mission-control/issues/271)) move to a later wave.
- No invitations and no local passwords.
- A user starts with an OS login, an email address or a login to an external system such as GitHub, and links other identities to the same Account.

## Goals / Non-Goals

**Goals**

- Start an Account in each of the three ways, and link or remove other identities later.
- Keep an email address and verified external identities without a directory `Individual`.
- Upgrade `setup.json` versions 1 to 3 offline to a smaller version 4.
- Check each protected operation for the Account of its caller, and sign out of one browser or desktop window.

**Non-goals**

- Shared instances, invitations, local passwords, explicit sign-in, email delivery and email verification.
- Remote access ([#255](https://github.com/moonrockz/mission-control/issues/255)) and repository credentials ([#126](https://github.com/moonrockz/mission-control/issues/126)).

## Decisions

### ACC-1. One Account for each personal instance

A personal instance has one `Account` with a stable `AccountId`. The Account has:

- The verified external identities that the user linked. The key of an identity is its provider and its stable subject, never its login. The history keeps each change of a subject, also after a removal. A review names the history that it saw, so an old review never agrees with a later link.
- At most one `Individual`. The user selects or changes it with its own review. The server never selects it from a name, a login or an email address. A change of the Individual keeps the linked identities.
- At most one email address. It is a text that the user gave. It is not a verified external identity, and no rule of access reads it.

`Principal` is the Account ID. An OS login, an email address, a display profile and a GitHub login never decide access.

**Open: the email address.** The owner has a comment on this item of the proposal. Do not start the email part of task 1.3 before the answer.

**Open: the start of the Account.** The requirements say that an Account shows how the user started it. A stored value needs rules for an upgraded file that already has links, for the removal of the identity that the user started with, for a new GitHub login and for a cleared email address. The recommendation is to store no value: the first step of the setup is a choice between three actions, and Account shows the OS login, the email address and the linked identities that exist now. Each of those rules then has no case. The alternative is a stored reference (`OsLogin`, `Email` or `External(provider, subject)`) that returns to `OsLogin` when its identity is removed.

### ACC-2. Setup file version 4

Version 4 has the same parts as version 3, and its Account can have no Individual:

| Part | Content |
| --- | --- |
| `account_id` | The stable Account ID |
| `setup` | Persona, skipped steps, products, directory records, and the Account with its optional Individual and its GitHub identities |
| `github_history` | Each change of a GitHub link, in order |
| `github_store` | The references to saved credentials and their pending cleanup |

An earlier plan had three sections with an instance ID, a list of Accounts, a generation for each identity key, a permanent reference and a revision for each Individual, and a second history. Those facts separate several users. With one user, no code reads them, so they go. A later wave for shared instances adds them in a new version of the file, with the code that reads them.

- A status read never writes the file. The first save writes version 4. The server can save without a user, when it completes a pending cleanup of a credential at its start.
- Before that save the server copies the exact old text to `setup.before-version-4.json`. It refuses the save when the copy fails.
- The reader refuses a field of version 4 that it does not know. Versions 1 to 3 open as they do in the releases: a field that the reader does not know stays only in the copy.
- The reader also refuses a history of another Account, and a saved credential without its link in the history. It does not change the file. So this release never opens a file of a later release that requires a sign-in.
- The email address and the history of changes that are not a GitHub link come with task 1.3. Version 4 was never released, so they can still go into it.
- A new provider needs a new version of the file.
- An event has no login, email address, token, device code or session key.
- Releases 0.18.0 and 0.19.0 refuse version 4 and do not change the file.

### SES-1. Authorization and sign-out

The loopback listener, the `Host` and `Origin` checks, the cookie and the view key do not change.

- Each opened link or access code gives one client. Its identifier is a digest of its view key. The client acts for the Account of the instance until it signs out or the server ends.
- The server gets the scope and the effect of each command from the tool registry. It asks Moon-Lander before it executes a command of a user or a program, and it refuses a command without a class. It checks the client again before a late effect and before a private reply.
- A hosted agent uses only the grant of its turn. It never uses the session of a user.
- With one user, the policy permits each classified operation. What the check still gives is the refusal of unclassified commands, the separation of agents, and a stop of work and events after a sign-out.
- The server reads the setup file at the first request and after a failed save. When it cannot read them, it refuses protected work. Status, repair and stop of the operator still work.

**Sign out** is `POST /session/end`. It needs the cookie and the view key of one browser.

- It ends each session of that browser, its events and its pending reviews. Other browsers, desktop windows, programs and agents continue.
- It also ends each launch link of the server that can still work. Without this rule, the next person at the browser could open a link again from the history. An access code works only once, so a code that nobody used stays.
- The view removes its key and its drafts, and it does not connect again. Without an answer, the page does not say that the user signed out.

### UI-1. Web, desktop and command line

- The setup asks how the user wants to start, and offers the OS login first. GitHub uses device approval, a personal access token or the GitHub CLI. No form has a password of Mission Control.
- The Account item shows the identities, the optional Individual and **Sign out**. Each surface says that an email address is not verified.
- `mission-control setup` and `setup --status` give the same choices and facts. A token never goes into an argument, an address or a log.

### KB-1. Documents of a declared type

This branch made Knowledge show and find a document by its declared type and by the built-in type above it. The only requirement was for invitations. The behavior is general and it protects the open vocabulary, so it stays with its own requirement in `app/data-dictionary`. The built-in class `Invitation` goes.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The removal also removes a check that closed a path | Keep the tests of unclassified commands, agents, sign-out, stale reviews and damaged files, and run them after the removal |
| A later wave needs the shared design again | The local branch `archive/accounts-shared-sign-in` keeps the complete code and plan |
| A person reads an email address as a proof | Show it as not verified, and give it to no rule of access |

## Migration Plan

1. Read versions 1 to 3 offline without a change of the file.
2. At the first save, copy the old file and write version 4. Keep the Account ID, the directory, the links, their history, the references to saved credentials and the pending cleanup.
3. To go back, disconnect each link that has a saved credential, stop the server and put `setup.before-version-4.json` in the place of `setup.json`.