---
stepsCompleted: [1, 2, 3, 4, 5, 6, 7, 8]
inputDocuments: ['prd.md']
workflowType: 'architecture'
---

# Architecture Decision Document - bookmarks

## Project Context Analysis

The [PRD](prd.md) asks for one list of bookmarks for each user, with four functional requirements and one performance requirement.

## Core Architectural Decisions

### Data Architecture

- One table `bookmarks` with the columns `address`, `title` and `saved_at`.
- The address is the primary key, so the store itself refuses a duplicate (FR2).

### API Design

- `POST /bookmarks` saves a bookmark (FR1, FR2).
- `GET /bookmarks` lists the bookmarks, newest first (FR3).
- `DELETE /bookmarks/{address}` removes a bookmark (FR4).

## Project Structure

```text
src/
  bookmarks/
    service.ts
    store.ts
  web/
    list.tsx
```
