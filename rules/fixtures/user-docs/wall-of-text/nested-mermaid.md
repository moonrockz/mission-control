---
type: Guide
title: Nested Diagram Example
description: Demonstrates a four-backtick code block wrapping a three-backtick mermaid snippet.
---
# Nested Diagram Example

This page uses sections and short paragraphs to stay readable, while including only one outer visual element: a four-backtick Markdown code fence that quotes a three-backtick mermaid block inside it.

## Why four backticks matter

When you document Markdown examples inside Markdown pages, wrap the inner fence with four backticks so parsers treat the inner fence as literal text rather than an active diagram block.

This ensures the outer block counts as a single code block rather than both a code block and a diagram.

````markdown
```mermaid
flowchart LR
  A --> B
```
````

## Keeping visual variety balanced

A long page over three hundred and fifty body words should still mix at least two distinct visual or structural kinds, such as combining code blocks with a summary table, a bulleted list, or a callout note.

Adding a second structural element helps readers scan the key takeaways without needing to read every paragraph from start to finish.

When a page relies on only one kind of visual block across hundreds of words, eyes still encounter a repetitive rhythm between paragraphs.

## Checking the result

Run the user documentation rules against the page after drafting to see whether visual variety meets the rubric threshold.

If the check flags low visual variety, convert an inline enumeration into a bulleted list or summarize key parameters in a compact table.

Small structural upgrades make long explanatory pages far easier to skim on a second visit.

## Next steps

Review the readability guidelines for examples of how tables, lists, callouts, and diagrams complement each other on user guides.

Consistent structure across every page in a documentation set builds reader trust and speeds up onboarding for new contributors.

Verify every edited page with both the OKF rule pack and the draft factory check before opening a pull request so that scores stay aligned across tools.

## Maintenance notes

When a documentation page grows over time, revisit its outline during each release cycle to ensure every section stays short, focused, and easy to scan for returning readers who are looking for one specific answer.

Keep code examples aligned with the latest released syntax and make sure any nested Markdown snippets use matching fence lengths so static site generators and automated linters parse them identically across platforms.
