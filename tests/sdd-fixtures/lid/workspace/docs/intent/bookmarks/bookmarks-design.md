# Bookmarks

## Context and Design Philosophy

The bookmarks service is small on purpose. It keeps a bookmark as an address, a title and a save time, and it has four operations. The [specs](bookmarks-specs.md) give the behavior of each operation.

## Data Model

| Field | Meaning |
| --- | --- |
| `address` | The web address. It is the key of a bookmark. |
| `title` | The title that the user gave. |
| `saved_at` | The time of the save. The list sorts on it. |

## Operations

- Save: store a new bookmark, or report a duplicate when the address exists.
- List: return the bookmarks, newest first.
- Remove: delete the bookmark of an address.

## Decisions & Alternatives

- The address is the key; see [bookmark storage](../../decisions/bookmark-storage.md).

## Open Questions & Future Decisions

### Resolved

- A duplicate keeps the first title, not the new one.

### Deferred

- An undo of a removal.
