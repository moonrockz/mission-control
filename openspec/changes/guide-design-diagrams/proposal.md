## Why

The current guidance asks authors to use diagrams where useful. Authors need guidance on which notation fits each subject and how to explain the design in prose that stands on its own.

## What Changes

- Guide authors to use state, sequence, data flow, and business process diagrams for the subjects they explain.
- Ask authors to describe the design in prose and link diagrams to the sections they support.
- Keep the same guidance in the Markdown and offline HTML workflows. Release packaging and runtime behavior are out of scope.

## Capabilities

### New Capabilities

None. This change revises authoring guidance.

### Modified Capabilities

None. Existing requirements for `openspec-extensions` remain valid.

## Impact

The next tools release includes the Markdown guidance in `moonrockz-design.zip` and the HTML guidance in the tools CLI. The `moonrockz/openspec-ext` module owns the HTML bundle.
