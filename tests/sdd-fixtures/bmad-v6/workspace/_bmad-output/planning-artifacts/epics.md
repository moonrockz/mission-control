---
status: final
stepsCompleted: [1, 2, 3, 4]
inputDocuments: ['prd.md', 'architecture.md']
---

# bookmarks - Epic Breakdown

## Overview

This file breaks the requirements of the [PRD](prd.md) and the [architecture](architecture.md) into one epic with three stories.

## Requirements Inventory

### Functional Requirements

- FR1: Save a bookmark with an address and a title.
- FR2: Refuse a second bookmark for the same address.
- FR3: List the bookmarks, newest first.
- FR4: Remove a bookmark.

### NonFunctional Requirements

- NFR1: List 500 bookmarks in under one second.

### FR Coverage Map

| Requirement | Story |
| --- | --- |
| FR1 | Story 1.1 |
| FR2 | Story 1.1 |
| FR3 | Story 1.2 |
| FR4 | Story 1.3 |

## Epic List

- Epic 1: Personal bookmark list

## Epic 1: Personal bookmark list

A user keeps a short list of web addresses and opens them again later.

### Story 1.1: Save a bookmark

As a reader,
I want to save the address of a page with a title,
So that I can open the page again later.

**Acceptance Criteria:**

**Given** the address is not in my list
**When** I save it with a title
**Then** my list has a bookmark with that address and that title

**Given** the address is already in my list
**When** I save it again
**Then** my list keeps the first bookmark
**And** I see that the address is already a bookmark

### Story 1.2: List bookmarks

As a reader,
I want to see my bookmarks with the newest first,
So that I find what I saved recently.

**Acceptance Criteria:**

**Given** I saved `Maps` before `News`
**When** I open my list
**Then** I see `News` first and `Maps` second

### Story 1.3: Remove a bookmark

As a reader,
I want to remove a bookmark,
So that my list holds only pages that I still want.

**Acceptance Criteria:**

**Given** my list has `Maps` and `News`
**When** I remove `Maps`
**Then** my list shows only `News`
