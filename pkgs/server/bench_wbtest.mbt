///|
/// Builds a synthetic Markdown document of approximately `repeat_count * 255` bytes.
fn bench_large_markdown(title : String, repeat_count : Int32) -> String {
  let out = StringBuilder()
  out.write_string(
    "---\ntype: Concept\ntitle: \{title}\ndescription: Large benchmark document.\n---\n\n# \{title}\n\n",
  )
  let para = "The hub delegates workspace-scaling analysis to a supervised worker process so interactive SignalR pings, workspace listings, and single-document views remain responsive on repositories containing hundreds of documents and megabyte specifications.\n\n"
  for i in 0..<repeat_count {
    if i % 64 == 0 {
      out.write_string("## Section \{i / 64 + 1}\n\n")
    }
    out.write_string(para)
  }
  out.to_string()
}

///|
/// Seeds a synthetic workspace with `small_docs` KB docs, 1 `kb/index.md`,
/// 2 OpenSpec docs, and optional two large docs (each ~`large_repeats * 255` bytes).
async fn seed_bench_workspace(
  root : String,
  small_docs : Int32,
  large_repeats : Int32,
) -> Unit {
  seed_synthetic_workspace(root, small_docs)
  if large_repeats > 0 {
    @fs.write_file(
      "\{root}/kb/large-alpha.md",
      bench_large_markdown("Large Alpha", large_repeats),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{root}/kb/large-beta.md",
      bench_large_markdown("Large Beta", large_repeats),
      create_mode=CreateOrTruncate,
    )
  }
}

///|
/// Builds a valid synthetic JSON payload of approximately `target_bytes` bytes
/// to measure hub-side `@json.parse` cost near `FrameByteLimit` (P3-5).
fn build_large_json_reply(target_bytes : Int32) -> String {
  let out = StringBuilder(capacity=target_bytes + 1024)
  out.write_string("{\"items\":[")
  let entry = "{\"path\":\"kb/doc.md\",\"kind\":\"Paragraph\",\"text\":\"The supervised analysis worker bounds every reply below FrameByteLimit so hub JSON parsing stays predictable.\"}"
  let mut written = 12
  let mut first = true
  while written + entry.length() + 4 < target_bytes {
    if !first {
      out.write_char(',')
      written += 1
    }
    first = false
    out.write_string(entry)
    written += entry.length()
  }
  out.write_string("]}")
  out.to_string()
}

///|
/// Writes `count` Markdown files that are in no bundle, 30 in each folder
/// `notes-<n>` of the workspace root.
async fn seed_markdown_outside_bundles(root : String, count : Int32) -> Unit {
  for i in 0..<count {
    let folder = "\{root}/notes-\{i / 30}"
    @fs.mkdir(folder, permission=0o755, recursive=true, allow_exist=true)
    @fs.write_file(
      "\{folder}/note-\{i}.md",
      "# Note \{i}\n\nA note that is in no bundle.\n",
      create_mode=CreateOrTruncate,
    )
  }
}

///|
/// Declares a Wasm extension in the committed configuration of the workspace,
/// and writes its module file. The module is not a program that a host can
/// run: the declaration is what stops the cache of the scorecards.
async fn seed_declared_extension(root : String) -> Unit {
  @fs.mkdir(
    "\{root}/extensions",
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.write_file(
    "\{root}/extensions/team-checks.wasm",
    module_bytes,
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    "\{root}/mission-control.toml",
    "[kb.extensions.team-checks]\nfile = \"extensions/team-checks.wasm\"\n",
    create_mode=CreateOrTruncate,
  )
}

///|
/// The number of bytes of the JSON of a reply with 1,000 problems of one
/// document, each with this text as its message. A text that is longer than
/// the limit of a message is cut, as the server cuts it.
fn bench_problems_reply_bytes(
  workspace : @app.WorkspaceId,
  text : String,
) -> Int32 raise {
  let problems : Array[@app.WireProblem] = []
  for line in 1..<=@app.max_workspace_problems {
    problems.push(
      @app.WireProblem(
        severity=Warning,
        source=Rule(rule="openspec-requirement-not-ears"),
        subject=Document(
          path="openspec/changes/add-status/specs/status/spec.md",
        ),
        line~,
        message=@app.ProblemMessage::cut(text),
      ),
    )
  }
  let reply = @app.WorkspaceProblems::of_all(
    workspace~,
    problems=ReadOnlyArray::from_array(problems),
  )
  @utf8.encode(reply.to_json().stringify()).length()
}

///|
/// Measures all 10 phase timings required by `mise run bench:server` (Task 7.2),
/// and the numbers of the list of problems (`add-problems-panel`, task 2.5).
/// In normal `moon test` runs (`MISSION_CONTROL_BENCH_SERVER` unset), runs a tiny
/// 5-document smoke pass so the benchmark harness stays continuously tested.
async test "bench server phases" {
  let full_mode = @env.get_env_var("MISSION_CONTROL_BENCH_SERVER") == Some("1")
  let small_docs = if full_mode { 295 } else { 3 }
  let large_repeats = if full_mode { 4_200 } else { 0 }
  let outside_docs = if full_mode { 300 } else { 3 }
  let reply_bytes = if full_mode {
    // Near the default 16 MiB FrameByteLimit (P3-5).
    16 * 1024 * 1024 - 4096
  } else {
    8 * 1024
  }
  with_workspace_app(
    "bench-server-phases",
    async fn(ws_dir) { seed_bench_workspace(ws_dir, small_docs, large_repeats) },
    async fn(app, ws_ref, ws_dir) {
      let ws_root = app.resolve_workspace_root(ws_ref)
      let paths = CommentsPaths(ws_root)
      let listings = Listings(paths)

      // 1. Cold phase timings: rule_plan_ms, views_ms, score_ms (using real wall-clock)
      let real_cache = AnalysisCache(now=system_time)
      let cold_rt : AnalysisRuntime = {
        ..app.in_process_analysis_runtime(ws_ref.workspace),
        cache: real_cache,
      }
      ignore(exec_list_workspace_intent(cold_rt, ws_ref.workspace, ws_root))
      ignore(exec_evaluate_all_scorecards(cold_rt, ws_ref.workspace, ws_root))
      let rule_plan_ms = real_cache.stats.rule_plan_ms
      let views_ms = real_cache.stats.views_ms
      let score_ms = real_cache.stats.score_ms

      // 2. Warm handle-open stat_walk_ms (P2-8)
      real_cache.stats.stat_walk_ms = 0L
      let warm_rt : AnalysisRuntime = {
        ..app.in_process_analysis_runtime(ws_ref.workspace),
        cache: real_cache,
      }
      ignore(
        warm_rt.cache.load_or_refresh_workspace(
          workspace_id=ws_ref.workspace,
          paths,
          listings,
          limits=warm_rt.classifier_limits,
          extensions=warm_rt.extensions,
          generation=warm_rt.generation,
          force_rehash=false,
        ),
      )
      let stat_walk_ms = real_cache.stats.stat_walk_ms

      // 3. Cold bundle_parse_ms and validate_ms over the KB bundle
      let (kb_texts, _) = read_bundle_markdown_files(
        paths,
        listings,
        "kb",
        ["openspec"],
        max_files=default_max_bundle_markdown_files,
      )
      let kb_set = @okf.DocumentSet::of_texts(kb_texts[:])
      let kb_root = @okf.StoreDir("kb")
      let kb_label = @okf.BundleLabel("kb")
      let t_parse = @async.now()
      let kb_bundle = @okf.load_bundle(kb_set, root=kb_root, label=kb_label)
      let bundle_parse_ms = @async.now() - t_parse

      let clock = @okf.FixedClock(
        @okf.Instant::parse("2026-01-01T00:00:00Z").unwrap(),
      )
      let knowledge = @okf.Knowledge([kb_bundle])
      let rules = [okf_conformance_of(kb_bundle)]
      let t_validate = @async.now()
      ignore(@knowledge.validate(knowledge, rules[:], clock))
      let validate_ms = @async.now() - t_validate

      // 4. Hub-side @json.parse cost near FrameByteLimit (P3-5)
      let huge_reply = build_large_json_reply(reply_bytes)
      let t_hub_parse = @async.now()
      ignore(@json.parse(huge_reply))
      let hub_max_reply_parse_ms = @async.now() - t_hub_parse

      // 5. Worker-backed max_hub_ping_ms, warm_board_ms, edit_1_doc_ms
      let mut max_hub_ping_ms = 0L
      let mut warm_board_ms = 0L
      let mut edit_1_doc_ms = 0L
      let mut problems_warm_ms = 0L
      let mut problems_outside_first_ms = 0L
      let mut problems_outside_warm_ms = 0L
      let mut problems_extension_first_ms = 0L
      let mut problems_extension_repeat_ms = 0L
      @async.with_task_group(pool_group => {
        let pool = match @env.get_env_var("MISSION_CONTROL_BENCH_CLI") {
          Some(cli_path) if !cli_path.is_empty() => {
            let starter : Starter = if cli_path.has_suffix(".wasm") {
              {
                program: "moonrun",
                args: [cli_path, "--", "__analysis-worker"],
              }
            } else {
              { program: cli_path, args: ["__analysis-worker"], }
            }
            WorkerPool::from_starter(
              pool_group,
              starter,
              app_version=@contracts.version().to_string(),
              now=system_time,
              log=_ => (),
            )
          }
          _ => {
            let driver : InMemoryPipeWorkerDriver[Unit] = {
              group: pool_group,
              app_version: app.version.to_string(),
              frame_limit: @core.FrameByteLimit::default(),
              next_pid: Ref(7000),
            }
            WorkerPool(
              pool_group,
              driver as &WorkerDriver,
              app_version=app.version.to_string(),
              now=app.now,
            )
          }
        }
        app.worker_pool.val = Some(pool)
        defer @async.protect_from_cancel(() => {
          pool.shutdown()
          app.worker_pool.val = None
        })

        // Cold concurrent board load while polling app.info() every 50 ms
        let done = Ref(false)
        let max_ping = Ref(0L)
        @async.with_task_group(load_group => {
          load_group.spawn_bg(() => {
            let mut ran = 0
            while !done.val || ran == 0 {
              let t0 = @async.now()
              ignore(app.info())
              let elapsed = @async.now() - t0
              if elapsed > max_ping.val {
                max_ping.val = elapsed
              }
              ran += 1
              if !done.val {
                @async.sleep(50)
              }
            }
          })
          ignore(
            @async.all([
              () => ignore(app.list_workspace_intent(ws_ref)),
              () => ignore(app.list_workspace_dictionary(ws_ref)),
              () => ignore(app.evaluate_workspace_sdlc(ws_ref)),
              () => ignore(app.list_workspace_knowledge(ws_ref)),
            ]),
          )
          done.val = true
        })
        max_hub_ping_ms = max_ping.val

        // Warm board load (intent + sdlc)
        let t_warm = @async.now()
        ignore(app.list_workspace_intent(ws_ref))
        ignore(app.evaluate_workspace_sdlc(ws_ref))
        warm_board_ms = @async.now() - t_warm

        // Single-document edit + incremental reload
        @fs.write_file(
          "\{ws_dir}/kb/doc-0.md",
          "---\ntype: Concept\ntitle: Concept 0 Edited\ndescription: Updated concept 0\n---\n# Concept 0 Edited\n\nUpdated body for incremental benchmark.\n",
          create_mode=CreateOrTruncate,
        )
        let t_edit = @async.now()
        ignore(app.list_workspace_intent(ws_ref))
        ignore(app.evaluate_workspace_sdlc(ws_ref))
        edit_1_doc_ms = @async.now() - t_edit

        // 6. The list of problems. A call without a change: the evaluation of
        // the edit is in the cache.
        ignore(app.list_workspace_problems(ws_ref))
        let t_problems = @async.now()
        let before_outside = app.list_workspace_problems(ws_ref)
        problems_warm_ms = @async.now() - t_problems

        // Markdown files outside the bundles: the first call after the files
        // are new evaluates the rules, and the next call only lists the
        // folders.
        seed_markdown_outside_bundles(ws_dir, outside_docs)
        let t_outside = @async.now()
        let with_outside = app.list_workspace_problems(ws_ref)
        problems_outside_first_ms = @async.now() - t_outside
        let t_outside_warm = @async.now()
        ignore(app.list_workspace_problems(ws_ref))
        problems_outside_warm_ms = @async.now() - t_outside_warm
        assert_eq(
          with_outside.counts.total() - before_outside.counts.total(),
          outside_docs.to_int64(),
        )

        // A workspace that declares a Wasm extension has no cache of the
        // scorecards: each call evaluates the rules.
        seed_declared_extension(ws_dir)
        let t_extension = @async.now()
        ignore(app.list_workspace_problems(ws_ref))
        problems_extension_first_ms = @async.now() - t_extension
        let t_extension_repeat = @async.now()
        ignore(app.list_workspace_problems(ws_ref))
        problems_extension_repeat_ms = @async.now() - t_extension_repeat
      })

      // 7. The size of a reply with 1,000 problems: with the message of a real
      // rule, and with messages at the limit whose characters have the longest
      // JSON form.
      let problems_reply_bytes = bench_problems_reply_bytes(
        ws_ref.workspace,
        "the requirement sentence `Status display SHALL show the value.` is not in EARS form",
      )
      let problems_reply_max_bytes = bench_problems_reply_bytes(
        ws_ref.workspace,
        "\"".repeat(20000),
      )

      assert_true(stat_walk_ms >= 0L)
      assert_true(rule_plan_ms >= 0L)
      assert_true(bundle_parse_ms >= 0L)
      assert_true(views_ms >= 0L)
      assert_true(validate_ms >= 0L)
      assert_true(score_ms >= 0L)
      assert_true(hub_max_reply_parse_ms >= 0L)
      assert_true(warm_board_ms >= 0L)
      assert_true(edit_1_doc_ms >= 0L)
      assert_true(max_hub_ping_ms >= 0L)
      assert_true(problems_warm_ms >= 0L)
      assert_true(problems_outside_first_ms >= 0L)
      assert_true(problems_outside_warm_ms >= 0L)
      assert_true(problems_extension_first_ms >= 0L)
      assert_true(problems_extension_repeat_ms >= 0L)
      assert_true(problems_reply_bytes <= problems_reply_max_bytes)
      assert_true(
        problems_reply_max_bytes < @core.FrameByteLimit::default().to_int(),
      )

      if full_mode {
        let payload : Json = {
          "stat_walk_ms": Json::number(stat_walk_ms.to_double()),
          "rule_plan_ms": Json::number(rule_plan_ms.to_double()),
          "bundle_parse_ms": Json::number(bundle_parse_ms.to_double()),
          "views_ms": Json::number(views_ms.to_double()),
          "validate_ms": Json::number(validate_ms.to_double()),
          "score_ms": Json::number(score_ms.to_double()),
          "hub_max_reply_parse_ms": Json::number(
            hub_max_reply_parse_ms.to_double(),
          ),
          "warm_board_ms": Json::number(warm_board_ms.to_double()),
          "edit_1_doc_ms": Json::number(edit_1_doc_ms.to_double()),
          "max_hub_ping_ms": Json::number(max_hub_ping_ms.to_double()),
          "problems_warm_ms": Json::number(problems_warm_ms.to_double()),
          "problems_outside_first_ms": Json::number(
            problems_outside_first_ms.to_double(),
          ),
          "problems_outside_warm_ms": Json::number(
            problems_outside_warm_ms.to_double(),
          ),
          "problems_extension_first_ms": Json::number(
            problems_extension_first_ms.to_double(),
          ),
          "problems_extension_repeat_ms": Json::number(
            problems_extension_repeat_ms.to_double(),
          ),
          "problems_reply_bytes": Json::number(problems_reply_bytes.to_double()),
          "problems_reply_max_bytes": Json::number(
            problems_reply_max_bytes.to_double(),
          ),
        }
        println("BENCH_SERVER_JSON:\{payload.stringify()}")
      }
    },
  )
}
