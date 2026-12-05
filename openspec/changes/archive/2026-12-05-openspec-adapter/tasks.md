# Tasks: Live OpenSpec Intent Adapter (`openspec-adapter`)

## 1. Shared App Contract
- [x] 1.1 Add `pkgs/contracts/app/intent.mbt` defining JSON wire DTOs (`WorkspaceIntent`, `WireIntentItem`, `WireReadingPacket`, `WirePacketDocument`, `WireRequirementDelta`, `WireScenario`, `WireTaskItem`, `WireTaskProgress`, `WireIntentDiagnostic`)
- [x] 1.2 Add `list_workspace_intent` command to `pkgs/contracts/app/commands.mbt` and `server_commands`, plus round-trip tests in `pkgs/contracts/app/app_test.mbt`

## 2. Pure OpenSpec Adapter & Server Core
- [x] 2.1 Add `"moonrockz/intent@0.6.0"` dependency to `pkgs/server/moon.mod` and `pkgs/server/core/moon.pkg`
- [x] 2.2 Implement `OpenSpecIntentAdapter` (`impl @intent.IntentAdapter`), Markdown requirement/task extraction, symlink-confined `inspect_workspace_intent`, and `intent_projection_to_wire` in `pkgs/server/core/openspec_adapter.mbt`
- [x] 2.3 Add 4-target unit tests in `pkgs/server/core/openspec_adapter_test.mbt`

## 3. Server RPC Integration
- [x] 3.1 Register `list_workspace_intent` in `pkgs/server/operations.mbt` and test it in `pkgs/server/operations_wbtest.mbt`

## 4. Web UI Live Projection & Verification
- [x] 4.1 Wire `IntentLoad`, `ListWorkspaceIntent` effect, and live Plan / Build / Review projection in `apps/web/`
- [x] 4.2 Rebuild `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`) and add live OpenSpec browser assertions to `tests/launch-browser/launch.spec.cjs`
- [x] 4.3 Run `moon info`, `mise run format`, `mise run lint`, `mise run validate`, `moon test`, and `mise run test:browser`
