---
stepsCompleted: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
inputDocuments: []
workflowType: 'prd'
---

# Product Requirements Document - bookmarks

**Author:** Sam
**Date:** 2026-11-03

## Executive Summary

Bookmarks lets a person keep the web addresses that matter to them in one short list, with the newest at the top. The first release covers saving, listing and removing bookmarks.

## Success Criteria

- A user saves a bookmark in under five seconds.
- No bookmark list holds the same address twice.

## Product Scope

The first release has one list for each user. Folders, tags and sharing are out of scope.

## User Journeys

### Keep a useful page

Sam reads a page about trail maps, saves it with the title `Maps`, and finds it at the top of the list the next day.

## Functional Requirements

### Bookmark Management

- FR1: WHEN the user saves a web address with a title, the bookmarks service SHALL store a bookmark with that address and that title.
- FR2: IF the user saves a web address that a bookmark already has, THEN the bookmarks service SHALL keep the existing bookmark and report the duplicate.
- FR3: WHEN the user opens the bookmark list, the bookmarks service SHALL show the bookmarks in the order of their save time, with the newest first.
- FR4: WHEN the user removes a bookmark, the bookmarks service SHALL delete that bookmark from the list.

## Non-Functional Requirements

### Performance

- NFR1: The bookmark list shows 500 bookmarks in under one second.
