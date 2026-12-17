# Journeys of one user

[Design](../design.md) · [Tasks](../tasks.md) · [Accounts #125](https://github.com/moonrockz/mission-control/issues/125)

Sam uses Mission Control on their own computer. Sam starts without a password or an invitation, and links other accounts when they help.

The screens are in the product: **Account → My profile and identities** in the browser and the desktop app, and `mission-control setup` → **My profile** in a terminal. The earlier journeys for shared instances, invitations and sign-in methods are in the Git history of this folder. [#271](https://github.com/moonrockz/mission-control/issues/271) holds the sign-in between OS users.

## Journeys

| Journey | Sam does | Sam sees | If it goes wrong |
| --- | --- | --- | --- |
| S1 · Start offline | Opens Mission Control and chooses **Continue locally** | Home. The first saved change makes the Account | Two first saves give one Account |
| S2 · Upgrade | Opens an instance of an earlier release without a network | The same links, Individual, teams and saved credentials | The earlier file stays as a copy. A damaged file stays unchanged and Sam gets the repair steps |
| S3 · Start with an email address | Open: needs the owner's answer, see the [design](../design.md) | | |
| G1 · Link with a token | Chooses **Enter a personal access token**, then **Verify token** | The GitHub login and its numeric ID, before anything is saved | A refused token lets Sam try again. The token never appears in the page, the terminal or `setup.json` |
| G2 · Link with a code | Chooses **Approve on GitHub**, checks the app and the login there, and returns | The same review as G1. The approval alone links nothing | A denied, expired or cancelled request returns to the choice of a method. A late approval links nothing |
| G3 · Confirm the link | Chooses **Link without a directory record**, a new record or their own Individual, then reviews the link | The instance, the login, the ID, the Individual if there is one, and the storage choice | A changed GitHub user or record stops the link and starts a new review. A failed credential save keeps the link |
| G4 · Add or remove a login | Links a second login, or chooses **Disconnect** | Both logins on one Account. After a disconnect, the Individual, the teams and the other login stay | An old review cannot remove a newer link |
| I1 · Choose the Individual | Opens a record and chooses **This is me** | The record and its relationships, and then a separate confirmation | A similar name never selects a record. The links stay after a change |
| R1 · Check a repository | Chooses **Check a repository** and any of issues, discussions and pull requests | One result for each selected read | A failed read does not hide the others, and the link stays |
| O1 · Sign out | Chooses **Sign out** in Account and confirms | How to open Mission Control again. Other browsers, the terminal and the agents continue | The old cookie and the earlier links give no access |

## Words on the screen

| Text | Meaning |
| --- | --- |
| Verified at link time | GitHub returned this login and this ID for the credential at that time. It does not prove who is at the keyboard |
| Confirmed by you | Sam chose this Individual. A name, a login or an email address never chooses it |
| No saved credential | The link works, and the next GitHub read asks for a credential |
| Readable | One list operation worked for one repository at the time that the screen shows |

A link, an Individual, a team and a persona grant no permissions.

## Evidence

| Journey | Tests |
| --- | --- |
| S1, S2 | `tests/accounts-acceptance/`, `pkgs/server/setup_file_wbtest.mbt`, `tests/launch-acceptance/features/account.feature` |
| G1 to G4, R1 | `pkgs/server/github_request_wbtest.mbt`, `tests/cli-acceptance/github_wbtest.mbt`, the Account checks in `tests/launch-browser/launch.spec.cjs` |
| I1 | `tests/workspace-laws/setup_wbtest.mbt`, `tests/cli-acceptance/github_wbtest.mbt`, `tests/launch-browser/launch.spec.cjs` |
| O1 | `pkgs/server/sign_out_wbtest.mbt`, `tests/launch-acceptance/features/access.feature`, `tests/launch-browser/launch.spec.cjs` |

The tests use synthetic GitHub replies. [#264](https://github.com/moonrockz/mission-control/pull/264) records a live GitHub link on Windows, before the changes of this wave. The clipboard step of the desktop app has no live check on macOS and Linux.
