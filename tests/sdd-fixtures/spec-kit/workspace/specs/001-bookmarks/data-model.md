# Data Model: Bookmarks

## Bookmark

| Field | Type | Rule |
| --- | --- | --- |
| `address` | text | Primary key. A second save of the same address is a duplicate (FR-002). |
| `title` | text | The address when the reader gives no title. |
| `saved_at` | timestamp | The list sorts on it, newest first (FR-003). |

See the [spec](spec.md) for the requirements.
