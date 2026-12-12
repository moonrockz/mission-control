# Bookmark Removal

## Purpose

A user can save bookmarks, reject duplicate addresses, and list saved bookmarks newest first, but cannot remove an unwanted bookmark from the list.

## Scope

- Add a single-bookmark removal operation to the bookmarks service.
- Add a remove control to each row in the bookmark list view.

Out of scope: undo after removal, and removing multiple bookmarks in one action.

## Design

- The bookmarks service exposes `remove_bookmark(id)` returning a typed result when the identifier does not exist.
- The bookmark list view renders one remove button per bookmark row and refreshes the list after confirmation.
