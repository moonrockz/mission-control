# Tasks

## 1. Measure the current journeys (moonbase-lyt.10)

- [x] 1.1 Build isolated Git fixtures and add counters for calls, checkout probes, worker waits and cache work. Verify known counts on small inputs in server tests and document the benchmark command.
- [x] 1.2 Add browser journey measurements for launch, refresh, switching, reading, return and one edit. Run PERF-1 on the unchanged application and save the baseline with fixture sizes, revision, platform, target, samples and timing boundaries. Check the output excludes sensitive data.

## 2. Register and manage workspaces (moonbase-lyt.11)

- [x] 2.1 Implement WS-1 and the format 2 reader, atomic save and backup. Verify format 1 deferral, confirmation, restart, invalid inputs, concurrent changes and failed saves in core tests and tests/workspace-laws.
- [x] 2.2 Add API-1 membership commands, codecs and internal registry entries. Verify round trips, exposure and stable identifiers on all supported targets.
- [x] 2.3 Implement direct registered lookup and launch resolution. Exercise missing paths, replaced roots, submodules, links, case rules, unknown IDs, missing checkout opening times across restarts and zero unrelated probes in tests/workspace-acceptance and tests/launch-acceptance.
- [x] 2.4 Implement discovery, branch selection, binding, creation, forgetting and independent deletion protections. Verify dirty files, partial failure recovery and events across two clients with server and acceptance tests.
- [x] 2.5 Block existing-branch binding until a real Git acceptance test confirms a removed local branch with a surviving remote namesake leaves both branch and destination absent. Reject changed tips and test successful binding without a new ref.
- [x] 2.6 Test deletion from an inactive card and refusal of the same request after opening makes that checkout the default. Verify the primary checkout stays protected regardless of order.
- [x] 2.7 Add CLI add and forget, adjust list and current-folder resolution, update help and migration instructions. Verify text and JSONL behavior, upgrade and rollback using isolated native and wasm launches.
- [x] 2.8 Add the selection, recovery, empty-state and membership controls to the sidebar and palette. Update guides, screenshots and web bundle. Verify keyboard use, cancel, stale selections and active removal in web laws and browser tests.

## 3. Show only associated activity by default (moonbase-lyt.12)

- [x] 3.1 Add the tracked query and Tool Registry entry. Test empty, unavailable and populated codecs and the unborn repository with no base in both scopes. Preserve the list_runs wire contract with tests/runs-laws.
- [x] 3.2 Implement RUN-1 and check exact Git calls in server tests. Verify local versus remote tips, external switches, forks, parked rows, base changes, live overlays, unavailable stores and full discovery in tests/runs-acceptance.
- [x] 3.3 Connect Home, Delivery and the palette. Test initial and timed loads, all counters, empty scope, explicit discovery, return and late replies in web state and real browser tests. Refresh the guides, screenshots and bundle.

## 4. Load only what the user needs (moonbase-lyt.13)

- [x] 4.1 Implement UI-1 for shell, Intent, Review, Build, Knowledge, Products, Settings, Problems and explicit shortcuts. Test exact issued effects for cold, warm, hidden, failure, retry and reconnect states in the web package.
- [x] 4.2 Add bounded retained snapshots and generation checks. Verify invalidation on write, branch change, external edit, removal and A to B to A navigation with tests/web-laws and launch-browser.
- [x] 4.3 Share verified equivalent in-flight reads per SRV-1. Test duplicates, different inputs, cancellation, retry, external changes and write races with the pooled worker and in-process executor. Verify unchanged freshness and extension bypass tests.
- [x] 4.4 Document when counts become available and how refresh works. Check guides, screenshots and regenerated bundle against the visible behavior in all three browsers.

## 5. Verify the integrated wave (moonbase-lyt.14)

- [x] 5.1 Rerun PERF-1 on the same fixtures. Compare medians, ranges and work counts, require zero unrelated probes and no hidden-view reads, investigate regressions and record the evidence for or against further indexing.
- [x] 5.2 Complete independent code, format-boundary and documentation reviews. Verify corrections with regressions and the delivery checkpoint. Pass Strict checks including mise run check, test:browser, site checks and validate:openspec before completing tasks.

## Verification record

- The [journey measurements](design.md#workspace-journey-measurements) compare five samples per fixture before and after implementation. A final smoke run on `58d0b791` confirmed the same request, Git and checkout counts.
- `mise run check` passed on `58d0b791` on macOS arm64, including the four target suites, native and Wasm launch scenarios, and OpenSpec validation. `mise run test:browser` passed 174 UI, 3 store and 39 policy checks across Chromium, WebKit and Firefox.
- `mise run build:site`, `mise run check:site` and `mise run test:site` passed. Independent code, format and documentation reviews led to corrections. The delivery checkpoint returned Continue.

## Workflow follow-up

- Archive the change, verify the synchronized specs and complete the pre-PR delivery checkpoint. Include platform checks for path and Git behavior.
- Land the performance wave in one integration pull request. Close its work items after verification and keep the campaign open for Studio Form Assist.
