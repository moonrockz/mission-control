///|
/// In-memory pipe-backed `WorkerSession` running the REAL `run_analysis_worker_io`
/// loop in a background coroutine — exercises the full JSON framing, `Hello`
/// handshake, `Call` envelope forwarding (`host_env`, `project_extensions`,
/// limits), and `FrameByteLimit` check without spawning an external binary.
priv struct InMemoryPipeWorkerSession {
  pid_val : Int32
  to_worker : @io.PipeWrite
  from_worker : @io.PipeRead
  codec : &@core.WorkerCodec
  frame_limit : @core.FrameByteLimit
  exited : Ref[Bool]
  exit_cond : @cond_var.Cond
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn pid(self) {
  self.pid_val
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn send_request(
  self,
  envelope,
) {
  let bytes = self.codec.encode_request(envelope) catch {
    err => raise CodecError(err)
  }
  write_length_prefixed_frame(self.to_worker, bytes, self.frame_limit)
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn recv_reply(self) {
  let bytes = read_length_prefixed_frame(self.from_worker, self.frame_limit)
  self.codec.decode_reply(bytes[:]) catch {
    err => raise CodecError(err)
  }
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn close_input(self) {
  self.to_worker.close()
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn kill(self) {
  self.to_worker.close()
  self.from_worker.close()
}

///|
impl WorkerSession for InMemoryPipeWorkerSession with fn wait_exit(self) {
  while !self.exited.val {
    self.exit_cond.wait()
  }
  0
}

///|
priv struct InMemoryPipeWorkerDriver[X] {
  group : @async.TaskGroup[X]
  app_version : String
  frame_limit : @core.FrameByteLimit
  next_pid : Ref[Int32]
}

///|
impl[X] WorkerDriver for InMemoryPipeWorkerDriver[X] with fn spawn(self, slot~) {
  ignore(slot)
  let (worker_in, hub_out) = @io.pipe()
  let (hub_in, worker_out) = @io.pipe()
  let exited = Ref(false)
  let exit_cond = @cond_var.Cond()
  let pid_val = self.next_pid.val
  self.next_pid.val += 1
  let group = self.group
  let app_version = self.app_version
  let frame_limit = self.frame_limit
  self.group.spawn_bg(no_wait=true, () => {
    defer {
      worker_in.close()
      worker_out.close()
      exited.val = true
      exit_cond.broadcast()
    }
    run_analysis_worker_io(
      worker_in,
      worker_out,
      reads=group,
      app_version~,
      frame_limit~,
    )
  })
  let session : InMemoryPipeWorkerSession = {
    pid_val,
    to_worker: hub_out,
    from_worker: hub_in,
    codec: @core.JsonWorkerCodec() as &@core.WorkerCodec,
    frame_limit,
    exited,
    exit_cond,
  }
  session as &WorkerSession
}

///|
/// Creates a synthetic workspace with `doc_count` KB Markdown concepts, 1 KB
/// `index.md`, and 2 OpenSpec Markdown documents (`doc_count + 3` total docs).
async fn seed_synthetic_workspace(root : String, doc_count : Int32) -> Unit {
  @fs.mkdir("\{root}/kb", permission=0o755, recursive=true, allow_exist=true)
  @fs.mkdir(
    "\{root}/openspec/changes/feat-alpha",
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    "\{root}/openspec/specs/core",
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.write_file(
    "\{root}/kb/index.md",
    "---\nokf_version: \"0.3\"\ntitle: Synthetic KB\n---\n# Synthetic KB\n",
    create_mode=CreateOrTruncate,
  )
  for i in 0..<doc_count {
    @fs.write_file(
      "\{root}/kb/doc-\{i}.md",
      "---\ntype: Concept\ntitle: Concept \{i}\ndescription: Synthetic concept \{i}\n---\n# Concept \{i}\n\nBody for concept \{i}.\n",
      create_mode=CreateOrTruncate,
    )
  }
  @fs.write_file(
    "\{root}/openspec/changes/feat-alpha/proposal.md",
    "# Proposal\n\n## Why\n\nSynthetic performance check.\n\n## What Changes\n\n- Keep analysis fast.\n",
    create_mode=CreateOrTruncate,
  )
  @fs.write_file(
    "\{root}/openspec/specs/core/spec.md",
    "# Core Spec\n\n### Requirement: Fast reads\nThe system SHALL answer quickly.\n",
    create_mode=CreateOrTruncate,
  )
}

///|
async test "AnalysisCache work counts: cold board load, warm repeat, single-file edit, and policy edit" {
  // 97 KB concepts + 1 kb/index.md + 2 openspec docs = 100 Markdown documents
  with_workspace_app(
    "cache-work-100",
    async fn(ws_dir) { seed_synthetic_workspace(ws_dir, 97) },
    async fn(app, ws_ref, ws_dir) {
      // 1. Cold board load: intent + dictionary + sdlc
      ignore(app.list_workspace_intent(ws_ref))
      ignore(app.list_workspace_dictionary(ws_ref))
      let sdlc1 = app.evaluate_workspace_sdlc(ws_ref)
      let stats = app.in_process_cache.stats
      assert_eq(stats.rule_plan_loads, 1)
      assert_eq(stats.views_built, 100)
      assert_eq(stats.intent_computations, 1)
      assert_eq(stats.scorecard_computations, 1)

      // 2. Warm repeat of intent + sdlc: 0 rule plan loads, 0 views built, 0 reparses
      let rp_before = stats.rule_plan_loads
      let views_before = stats.views_built
      let reparsed_before = stats.docs_reparsed
      let sc_before = stats.scorecard_computations
      ignore(app.list_workspace_intent(ws_ref))
      let sdlc2 = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(stats.rule_plan_loads - rp_before, 0)
      assert_eq(stats.views_built - views_before, 0)
      assert_eq(stats.docs_reparsed - reparsed_before, 0)
      assert_eq(stats.scorecard_computations - sc_before, 0)
      assert_eq(sdlc2, sdlc1)

      // 3. Single-file edit: 0 rule plan loads, 1 doc reparsed, 1 view rebuilt
      let rp_e = stats.rule_plan_loads
      let views_e = stats.views_built
      let reparsed_e = stats.docs_reparsed
      @fs.write_file(
        "\{ws_dir}/kb/doc-0.md",
        "---\ntype: Concept\ntitle: Concept 0 Edited\ndescription: Edited body\n---\n# Concept 0 Edited\n\nUpdated.\n",
        create_mode=CreateOrTruncate,
      )
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      assert_eq(stats.rule_plan_loads - rp_e, 0)
      assert_eq(stats.docs_reparsed - reparsed_e, 1)
      assert_eq(stats.views_built - views_e, 1)

      // 4. Policy file edit invalidates Layer 1 rule plans immediately
      let rp_p = stats.rule_plan_loads
      @fs.write_file(
        "\{ws_dir}/mission-control.toml",
        "[kb]\n",
        create_mode=CreateOrTruncate,
      )
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      assert_eq(stats.rule_plan_loads - rp_p, 1)
    },
  )
}

///|
async test "AnalysisCache scaling ratio: 4x workspace size stays strictly below 10x work" {
  let v1 = Ref(0)
  let v4 = Ref(0)
  with_workspace_app(
    "cache-scale-25",
    async fn(ws_dir) { seed_synthetic_workspace(ws_dir, 22) },
    async fn(app, ws_ref, _) {
      let start = app.in_process_cache.stats.views_built
      ignore(app.list_workspace_intent(ws_ref))
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      v1.val = app.in_process_cache.stats.views_built - start
    },
  )
  with_workspace_app(
    "cache-scale-100",
    async fn(ws_dir) { seed_synthetic_workspace(ws_dir, 97) },
    async fn(app, ws_ref, _) {
      let start = app.in_process_cache.stats.views_built
      ignore(app.list_workspace_intent(ws_ref))
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      v4.val = app.in_process_cache.stats.views_built - start
    },
  )
  assert_eq(v1.val, 25)
  assert_eq(v4.val, 100)
  assert_true(v4.val < v1.val * 10)
}

///|
async test "PooledWorkerExecutor and InProcessAnalysisExecutor return identical replies on mounted workspace (P1-3)" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("worker-parity-ws")
    let ext_kb = case.make("mounted-kb")
    let user_cfg = case.make("user-cfg")
    seed_synthetic_workspace(ws_dir, 4)
    @fs.mkdir(
      "\{ws_dir}/.mission-control/dictionary",
      recursive=true,
      allow_exist=true,
    )
    @fs.write_file(
      "\{ws_dir}/.mission-control/dictionary/team.ttl",
      "@prefix mc: <urn:mc:vocab#> .\n@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .\n<urn:acme:track> a rdfs:Class ; rdfs:label \"Discovery Track\" ; rdfs:subClassOf mc:Effort .\n<urn:acme:gate> rdfs:label \"Release Gate\" ; rdfs:subClassOf mc:Milestone .\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/index.md",
      "---\nokf_version: \"0.3\"\ntitle: External Mount\n---\n# External Mount\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/term.md",
      "---\ntype: Concept\ntitle: Mounted Term\ndescription: From user mount\n---\n# Mounted Term\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/beta.md",
      "---\ntype: Milestone\ntitle: Beta\nid: beta\narchived: true\n---\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/gate.md",
      "---\ntype: Release Gate\ntitle: Gate\nid: gate\nowner: Platform team\ntarget: 2027-01\nworkstream: /stream.md\nproducts: [/gone.md]\n---\n\n## Conditions\n\n- One team uses it.\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/stream.md",
      "---\ntype: Workstream\ntitle: Stream\nid: stream\n---\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ext_kb}/year.md",
      "---\ntype: Roadmap\ntitle: Year\nmilestones:\n  - milestone: /gate.md\n    confidence: high\n  - /beta.md\n  - /gone.md\n---\n",
      create_mode=CreateOrTruncate,
    )
    // A Windows path has a `\` between each two names, and TOML reads each one
    // as an escape.
    let escaped_ext = ext_kb.replace_all(old="\\", new="\\\\")
    @fs.write_file(
      "\{user_cfg}/mission-control.toml",
      "[workspace.mounts.team-kb]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"\{escaped_ext}\"\n",
      create_mode=CreateOrTruncate,
    )
    let host_env : @core.HostEnv = {
      platform,
      system_config_dir: None,
      user_config_dir: Some(@core.FolderPath(user_cfg, platform)),
      env_vars: [],
    }
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle("worker-parity"),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
    @async.with_task_group(group => {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )

      // 1. Run the operations in-process
      let in_intent = app.list_workspace_intent(ws_ref)
      let in_dict = app.list_workspace_dictionary(ws_ref)
      let in_knowledge = app.list_workspace_knowledge(ws_ref)
      let in_products = app.list_products(ws_ref)
      let in_sdlc = app.evaluate_workspace_sdlc(ws_ref)
      let in_view = app.read_resource_view({
        workspace: ws_ref,
        path: "kb/doc-0.md",
      })
      let in_card = app.read_scorecard({
        workspace: ws_ref,
        target: Document(path="kb/doc-0.md"),
      })
      let in_plan = app.read_rule_plan({ workspace: ws_ref, scope: PolicyRoot, })
      let kinds_request : @core.ResolveEffortKindsRequest = {
        workspace: ws_ref,
        names: ["discovery track", "Epik"],
      }
      let in_kinds = app.analysis_executor().resolve_effort_kinds(kinds_request)
      let in_planning = app.analysis_executor().list_planning_documents(ws_ref)

      // 2. Attach real framed worker loop over @io.pipe() and re-run the operations
      let driver = InMemoryPipeWorkerDriver::{
        group,
        app_version: case.app.version.to_string(),
        frame_limit: @core.FrameByteLimit::default(),
        next_pid: Ref(9001),
      }
      let pool = WorkerPool(
        group,
        driver as &WorkerDriver,
        app_version=case.app.version.to_string(),
      )
      app.worker_pool.val = Some(pool)

      let wk_intent = app.list_workspace_intent(ws_ref)
      let wk_dict = app.list_workspace_dictionary(ws_ref)
      let wk_knowledge = app.list_workspace_knowledge(ws_ref)
      let wk_products = app.list_products(ws_ref)
      let wk_sdlc = app.evaluate_workspace_sdlc(ws_ref)
      let wk_view = app.read_resource_view({
        workspace: ws_ref,
        path: "kb/doc-0.md",
      })
      let wk_card = app.read_scorecard({
        workspace: ws_ref,
        target: Document(path="kb/doc-0.md"),
      })
      let wk_plan = app.read_rule_plan({ workspace: ws_ref, scope: PolicyRoot, })
      let wk_kinds = app.analysis_executor().resolve_effort_kinds(kinds_request)
      let wk_planning = app.analysis_executor().list_planning_documents(ws_ref)

      assert_eq(wk_intent, in_intent)
      assert_eq(wk_dict, in_dict)
      assert_eq(wk_knowledge, in_knowledge)
      assert_eq(wk_products, in_products)
      assert_eq(wk_sdlc, in_sdlc)
      assert_eq(wk_view, in_view)
      assert_eq(wk_card, in_card)
      assert_eq(wk_plan, in_plan)
      assert_eq(wk_kinds, in_kinds)
      assert_eq(wk_planning, in_planning)
      assert_eq(
        wk_planning.milestones.map(item => {
          (item.id, item.document.name, item.archived)
        }),
        [
          (@planning.PlanningId::parse("beta"), "team-kb:/beta.md", true),
          (@planning.PlanningId::parse("gate"), "team-kb:/gate.md", false),
        ],
      )
      guard wk_planning.roadmaps is [year] else { fail("no roadmap") }
      assert_eq(
        year.entries.map(entry => {
          (
            entry.milestone.path,
            entry.milestone.target.map(target => target.archived),
            entry.confidence,
          )
        }),
        [
          ("/gate.md", Some(false), Some("high")),
          ("/beta.md", Some(true), None),
          ("/gone.md", None, None),
        ],
      )
      let gate = wk_planning.milestones[1]
      assert_eq(
        gate.document.declared_type.map(declared => declared.label),
        Some("Release Gate"),
      )
      assert_eq(
        gate.workstream.bind(link => link.target).map(target => target.name),
        Some("team-kb:/stream.md"),
      )
      assert_eq(gate.products.map(link => link.target is Some(_)), [false])
      assert_eq(
        wk_planning.subtypes.map(subtype => {
          (subtype.declared.label, subtype.builtin)
        }),
        [("Release Gate", @app.PlanningType::Milestone)],
      )
      assert_eq(wk_kinds.answers.length(), 1)
      assert_eq(
        wk_kinds.answers[0].kind.map(kind => kind.label()),
        Some("Discovery Track"),
      )
      assert_true(
        wk_knowledge.bundles.iter().any(b => b.title == "External Mount"),
      )

      // 3. Cache completeness (P2-5): mutating workflow.toml and external mount
      // immediately invalidates scorecards and knowledge replies.
      let wf_saved = app.save_workspace_workflow({
        workspace: ws_ref,
        preset: "regulated-bpmn-v1",
        min_scorecard: 90,
        require_security_gate: true,
      })
      assert_eq(wf_saved.workflow.preset, "regulated-bpmn-v1")
      @fs.write_file(
        "\{ext_kb}/term2.md",
        "---\ntype: Concept\ntitle: Mounted Term 2\ndescription: Added later\n---\n# Mounted Term 2\n",
        create_mode=CreateOrTruncate,
      )
      let wk_knowledge2 = app.list_workspace_knowledge(ws_ref)
      assert_true(wk_knowledge2 != wk_knowledge)

      // 4. Direct target-file read guarantees exact fnv1a64 agreement with
      // read_document_text for BOTH read_resource_view and read_scorecard(Document) (CACHE-2, Finding #6).
      @fs.write_file(
        "\{ws_dir}/kb/doc-0.md",
        "---\ntype: Concept\ntitle: Fresh Fingerprint\n---\n# Fresh Fingerprint\n",
        create_mode=CreateOrTruncate,
      )
      let doc_text = app.read_document_text({
        workspace: ws_ref,
        path: "kb/doc-0.md",
      })
      let doc_view = app.read_resource_view({
        workspace: ws_ref,
        path: "kb/doc-0.md",
      })
      let doc_scorecard = app.read_scorecard({
        workspace: ws_ref,
        target: Document(path="kb/doc-0.md"),
      })
      assert_eq(doc_view.fingerprint, doc_text.fingerprint)
      assert_eq(doc_scorecard.fingerprint, Some(doc_text.fingerprint))

      // 5. Mutation generation survives an intervening list_workspace_knowledge
      // call so the next evaluate_workspace_sdlc still forces rehash (Finding #3).
      ignore(
        app.save_workspace_workflow({
          workspace: ws_ref,
          preset: "openspec-sdlc-v1",
          min_scorecard: 80,
          require_security_gate: false,
        }),
      )
      ignore(app.list_workspace_knowledge(ws_ref))
      let sdlc_after_wf = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(sdlc_after_wf.workflow.preset, "openspec-sdlc-v1")

      pool.shutdown()
    })
  })
}

///|
async test "Wasm extension declaration bypasses Layer 2 cache and reloads per request" {
  with_workspace_app(
    "cache-wasm-ext",
    async fn(ws_dir) {
      seed_synthetic_workspace(ws_dir, 2)
      @fs.write_file(
        "\{ws_dir}/mission-control.toml",
        "[kb.extensions.demo]\nfile = \"extensions/demo.wasm\"\n",
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, _) {
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      let loads_after_1 = app.in_process_cache.stats.rule_plan_loads
      let views_after_1 = app.in_process_cache.stats.views_built
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      assert_eq(app.in_process_cache.stats.rule_plan_loads, loads_after_1 + 1)
      // Structure-provider / declared Wasm extensions also bypass Layer 2 views (Finding #4).
      assert_true(app.in_process_cache.stats.views_built > views_after_1)
    },
  )
}

///|
async test "Warm scorecard cache invalidates when a bundle Turtle dictionary file changes" {
  with_workspace_app(
    "cache-bundle-ttl",
    async fn(ws_dir) {
      seed_synthetic_workspace(ws_dir, 2)
      @fs.write_file(
        "\{ws_dir}/openspec/changes/feat-alpha/proposal.md",
        "# Proposal\n\n## Why\n\nUses CC# in the legacy API.\n\n## What Changes\n\n- Replace CC# references.\n",
        create_mode=CreateOrTruncate,
      )
      @fs.write_file(
        "\{ws_dir}/kb/glossary.ttl",
        (
          #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
          #|@prefix ex: <https://example.org/dict/> .
          #|ex:pan a skos:Concept ;
          #|  skos:prefLabel "Credit Card Number (PAN)" ;
          #|  skos:definition "Primary Account Number." .
          #|ex:cc-legacy a skos:Concept ;
          #|  skos:prefLabel "CC#" ;
          #|  skos:related ex:pan .
          #|
        ),
        create_mode=CreateOrTruncate,
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let sdlc1 = app.evaluate_workspace_sdlc(ws_ref)
      let sc_after_1 = app.in_process_cache.stats.scorecard_computations
      assert_eq(sc_after_1, 1)

      // Unchanged repeat hits warm scorecard cache
      let sdlc_warm = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(app.in_process_cache.stats.scorecard_computations, sc_after_1)
      assert_eq(sdlc_warm, sdlc1)

      // Deprecating CC# inside the bundle's Turtle dictionary must invalidate
      // scorecards even when no external mounts are configured.
      @fs.write_file(
        "\{ws_dir}/kb/glossary.ttl",
        (
          #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
          #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
          #|@prefix ex: <https://example.org/dict/> .
          #|ex:pan a skos:Concept ;
          #|  skos:prefLabel "Credit Card Number (PAN)" ;
          #|  skos:definition "Primary Account Number." .
          #|ex:cc-legacy a skos:Concept ;
          #|  skos:prefLabel "CC#" ;
          #|  owl:deprecated true ;
          #|  skos:related ex:pan .
          #|
        ),
        create_mode=CreateOrTruncate,
      )
      let sdlc2 = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(
        app.in_process_cache.stats.scorecard_computations,
        sc_after_1 + 1,
      )
      assert_true(sdlc2 != sdlc1)
      assert_true(sdlc2.to_json().stringify().contains("deprecated"))
    },
  )
}

///|
async test "Layer 1 cache refreshes incomplete-scan diagnostics when bundle crosses file limit in either direction" {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make("cache-truncation-transitions")
    seed_synthetic_workspace(ws_dir, 2) // kb/index.md + doc-0.md + doc-1.md = 3 files
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let paths = CommentsPaths(ws_path)
    let cache = AnalysisCache()
    let limits = @packs.RegoClassifierLimits::default()
    let extensions : ServerExtensions = {
      host: None,
      permit: @core.ProjectExtensions::Deny,
    }
    let has_trunc_warning = (loaded : LoadedWorkspaceRulePlans) => {
      let mut in_extra = false
      let mut in_plan = false
      for b in loaded.bundles {
        if b.root_rel == "kb" {
          in_extra = b.extra_problems
            .iter()
            .any(msg => msg.contains("scan limit"))
          in_plan = b.plan
            .plan_problems()
            .iter()
            .any(p => p.reason.contains("scan limit"))
        }
      }
      (in_extra, in_plan)
    }

    // 1. Warm below the 4-file limit (3 files): not truncated, no warning
    let (loaded1, ws1) = cache.load_or_refresh_workspace(
      workspace_id=ws_id,
      paths,
      Listings(paths),
      limits~,
      extensions~,
      force_rehash=false,
      max_bundle_files=4,
    )
    assert_eq(cache.stats.rule_plan_loads, 1)
    assert_eq(has_trunc_warning(loaded1), (false, false))
    assert_eq(ws1.unwrap().bundles.get("kb").unwrap().truncated, false)

    // 2. Grow past the 4-file limit (5 files): Layer 1 invalidates and adds warning
    @fs.write_file(
      "\{ws_dir}/kb/doc-2.md",
      "---\ntype: Concept\ntitle: Concept 2\n---\n# Concept 2\n",
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      "\{ws_dir}/kb/doc-3.md",
      "---\ntype: Concept\ntitle: Concept 3\n---\n# Concept 3\n",
      create_mode=CreateOrTruncate,
    )
    let (loaded2, ws2) = cache.load_or_refresh_workspace(
      workspace_id=ws_id,
      paths,
      Listings(paths),
      limits~,
      extensions~,
      force_rehash=false,
      max_bundle_files=4,
    )
    assert_eq(cache.stats.rule_plan_loads, 2)
    assert_eq(has_trunc_warning(loaded2), (true, true))
    assert_eq(ws2.unwrap().bundles.get("kb").unwrap().truncated, true)

    // 3. Shrink back below the 4-file limit (3 files): Layer 1 invalidates and clears warning
    @fs.remove("\{ws_dir}/kb/doc-2.md")
    @fs.remove("\{ws_dir}/kb/doc-3.md")
    let (loaded3, ws3) = cache.load_or_refresh_workspace(
      workspace_id=ws_id,
      paths,
      Listings(paths),
      limits~,
      extensions~,
      force_rehash=false,
      max_bundle_files=4,
    )
    assert_eq(cache.stats.rule_plan_loads, 3)
    assert_eq(has_trunc_warning(loaded3), (false, false))
    assert_eq(ws3.unwrap().bundles.get("kb").unwrap().truncated, false)
  })
}

///|
async test "list_workspace_problems: second call without a change" {
  with_workspace_app(
    "problems-cache-warm",
    async fn(ws_dir) {
      seed_synthetic_workspace(ws_dir, 2)
      write_workspace_file(ws_dir, "README.md", "# Readme\n")
    },
    async fn(app, ws_ref, _) {
      ignore(app.evaluate_workspace_sdlc(ws_ref))
      let stats = app.in_process_cache.stats
      assert_eq(stats.scorecard_computations, 1)
      let loads = stats.rule_plan_loads
      let views = stats.views_built
      // The list comes from the pass that `evaluate_workspace_sdlc` made.
      let first = call_problems(app, ws_ref)
      let second = call_problems(app, ws_ref)
      assert_eq(stats.scorecard_computations, 1)
      assert_eq(stats.rule_plan_loads, loads)
      assert_eq(stats.views_built, views)
      assert_eq(second, first)
      assert_true(
        problem_rows(first).contains("warning stray-markdown README.md"),
      )
    },
  )
}

///|
async test "list_workspace_problems: Markdown file outside the bundles changes" {
  with_workspace_app(
    "problems-cache-outside",
    async fn(ws_dir) { seed_synthetic_workspace(ws_dir, 2) },
    async fn(app, ws_ref, ws_dir) {
      let stray = "warning stray-markdown NOTES.md"
      let stats = app.in_process_cache.stats
      assert_false(problem_rows(call_problems(app, ws_ref)).contains(stray))
      assert_eq(stats.scorecard_computations, 1)
      // A new file outside the bundles changes no document of a bundle.
      write_workspace_file(ws_dir, "NOTES.md", "# Notes\n")
      assert_true(problem_rows(call_problems(app, ws_ref)).contains(stray))
      assert_eq(stats.scorecard_computations, 2)
      // No rule reads the text of the file. A change of its text is no change
      // of the list.
      write_workspace_file(ws_dir, "NOTES.md", "# Notes\n\nMore text.\n")
      assert_true(problem_rows(call_problems(app, ws_ref)).contains(stray))
      assert_eq(stats.scorecard_computations, 2)
      @fs.remove("\{ws_dir}/NOTES.md")
      assert_false(problem_rows(call_problems(app, ws_ref)).contains(stray))
      assert_eq(stats.scorecard_computations, 3)
    },
  )
}

///|
async test "list_workspace_problems: only a configuration file changes" {
  with_workspace_app(
    "problems-cache-config",
    async fn(ws_dir) { seed_synthetic_workspace(ws_dir, 2) },
    async fn(app, ws_ref, ws_dir) {
      let stats = app.in_process_cache.stats
      let first = call_problems(app, ws_ref)
      assert_false(
        problem_rows(first).any(row => row.contains(" configuration ")),
      )
      assert_eq(stats.scorecard_computations, 1)
      // The file of the user is outside the workspace. No file of the
      // workspace changes.
      @fs.write_file(
        "\{ws_dir}/../problems-user-config/mission-control.toml",
        "[workspace.mounts.Team_KB]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"nowhere\"\n",
        create_mode=CreateOrTruncate,
      )
      let second = call_problems(app, ws_ref)
      assert_eq(
        problem_rows(second).filter(row => row.contains(" configuration ")),
        ["error configuration User configuration"],
      )
      assert_true(
        second.problems
        .iter()
        .any(problem => {
          problem.source == Configuration &&
          problem.subject is Other(label="User configuration")
        }),
      )
      assert_eq(second.counts.errors, first.counts.errors + 1)
      // The reply has no path of the host.
      assert_false(
        second.to_json().stringify().contains("problems-user-config"),
      )
      // The user corrects the name. The problem goes.
      @fs.write_file(
        "\{ws_dir}/../problems-user-config/mission-control.toml",
        "",
        create_mode=CreateOrTruncate,
      )
      assert_eq(call_problems(app, ws_ref), first)
    },
    user_config_dir="problems-user-config",
  )
}

///|
/// Writes the workspace of the running example of the problem list: a
/// requirement that is not in EARS form, a setting that names no rule, and a
/// deprecated term of the dictionary.
async fn write_three_problem_kinds(ws_dir : String) -> Unit {
  write_status_change(ws_dir)
  write_notes_bundle(ws_dir)
  write_workspace_file(
    ws_dir, "mission-control.toml", "[kb.severity]\nlink-brokn = \"warn\"\n",
  )
  write_workspace_file(
    ws_dir,
    "kb/glossary.ttl",
    (
      #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
      #|@prefix ex: <https://example.org/dict/> .
      #|ex:workflow-status a skos:Concept ;
      #|  skos:prefLabel "workflow status" ;
      #|  skos:definition "The state of a workflow." .
      #|ex:workflow-state a skos:Concept ;
      #|  skos:prefLabel "workflow state" ;
      #|  owl:deprecated true ;
      #|  skos:related ex:workflow-status .
      #|
    ),
  )
}

///|
async test "Worker and in-process executor agree on list_workspace_problems" {
  with_workspace_app(
    "problems-worker-parity",
    async fn(ws_dir) {
      write_three_problem_kinds(ws_dir)
      write_workspace_file(ws_dir, "README.md", "# Readme\n")
      write_workspace_file(
        ws_dir, ".mission-control/workflows/broken.yaml", "workflow: broken\nextends: [\n",
      )
    },
    async fn(app, ws_ref, _) {
      // 1. The executor without workers.
      let in_process = call_problems(app, ws_ref)
      let rows = problem_rows(in_process)
      assert_true(rows.contains("error rule-plan mission-control.toml"))
      assert_true(
        rows.contains(
          "error workflow:PackInvalid .mission-control/workflows/broken.yaml",
        ),
      )
      assert_true(
        rows.contains(
          "warning term-audit openspec/changes/add-status/proposal.md",
        ),
      )
      assert_true(
        rows.contains(
          "warning openspec-requirement-not-ears \{status_delta_path}:14",
        ),
      )
      assert_true(rows.contains("warning stray-markdown README.md"))
      // 2. The same call through the real worker loop, with its frames, over
      // a pipe.
      @async.with_task_group(group => {
        let driver = InMemoryPipeWorkerDriver::{
          group,
          app_version: app.version.to_string(),
          frame_limit: @core.FrameByteLimit::default(),
          next_pid: Ref(9101),
        }
        let pool = WorkerPool(
          group,
          driver as &WorkerDriver,
          app_version=app.version.to_string(),
        )
        app.worker_pool.val = Some(pool)
        let from_worker = call_problems(app, ws_ref)
        assert_eq(from_worker, in_process)
        // The worker keeps the evaluation. The second call is equal.
        assert_eq(call_problems(app, ws_ref), in_process)
        pool.shutdown()
        app.worker_pool.val = None
      })
    },
  )
}

///|
async test "list_workspace_problems: workflow pack or committed workflow config change invalidates cache" {
  with_workspace_app(
    "problems-cache-workflow",
    async fn(ws_dir) { write_notes_bundle(ws_dir) },
    async fn(app, ws_ref, ws_dir) {
      let stats = app.in_process_cache.stats
      let initial = call_problems(app, ws_ref)
      assert_eq(problem_rows(initial), [])
      let computations_after_first = stats.scorecard_computations
      // Warm call does not re-evaluate.
      let _ = call_problems(app, ws_ref)
      assert_eq(stats.scorecard_computations, computations_after_first)
      // Adding an invalid workflow pack invalidates the cache.
      write_workspace_file(
        ws_dir, ".mission-control/workflows/broken.yaml", "workflow: broken\nextends: [\n",
      )
      let after_pack = call_problems(app, ws_ref)
      assert_true(stats.scorecard_computations > computations_after_first)
      assert_true(
        problem_rows(after_pack).contains(
          "error workflow:PackInvalid .mission-control/workflows/broken.yaml",
        ),
      )
      let computations_after_pack = stats.scorecard_computations
      // Updating committed workflow config invalidates the cache again.
      write_workspace_file(
        ws_dir, "mission-control.toml", "[workflow]\npreset = \"not a valid name!\"\n",
      )
      let after_config = call_problems(app, ws_ref)
      assert_true(stats.scorecard_computations > computations_after_pack)
      assert_true(
        problem_rows(after_config).contains(
          "error workflow:PackInvalid mission-control.toml",
        ),
      )
    },
  )
}

///|
async test "list_workspace_problems: OpenSpec-only workspace skips stray-markdown and hidden agent dirs until an OKF bundle is added" {
  with_workspace_app(
    "problems-cache-consumer-openspec",
    async fn(ws_dir) {
      write_workspace_file(ws_dir, "README.md", "# Consumer Project\n")
      write_workspace_file(ws_dir, ".claude/guide.md", "# Agent Guide\n")
      write_workspace_file(
        ws_dir, "openspec/specs/events/spec.md", "# Events\n\n## Requirements\n\n### Requirement: Emit\nWHEN a user clicks, the system SHALL emit.\n\n#### Scenario: Ok\n- **WHEN** clicked\n- **THEN** emitted\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      // Without an OKF bundle, no stray-markdown or concept-missing-description is emitted.
      let initial = call_problems(app, ws_ref)
      let rows1 = problem_rows(initial)
      assert_false(rows1.iter().any(r => r.contains("stray-markdown")))
      assert_false(
        rows1.iter().any(r => r.contains("concept-missing-description")),
      )
      // Adding an OKF bundle invalidates the cache and enables stray-markdown for README.md (still skipping .claude/).
      write_workspace_file(
        ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\n---\n# Knowledge\n",
      )
      let after_okf = call_problems(app, ws_ref)
      let rows2 = problem_rows(after_okf)
      assert_true(rows2.contains("warning stray-markdown README.md"))
      assert_false(rows2.iter().any(r => r.contains(".claude")))
      write_workspace_file(ws_dir, "notes/README.md", "# Notes\n")
      write_workspace_file(
        ws_dir, "mission-control.toml", "[kb.scope.stray-markdown]\ntargets = [\"tree:notes\"]\n",
      )
      // The root README sorts first and must not consume the only slot.
      let paths = CommentsPaths(app.resolve_workspace_root(ws_ref))
      let (files, truncated) = read_bundle_markdown_files(
        paths,
        Listings(paths),
        "",
        [],
        max_files=1,
        accept=path => path.has_prefix("notes/"),
        read_text=false,
      )
      assert_eq(files, [("notes/README.md", "")])
      assert_false(truncated)
      let scoped = problem_rows(call_problems(app, ws_ref))
      assert_false(scoped.contains("warning stray-markdown README.md"))
      assert_true(scoped.contains("warning stray-markdown notes/README.md"))
      guard app.read_rule_plan({ workspace: ws_ref, scope: PolicyRoot, })
        is Plan(plan) else {
        fail("expected plan")
      }
      let rule = plan.rules
        .iter()
        .find_first(r => r.name == "stray-markdown")
        .unwrap()
      assert_eq(rule.finding_count, 1)
      assert_eq(rule.scope_history.length(), 1)
      write_workspace_file(
        ws_dir, "mission-control.toml", "[kb.scope.stray-markdown]\ntargets = []\n",
      )
      assert_false(
        problem_rows(call_problems(app, ws_ref))
        .iter()
        .any(r => r.contains("stray-markdown")),
      )
    },
  )
}

///|
async test "AnalysisCache shares composed sources and product bundles across RPCs and invalidates on edits, new bundles, config, and trash" {
  with_workspace_app(
    "cache-products-sources",
    async fn(ws_dir) {
      write_workspace_file(
        ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n# Catalog\n",
      )
      write_workspace_file(
        ws_dir, "kb/alpha.md", "---\ntype: Product\ntitle: Alpha\ndescription: First product\nversion: \"1.0.0\"\n---\n# Alpha\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let stats = app.in_process_cache.stats
      // 1. Cold list_products composes sources once and loads product bundles once.
      let p1 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 1)
      assert_eq(stats.product_bundle_loads, 1)
      let alpha_fp1 = match p1 {
        Available(r) => {
          assert_eq(r.products.length(), 1)
          assert_eq(r.products[0].title, "Alpha")
          assert_eq(r.products[0].version, Some("1.0.0"))
          guard r.products[0].document_fingerprint is Some(fp) else {
            fail("expected fingerprint for Alpha")
          }
          fp
        }
        _ => fail("expected Available products report")
      }

      // 2. Warm repeat of list_products, preview_product_draft, list_workspace_sources,
      //    list_workspace_knowledge, and list_workspace_dictionary all reuse cached sources & product bundles!
      let p2 = app.list_products(ws_ref)
      assert_eq(p2, p1)
      let preview = app.preview_product_draft({
        workspace: ws_ref,
        mode: Update({
          ..@app.UpdateProductPatch::empty(
            bundle_label="kb",
            document_path="/alpha.md",
            expected_fingerprint=alpha_fp1,
          ),
          version: Set("1.1.0"),
        }),
        precondition: None,
      })
      assert_true(preview is Available(..))
      ignore(app.list_workspace_sources(ws_ref))
      ignore(app.list_workspace_knowledge(ws_ref))
      ignore(app.list_workspace_dictionary(ws_ref))
      assert_eq(stats.source_compositions, 1)
      assert_eq(stats.product_bundle_loads, 1)

      // 3. Editing an existing product document invalidates product_bundle_loads without
      //    repeating the full workspace source walk (source_compositions stays 1!).
      write_workspace_file(
        ws_dir, "kb/alpha.md", "---\ntype: Product\ntitle: Alpha Renamed\ndescription: Updated\nversion: \"2.0.0\"\n---\n# Alpha Renamed\n",
      )
      let p3 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 1)
      assert_eq(stats.product_bundle_loads, 2)
      let alpha_fp2 = match p3 {
        Available(r) => {
          assert_eq(r.products.length(), 1)
          assert_eq(r.products[0].title, "Alpha Renamed")
          assert_eq(r.products[0].version, Some("2.0.0"))
          guard r.products[0].document_fingerprint is Some(fp) else {
            fail("expected updated fingerprint for Alpha Renamed")
          }
          assert_true(fp != alpha_fp1)
          fp
        }
        _ => fail("expected updated Available products report")
      }

      // 4. Adding a new product bundle invalidates BOTH sources and product bundles.
      write_workspace_file(
        ws_dir, "extra/index.md", "---\nokf_version: \"0.3\"\ntitle: Extra\n---\n# Extra\n",
      )
      write_workspace_file(
        ws_dir, "extra/beta.md", "---\ntype: Product\ntitle: Beta\ndescription: Second product\nversion: \"0.1.0\"\n---\n# Beta\n",
      )
      let p4 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 2)
      assert_eq(stats.product_bundle_loads, 3)
      match p4 {
        Available(r) => assert_eq(r.products.length(), 2)
        _ => fail("expected 2 products after adding extra bundle")
      }

      // 5. Committed KB config edit invalidates product bundle loads.
      write_workspace_file(
        ws_dir, "mission-control.toml", "[kb]\ndisabled = [\"product-missing-owner\"]\n",
      )
      ignore(app.list_products(ws_ref))
      assert_eq(stats.product_bundle_loads, 4)

      // 6. Binning and restoring a product via hub mutations reflects immediately in products & trash!
      let bin_reply = app.bin_product_resource({
        workspace: ws_ref,
        bundle_label: "kb",
        document_path: "/alpha.md",
        expected_fingerprint: alpha_fp2,
        children: RefuseIfActiveChildren,
      })
      let trash_id = match bin_reply {
        Applied(report=r, ..) => {
          assert_eq(r.products.length(), 1)
          assert_eq(r.trashed_items.length(), 1)
          r.trashed_items[0].id
        }
        _ => fail("expected bin_product_resource Applied")
      }
      let p_binned = app.list_products(ws_ref)
      match p_binned {
        Available(r) => {
          assert_eq(r.products.length(), 1)
          assert_eq(r.trashed_items.length(), 1)
        }
        _ => fail("expected Available after bin")
      }
      let restore_reply = app.restore_product_resource({
        workspace: ws_ref,
        target: FromTrash(entry_id=trash_id),
      })
      match restore_reply {
        Applied(report=r, ..) => {
          assert_eq(r.products.length(), 2)
          assert_eq(r.trashed_items.length(), 0)
        }
        _ => fail("expected restore_product_resource Applied")
      }
    },
  )
}

///|
async test "Worker and in-process executor agree on list_products with warm reuse and invalidation" {
  with_workspace_app(
    "products-worker-parity",
    async fn(ws_dir) {
      write_workspace_file(
        ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n# Catalog\n",
      )
      write_workspace_file(
        ws_dir, "kb/alpha.md", "---\ntype: Product\ntitle: Alpha\ndescription: First product\nversion: \"1.0.0\"\n---\n# Alpha\n",
      )
      write_workspace_file(
        ws_dir, "kb/suite.md", "---\ntype: Enterprise Suite\ntitle: Office\ndescription: A suite\n---\n# Office\n",
      )
      write_workspace_file(
        ws_dir, ".mission-control/dictionary/types.ttl", suite_types_ttl,
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let in_process = app.list_products(ws_ref)
      guard in_process is Available(first) else { fail("expected a report") }
      assert_eq(
        first.products
        .iter()
        .map(p => (p.title, p.declared_type.map(t => t.label)))
        .collect(),
        [("Alpha", None), ("Office", Some("Enterprise Suite"))],
      )
      @async.with_task_group(group => {
        let driver = InMemoryPipeWorkerDriver::{
          group,
          app_version: app.version.to_string(),
          frame_limit: @core.FrameByteLimit::default(),
          next_pid: Ref(9201),
        }
        let pool = WorkerPool(
          group,
          driver as &WorkerDriver,
          app_version=app.version.to_string(),
        )
        app.worker_pool.val = Some(pool)
        // Cold worker call matches in-process executor.
        let from_worker_cold = app.list_products(ws_ref)
        assert_eq(from_worker_cold, in_process)
        // Warm worker repeat matches too.
        let from_worker_warm = app.list_products(ws_ref)
        assert_eq(from_worker_warm, in_process)
        // Editing a product invalidates the worker's cache immediately.
        write_workspace_file(
          ws_dir, "kb/alpha.md", "---\ntype: Product\ntitle: Alpha v2\ndescription: Updated\nversion: \"2.0.0\"\n---\n# Alpha v2\n",
        )
        let after_edit = app.list_products(ws_ref)
        match after_edit {
          Available(r) => {
            assert_eq(r.products.length(), 2)
            assert_eq(r.products[0].title, "Alpha v2")
            assert_eq(r.products[0].version, Some("2.0.0"))
          }
          _ => fail("expected Available after edit on worker")
        }
        pool.shutdown()
        app.worker_pool.val = None
      })
    },
  )
}

///|
async test "AnalysisCache detects depth-18 bundles, index.md directories, and confined mounts without clobbering" {
  with_workspace_app(
    "cache-edge-cases",
    async fn(ws_dir) {
      write_workspace_file(
        ws_dir, "mission-control.toml", "[workspace.mounts.docs-mount]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"docs\"\n",
      )
      write_workspace_file(
        ws_dir, "docs/guide/index.md", "---\nokf_version: \"0.3\"\ntitle: Guide\n---\n# Guide\n",
      )
      write_workspace_file(
        ws_dir, "docs/guide/prod.md", "---\ntype: Product\ntitle: Guide Product\ndescription: Mounted\nversion: \"1.0.0\"\n---\n# Guide Product\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let stats = app.in_process_cache.stats
      // 1. Cold call discovers the confined mount bundle; warm repeat hits
      //    without spurious `is_root` directory-cache clobbering.
      let p1 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 1)
      assert_eq(stats.product_bundle_loads, 1)
      match p1 {
        Available(r) => assert_eq(r.products.length(), 1)
        _ => fail("expected Available with 1 mounted product")
      }
      let p2 = app.list_products(ws_ref)
      assert_eq(p2, p1)
      assert_eq(stats.source_compositions, 1)
      assert_eq(stats.product_bundle_loads, 1)

      // 2. Adding an OKF bundle at depth 18 (> 16, <= okf_scan_depth_limit=32)
      //    invalidates cached sources and surfaces the new product.
      let deep_rel = "d01/d02/d03/d04/d05/d06/d07/d08/d09/d10/d11/d12/d13/d14/d15/d16/d17/d18"
      write_workspace_file(
        ws_dir,
        "\{deep_rel}/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Deep\n---\n# Deep\n",
      )
      write_workspace_file(
        ws_dir,
        "\{deep_rel}/deep_prod.md",
        "---\ntype: Product\ntitle: Deep Product\ndescription: Depth 18\nversion: \"1.0.0\"\n---\n# Deep Product\n",
      )
      let p3 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 2)
      assert_eq(stats.product_bundle_loads, 2)
      match p3 {
        Available(r) => assert_eq(r.products.length(), 2)
        _ => fail("expected 2 products after adding depth-18 bundle")
      }

      // 3. A directory literally named `index.md` containing a nested bundle is
      //    still walked and detected on cache refresh.
      write_workspace_file(
        ws_dir, "holder/index.md/sub/index.md", "---\nokf_version: \"0.3\"\ntitle: Nested\n---\n# Nested\n",
      )
      write_workspace_file(
        ws_dir, "holder/index.md/sub/nested.md", "---\ntype: Product\ntitle: Nested Product\ndescription: Under dir named index.md\nversion: \"1.0.0\"\n---\n# Nested Product\n",
      )
      let p4 = app.list_products(ws_ref)
      assert_eq(stats.source_compositions, 3)
      assert_eq(stats.product_bundle_loads, 3)
      match p4 {
        Available(r) => assert_eq(r.products.length(), 3)
        _ => fail("expected 3 products after adding bundle under index.md/ dir")
      }

      // 4. Hub `list_workspace_sources` uses peek_workspace_generation and does
      //    not consume a pending `force_rehash` flag meant for workers.
      app.bump_workspace_generation(ws_ref.workspace)
      ignore(app.list_workspace_sources(ws_ref))
      let (_, pending_force) = app.take_workspace_generation(ws_ref.workspace)
      assert_true(pending_force)
    },
  )
}

///|
async test "equal verified reads share one computation and a refusal leaves a retryable key" {
  with_workspace_app(
    "verified-reads",
    async fn(dir) { seed_synthetic_workspace(dir, 3) },
    async fn(app, target, _) {
      ignore(app.list_workspace_intent(target))
      let cache = app.in_process_cache
      assert_eq(cache.stats.views_built, 6)
      guard cache.workspaces.get(target.workspace) is Some(ws) else {
        fail("No snapshot")
      }
      let reads : SharedReads[Int32] = SharedReads::new()
      let key = verified_read(ws, openspec_snapshot_digest(ws))
      let starts = Ref(0)
      let compute = async fn() -> Int32 raise Refusal {
        if starts.val < 0 {
          raise Refusal("retry")
        }
        starts.val += 1
        @async.sleep(15)
        42
      }
      @async.with_task_group(group => {
        let first = group.spawn(() => reads.read(Some(key), compute))
        let second = group.spawn(() => reads.read(Some(key), compute))
        let changed = group.spawn(() => {
          reads.read(Some({ ..key, digest: "edited", }), compute)
        })
        assert_eq(first.wait(), 42)
        assert_eq(second.wait(), 42)
        assert_eq(changed.wait(), 42)
      })
      assert_eq(starts.val, 2)
      assert_true(reads.pending.is_empty())
      for cancel_first in [true, false] {
        starts.val = 0
        @async.with_task_group(group => {
          let first = group.spawn(
            () => reads.read(Some(key), compute),
            allow_failure=true,
          )
          @async.sleep(1)
          let other = group.spawn(
            () => reads.read(Some(key), compute),
            allow_failure=true,
          )
          @async.sleep(1)
          if cancel_first {
            first.cancel()
            assert_eq(other.wait(), 42)
          } else {
            other.cancel()
            assert_eq(first.wait(), 42)
          }
        })
        assert_eq(starts.val, 1)
        assert_true(reads.pending.is_empty())
      }
      starts.val = -1
      let failure = try {
        ignore(reads.read(Some(key), compute))
        false
      } catch {
        Refusal(_) => true
      }
      assert_true(failure)
      starts.val = 0
      assert_eq(reads.read(Some(key), compute), 42)
      assert_true(reads.pending.is_empty())
      let before = cache.stats.scorecard_computations
      @async.with_task_group(group => {
        let scores = group.spawn(() => app.evaluate_workspace_sdlc(target))
        let problems = group.spawn(() => app.list_workspace_problems(target))
        ignore(scores.wait())
        ignore(problems.wait())
      })
      assert_eq(cache.stats.scorecard_computations - before, 1)
    },
  )
}

///|
/// The worker processes frames serially. A later frame must verify inputs
/// again, even when both frames were queued against the same generation.
async test "worker dispatch reuses verified analysis and observes intervening edits" {
  with_workspace_app(
    "worker-reads",
    async fn(dir) { seed_synthetic_workspace(dir, 3) },
    async fn(app, target, dir) {
      let request = {
        ..pool_test_request("worker-reads", ListWorkspaceIntent),
        workspace_id: target.workspace,
        real_root: app.resolve_workspace_root(target),
        host_env: app.host_env,
        payload: target.to_json(),
      }
      let cache = app.in_process_cache
      let dispatch = async fn(op : @core.WorkerOp) -> Unit {
        guard dispatch_worker_call({ ..request, op, }, app.machine, cache, None)
          is Ok(_) else {
          fail("worker refused the read")
        }
      }
      dispatch(ListWorkspaceIntent)
      dispatch(ListWorkspaceIntent)
      assert_eq(cache.stats.intent_computations, 1)
      dispatch(EvaluateWorkspaceSdlc)
      dispatch(ListWorkspaceProblems)
      assert_eq(cache.stats.scorecard_computations, 1)
      @fs.write_file(
        "\{dir}/openspec/changes/feat-alpha/proposal.md",
        "# Revised proposal\n\n## Why\n\nEdited outside the app.\n",
        create_mode=CreateOrTruncate,
      )
      dispatch(ListWorkspaceIntent)
      assert_eq(cache.stats.intent_computations, 2)
    },
  )
}

///|
async test "a returning worker rechecks edits and matches in-process analysis after handoff" {
  with_workspace_app(
    "reclaim-analysis",
    dir => seed_synthetic_workspace(dir, 2),
    async fn(app, target, dir) {
      let read : @app.ReadResourceView = {
        workspace: target,
        path: "kb/doc-0.md",
      }
      let request = {
        ..pool_test_request("reclaim-analysis", ReadResourceView),
        workspace_id: target.workspace,
        real_root: app.resolve_workspace_root(target),
        host_env: app.host_env,
        payload: read.to_json(),
      }
      let caches = [AnalysisCache(), AnalysisCache()]
      let on_owner = async fn(index : Int32) -> Json {
        let submission : AnalysisSubmission = {
          read: Normal,
          request,
          app: Some(app),
          priority: Interactive,
          submitted_at: @async.now(),
        }
        let (actual, state) = submission.prepare(
          try! @workers.Slot::from_int(index),
        )
        guard state is Some(sent) else { fail("missing refresh") }
        if index == 1 || sent.generation.to_int64() > 0L {
          assert_true(actual.force_rehash)
        }
        guard dispatch_worker_call(actual, app.machine, caches[index], None)
          is Ok(result) else {
          fail("worker refused the read")
        }
        app.workspace_generations[target.workspace] = app
          .workspace_refresh(target.workspace)
          .acknowledge(sent)
        result
      }
      let original = on_owner(0)
      assert_eq(original, app.read_resource_view(read).to_json())
      @fs.write_file(
        "\{dir}/kb/doc-0.md",
        "---\ntype: Concept\ntitle: Changed\ndescription: Edited body\n---\n# Changed\n\nUpdated.\n",
        create_mode=CreateOrTruncate,
      )
      app.bump_workspace_generation(target.workspace)
      let edited = on_owner(1)
      assert_true(edited != original)
      assert_false(app.workspace_refresh(target.workspace).pending)
      assert_eq(on_owner(0), edited)
      assert_eq(edited, app.read_resource_view(read).to_json())
    },
  )
}

///|
let suite_types_ttl : String =
  #|@prefix mc: <urn:mc:vocab#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix acme: <https://acme.example/terms#> .
  #|acme:EnterpriseSuite rdfs:label "Enterprise Suite" ; rdfs:subClassOf mc:ProductSuite .
  #|

///|
/// The titles of the suites and of the products of a reply.
fn suites_and_products(
  reply : @app.WorkspaceProducts,
) -> (Array[String], Array[String]) raise {
  guard reply is Available(report) else { fail("expected a products report") }
  let titles = (kind : @app.ProductKind) => {
    report.products
    .iter()
    .filter(p => p.kind == kind)
    .map(p => p.title)
    .collect()
  }
  (titles(Suite), titles(Product))
}

///|
async test "A new type declaration changes the next catalog, problems and scorecards without a restart" {
  for bundle_layer in [false, true] {
    with_workspace_app(
      "declared-types-\{bundle_layer}",
      async fn(ws_dir) {
        // The product profile is in the policy root or in the layer of the
        // bundle.
        if bundle_layer {
          write_workspace_file(
            ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\nx-mission-control:\n  use: [product]\n---\n# Catalog\n",
          )
        } else {
          write_workspace_file(
            ws_dir, "mission-control.toml", "[kb]\nuse = [\"product\"]\n",
          )
          write_workspace_file(
            ws_dir, "kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Catalog\n---\n# Catalog\n",
          )
        }
        write_workspace_file(
          ws_dir, "kb/suite.md", "---\ntype: Enterprise Suite\ntitle: Acme Office\ndescription: A suite\n---\n# Acme Office\n",
        )
        write_workspace_file(
          ws_dir, "kb/word/product.md", "---\ntype: Product\ntitle: Word\ndescription: A product\n---\n# Word\n",
        )
      },
      async fn(app, ws_ref, ws_dir) {
        let types_file = ".mission-control/dictionary/types.ttl"
        let missing_charter = "product-missing-charter kb/suite.md"
        let has_finding = async fn() -> Bool {
          problem_rows(call_problems(app, ws_ref))
          .iter()
          .any(r => r.contains(missing_charter))
        }
        let stats = app.in_process_cache.stats
        // 1. Without a declaration the document is no suite.
        assert_eq(
          suites_and_products(app.list_products(ws_ref)),
          ([], ["Word"]),
        )
        assert_false(has_finding())
        // 2. The declaration makes it a suite that owns the product.
        write_workspace_file(ws_dir, types_file, suite_types_ttl)
        let listed = app.list_products(ws_ref)
        assert_eq(suites_and_products(listed), (["Acme Office"], ["Word"]))
        guard listed is Available(report) else { fail("expected a report") }
        let word = report.products
          .iter()
          .find_first(p => p.title == "Word")
          .unwrap()
        assert_eq(word.suite.map(s => s.title), Some("Acme Office"))
        assert_true(has_finding())
        // 3. An unchanged workspace uses the caches.
        let loads = stats.product_bundle_loads
        let scored = stats.scorecard_computations
        assert_eq(app.list_products(ws_ref), listed)
        assert_true(has_finding())
        assert_eq(stats.product_bundle_loads, loads)
        assert_eq(stats.scorecard_computations, scored)
        // 4. A changed parent has an effect in the next reply.
        write_workspace_file(
          ws_dir,
          types_file,
          suite_types_ttl.replace_all(old="mc:ProductSuite", new="mc:Product"),
        )
        assert_eq(
          suites_and_products(app.list_products(ws_ref)),
          ([], ["Acme Office", "Word"]),
        )
        // 5. Without the file the document has no built-in type again.
        @fs.remove("\{ws_dir}/\{types_file}")
        assert_eq(
          suites_and_products(app.list_products(ws_ref)),
          ([], ["Word"]),
        )
        assert_false(has_finding())
      },
    )
  }
}
