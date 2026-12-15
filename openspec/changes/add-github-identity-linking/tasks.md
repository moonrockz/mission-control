# Tasks

## 1. Keep the personal Account available offline

- [ ] 1.1 Update the dictionary and intrinsic Knowledge for ACC-1. Check the Account, Individual, verified external identity, Principal and persona definitions with the dictionary command and Knowledge tests.
- [ ] 1.2 Model instance Account IDs and GitHub subjects in contracts and server core. Prove uniqueness, independent instances, login changes and link removal in `tests/server-laws/`.
- [ ] 1.3 Implement the private version 3 reader and writer. Test both old versions, no write on read, concurrent edits, failure before replacement, restart and unknown versions in server fixtures. Document upgrade and recovery and verify the example against both old fixtures.

## 2. Verify and confirm one identity

- [ ] 2.1 Implement the verification states and provider ports. Use a fake clock and provider to test pending approval, repeated slow-down, refusal, expiry, cancellation, late replies and bounded work in `tests/server-laws/`.
- [ ] 2.2 Add client-bound local operations and protected PAT input. Verify host, view, program and tool access rules, stale sessions, cross-client requests and secret redaction with server tests and synthetic values.
- [ ] 2.3 Route GitHub CLI verification through the new review. Test active user changes, automation overrides, existing Individuals, concurrent confirm and cancel, stale relationships, old actions and replay. Test every mutation against a concurrent create and a disconnect followed by relink of the same subject. Verify the newer link and storage choice survive. Check the saved link and audit after restart.
- [ ] 2.4 Implement the GitHub App and PAT adapters with published Moon-Lander device support. Record the installed version. Verify the fixed destinations, authenticated user response and bounded failure paths against a fake transport. Test numeric REST IDs 9007199254740992 and 9007199254740993 as distinct exact decimal strings, invalid numbers and parity with the text ID from the CLI. Document the public app configuration and verify it contains no secret.

## 3. Let the user choose credential reuse

- [ ] 3.1 Connect the released Moon-Lander store. Verify availability, secure save, read, replacement and removal with isolated fixtures on each supported OS. Check the temporary path when the store is locked or absent.
- [ ] 3.2 Implement scoped generations and cleanup recovery. Interrupt each file and store operation in server tests. Verify late saves, repeated unlink, revoked credentials and cleanup after restart never restore a retired credential. Document the difference between disconnect and GitHub revocation.

## 4. Link from the CLI and Account menu

- [ ] 4.1 Add the three methods, local continuation, review, save choice and disconnect to CLI setup. Exercise hidden input, noninteractive refusal, cancellation and redacted output in `tests/cli-acceptance/`. Run the documented CLI examples with fixtures.
- [ ] 4.2 Extend the Account menu and guided setup. Test keyboard access, cancel, expiry, retry, review and offline use. Verify no secret survives reload or enters browser storage in `tests/launch-browser/`. Update the Account guide and screenshots with synthetic data and regenerate the web bundle.
- [ ] 4.3 Exercise link, change, restart and disconnect across the CLI and browser with isolated GitHub and store fixtures. Check `tests/launch-acceptance/` and browser results for shared data, unchanged authority and absence of secrets in files, output and audit.

## Workflow follow-up

- Record upstream package and platform evidence in [#125](https://github.com/moonrockz/mission-control/issues/125). Run the landing checks before marking tasks complete. Archive the change with the wave 1 integration PR.
