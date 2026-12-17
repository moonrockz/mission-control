# Tasks

[Mission Control #125](https://github.com/moonrockz/mission-control/issues/125) · Landing wave 2 · [Design](design.md)

## 1. Preserve personal access and private state

- [x] 1.1 Define typed instance, Account, method, session and invitation records. Prove uniqueness, isolation and method availability under concurrent changes in `tests/server-laws/`.
- [x] 1.2 Migrate private setup versions 1–3 on write. Preserve the owner, directory, links, history and credential cleanup. Test first use, read-only status, interrupted writes, damaged files, refusal by an older release, rollback and restart in `tests/accounts-acceptance/`.
- [x] 1.3 Add Invitation to the dictionary and intrinsic Knowledge. Prove subtype queries include workspace records and that no such record can confer access or expose a real invitation.

## 2. Verify the local service and each method

- [ ] 2.1 Implement verified launch for browser, desktop and CLI without operator secrets. Test service substitution, origin checks, stale launches, denied peers and explicit OS mappings on Windows, Linux and macOS.
- [x] 2.2 Verify a maintained Argon2id dependency against published vectors and supported server targets. Implement protected password enrollment and sign-in with bounded work, weak-password checks, uniform failures and throttling. Test unavailable verifier and hidden input failures.
- [x] 2.3 Bind fresh GitHub device approval to the client and purpose. Test expiry, cancellation, subject changes and rejection of linking credentials. Isolate host profiles, reviews, saved references and method changes by Account. Test two migrated links with one enabled, link-only approval, method replacement during sign-in and unauthorized directory claims through setup and linking.

## 3. Protect work and sessions

- [ ] 3.1 Issue and rotate sessions after proof. Give one client identifier to each verified launch, because the attempt limits count clients, and limit the clients of one computer user. Retain offline personal launch and support verified opt-in to explicit sign-in. Move a personal instance that requires sign-in to the protected root of task 2.1. Exercise the protected cutover and its interruption, missing protected state, legacy startup and attachment, policy changes, last-method protection with the evidence of a refused removal, expiry, sign-out and restart with a controlled clock. Cancel the link reviews of a client together with its session.
- [ ] 3.2 Require current Moon-Lander authority for each protected operation and recipient. Give each operation the Account of its caller and the setup view of that Account. Refuse a directory edit that would damage the record of another Account. On a shared instance show no project in a setup reply without a project grant, and refuse the GitHub CLI of the operator for a link. Exercise greetings, controls, HTTP, the hub, files, streams, tools, private GitHub requests and delayed work. Prove unknown operations and unavailable decisions disclose nothing. Deny shared members and administrators access to peer links, stops, process lists and diagnostic events with a personal peer running.
- [ ] 3.3 Test two users on one computer with separate sessions, permissions and resources. Use the initial Moon-Lander policy to prove the same read succeeds for self and fails for a peer. Reject client and instance replay, stale reconnects, borrowed agent authority and cross-user delivery in `tests/accounts-acceptance/`.

## 4. Admit shared users

- [ ] 4.1 Create a new shared instance with one verified administrator and invitations only. Test interrupted setup, competing initializers, private state loss and refusal to convert a personal root.
- [ ] 4.2 Issue, review, withdraw and consume private invitations. Recheck issuer, target revision, reservation, proof and deadline atomically. Test local and GitHub invitations, lost replies, races and audit redaction.
- [ ] 4.3 Implement independently enabled local registration and eligible first GitHub sign-in. Permit a GitHub link for an Account without an Individual. Prove existing subjects win, reserved identifiers stay protected, policy changes invalidate reviews and new Accounts receive only self-service access.

## 5. Deliver the signed-in experience

- [ ] 5.1 Add CLI setup, policy, invitation, registration, sign-in, status and sign-out commands with opt-in session storage. Cover protected input, locked stores, cancellation, machine output and noninteractive refusal in `tests/cli-acceptance/`.
- [ ] 5.2 Add accessible browser and desktop sign-in, enrollment and Account controls. Test keyboard focus, shared profile isolation, clearing private state, authorized return routes and cancellation in `tests/web-acceptance/` and browser trials.
- [ ] 5.3 Exercise real launch, offline upgrade and shared sign-in, same-name instances, `web .`, `--no-open`, launcher loss and denied reconnect across clients in `tests/launch-acceptance/`. Verify no secrets in ordinary output, exports, logs, URLs or tools. Update the Home, CLI and server guides and screenshots.
- [ ] 5.4 Regenerate interfaces and the web bundle. Complete independent boundary and code reviews and Strict verification on the combined wave, including browser and platform evidence. Keep shared access disabled wherever verified launch cannot be established.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
