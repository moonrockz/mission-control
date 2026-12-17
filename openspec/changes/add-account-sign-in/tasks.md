# Tasks

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125) · Landing wave 2 · [Design](design.md)

## 1. Make the Account model smaller

- [ ] 1.1 Remove local passwords, explicit sign-in, invitations, registration, rights and access modes from `pkgs/server/`, `pkgs/server/accounts/`, `pkgs/server/access/`, the dictionary, the intrinsic vocabulary, the tests and the guides. Keep link generations, removed keys, client sessions, the refusal of unclassified commands and the search for declared types.
- [ ] 1.2 Write the smaller `setup.json` version 4. Verify offline upgrades of versions 1 to 3, status without a write, the copy of the old file, two first saves, damaged and unknown content, and restart in `tests/accounts-acceptance/` and `tests/server-laws/`.
- [ ] 1.3 Link GitHub without an Individual, select or change the Individual on its own, and start with an OS login, an email address or a GitHub login. Update the definition of Account in the dictionary and the intrinsic vocabulary. The email address and the start of the Account need the two open answers in the design.

## 2. Protect sessions and Sign out

- [ ] 2.1 Verify authorization and Sign out after the removal, with the changed requirements for links and sessions, in `pkgs/server/` and `tests/launch-acceptance/`.

## 3. Deliver the experience

- [ ] 3.1 Give the start, link and Individual choices in `mission-control setup`; verify in `tests/cli-acceptance/`.
- [ ] 3.2 Give the same choices in the setup and the Account item of the web UI and the desktop app; verify in `tests/web-acceptance/` and `tests/launch-browser/`.
- [ ] 3.3 Pass the launch, upgrade and Sign out scenarios in `tests/launch-acceptance/`. Update the guides, `mockups/journeys.md` and the screenshots. Update [#125](https://github.com/moonrockz/mission-control/issues/125) and [#255](https://github.com/moonrockz/mission-control/issues/255), and close [#271](https://github.com/moonrockz/mission-control/issues/271) as deferred.
- [ ] 3.4 Regenerate the interfaces and the web bundle, complete the independent reviews and Strict verification of the wave, and archive the change.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.