///|
/// Pick four real workspace paths that cover all four modulo slots and split
/// 2:2 in the elastic pair. Random temporary directory prefixes otherwise
/// give one trial a much more favorable assignment than another.
async fn worker_bench_targets(
  case : Case,
  width : Int32,
) -> (@core.ProjectList, Array[@app.WorkspaceRef]) {
  let mut projects = @core.ProjectList::empty()
  let targets : Array[@app.WorkspaceRef] = []
  let four = try! @core.PoolSize(4)
  let pair = try! @core.Membership([
    try! @core.Slot::from_int(0),
    try! @core.Slot::from_int(1),
  ])
  for i in 0..<512 {
    let slot = targets.length()
    let name = "worker-bench-\{i}"
    let root = @core.FolderPath(below(case.folder, name), test_platform())
    let workspace = @core.workspace_id_of(root)
    if @core.slot_for_workspace(workspace, four) != slot ||
      pair.select(@core.workspace_hash(workspace)).to_int() != slot % 2 {
      continue
    }
    seed_bench_workspace(case.make(name), 145, 1050)
    let (next, admission, _) = projects.admit(
      PlainFolder(@core.ValidatedFolder::of_path(root)),
      title=@app.ProjectTitle(name),
      caption=None,
      millis(1000L),
    )
    projects = next
    match admission {
      Added(entry, _) | Existing(entry, _) =>
        targets.push({ project: entry.id, workspace, })
    }
    if targets.length() == width {
      break
    }
  }
  assert_eq(targets.length(), width)
  (projects, targets)
}

///|
fn worker_bench_p95(samples : Array[Int64]) -> Json {
  if samples.is_empty() {
    return Json::null()
  }
  samples.sort()
  Json::number(samples[(samples.length() * 95 - 1) / 100].to_double())
}

///|
/// Manual run only. Use MISSION_CONTROL_BENCH_WORKERS=fixed1, fixed2,
/// fixed4, elastic, or saturation, plus the path in MISSION_CONTROL_BENCH_CLI.
/// MISSION_CONTROL_BENCH_KEYS selects hot, pair or four (default).
/// Pool startup and cache warming count against the measured time.
async test "manual process worker throughput and admission" {
  guard @env.get_env_var("MISSION_CONTROL_BENCH_WORKERS") is Some(trial) else {
    return
  }
  guard @env.get_env_var("MISSION_CONTROL_BENCH_CLI") is Some(cli) &&
    !cli.is_empty() else {
    fail("set MISSION_CONTROL_BENCH_CLI to the CLI under test")
  }
  let workload = @env.get_env_var("MISSION_CONTROL_BENCH_KEYS").unwrap_or(
    "four",
  )
  let width = match workload {
    "hot" => 1
    "pair" => 2
    "four" => 4
    _ => fail("unknown worker workload: \{workload}")
  }
  let fixed = match trial {
    "fixed1" => Some(try! @core.PoolSize(1))
    "fixed2" => Some(try! @core.PoolSize(2))
    "fixed4" => Some(try! @core.PoolSize(4))
    "elastic" | "saturation" => None
    _ => fail("unknown worker benchmark: \{trial}")
  }
  let starter : Starter = if cli.has_suffix(".wasm") {
    { program: "moonrun", args: [cli, "--", "__analysis-worker"], }
  } else {
    { program: cli, args: ["__analysis-worker"], }
  }
  with_case(async fn(case) {
    let (projects, targets) = worker_bench_targets(case, width)
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        @contracts.version(),
        projects,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env=@core.HostEnv::empty(test_platform()),
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=system_time,
      )
      let batch : Array[Int64] = []
      let interactive : Array[Int64] = []
      let active : Array[Int64] = []
      let latencies : Array[Int64] = []
      let mut peak_live = 0
      let mut peak_pending = 0
      let mut peak_waiting = 0
      let mut peak_ready = 0
      let cache : Map[String, Int32] = Map([])
      let mut summaries = 0
      let mut starts = 0
      let mut exits = 0
      let mut removals = 0
      let mut growth = 0
      let mut handoffs = 0
      let mut rejected = 0
      let mut admission_timeout = 0
      let mut queued_timeout = 0
      let mut execution_timeout = 0
      let pool = WorkerPool::from_starter(
        group,
        starter,
        app_version=app.version.to_string(),
        pool_size?=fixed,
        policy=@core.AnalysisPoolPolicy(),
        queue_wait=(priority, wait) => {
          match priority {
            Batch => batch.push(wait)
            Interactive => interactive.push(wait)
          }
        },
        measure=m => {
          peak_live = peak_live.max(m.live)
          peak_pending = peak_pending.max(m.pending)
          peak_waiting = peak_waiting.max(m.waiting)
          peak_ready = peak_ready.max(m.ready)
          match m.reason {
            Completed(_, ms) => active.push(ms)
            Grew(_) => growth += 1
            Removed(_) => removals += 1
            Handoff => handoffs += 1
            Rejected => rejected += 1
            DeadlineExpired(Admission) => admission_timeout += 1
            DeadlineExpired(Queued) => queued_timeout += 1
            DeadlineExpired(Execution) => execution_timeout += 1
            _ => ()
          }
        },
        log=line => {
          if line.has_prefix("worker_started ") {
            starts += 1
          }
          if line.has_prefix("worker_exited ") {
            exits += 1
          }
          if line.contains("analysis_cache_summary ") {
            summaries += 1
            for token in line.split(" ") {
              let parts = token.split("=").to_array()
              if parts.length() == 2 {
                let field = parts[0].to_owned()
                let value = @string.parse_int(parts[1]) catch { _ => continue }
                cache[field] = cache.get_or_default(field, 0) + value
              }
            }
          }
        },
      )
      app.worker_pool.val = Some(pool)
      defer @async.protect_from_cancel(() => pool.shutdown())
      let mut done = false
      let mut max_hub_ms = 0L
      let mut pings = 0
      let mut failures = 0
      let mut elapsed = 0L
      let count = if trial == "saturation" { 112 } else { 48 }
      let start = @async.now()
      @async.with_task_group(run => {
        run.spawn_bg(() => {
          while !done {
            let due = @async.now() + 10L
            @async.sleep(10)
            ignore(app.call(@app.app_info.name(), no_request.to_json()))
            max_hub_ms = max_hub_ms.max(@async.now() - due)
            pings += 1
          }
        })
        @async.with_task_group(calls => {
          for i in 0..<count {
            let target = targets[i % width]
            let kind = i / width % 4
            calls.spawn_bg(() => {
              let submitted = @async.now()
              try {
                match kind {
                  0 => ignore(app.evaluate_workspace_sdlc(target))
                  1 => ignore(app.list_workspace_intent(target))
                  2 => ignore(app.list_workspace_dictionary(target))
                  _ =>
                    ignore(
                      app.read_resource_view({
                        workspace: target,
                        path: "kb/doc-0.md",
                      }),
                    )
                }
              } catch {
                Refusal(reason) if trial == "saturation" &&
                  (
                    reason == WorkerPoolError::Overloaded.message() ||
                    reason == WorkerPoolError::AdmissionTimedOut.message()
                  ) => {
                  failures += 1
                  return
                }
                Refusal(reason) => fail(reason)
              }
              latencies.push(@async.now() - submitted)
            })
          }
        })
        elapsed = @async.now() - start
        done = true
      })
      assert_eq(latencies.length() + failures, count)
      assert_eq(failures, rejected + admission_timeout)
      assert_true(pings > 0 && elapsed > 0L)
      pool.shutdown()
      let cache_stat = (name : String) => {
        match cache.get(name) {
          Some(value) => Json::number(value.to_double())
          None => Json::null()
        }
      }
      let payload : Json = {
        "workload": Json::string(workload),
        "process_starts": Json::number(starts.to_double()),
        "process_exits": Json::number(exits.to_double()),
        "retirements": Json::number(removals.to_double()),
        "cache_summaries": Json::number(summaries.to_double()),
        "docs_reparsed": cache_stat("docs_reparsed"),
        "views_built": cache_stat("views_built"),
        "intent_computations": cache_stat("intent_computations"),
        "scorecard_computations": cache_stat("scorecard_computations"),
        "trial": Json::string(trial),
        "requests": Json::number(count.to_double()),
        "successful": Json::number(latencies.length().to_double()),
        "elapsed_ms": Json::number(elapsed.to_double()),
        "successful_per_second": Json::number(
          latencies.length().to_double() * 1000.0 / elapsed.to_double(),
        ),
        "batch_wait_p95_ms": worker_bench_p95(batch),
        "interactive_wait_p95_ms": worker_bench_p95(interactive),
        "active_p95_ms": worker_bench_p95(active),
        "latency_p95_ms": worker_bench_p95(latencies),
        "max_hub_ms": Json::number(max_hub_ms.to_double()),
        "hub_pings": Json::number(pings.to_double()),
        "peak_live": Json::number(peak_live.to_double()),
        "peak_ready": Json::number(peak_ready.to_double()),
        "peak_pending": Json::number(peak_pending.to_double()),
        "peak_waiting": Json::number(peak_waiting.to_double()),
        "growth": Json::number(growth.to_double()),
        "handoffs": Json::number(handoffs.to_double()),
        "rejected": Json::number(rejected.to_double()),
        "admission_timeout": Json::number(admission_timeout.to_double()),
        "queued_timeout": Json::number(queued_timeout.to_double()),
        "execution_timeout": Json::number(execution_timeout.to_double()),
      }
      println("BENCH_WORKERS_JSON:\{payload.stringify()}")
    })
  })
}
