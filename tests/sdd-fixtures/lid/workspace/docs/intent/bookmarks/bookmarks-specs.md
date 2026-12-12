# Bookmarks Specs

**LLD**: docs/intent/bookmarks/bookmarks-design.md

**Implementing artifacts**:

- src/bookmarks.ts
- tests/bookmarks.test.ts

Markers: `[x]` implemented, `[ ]` active gap, `[D]` deferred.

## Save

- [x] **BKMK-SAVE-001**: WHEN the user saves a web address with a title, the bookmarks service SHALL store a bookmark with that address and that title.
- [x] **BKMK-SAVE-002**: IF the user saves a web address that a bookmark already has, THEN the bookmarks service SHALL keep the existing bookmark and report the duplicate.

## List

- [x] **BKMK-LIST-001**: WHEN the user opens the bookmark list, the bookmarks service SHALL show the bookmarks in the order of their save time, with the newest first.

## Remove

- [ ] **BKMK-DEL-001**: WHEN the user removes a bookmark, the bookmarks service SHALL delete that bookmark from the list.
