# Proposal

## Why

A user can save bookmarks but cannot remove one. The list grows with addresses that the user does not want, and the newest-first order puts old mistakes near the top after each import.

## What Changes

- Add the removal of a bookmark to the bookmarks service.
- Add a remove control to each row of the bookmark list.

Out of scope: an undo of a removal, and the removal of more than one bookmark at a time.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `bookmarks`: add the removal of a bookmark.

## Impact

- The bookmarks service gets one new operation.
- The bookmark list gets one new control on each row.
