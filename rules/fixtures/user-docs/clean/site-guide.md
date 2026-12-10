---
type: Guide
title: Site Authoring Guide
summary: Write nested code examples and structured sections cleanly.
---
# Site Authoring Guide

This guide uses Telescope-style `summary` frontmatter, mentions `![](example.png)` in inline code, and shows a four-backtick nested fence.

## Nested code fences

Wrap a three-backtick snippet inside four backticks when documenting Markdown itself:

````text
```moonbit notest
let version = "1.0.0"
```
````

## Key commands

| Command | Effect |
| --- | --- |
| `mise run build:site` | Builds the static site |
| `mise run check:site` | Verifies links and titles |
