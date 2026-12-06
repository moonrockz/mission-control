# Design

## Context

Both schemas guide authors through a concrete user or system journey. Markdown supports fenced Mermaid diagrams. The HTML workflow uses inline SVG so reviewers can open the page offline.

## Goals / Non-Goals

**Goals:** Match the diagram to the subject and connect it to prose that stands on its own.

**Non-Goals:** Add review gates, required design sections, or rendering dependencies.

## Decisions

### DOC-1. Place guidance in the design instruction and template

Describe the four diagram choices in the instruction. Keep a short reminder near the decisions in the template, where authors describe the behavior. For example, link a state diagram from a lifecycle decision and explain the conditions that cause its transitions in that decision's prose. A separate required Diagrams section would move figures away from the decisions they explain and add a section to every design.

### DOC-2. Use cross-references in the output format

Use Markdown heading links and footnotes for the Markdown schema. Use captions and fragment links for the offline HTML schema, with inline SVG for the diagrams. A browser script to render Mermaid in the HTML page would add a runtime dependency. Inline SVG keeps the page self-contained.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A reader cannot open or render a diagram. | Explain the relevant behavior and decisions in nearby prose. |
