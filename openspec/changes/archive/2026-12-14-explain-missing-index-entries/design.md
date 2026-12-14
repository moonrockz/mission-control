# Design

## Context

The index parser separates list entries from paragraphs. The rule currently says that no index links to the page.

## Goals / Non-Goals

**Goals**

Give the reader a usable example in the validation output.

**Non-Goals**

Keep prose as prose. Leave the validation policy unchanged.

## Decisions

### OKF-1. Describe the missing entry

For `/products/moonbase/product.md`, name the index to edit and show a bullet with the title, relative destination and description. Use the same guidance for any missing entry. This avoids another Markdown scan and gives accurate advice even if a paragraph already links to the concept.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A relative path works only from the right index. | Test the example against the named index, including a sub-index and a path with spaces and parentheses. Encode the destination and validate again. |
