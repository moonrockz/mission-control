## Why

Other repositories can install the shared HTML design schema, but they have no versioned download for the narrative Markdown schema that Mission Control uses. Mission Control also pins OpenSpec 1.14.3, while OpenSpec 2.3.0 is available.

## What Changes

- Rename the reusable Markdown schema to `moonrockz-design` and select it for new Mission Control changes.
- Include a standalone `moonrockz-design.zip` in the tools release so consumers can add the schema to their own OpenSpec projects.
- Pin OpenSpec 2.3.0 and regenerate the project agent skills. Accept the 2.3 series in `mission-control-tools openspec setup`.
- Keep the existing HTML install command and archived change artifacts. An upstream catalog submission is out of scope.

## Capabilities

### New Capabilities

### Modified Capabilities

- `openspec-extensions`: Provide a portable Markdown workflow beside the HTML bundle.
- `tools/distribution`: Package, verify, and publish the Markdown schema.
- `tools/openspec-commands`: Support OpenSpec 2.3 in consumer setup.

## Impact

- The published `moonrockz/openspec-ext` module gains OpenSpec 2.3 setup support, also included in the next `mission-control-tools` binary.
- The OpenSpec config, project skill files, release scripts, and consumer instructions change.
