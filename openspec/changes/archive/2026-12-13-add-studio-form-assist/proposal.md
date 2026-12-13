# Proposal

## Why

A person who has started a product form has to copy information from workspace documents or give a separate agent the draft and reconcile its answer by hand. Products Studio can use the hosted agent and product preview together to suggest individual values while the person keeps editing.

## What Changes

- Add **Assist form** to create and edit forms for products, suites and components. Start with blank fields and let the user explicitly request a replacement for a populated field.
- Run a durable, read-only `assist-form` turn for the registered workspace. Supply bounded evidence from products, the Data Dictionary, knowledge bundles, OpenSpec, permitted mounts and repository documents. Support the hosted bridge with MCP off.
- Derive the allowed fields on the server. Validate typed suggestions against the captured draft and preview the complete candidate with `ProductProfile`. Show evidence, omissions and findings alongside the suggestions.
- Let the user accept or dismiss each suggestion. Check the live draft again before accepting a value. Keep the normal preview and explicit Save.
- Resolve built-in RDF descriptions from the intrinsic vocabulary and keep the existing scalar custom attribute wire format.

Out of scope are automatic saves, file proposals, editing other studios, new provider integrations, a general repository crawler, background indexing, a new external tool and changes to the product file format.

## Capabilities

### New Capabilities

None. The existing authoring and product capabilities own the behavior.

### Modified Capabilities

- `agents/authoring` — register the action, pack evidence, enforce locks and verify a form result.
- `agents/tool-bridge` — deliver the same read-only turn and final result with and without MCP.
- `contracts/commands` — specify the typed start target, durable result and replay behavior.
- `contracts/tool-registry` — enrich product field descriptions at runtime without changing validation.
- `app/products` — review, refresh and merge individual suggestions into an open form.
- `app/agent-ui` — show the session and its status without offering file application or an unbound retry.

## Tracking

Wave B of `moonbase-lyt` follows the Tool registry in #176, Products Studio in #171, agent Sessions in #193 and explicit workspace tracking in #195. This is one landing wave with one integration pull request.

## Impact

The affected published modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-agents`, `moonrockz/mission-control-server`, `moonrockz/mission-control-web` and `moonrockz/mission-control-cli`. Reuse the session commands and the existing preview executor. Update the bundled UI, user guide and screenshots. Keep old request and session formats readable. No new service or MCP installation is required.

The agent receives selected form content and bounded workspace evidence only on request. The session store retains the normal turn history and validated result outside the checkout. Assist makes no changes to product files, mounted sources or Git state.
