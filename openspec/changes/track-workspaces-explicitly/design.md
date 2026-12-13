# Design

## Context

See [the proposal](proposal.md). A user adds the billing checkout of Payments, opens Intent, reads a document, and returns to Home. Another application has created 22 other checkouts. The user wants to see billing and occasionally inspect activity elsewhere.

At `7c374770`, `ProjectList::admit` remembers the requested root. Then `Entry::reconcile` replaces membership with Git's worktree list. The CLI also lists workspaces for each repository to find a current folder. In the web client, `Model::show_workspace` forces `ensure_sources`. Eight reads plus recording the open can each observe the repository. With 23 present worktrees this implies up to 207 checkout probes for those calls. This is a code-path estimate, not a latency measurement.

The existing server benchmark measures worker phases on a synthetic workspace. It omits the navigation, transport and rendering costs of this example. A warm scorecard hit still requires checking its inputs. The default worker pool has one slot and assigns all work for a workspace to the same slot.

One local native release run of `mise run bench:server -- native --json` at that revision returned 82 ms for warm intent plus SDLC, 108 ms after one edit, 54 ms for warm Problems and 28 ms for the metadata walk. These are separate measurements on synthetic data. They do not establish the cause of the reported slowdown.

## Goals / Non-Goals

**Goals** are to bound ordinary reads by the selected workspace and the visible task, keep explicit discovery useful, and measure the time until a user can act. Preserve path-based identifiers, the existing project-wide API and exact checks before writes.

**Non-goals** include a second source of truth for repository content, changes to agent worktree ownership, new background services and changes to run scoring.

## Decisions

### WS-1. Keep membership in the instance

A registered workspace is a canonical checkout root explicitly added or created in this instance. A branch describes the checkout's current position. A discovery result is only a candidate. Keeping the branch as the identity would break links after a branch switch. Plain folders retain one workspace and a bare repository can have none.

Use format 2 of `projects.toml`. Keep the common store, project metadata and ordered registrations. Each registration has a canonical root, optional opening time and origin (added, created or confirmed). Keep unselected paths and times in a separate history collection with a pending-review flag per repository. Exclude history from defaults, URI, tool, agent and launch lookups. Use platform folder equality and reject duplicate or colliding identities. No tracking file enters the checkout.

Adding billing from any subdirectory locates its root and common store. Repeating the choice returns the same membership. A branch choice uses an existing checkout after confirmation, or creates one at an explicitly chosen destination using the existing local branch. Recheck branch and store immediately before use. Refuse changed or ambiguous choices. Never switch an existing checkout implicitly.

### WS-2. Resolve the selected root directly

Use the server's registration map for ordinary lookups. Resolve a command's project and workspace before any checkout access. Verify the selected physical root and Git common directory against the registration. Read position for registered roots directly when needed. Never use discovery as a fallback for an unknown ID. Use a bounded number of concurrent checks for independent registered roots. A missing path stays listed and cannot supply content. Recording its opening time and forgetting it change only instance metadata. A failed store reports registered paths only.

A replacement repository can reuse both paths after a restart. Store a fingerprint of the common directory's filesystem identity in the instance file. On Wasm the host exposes only timestamps. Require a matching change stamp for at least one of `objects/info`, `refs/tags` and `config`. This tolerates branch renames that rewrite Git config. A change to all recorded stamps or switching server targets requires explicit readmission. This detects accidental replacement within the precision of the host metadata. It cannot distinguish reused identifiers or identical timestamps.

Serialize mutations per project, recheck the current registration revision at commit, save under the instance list lock and publish only committed changes. Keep slow Git work outside that lock. Forget removes local membership only. Delete uses current Git evidence to verify a linked worktree, independently protects the primary checkout and the current default, and retains dirty-tree confirmation. Opening a checkout makes it the default, so the sidebar and palette target an eligible inactive checkout directly without opening it. Recheck eligibility after confirmation. The first registered path is insufficient evidence of the primary checkout. If a Git action succeeds but saving fails, report both outcomes. Preserve a created checkout for binding, or show the deleted root as missing until forgotten. Do not repeat a destructive operation on retry.

### API-1. Keep discovery explicit

Use typed internal commands with the usual request, reply and refusal codecs. Add matching Tool Registry entries with `InternalRpcOnly`. Use `ReadOnly` for reads and `AdminOrControl` for instance membership changes. Preserve the existing exposure of other commands.

| Proposed command | Input and result |
| --- | --- |
| `resolve_launch_target` | Instance and current folder to deepest registered match or none. The client retains the last-project fallback. |
| `read_workspace_choices` | Project and explicit mode (saved candidates or Git discovery) to paths, available local branches, roles and a revision. Saved mode needs no Git scan. |
| `bind_workspace` | Project, selected path and optional expected branch to a verified registration. |
| `bind_existing_branch` | Project, local branch, expected tip and destination to a new checkout of that exact branch only. |
| `confirm_workspaces` | Project, revision and selected candidate roots to the updated set. Preserve other explicit additions. Reject stale selections. |
| `forget_workspace` | Workspace reference and revision to updated membership, even for a missing root. |
| `list_tracked_runs` | Project to empty, unavailable or scoped activity. Use a separate reply so an empty set needs no invented base. |

Reuse `add_project` for explicit path admission and reserve `create_workspace` for explicit creation. Its existing fallback can create a missing branch. Keep `bind_existing_branch` separate. Recheck the exact local ref, selected tip and occupancy at confirmation. Disallow branch creation, remote guessing and force. Verify the result before registration. If Git changes concurrently after the check, report any created path for recovery and do not register a different tip. Return role, availability and membership revision to the client with workspace state. Keep the existing `list_runs(ProjectId)` for explicit repository activity. An older server lacking the new query gets an upgrade message. Silently using the old query on launch would defeat the scope choice.

### RUN-1. Start with the eligible tips

For Payments, resolve billing's current local tip and the normal base directly. Deduplicate eligible names, skip detached, missing and unborn registrations and return empty before querying Git history or GitHub if none qualifies. Use the existing batched graph, task and health logic only for these tips. Suppress unclaimed base changes. Filter the cached project pull request report by same-repository head before projecting counts, parked rows, actions and recent merges. Keep fork provenance until filtering. Include live summaries bound to eligible branches. Full discovery retains branchless and unrelated runs, including live containers.

Start Home in tracked scope. Limit concurrent project reads, coalesce overlapping refreshes and preserve the 30-second visible-page timer. Delivery loads one project. Discover repository activity opens a labelled, one-shot project result from either view. Returning, changing project or reloading restores tracked scope. Inspecting another branch never registers it. Caches separate scope, project, registration revision and branch tips. Recheck Git on refresh and preserve the existing 60-second pull request cache. Reusing only a time-based full Git report could show a branch the user just forgot.

### UI-1. Request data from the visible route

Derive a set of required resources from route, panels, dialogs and explicit actions in the pure web state transition. Each consumer adds only its dependencies. The shell uses registered metadata and effective settings. Unknown badges remain empty. Loading one view no longer schedules every perspective.

| Consumer | Data needed on first use |
| --- | --- |
| Home or Delivery | Scoped activity and project metadata |
| Intent or Build | Intent, plus scores when a visible control needs them |
| Review | Selected packet or document, visible annotations and requested score |
| Knowledge or palette search | Selected collection, dictionary or rule scope, with definition on demand |
| Products | Products and selected detail dependencies |
| Mounts or Problems | Sources for Mounts, findings and required destination data for the open Problems drawer |

On return to billing, render a valid snapshot immediately. A route change alone does not force a full reload. Use a bounded per-workspace memory cache, with the active view pinned. A mutation, membership event, manual refresh, reconnection or changed position invalidates affected data. Revalidate on external-change checks and window refocus. Mark retained stale data visibly. For data without a reliable change signal, revalidate on next use. A direct document open and each write still verify current content. Never restore a forgotten workspace from a hash.

### SRV-1. Share only equivalent work

As shown in [Shared reads](#shared-reads), attach waiters to equivalent work and discard replies for obsolete route generations. Include instance, project, registration revision, canonical root, workspace, operation, normalized arguments, permissions, effective settings and verified input version in the key. A mutation generation alone cannot detect an external edit. Before reuse verify all relevant input stamps and hashes using the existing freshness rules. If a complete key is unavailable, perform a fresh read. Keep extension bypass and external mount checks. Share a scorecard computation between scores and problems only for identical verified inputs, projecting each reply separately.

#### Shared reads

```mermaid
sequenceDiagram
    participant A as View A
    participant S as Server
    participant W as Worker
    participant B as View B
    A->>S: Read billing intent
    S->>W: Analyse verified inputs
    B->>S: Read same billing intent
    S->>S: Verify equivalent inputs
    A->>S: Leave billing
    W-->>S: Return snapshot
    S-->>B: Deliver current result
```

Detach cancelled callers independently. Remove finished, failed and abandoned entries. Do not let an abandoned completion replace a newer entry. Check request generation, scope and membership before updating client state, including errors and transitions back to the same ID. Keep the worker priority queue and workspace affinity. More slots alone cannot reduce duplicate work for billing.

### PERF-1. Measure the same journey twice

Before implementation, run the journey harness against the parent revision, then against the completed wave on the same machine and release target. Use isolated local repositories, fixed content, a deterministic pull request source, two selected checkouts, and variants with zero and 22 additional unselected worktrees and unrelated branches. Start fresh processes for cold runs and repeat in the same session for warm runs. Record at least five samples per case, median and range. Keep fixture setup outside the timer.

Measure launch to usable Home, refresh to current rows, switch to actionable Intent, document selection to readable text, return and one external edit. Use browser events for start and visible controls for completion. Report server queue, Git and analysis work separately from transport and render. Compare request and probe counts, cache hits, reparses and view builds. Keep counts as deterministic checks and report timing regressions for investigation. A warm return must avoid repeated full requests for valid data. An edit must remain visible.

Only consider a persistent index in a follow-up if repeated measurements still identify rebuilding unchanged data across starts as a material cost. Record the dominant remaining cost and decision. Do not add a database based on worker-only timings.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| First use asks existing users to choose | Show preserved paths and last-opened times, allow deferral and support CLI binding. |
| Scoped counts differ from repository totals | Label scope and keep a direct route to full activity. |
| A badge appears later | Use an unknown state until the requested data arrives. Keep retry and refresh accessible. |
| Root replacement or a late reply exposes stale data | Recheck ownership, close stale selections and evict on forget or removal. |

## Migration Plan

1. Read version 1 without rewriting on startup. Retain all its Git roots as candidates. Show the one-time selection per project and allow an empty confirmation. Plain folders continue unchanged.
2. On the first successful save, preserve an instance-local backup of the original file before atomic replacement. Carry pending choices for other projects forward. Reject malformed and newer formats without modification. Keep the previous file on failure.
3. Upgrade the CLI, server and bundled UI together. On rollback stop the server, preserve the version 2 file separately and restore the original backup with the older binary. Registrations made after upgrade need manual reconciliation on rollback. No Git cleanup is part of migration.

## Workspace journey measurements

### Method

The browser drives one fresh Mission Control instance and one local Git repository per sample. Both variants register main and billing. Billing has one committed OpenSpec change with a proposal, design, delta spec and task list. The larger repository also has 22 unrelated branches with linked checkouts. Setup, registration and the initial server stop are outside the timers. Git uses isolated configuration and the fixture has no GitHub remote.

The application baseline is `9a6be463` with opt-in diagnostic counters. The implementation is `e522b644`. Both use the same journey driver and native release settings on the same Apple Silicon Mac, Git 2.56.1 and Playwright 1.64.1. Each column gives the median of five Chromium samples, with the minimum and maximum in parentheses when they differ. Cold means a fresh server and browser context. OS caches may already be warm.

Run from the repository root with the pinned toolchain and Chromium installed. Use the instrumented pre-change executable in place of the new one to repeat the comparison.

```sh
mise run web:bundle
mise exec -- moon build apps/cli/native --target native --release
NODE_PATH="$(mise where npm:@playwright/test)/node_modules" \
  MISSION_CONTROL_TEST_CLI="$PWD/_build/native/release/build/moonrockz/mission-control-cli/native/native.exe" \
  MISSION_CONTROL_BENCH_JOURNEYS=1 \
  playwright test -c tests/launch-browser/playwright.config.cjs \
    --project=chromium --workers=1 --grep "workspace journey" --repeat-each=5
```

### Time until usable

Launch includes starting the CLI and waiting for the billing row in Home. Reload waits for the same row. Switching and returning both wait for the billing change title in Intent. Reading opens Tasks from Review and waits for the first task text. Editing appends a task outside the timer, reloads and waits for the updated count. A separate browser regression checks returning after an external edit without reloading. Each step ends after two animation frames.

| Journey, ms | Before, 2 | Before, 24 | After, 2 | After, 24 |
| --- | ---: | ---: | ---: | ---: |
| Cold launch | 511 (495–673) | 498 (495–516) | 504 (490–524) | 504 (487–505) |
| Home reload | 457 (443–458) | 457 (439–458) | 456 (456–458) | 456 (456–458) |
| Switch checkout | 140 (130–236) | 257 (169–286) | 139 (88–139) | 127 (91–143) |
| Open Tasks | 84 (84–86) | 84 (70–86) | 82 (70–85) | 81 (69–85) |
| Return to checkout | 71 (70–73) | 99 (86–102) | 73 (71–74) | 74 (72–75) |
| Edit then reload | 426 (309–426) | 425 (308–426) | 309 (308–326) | 307 (306–323) |
| Return Home | 133 (130–134) | 132 (132–150) | 133 (132–135) | 135 (133–135) |

| RPCs during each step | Before, 2 | Before, 24 | After, 2 | After, 24 |
| --- | ---: | ---: | ---: | ---: |
| Cold launch | 5 | 5 | 5 | 5 |
| Home reload | 5 | 5 | 5 | 5 |
| Switch checkout | 9 | 9 | 3 | 3 |
| Open Tasks | 2 | 2 | 2 | 2 |
| Return to checkout | 9 | 9 | 4 | 4 |
| Edit then reload | 13 | 13 | 7 | 7 |
| Return Home | 1 | 1 | 1 | 1 |

### Server work

| Work across the session | Before, 2 | Before, 24 | After, 2 | After, 24 |
| --- | ---: | ---: | ---: | ---: |
| Total RPCs | 67 | 67 | 41 | 41 |
| Git processes | 81 (80–81) | 81 | 63 | 63 |
| Worktree enumerations | 51 (50–51) | 51 | 0 | 0 |
| Filesystem lookups | 220 (217–220) | 1318 (1318–1342) | 41 | 41 |
| Direct checkout inspections | 0 | 0 | 37 | 37 |
| Queue wait, ms | 863 (756–921) | 925 (714–984) | 3 (2–3) | 3 |
| Analysis, ms | 388 (385–403) | 402 (383–419) | 43 (41–53) | 43 (40–44) |
| Parsed documents | 5 | 5 | 5 | 5 |
| Built views | 5 | 5 | 5 | 5 |
| Reused views | 11 (7–11) | 7 (3–11) | 7 | 7 |

The total includes navigation between the timed steps. Filesystem lookups count calls to the machine's path check. Direct checkout inspections count a Git invocation that verifies a single checkout. The old server used repository-wide worktree listings followed by path checks instead. The new server test `list_workspaces ignores unregistered checkout roots and never saves on read` checks the actual working directory of each probe. With 22 unrelated roots added, all five runs still made 37 direct inspections, 41 path checks and no worktree listings. The fixture's two active registrations and the number of requests stayed fixed.

Queue and analysis times sum worker intervals, which can overlap browser actions and each other. Cache counters come from the default single worker. They count work recorded by the checkpoint. A task that finishes later contributes to a later window. Reuse counts track visits to cached views and can fall when the client stops asking for them.

| Work during selected steps | Before, 2 | Before, 24 | After, 2 | After, 24 |
| --- | ---: | ---: | ---: | ---: |
| Switch, analysis ms | 136 (118–152) | 190 (172–202) | 7 (7–11) | 7 (6–7) |
| Return, analysis ms | 81 (77–82) | 83 (78–102) | 2 | 2 (1–2) |
| Edit, analysis ms | 116 (93–134) | 112 (57–120) | 5 | 5 (4–6) |
| Return, documents parsed | 0 | 0 | 0 | 0 |
| Return, views built | 0 | 0 | 0 | 0 |
| Return, views reused | 0 | 0 | 0 | 0 |
| Edit, documents parsed | 1 | 1 | 1 | 1 |
| Edit, views built | 1 | 1 | 1 | 1 |
| Edit, views reused | 7 (3–7) | 3 (3–7) | 3 | 3 |

### Browser timing boundary

| Last frame to paint checkpoint, ms | Before, 2 | Before, 24 | After, 2 | After, 24 |
| --- | ---: | ---: | ---: | ---: |
| Cold launch | 89 (65–135) | 77 (72–79) | 68 (56–75) | 76 (63–82) |
| Home reload | 78 (72–78) | 72 (63–75) | 73 (71–75) | 71 (63–72) |
| Switch checkout | 6 (3–86) | 74 (18–94) | 72 (23–74) | 55 (22–74) |
| Open Tasks | 22 (19–24) | 16 (16–20) | 23 (21–25) | 23 (22–25) |
| Return to checkout | 6 (1–7) | 8 (4–13) | 7 (6–8) | 7 (6–8) |
| Edit then reload | 80 (10–107) | 64 (8–80) | 64 (63–78) | 61 (52–69) |
| Return Home | 52 (50–52) | 50 (45–67) | 46 (45–48) | 46 (45–47) |

This interval starts at the last incoming WebSocket frame observed during a step, or the step start if no frame arrives. It includes browser scheduling, Playwright observation and two animation frames. It cannot isolate network latency or CPU rendering time. The larger interval on the small-fixture switch coincides with six fewer requests and a nearly unchanged total duration. An earlier final frame can increase this interval even when the view is ready at the same time.

### Decision

Keep registration metadata in the instance file, reuse verified analysis in memory and defer persistent indexing. With 24 checkouts, median switching dropped from 257 to 127 ms and return from 99 to 74 ms. The small-fixture return increased by 2 ms and returning Home by up to 3 ms. Cold launch with 24 checkouts increased by 6 ms. These ranges overlap. Run-to-run variation, including local compilation during both sets of samples, limits conclusions from differences of a few milliseconds.

Home still accounts for the longest waits. Launch and reload each issue five requests and record no document analysis in these windows. The large-fixture session spends 43 ms in analysis overall, with zero rebuilds on return and one document rebuilt after an edit. A persistent index would add storage and invalidation costs without addressing the observed Home delay. A follow-up should separate process startup, connection setup, Git activity and painting on a representative large project before changing storage or worker counts.

The opt-in output contains numeric counts and durations only. The fixture tests local Git activity without remote service latency. Treat the times as local evidence, not a guarantee for other machines or network-backed projects.
