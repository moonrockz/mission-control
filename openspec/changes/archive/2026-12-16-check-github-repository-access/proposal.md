# Proposal

## Why

A linked GitHub login proves identity. Sam needs to know if that login can read issues and discussions before reviewing product intent. Pull request access is independent.

## What Changes

Offer an optional review and separate list checks from Account, native setup and selected work. Keep results temporary. Exclude imports, write actions, automatic Home feeds, Enterprise hosts, sign-in and permission changes.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/account` adds repository checks for a verified identity.

## Tracking

[Account journeys #125](https://github.com/moonrockz/mission-control/issues/125) and the read check portion of [#126](https://github.com/moonrockz/mission-control/issues/126).

## Impact

Changes the app contract, private server endpoint, web and native setup. No new dependencies or published module changes. Uses existing GitHub identities and repository references without introducing a new kind of work.
