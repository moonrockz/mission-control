# Tasks: Live RDF Data Dictionary & Prose Term Audit (`data-dictionary`)

## 1. Shared App Contract
- [x] 1.1 Add `pkgs/contracts/app/dictionary.mbt` defining `WireDictionaryGraph`, `WireDictionaryConcept`, `WireTermAuditFinding`, `WorkspaceDictionary`, and `AddDictionaryConcept`
- [x] 1.2 Add `list_workspace_dictionary` and `add_dictionary_concept` commands to `pkgs/contracts/app/commands.mbt` and `server_commands`, with round-trip tests in `pkgs/contracts/app/app_test.mbt`

## 2. Pure RDF Dictionary Engine & Server Core
- [x] 2.1 Add `"moonrockz/rdf@0.6.0"` to `pkgs/server/moon.mod`, `pkgs/server/core/moon.pkg`, and `"../../pkgs/rdf"` to `apps/desktop-host/moon.work`
- [x] 2.2 Implement `inspect_workspace_dictionary`, `audit_intent_prose`, and `merge_local_concept_turtle` in `pkgs/server/core/dictionary.mbt`
- [x] 2.3 Add 4-target unit tests in `pkgs/server/core/dictionary_test.mbt`

## 3. Server RPCs
- [x] 3.1 Register `list_workspace_dictionary` and `add_dictionary_concept` in `pkgs/server/operations.mbt` and test them in `pkgs/server/operations_wbtest.mbt`

## 4. Web UI Live Workbench & Verification
- [x] 4.1 Wire `DictionaryLoad`, `list_workspace_dictionary`, `add_dictionary_concept`, and live Knowledge → Data Dictionary rendering in `apps/web/`
- [x] 4.2 Rebuild `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`) and add live Data Dictionary browser assertions to `tests/launch-browser/launch.spec.cjs`
- [x] 4.3 Run `moon info`, `mise run format`, `mise run lint`, `mise run validate`, `moon test`, and `mise run test:browser`
