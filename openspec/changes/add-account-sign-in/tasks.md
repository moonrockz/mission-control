# Tasks

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125) · Landing wave 2 · [Design](design.md)

## 1. Simplify Account model and storage

- [ ] 1.1 Prune the unpushed password (`pkgs/server/passwords`, `mooncrypt`), `Invitation` (dictionary, intrinsic Knowledge, records), and shared-registration code; add typed `StartingIdentity` (`OsLogin`, `Email`, `ExternalAccount`) with parsed email validation and property laws in `tests/server-laws/`.
- [ ] 1.2 Keep the lean `setup.json` version 4 envelope and `setup.before-version-4.json` backup without password, invitation, or shared-registration fields; verify offline version 1–3 upgrades, read-only status, damaged-file refusal, and restart in `tests/accounts-acceptance/`.
- [ ] 1.3 Support starting with an OS login, email address, or verified GitHub login (without requiring a directory `Individual` first), linking and unlinking additional accounts, and recording sanitized private Account history.

## 2. Protect sessions and Sign out

- [ ] 2.1 Reconcile and verify per-caller Moon-Lander authorization (`pkgs/server/access`, `pkgs/server/authority.mbt`) and browser/desktop **Sign out** (`POST /session/end`) after pruning shared-instance and password paths.

## 3. Deliver the starting, linking, and Sign out experience

- [ ] 3.1 Update `mission-control setup` and Account CLI commands to start with OS login, email address, or GitHub login and link or unlink accounts without passwords or invitations; verify in `tests/cli-acceptance/`.
- [ ] 3.2 Update the Web UI and Desktop Account menu and setup flow to show and edit the starting identity (OS login, email, GitHub), link or unlink accounts without requiring an `Individual`, and keep **Sign out** accessible; verify in `tests/web-acceptance/` and browser checks.
- [ ] 3.3 Pass real launch, offline version 1–3 upgrade, and Sign out scenarios in `tests/launch-acceptance/`; update guides and screenshots; close [#271](https://github.com/moonrockz/mission-control/issues/271) as deferred to [#255](https://github.com/moonrockz/mission-control/issues/255) / Wave 3.
- [ ] 3.4 Regenerate interfaces and the web bundle, complete independent boundary and code reviews and Strict verification on the combined wave, and archive `add-account-sign-in`.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
