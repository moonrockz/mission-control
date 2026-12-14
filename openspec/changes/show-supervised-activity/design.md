# Design

## Context

The dictionary uses Worker for the owner of a campaign change. Here an analysis worker executes workspace reads. A slot can outlive many child processes. The hosted agent bridge also runs Claude Code and Codex children. The provider starts its own MCP adapter from configuration. Extension guests run inside a host. Neither gives the server a separate process handle. One-shot tools, detached servers, peer processes and descendants are outside supervision.

## Goals / Non-Goals

Inspect work without scheduling work, changing admission, controlling children or inspecting the system process list. Preserve existing server controls.

## Decisions

### OBS-1. Observe ownership

A read in the default one-slot pool starts slot 0. Associate a session with its PID and start time at spawn, before Hello. Remove it on reap, including failed Hello and cancellation. Protect replacement sessions from late exits. Count recovery starts separately from first starts and normal idle wakes. Use the current supervisor state, queue length and active call lookup. Project times with an injected clock and clamp negative deltas. Derive workload only from typed operation and priority and an opaque workspace reference. Keep no request history or process output. Track hosted CLI lifetimes through optional callbacks at spawn and wait. Bound the provider roster to 64 and report overflow.

### OBS-2. Separate projection from scheduling

Supply immutable slot observations and fixed or elastic sizing to a pure projection. A fixed pool has constant membership. Unavailable admission statistics, RSS and CPU stay absent. There is no portable resource sampler on these handles. On the adoption branch, feed the same projection from ManagedPool.metrics() at sample time (slots, pending, waiting, revision), the measure callback (rejection and expiry events), the session driver, and the submission at actual dispatch. Retain the active owner through handoff. Never predict rendezvous placement with fixed modulo. WorkerEvent alone only gives dispatch and unexpected exit. Leave unobserved facts unavailable. No actors dependency or second scheduler is needed here.

### OBS-3. Connect the managed pool when it lands

The following mapping uses the APIs in Mission Control #213 and Moon-Lander #198. Only the fixed scheduler is present on main. Preserve the snapshot command, provider registrations and roster when replacing the local slot adapter.

| Source on the adoption branch | Observation |
| --- | --- |
| `AnalysisPoolPolicy.sizing` | Use the effective fixed size or elastic minimum and capped maximum. |
| `ManagedPool.metrics()` | Pass slots, revision, ready and pending to `PoolObservation::Managed`. Pass waiting as blocked producers. Ready counts unreserved credits. |
| `measure` callback | Count `Rejected` and `DeadlineExpired` once per event. Do not sum gauges. |
| `driver.spawn` and `analysis_session.wait_exit` | Register a successful spawn before initialization and remove its generation on reap. Live counts registered processes, including children still starting or retiring. |
| `analysis_session.invoke` | Pair the selected slot with the submitted operation, priority and workspace code until invocation ends. Never use a queued request to predict the next owner. |

The current framework exposes no managed per-slot state snapshot. Report unknown states until the driver or framework supplies them. A missing session alone does not establish backoff or escalation. Never forward the free-form reason from `UnexpectedExit`.

### UI-1. Keep the local read separate

The internal authenticated `list_process_activity` command skips diagnostic self-recording. Extending periodic `list_activity` calls would repeat filesystem and peer probes. Request a local sample on entry, then rearm after a successful response with a delay and a generation check. Invalidate on close, disconnect and tab exit. Stop after failure until refresh or re-entry. Existing Activity still owns server actions.

Give servers and processes separate scroll areas. Either list may grow. Stacking them would force the operator to scroll past the first list to reach the second. In wide drawers, put server instances and connected clients on the left and local processes on the right. Each pane is keyboard focusable and fits the drawer height. Scrolling or refreshing either list must leave the other in place.

At drawer widths of 44 rem or less, keep **Servers & clients** and **Processes** above the scroll area. Show one pane at a time, starting with servers. Switching panes uses the existing samples and preserves the selection on refresh. The choice affects only the narrow layout. Keep both panes mounted so a resize does not recreate the lists.

Use the shell typeface, tabular numbers and theme tokens (Moonrockz light background #f8faff, text #0c172e, muted text #4a5c7d, accent #e7eef9, warning text from the theme). Align names left and keep state in text. Reserve emphasis for recovery. Wrap narrow rows without a second horizontal page scroll.

### UI-2. Activity mockup

Open the [interactive mockup](mockups/activity.html). **Large lists** shows eight servers and 64 analysis slots. Scroll either pane to the end and check that the other stays in place. Compare the [desktop layout](mockups/activity-1120.png) with the phone views for [servers and clients](mockups/activity-390.png) and [processes](mockups/activity-processes-390.png). The mockup uses fictional data. Its scenario selector and notes are for design review only.

![Activity with eight server instances in the left pane and a 64-slot analysis pool in the right pane](mockups/activity-1120.png)

Select **Fixed pool** to see why a ready worker can coexist with a queue. Workspace affinity sends both waiting reads to slot 0. The pool counts include only analysis workers. The Codex and Claude Code rows show separate hosted turns.

Select **Recovery** and then **Refresh** to see slot 0 acquire a new PID while slot 1 remains at its restart limit. **Elastic preview** illustrates the planned #213 integration. **In process** shows the roster when the server handles analysis itself. Refresh advances the sample manually. The mockup never connects to a server or controls a process.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Short work falls between samples | Show current state and elapsed time. Keep Events for completed calls. |
| A process exits during retirement | Track ownership separately from scheduling and test delayed cleanup. |
| API compatibility | Add a command. Older clients ignore it and older servers retain the rest of Activity. |

## Migration Plan

Ship the server and bundle together. Roll back both without data migration. Check projection laws and real process boundaries. A declaration or arithmetic proof would not verify lifecycle ordering or transport behavior.
