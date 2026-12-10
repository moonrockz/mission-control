# High-Level Design: Bookmarks

## Problem

People lose track of the pages that they want to read again. Browser history is too long, and a shared bookmark service is too much for one person.

## Approach

One service keeps one list of bookmarks for each user. The list is short and shows the newest bookmark first.

## Goals

- Save a page in one step.
- Never keep the same address twice.

## Non-Goals

- Folders, tags and sharing.

## Design Tree

- [bookmarks](intent/bookmarks/bookmarks-design.md): save, refuse duplicates, list and remove.

## Key Design Decisions

- [Store bookmarks keyed by address](decisions/bookmark-storage.md)
