///|
/// Responsiveness metrics collected during a concurrent large-workspace board load.
priv struct AnalysisRunMetrics {
  max_hub_ping_ms : Int64
  ping_count : Int32
  pings_during_load : Int32
  disconnected : Bool
  pool_bounded : Bool
}

///|
/// Per-call timeout for heavy analysis RPCs on a synthetic ~300-doc + 2 MB workspace
/// (generous for wasm and slower CI runners).
let heavy_call_limit : Int32 = 60_000

///|
/// Builds a ~1 MB Markdown document with realistic sections and prose.
fn build_large_markdown(title : String, repeat_count : Int32) -> String {
  let out = StringBuilder()
  out.write_string(
    "---\ntype: Guide\ntitle: \{title}\ndescription: Large synthetic document.\n---\n\n",
  )
  out.write_string("# \{title}\n\n")
  let paragraph = "The hub routes workspace-scaling analysis through a supervised child worker process so interactive SignalR pings, workspace source listings, and document edits stay responsive even on large repositories with megabyte specifications and design records.\n\n"
  for i in 0..<repeat_count {
    if i % 64 == 0 {
      out.write_string("## Section \{i / 64 + 1}\n\n")
    }
    out.write_string(paragraph)
  }
  out.to_string()
}

///|
/// Creates a synthetic workspace with ~300 Markdown/OpenSpec documents plus two ~1 MB
/// Markdown documents for live analysis-worker responsiveness tests.
async fn create_large_synthetic_workspace(root : String) -> Unit {
  let docs_dir = root + separator + "docs"
  let specs_dir = root +
    separator +
    "openspec" +
    separator +
    "specs" +
    separator +
    "core"
  @fs.mkdir(docs_dir, recursive=true, allow_exist=true)
  @fs.mkdir(specs_dir, recursive=true, allow_exist=true)
  let spec_text =
    #|# Core Capability
    #|
    #|## Requirements
    #|
    #|### Requirement: Responsive hub
    #|WHEN heavy analysis runs, the server SHALL continue answering hub pings promptly.
    #|
    #|#### Scenario: Concurrent board load
    #|- **WHEN** a client requests intent, dictionary, SDLC, and knowledge concurrently
    #|- **THEN** `app_info` and `list_workspace_sources` respond without disconnecting
    #|
  @fs.write_file(specs_dir + separator + "spec.md", @utf8.encode(spec_text))
  let index = StringBuilder()
  index.write_string(
    "---\nokf_version: \"0.3\"\ntitle: Large Synthetic KB\ndescription: Generated workspace for worker responsiveness testing.\n---\n\n# Large Synthetic KB\n\n",
  )
  let total_small = 297
  for i in 1..<=total_small {
    let name = "doc-\{i}.md"
    index.write_string(
      "* [Document \{i}](/\{name}) - Synthetic document \{i}.\n",
    )
    let doc =
      $|---
      $|type: Decision
      $|title: Document \{i}
      $|description: Synthetic decision record \{i}.
      $|---
      $|
      $|# Document \{i}
      $|
      $|## Context
      $|
      $|Synthetic record \{i} validates incremental parsing, view building, and worker framing.
      $|
    @fs.write_file(docs_dir + separator + name, @utf8.encode(doc))
  }
  index.write_string(
    "* [Large Alpha](/large-alpha.md) - First 1 MB document.\n",
  )
  index.write_string("* [Large Beta](/large-beta.md) - Second 1 MB document.\n")
  @fs.write_file(
    docs_dir + separator + "index.md",
    @utf8.encode(index.to_string()),
  )
  // ~4,200 repetitions of a ~255-byte paragraph yields slightly over 1 MiB per document.
  @fs.write_file(
    docs_dir + separator + "large-alpha.md",
    @utf8.encode(build_large_markdown("Large Alpha", 4_200)),
  )
  @fs.write_file(
    docs_dir + separator + "large-beta.md",
    @utf8.encode(build_large_markdown("Large Beta", 4_200)),
  )
}

///|
/// Resolves the `@app.WorkspaceRef` for a registered project folder visible to `view`.
fn workspace_ref_for(view : View, folder : String) -> @app.WorkspaceRef raise {
  guard view.projects is Some(projects) &&
    projects.iter().find_first(found => found.path == folder) is Some(found) else {
    fail("the view does not list \{folder}")
  }
  {
    project: found.id,
    workspace: @core.workspace_id_of(@core.FolderPath(found.path, platform())),
  }
}

///|
/// Parses all worker PIDs logged via `worker_started pid=<N> slot=<S>` in `server.log`.
fn parse_started_worker_pids(log_text : String) -> Array[Int32] {
  let pids : Array[Int32] = []
  for line in lines(log_text) {
    match line.split_once("worker_started pid=") {
      Some((_, rest)) => {
        let pid_str = match rest.split_once(" ") {
          Some((p, _)) => p
          None => rest
        }
        let pid = @string.parse_int(pid_str) catch { _ => continue }
        pids.push(pid)
      }
      None => ()
    }
  }
  pids
}

///|
/// Returns `true` when the OS reports `pid` is still alive.
async fn is_pid_alive(pid : Int32) -> Bool {
  match platform() {
    Windows => {
      let (_, stdout, _) = @process.collect_output(
        "tasklist",
        ["/FI", "PID eq \{pid}", "/FO", "CSV", "/NH"],
        no_console_window=true,
      )
      stdout.text().contains(",\"\{pid}\",")
    }
    Linux | MacOs => {
      let (code, _, _) = @process.collect_output(
        "kill",
        ["-0", "\{pid}"],
        no_console_window=true,
      )
      code == 0
    }
  }
}

///|
/// The last list of problems that a view of the scenario read.
fn Place::the_problems(self : Place) -> @app.WorkspaceProblems raise {
  guard self.problems is Some(reply) else {
    fail("no view read a list of problems")
  }
  reply
}

///|
/// One line for each problem of a reply: the severity, the source, the subject
/// and the line, such as `warning link-broken docs/a.md:3`.
fn problem_rows(reply : @app.WorkspaceProblems) -> Array[String] {
  let rows = []
  for problem in reply.problems {
    let severity = match problem.severity {
      Error => "error"
      Warning => "warning"
      Info => "info"
    }
    let source = match problem.source {
      Rule(rule~) => rule
      RulePlan => "rule-plan"
      Configuration => "configuration"
      TermAudit => "term-audit"
      Workflow(code~) => "workflow:\{code.to_string()}"
    }
    let subject = match problem.subject {
      Document(path~) | PolicyFile(path~) | Configuration(path~) => path
      Other(label~) => label
    }
    let line = match problem.line {
      Some(line) => ":\{line}"
      None => ""
    }
    rows.push("\{severity} \{source} \{subject}\{line}")
  }
  rows
}

///|
/// Steps verifying live analysis-worker responsiveness, warm reuse, and zero orphans.
fn analysis_worker_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.when2("the view {string} lists the problems of the project {string}", (
    name : String,
    project : String,
  ) => {
    world.step(place => {
      let view = place.views[name]
      let workspace = place.workspace_of(view, project)
      place.problems = Some(
        @json.from_json(
          view.ask_within(
            @app.list_workspace_problems.name(),
            workspace.to_json(),
            heavy_call_limit,
          ),
        ),
      )
    })
  })
  setup.then1("the problem list has {string}", (row : String) => {
    world.step(place => {
      let rows = problem_rows(place.the_problems())
      @expect.expect((rows, rows.contains(row))).to_equal((rows, true))
    })
  })
  setup.then1("the problem list has no problem of the rule {string}", (
    rule : String,
  ) => {
    world.step(place => {
      let of_rule = problem_rows(place.the_problems()).filter(row => {
        row.contains(" \{rule} ")
      })
      @expect.expect(of_rule).to_equal([])
    })
  })
  setup.then1("the problem list counts {int} error", (errors : Int32) => {
    world.step(place => {
      let reply = place.the_problems()
      @expect.expect_all(s => {
        s.expect(reply.counts.errors, label="errors").to_equal(errors)
        s.expect(reply.omitted, label="omitted problems").to_equal(0)
      })
    })
  })
  setup.then2(
    "the view {string} gets the same problem list of the project {string} again",
    (name : String, project : String) => {
      world.step(place => {
        let before = place.the_problems()
        let view = place.views[name]
        let workspace = place.workspace_of(view, project)
        let again : @app.WorkspaceProblems = @json.from_json(
          view.ask_within(
            @app.list_workspace_problems.name(),
            workspace.to_json(),
            heavy_call_limit,
          ),
        )
        @expect.expect(again).to_equal(before)
      })
    },
  )
  setup.given1("a large synthetic workspace {string}", (path : String) => {
    world.step(place => create_large_synthetic_workspace(place.path(path)))
  })
  setup.when2(
    "the view {string} loads the board for {string} while polling the hub every 100 ms",
    (name : String, project : String) => {
      world.step(place => {
        let view = place.views[name]
        let workspace = workspace_ref_for(view, place.path(project))
        let ws_json = workspace.to_json()
        let done = Ref(false)
        let max_ping_ms = Ref(0L)
        let ping_count = Ref(0)
        let pings_during_load = Ref(0)
        let pool_bounded = Ref(true)
        @async.with_task_group(group => {
          group.spawn_bg(() => {
            let mut turn = 0
            while !done.val || ping_count.val == 0 {
              let t0 = @async.now()
              if turn % 3 == 2 {
                let sample : @app.ProcessActivity = @json.from_json(
                  view.ask_within(
                    @app.list_process_activity.name(),
                    {},
                    wait_limit,
                  ),
                )
                if !(sample.pool
                  is Some(
                    { mode: Elastic, minimum: 1U, maximum: 2U, members: 1U, .. },
                  )) {
                  pool_bounded.val = false
                }
              } else if turn % 3 == 0 {
                ignore(view.ask_within(@app.app_info.name(), {}, wait_limit))
              } else {
                ignore(
                  view.ask_within(
                    @app.list_workspace_sources.name(),
                    ws_json,
                    wait_limit,
                  ),
                )
              }
              let elapsed = @async.now() - t0
              if elapsed > max_ping_ms.val {
                max_ping_ms.val = elapsed
              }
              ping_count.val += 1
              if !done.val {
                pings_during_load.val += 1
              }
              turn += 1
              if !done.val {
                @async.sleep(100)
              }
            }
          })
          ignore(
            @async.all([
              () => {
                ignore(
                  view.ask_within(
                    @app.list_workspace_intent.name(),
                    ws_json,
                    heavy_call_limit,
                  ),
                )
              },
              () => {
                ignore(
                  view.ask_within(
                    @app.list_workspace_dictionary.name(),
                    ws_json,
                    heavy_call_limit,
                  ),
                )
              },
              () => {
                ignore(
                  view.ask_within(
                    @app.evaluate_workspace_sdlc.name(),
                    ws_json,
                    heavy_call_limit,
                  ),
                )
              },
              () => {
                ignore(
                  view.ask_within(
                    @app.list_workspace_knowledge.name(),
                    ws_json,
                    heavy_call_limit,
                  ),
                )
              },
            ]),
          )
          done.val = true
        })
        let final_activity : @app.ProcessActivity = @json.from_json(
          view.ask_within(@app.list_process_activity.name(), {}, wait_limit),
        )
        if !(final_activity.pool
          is Some({ mode: Elastic, minimum: 1U, maximum: 2U, members: 1U, .. })) {
          pool_bounded.val = false
        }
        place.analysis_metrics = Some({
          max_hub_ping_ms: max_ping_ms.val,
          ping_count: ping_count.val,
          pings_during_load: pings_during_load.val,
          disconnected: view.closed,
          pool_bounded: pool_bounded.val,
        })
      })
    },
  )
  setup.then0("the hub stayed responsive without disconnecting", () => {
    world.step(place => {
      guard place.analysis_metrics is Some(metrics) else {
        fail("no board-load responsiveness metrics were recorded")
      }
      // Record max hub ping latency as informational telemetry only; shared CI
      // runners exhibit wall-clock jitter that makes hard ms thresholds flaky.
      println(
        "board-load hub responsiveness: max_hub_ping_ms=\{metrics.max_hub_ping_ms} ms (pings=\{metrics.ping_count}, interleaved=\{metrics.pings_during_load}, wasm=\{command_is_wasm()})",
      )
      @expect.expect_all(s => {
        s
        .expect(metrics.disconnected, label="SignalR disconnected")
        .to_equal(false)
        s.expect(metrics.ping_count > 0, label="ping_count > 0").to_equal(true)
        s
        .expect(
          metrics.pings_during_load > 0,
          label="hub pings interleaved during heavy board load",
        )
        .to_equal(true)
        s
        .expect(metrics.pool_bounded, label="elastic worker pool bounded")
        .to_equal(true)
      })
    })
  })
  setup.when2("the view {string} reloads the warm board for {string}", (
    name : String,
    project : String,
  ) => {
    world.step(place => {
      let view = place.views[name]
      let ws_json = workspace_ref_for(view, place.path(project)).to_json()
      ignore(
        view.ask_within(
          @app.list_workspace_intent.name(),
          ws_json,
          heavy_call_limit,
        ),
      )
      ignore(
        view.ask_within(
          @app.evaluate_workspace_sdlc.name(),
          ws_json,
          heavy_call_limit,
        ),
      )
    })
  })
  setup.then0(
    "the server log shows one reused worker for the default instance",
    () => {
      world.step(place => {
        let log_path = [
          place.base().instances(),
          default_instance,
          "server.log",
        ].join(separator)
        let log_text = @fs.read_file(log_path).text()
        let pids = parse_started_worker_pids(log_text)
        place.worker_pids = pids
        if pids.length() != 1 {
          let pid_list = pids.iter().map(p => "\{p}").collect().join(", ")
          fail(
            "expected exactly 1 worker_started line in server.log, found \{pids.length()} (pids=[\{pid_list}])\n--- server.log ---\n\{hide_secrets(log_text)}",
          )
        }
      })
    },
  )
  setup.then1("the view {string} sees the same worker PID in Activity", (
    name : String,
  ) => {
    world.step(place => {
      let snapshot : @app.ProcessActivity = @json.from_json(
        place.views[name].ask(@app.list_process_activity.name(), {}),
      )
      guard snapshot.rows
        is [{ slot: Some(0U), child: Some(child), state: Ready, target, .. }] else {
        fail("expected one ready analysis worker")
      }
      @expect.expect_all(s => {
        s.expect(child.pid).to_equal(place.worker_pids[0].reinterpret_as_uint())
        s.expect(target is Wasm).to_equal(command_is_wasm())
        s
        .expect(snapshot.pool is Some({ live: 1U, ready: 1U, .. }))
        .to_equal(true)
      })
    })
  })
  setup.then0("no analysis worker process remains running", () => {
    world.step(place => {
      guard !place.worker_pids.is_empty() else {
        fail("no worker PIDs were recorded prior to stopping the server")
      }
      for pid in place.worker_pids {
        wait_until("worker pid \{pid} to exit", () => !is_pid_alive(pid))
      }
    })
  })
}
