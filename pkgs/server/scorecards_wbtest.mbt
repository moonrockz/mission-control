// White-box operation tests for server rule plans, policy-file checks,
// `read_scorecard`, `evaluate_workspace_sdlc`, `save_workspace_workflow`, and
// plan classifiers in `read_resource_view` (SRV-1, SRV-2, GATE-1, SCORE-5, SCORE-6).

///|
fn dec_wb(s : String) -> @numerics.Decimal {
  @numerics.Decimal(s) catch {
    _ => abort("invalid decimal: \{s}")
  }
}

///|
async fn with_workspace_app(
  case_name : String,
  setup : async (String) -> Unit,
  run : async (App, @app.WorkspaceRef, String) -> Unit,
  extensions~ : ServerExtensions = ServerExtensions(),
  user_config_dir? : String,
  fixture_timeout_ms? : Int32,
) -> Unit {
  let run_in_case = async fn(case : Case) {
    let platform = test_platform()
    let ws_dir = case.make(case_name)
    setup(ws_dir)
    // A test of the configuration of the user gives the folder of that
    // configuration. Without it the app reads no configuration of the host.
    let host_env : @core.HostEnv = match user_config_dir {
      Some(name) =>
        {
          platform,
          system_config_dir: None,
          user_config_dir: Some(@core.FolderPath(case.make(name), platform)),
          env_vars: [],
        }
      None => @core.HostEnv::empty(platform)
    }
    let ws_path = @core.FolderPath::FolderPath(ws_dir, platform)
    let ws_id = @core.workspace_id_of(ws_path)
    let (list1, admission, _) = @core.ProjectList::empty().admit(
      PlainFolder(@core.ValidatedFolder::of_path(ws_path)),
      title=@app.ProjectTitle::ProjectTitle(case_name),
      caption=None,
      millis(1000L),
    )
    let proj_id = match admission {
      Added(entry, _) | Existing(entry, _) => entry.id
    }
    @async.with_task_group(async fn(group) {
      let app = App(
        case.app.folder,
        case.app.version,
        list1,
        states=FolderStates(group, check=folder_state),
        machine=RealMachine::RealMachine(group) as &Machine,
        host_env~,
        extensions~,
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      run(app, ws_ref, ws_dir)
    })
  }
  with_case(run_in_case, fixture_timeout_ms?)
}

///|
async fn mkdir_p(path : String) -> Unit {
  if !@fs.exists(path) {
    @fs.mkdir(path)
  }
}

///|
async test "read_scorecard is read-only, matches read_document_text fingerprint, omits fingerprint on Item, and refuses escaping paths" {
  with_workspace_app(
    "sc-readonly",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-note")
      mkdir_p(chg)
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Add Note\n\nSummary paragraph.\n\nMore detail.\n",
      )
      @fs.write_file(
        below(chg, "design.md"),
        "# Design\n\nDesign summary.\n\nMore detail.\n",
      )
      mkdir_p(below(ws_dir, "docs"))
      @fs.write_file(
        below(below(ws_dir, "docs"), "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Docs\n",
      )
      @fs.write_file(
        below(below(ws_dir, "docs"), "guide.md"),
        "---\ntype: Guide\ntitle: Guide\n---\n# Guide\n\nSome guide prose.\n",
      )
      mkdir_p(below(ws_dir, "notes"))
      @fs.write_file(
        below(below(ws_dir, "notes"), "todo.md"),
        "# Todo\n\nOutside any bundle.\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let res_log = below(below(ws_dir, ".mission-control"), "resources.jsonl")
      assert_false(@fs.exists(res_log))

      // 1. Fingerprint of read_scorecard matches read_document_text.
      let doc_path = "openspec/changes/add-note/proposal.md"
      let txt_req : @app.ReadDocumentText = {
        workspace: ws_ref,
        path: doc_path,
      }
      let txt_reply : @app.DocumentText = @json.from_json(
        app.call(@app.read_document_text.name(), txt_req.to_json()),
      )
      let sc_req : @app.ReadScorecardRequest = {
        workspace: ws_ref,
        target: Document(path=doc_path),
      }
      let sc_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), sc_req.to_json()),
      )
      assert_eq(sc_reply.fingerprint, Some(txt_reply.fingerprint))
      assert_eq(sc_reply.outcome, Scored(score=dec_wb("100"), grade=A))
      assert_true(sc_reply.container is Some(_))
      assert_false(@fs.exists(res_log))

      // 2. Item scorecard has no fingerprint.
      let item_id = sc_reply.container.unwrap().item_id
      let item_req : @app.ReadScorecardRequest = {
        workspace: ws_ref,
        target: Item(item_id~),
      }
      let item_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), item_req.to_json()),
      )
      assert_eq(item_reply.fingerprint, None)
      assert_eq(item_reply.scored_count, 2)

      // 3. Knowledge Base document with no scoring rule is Unscored with rubric.
      let kb_req : @app.ReadScorecardRequest = {
        workspace: ws_ref,
        target: Document(path="docs/guide.md"),
      }
      let kb_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), kb_req.to_json()),
      )
      assert_eq(kb_reply.outcome, Unscored)
      assert_true(kb_reply.rubric.rules.length() > 0)

      // 4. Stray Markdown file outside every bundle works for read_resource_view and read_scorecard.
      let rv_req : @app.ReadResourceView = {
        workspace: ws_ref,
        path: "notes/todo.md",
      }
      let rv_reply : @app.ResourceViewReply = @json.from_json(
        app.call(@app.read_resource_view.name(), rv_req.to_json()),
      )
      assert_true(rv_reply.parts.length() > 0)
      let stray_req : @app.ReadScorecardRequest = {
        workspace: ws_ref,
        target: Document(path="notes/todo.md"),
      }
      let stray_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), stray_req.to_json()),
      )
      assert_eq(stray_reply.outcome, Unscored)
      assert_true(stray_reply.rubric.rules.length() > 0)

      // 5. Escaping path and unknown item are refused.
      let escape_refused = try {
        let bad_req : @app.ReadScorecardRequest = {
          workspace: ws_ref,
          target: Document(path="../secret.md"),
        }
        let _ = app.call(@app.read_scorecard.name(), bad_req.to_json())
        false
      } catch {
        Refusal(_) => true
        _ => false
      }
      assert_true(escape_refused)

      let unknown_item = try {
        let bad_item : @app.ReadScorecardRequest = {
          workspace: ws_ref,
          target: Item(item_id="urn:mc:intent:missing"),
        }
        let _ = app.call(@app.read_scorecard.name(), bad_item.to_json())
        false
      } catch {
        Refusal(msg) => msg.contains("urn:mc:intent:missing")
        _ => false
      }
      assert_true(unknown_item)
      assert_false(@fs.exists(res_log))
    },
  )
}

///|
async test "committed project config only: local override ignored, project weight/disable/use honored, TOML syntax error produces rule problem" {
  with_workspace_app(
    "sc-config",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-x")
      mkdir_p(chg)
      mkdir_p(below(chg, "specs"))
      mkdir_p(below(below(chg, "specs"), "demo"))
      @fs.write_file(below(chg, "proposal.md"), "# Short\nOnly two.\n")
      @fs.write_file(
        below(below(below(chg, "specs"), "demo"), "spec.md"),
        "# Spec Delta\n\nSummary.\n\n## ADDED Requirements\n\n### Requirement: X\nThe system SHALL do X.\n",
      )
      // Committed config sets weight=20 for no-scenario, disables too-short, and names openspec in kb.use.
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"openspec\"]\ndisable = [\"openspec-document-too-short\"]\n\n[kb.weight]\nopenspec-requirement-no-scenario = \"20\"\n",
      )
      // Local override tries to set weight=50; server MUST ignore it!
      @fs.write_file(
        below(ws_dir, "mission-control.local.toml"),
        "[kb.weight]\nopenspec-requirement-no-scenario = \"50\"\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let spec_req : @app.ReadScorecardRequest = {
        workspace: ws_ref,
        target: Document(path="openspec/changes/add-x/specs/demo/spec.md"),
      }
      let spec_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), spec_req.to_json()),
      )
      // Weight 20 from committed mission-control.toml, NOT 50 from local override.
      assert_eq(spec_reply.outcome, Scored(score=dec_wb("80"), grade=B))
      // No rule-override-refused for openspec in kb.use!
      assert_false(
        spec_reply.problems.iter().any(p => p.contains("rule-override-refused")),
      )
      // openspec-document-too-short is disabled and absent from rubric.
      assert_false(
        spec_reply.rubric.rules
        .iter()
        .any(r => r.rule == "openspec-document-too-short"),
      )

      // Now break committed config with TOML syntax error.
      @fs.write_file(below(ws_dir, "mission-control.toml"), "[kb\nbroken =\n")
      let broken_reply : @app.ScorecardReply = @json.from_json(
        app.call(@app.read_scorecard.name(), spec_req.to_json()),
      )
      // Falls back to default weight 8 -> score 92, plus 1 rule problem naming mission-control.toml!
      assert_eq(broken_reply.outcome, Scored(score=dec_wb("92"), grade=A))
      assert_true(
        broken_reply.rule_problems
        .iter()
        .any(rp => {
          rp.rule == None && rp.subject.contains("mission-control.toml")
        }),
      )
    },
  )
}

///|
async test "policy file checks refuse folder, 3 MiB Rego file, bundle pack outside bundle, and 2+ MiB bundle index" {
  with_workspace_app(
    "sc-policy-limits",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      // Folder at rules/dir.yaml
      mkdir_p(below(below(ws_dir, "rules"), "dir.yaml"))
      // 3 MiB Rego file
      let big_rego = String::make(3_000_000, ' ')
      @fs.write_file(below(below(ws_dir, "rules"), "big.rego"), big_rego)
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"./rules/dir.yaml\", \"./rules/big.rego\"]\n",
      )
      // Shared pack outside bundle `design`
      mkdir_p(below(ws_dir, "shared"))
      @fs.write_file(
        below(below(ws_dir, "shared"), "rules.yaml"),
        "pack: shared\nrules: []\n",
      )
      mkdir_p(below(ws_dir, "design"))
      @fs.write_file(
        below(below(ws_dir, "design"), "index.md"),
        "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [../shared/rules.yaml]\n---\n# Design\n",
      )
      @fs.write_file(
        below(below(ws_dir, "design"), "doc.md"),
        "---\ntype: Guide\ntitle: Doc\n---\n# Doc\n\nBody.\n",
      )
      // Bundle `huge` whose index.md is > 2 MiB
      mkdir_p(below(ws_dir, "huge"))
      let big_index = "---\nokf_version: \"0.3\"\n---\n" +
        String::make(2_200_134, 'a')
      @fs.write_file(below(below(ws_dir, "huge"), "index.md"), big_index)
      @fs.write_file(
        below(below(ws_dir, "huge"), "doc.md"),
        "---\ntype: Guide\ntitle: Doc\n---\n# Doc\n\nBody.\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      let ws_reply : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{ workspace: ws_ref, target: Workspace, }.to_json(),
        ),
      )
      // Folder and 3 MiB Rego file both appear as rule problems naming path and reason.
      assert_true(
        ws_reply.rule_problems
        .iter()
        .any(rp => rp.rule == None && rp.subject.contains("rules/dir.yaml")),
      )
      assert_true(
        ws_reply.rule_problems
        .iter()
        .any(rp => {
          rp.rule == None &&
          rp.subject.contains("rules/big.rego") &&
          rp.message.contains("262144")
        }),
      )

      // Bundle pack outside bundle: merge problem, NOT a rule problem!
      let design_reply : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path="design/doc.md"),
          }.to_json(),
        ),
      )
      assert_true(
        design_reply.problems
        .iter()
        .any(p => {
          p.contains("rule-pack-invalid") && p.contains("shared/rules.yaml")
        }),
      )
      assert_false(
        design_reply.rule_problems
        .iter()
        .any(rp => rp.subject.contains("shared/rules.yaml")),
      )

      // Huge index.md: policy root plan, merge problem naming huge/index.md and 2 MiB, NOT a rule problem!
      let huge_reply : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path="huge/doc.md"),
          }.to_json(),
        ),
      )
      assert_true(
        huge_reply.problems
        .iter()
        .any(p => p.contains("huge/index.md") && p.contains("2 MiB")),
      )
      assert_false(
        huge_reply.rule_problems
        .iter()
        .any(rp => rp.subject.contains("huge/index.md")),
      )
    },
  )
}

///|
async test "read_resource_view attaches workspace pack classifiers, bundle classifiers, dual origins, and live member-of facts only" {
  with_workspace_app(
    "sc-classifiers",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      @fs.write_file(
        below(below(ws_dir, "rules"), "team.yaml"),
        "pack: team\nclassify:\n  - name: team-purpose\n    match:\n      kind: section\n      level: 2\n      title: \"Purpose\"\n    assert:\n      type: Purpose\n  - name: team-step\n    match:\n      kind: list-item\n    assert:\n      type: Step\n",
      )
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"./rules/team.yaml\"]\n",
      )
      mkdir_p(below(ws_dir, "docs"))
      @fs.write_file(
        below(below(ws_dir, "docs"), "index.md"),
        "---\nokf_version: \"0.3\"\n---\n# Docs\n",
      )
      @fs.write_file(
        below(below(ws_dir, "docs"), "guide.md"),
        "---\ntype: Guide\ntitle: Guide\n---\n# Guide\n\n## Purpose\n\n- First step\n",
      )
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let live = below(below(below(ws_dir, "openspec"), "changes"), "add-live")
      mkdir_p(live)
      @fs.write_file(
        below(live, "proposal.md"),
        "# Live\n\nSummary.\n\nMore.\n",
      )
      let arch_dir = below(
        below(below(ws_dir, "openspec"), "changes"),
        "archive",
      )
      mkdir_p(arch_dir)
      let arch = below(arch_dir, "2026-01-01-old")
      mkdir_p(arch)
      @fs.write_file(
        below(arch, "proposal.md"),
        "---\nmember-of: urn:mc:intent:fake\n---\n# Old\n\nArchived.\n",
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      let guide_view : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: "docs/guide.md", }.to_json(),
        ),
      )
      // Purpose has BOTH BuiltIn and PolicyRoot origins on one fact!
      let purpose_fact = guide_view.facts
        .iter()
        .find_first(f => f.key == "type" && f.value == "Purpose")
        .unwrap()
      assert_true(purpose_fact.origins.contains(@app.WireFactOrigin::BuiltIn))
      assert_true(
        purpose_fact.origins.contains(@app.WireFactOrigin::PolicyRoot),
      )
      // Step has PolicyRoot origin only!
      let step_fact = guide_view.facts
        .iter()
        .find_first(f => f.key == "type" && f.value == "Step")
        .unwrap()
      assert_eq(step_fact.origins.iter().collect(), [
        @app.WireFactOrigin::PolicyRoot,
      ])

      // Live change proposal has BuiltIn member-of fact!
      let live_view : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{
            workspace: ws_ref,
            path: "openspec/changes/add-live/proposal.md",
          }.to_json(),
        ),
      )
      assert_true(
        live_view.facts
        .iter()
        .any(f => {
          f.target == Whole &&
          f.key == "member-of" &&
          f.origins.contains(@app.WireFactOrigin::BuiltIn)
        }),
      )

      // Archived proposal has NO BuiltIn member-of fact (only OfResource from frontmatter).
      let arch_view : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{
            workspace: ws_ref,
            path: "openspec/changes/archive/2026-01-01-old/proposal.md",
          }.to_json(),
        ),
      )
      assert_false(
        arch_view.facts
        .iter()
        .any(f => {
          f.key == "member-of" &&
          f.origins.contains(@app.WireFactOrigin::BuiltIn)
        }),
      )
      assert_true(
        arch_view.facts
        .iter()
        .any(f => {
          f.key == "member-of" &&
          f.origins.iter().collect() == [@app.WireFactOrigin::OfResource]
        }),
      )
    },
  )
}

///|
async test "late scoring error refuses evaluate_workspace_sdlc, read_scorecard, and save_workspace_workflow while keeping saved settings" {
  with_workspace_app(
    "sc-late-error",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-err")
      mkdir_p(chg)
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Proposal\n\nSummary.\n\nDetail.\n",
      )
      @fs.write_file(
        below(chg, "design.md"),
        "# Design\n\nSummary.\n\nDetail.\n",
      )
      @fs.write_file(
        below(chg, "tasks.md"),
        "# Tasks\n\nSummary.\n\n- [ ] 1.1 Task\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let item_id = Show::to_string(
        @core.live_intent_id_for_path(
          ws_ref.workspace,
          "openspec/changes/add-err/proposal.md",
        ).unwrap(),
      )
      app.scoring_error_hook.val = Some(path => {
        if path == "openspec/changes/add-err/tasks.md" {
          Some(
            @scoring.ScoringError::Arithmetic(
              target=path,
              error=@numerics.DecimalError::TooManyDigits(digits=10_000_001L),
            ),
          )
        } else {
          None
        }
      })

      // evaluate_workspace_sdlc refused.
      let eval_refused = try {
        let _ = app.call(@app.evaluate_workspace_sdlc.name(), ws_ref.to_json())
        false
      } catch {
        Refusal(_) => true
        _ => false
      }
      assert_true(eval_refused)

      // read_scorecard for Document, Item, Workspace all refused.
      for
        target in [
          @app.ScorecardTarget::Document(
            path="openspec/changes/add-err/tasks.md",
          ),
          @app.ScorecardTarget::Item(item_id~),
          @app.ScorecardTarget::Workspace,
        ] {
        let refused = try {
          let _ = app.call(
            @app.read_scorecard.name(),
            @app.ReadScorecardRequest::{ workspace: ws_ref, target, }.to_json(),
          )
          false
        } catch {
          Refusal(_) => true
          _ => false
        }
        assert_true(refused)
      }

      // save_workspace_workflow saves workflow.toml AND returns a refusal saying settings are saved.
      let save_req : @app.SaveWorkspaceWorkflow = {
        workspace: ws_ref,
        preset: "regulated-bpmn-v1",
        min_scorecard: 91,
        require_security_gate: true,
      }
      let save_msg = try {
        let _ = app.call(
          @app.save_workspace_workflow.name(),
          save_req.to_json(),
        )
        ""
      } catch {
        Refusal(msg) => msg
        _ => ""
      }
      assert_true(save_msg.contains("saved"))
      assert_true(save_msg.contains("not available"))
      let wf_file = below(below(ws_dir, ".mission-control"), "workflow.toml")
      assert_true(@fs.exists(wf_file))
      let wf_text = @fs.read_file(wf_file).text()
      assert_true(wf_text.contains("min_scorecard = 91"))
    },
  )
}

///|
async test "Task 5.4: server plan enforces Rego classifier host limits across read_resource_view and list_workspace_intent" {
  let delta_path = "openspec/changes/add-lim/specs/demo/spec.md"
  let delta_md =
    #|## ADDED Requirements
    #|
    #|### Requirement: Score floor
    #|The gate SHALL check the floor.
    #|
    #|#### Scenario: Pass
    #|- **WHEN** checked
    #|- **THEN** passes
    #|
  let pack_yaml =
    #|pack: lim-pack
    #|classify:
    #|  - name: tag-delta
    #|    rego:
    #|      module: |
    #|        package lim.tag
    #|        facts := [
    #|          {"part": p.key, "key": "lim-tag", "value": "ok"}
    #|          | some p in input.parts; p.kind == "section"; p.level == 2
    #|        ]
    #|
  with_workspace_app(
    "sc-limits",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      @fs.write_file(below(below(ws_dir, "rules"), "lim.yaml"), pack_yaml)
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"./rules/lim.yaml\"]\n",
      )
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-lim")
      mkdir_p(chg)
      mkdir_p(below(chg, "specs"))
      mkdir_p(below(below(chg, "specs"), "demo"))
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Add Lim\n\nSummary.\n\nDetail.\n",
      )
      @fs.write_file(
        below(below(below(chg, "specs"), "demo"), "spec.md"),
        delta_md,
      )
    },
    async fn(app, ws_ref, _ws_dir) {
      // Helper to test whether `tag-delta` passes at given RegoClassifierLimits.
      let passes_at = async fn(limits : @packs.RegoClassifierLimits) -> Bool {
        app.classifier_limits.val = limits
        let rv : @app.ResourceViewReply = @json.from_json(
          app.call(
            @app.read_resource_view.name(),
            @app.ReadResourceView::{ workspace: ws_ref, path: delta_path, }.to_json(),
          ),
        )
        !rv.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("tag-delta"))
      }

      // 1. Find exact least step budget `n` for `tag-delta`.
      let mut lo = 1
      let mut hi = 5000
      while lo < hi {
        let mid = lo + (hi - lo) / 2
        let ok = passes_at(
          @packs.RegoClassifierLimits(per_classifier_steps=mid),
        )
        if ok {
          hi = mid
        } else {
          lo = mid + 1
        }
      }
      let min_steps = lo
      assert_true(min_steps > 1)

      // At per_classifier_steps = n -> passes in both read_resource_view and list_workspace_intent.
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        per_classifier_steps=min_steps,
      )
      let rv_ok : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: delta_path, }.to_json(),
        ),
      )
      assert_false(
        rv_ok.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("tag-delta")),
      )
      assert_true(
        rv_ok.facts.iter().any(f => f.key == "lim-tag" && f.value == "ok"),
      )
      let intent_ok : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws_ref.to_json()),
      )
      assert_false(
        intent_ok.diagnostics
        .iter()
        .any(d => {
          d.kind.has_prefix("parse_problem:") &&
          d.path == Some(delta_path) &&
          d.message.contains("tag-delta")
        }),
      )

      // At per_classifier_steps = n - 1 -> classifier-problem in view & ParseProblem in intent.
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        per_classifier_steps=min_steps - 1,
      )
      let rv_fail : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: delta_path, }.to_json(),
        ),
      )
      assert_true(
        rv_fail.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("tag-delta")),
      )
      let intent_fail : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws_ref.to_json()),
      )
      assert_true(
        intent_fail.diagnostics
        .iter()
        .any(d => {
          d.kind.has_prefix("parse_problem:") &&
          d.path == Some(delta_path) &&
          d.message.contains("tag-delta")
        }),
      )

      // 2. total_view_steps boundary: n passes, n - 1 fails in both commands.
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        total_view_steps=min_steps.to_int64(),
      )
      let rv_tot_ok : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: delta_path, }.to_json(),
        ),
      )
      assert_false(
        rv_tot_ok.facts.iter().any(f => f.key == "classifier-problem"),
      )
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        total_view_steps=(min_steps - 1).to_int64(),
      )
      let rv_tot_fail : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: delta_path, }.to_json(),
        ),
      )
      assert_true(
        rv_tot_fail.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("tag-delta")),
      )
      let intent_tot_fail : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws_ref.to_json()),
      )
      assert_true(
        intent_tot_fail.diagnostics
        .iter()
        .any(d => {
          d.kind.has_prefix("parse_problem:") &&
          d.path == Some(delta_path) &&
          d.message.contains("tag-delta")
        }),
      )
    },
  )

  // 3. Output object-count and code-point limits at boundary and 1 above.
  // Use a 1-line document ("# A\n", 4 code points) with tight output bases so
  // the effective object limit is max(base, 4*1) and code-point limit is max(base, 4*4).
  with_workspace_app(
    "sc-output-limits",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      @fs.write_file(
        below(below(ws_dir, "rules"), "outlim.yaml"),
        (
          #|pack: outlim
          #|classify:
          #|  - name: emit-five
          #|    rego:
          #|      module: |
          #|        package outlim.emit
          #|        facts := [
          #|          {"part": p.key, "key": sprintf("k%d", [i]), "value": "abcd"}
          #|          | some p in input.parts; p.kind == "section"; some i in numbers.range(1, 5)
          #|        ]
          #|
        ),
      )
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"./rules/outlim.yaml\"]\n",
      )
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-o")
      mkdir_p(chg)
      mkdir_p(below(chg, "specs"))
      mkdir_p(below(below(chg, "specs"), "s"))
      @fs.write_file(below(chg, "proposal.md"), "# P\n")
      // 1 line, 4 code points -> 4*lines = 4, 4*cps = 16.
      // `emit-five` produces 5 fact objects, each with key "k1" (2 cps) + value "abcd" (4 cps) = 30 cps total.
      @fs.write_file(below(below(below(chg, "specs"), "s"), "spec.md"), "# A\n")
    },
    async fn(app, ws_ref, _ws_dir) {
      let sp = "openspec/changes/add-o/specs/s/spec.md"
      // Object limit: max(5, 4) = 5 -> passes; max(4, 4) = 4 -> 5 > 4 fails!
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        max_fact_objects_base=5,
        max_code_points_base=100,
      )
      let rv_obj_ok : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: sp, }.to_json(),
        ),
      )
      assert_false(
        rv_obj_ok.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("emit-five")),
      )
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        max_fact_objects_base=4,
        max_code_points_base=100,
      )
      let rv_obj_fail : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: sp, }.to_json(),
        ),
      )
      assert_true(
        rv_obj_fail.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("emit-five")),
      )
      let intent_obj_fail : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws_ref.to_json()),
      )
      assert_true(
        intent_obj_fail.diagnostics
        .iter()
        .any(d => {
          d.kind.has_prefix("parse_problem:") &&
          d.path == Some(sp) &&
          d.message.contains("emit-five")
        }),
      )

      // Code point limit: 5 * (2 + 4) = 30 code points -> base=30 passes, base=29 fails!
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        max_fact_objects_base=100,
        max_code_points_base=30,
      )
      let rv_cp_ok : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: sp, }.to_json(),
        ),
      )
      assert_false(
        rv_cp_ok.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("emit-five")),
      )
      app.classifier_limits.val = @packs.RegoClassifierLimits(
        max_fact_objects_base=100,
        max_code_points_base=29,
      )
      let rv_cp_fail : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: sp, }.to_json(),
        ),
      )
      assert_true(
        rv_cp_fail.facts
        .iter()
        .any(f => f.key == "classifier-problem" && f.value.contains("emit-five")),
      )
      let intent_cp_fail : @app.WorkspaceIntent = @json.from_json(
        app.call(@app.list_workspace_intent.name(), ws_ref.to_json()),
      )
      assert_true(
        intent_cp_fail.diagnostics
        .iter()
        .any(d => {
          d.kind.has_prefix("parse_problem:") &&
          d.path == Some(sp) &&
          d.message.contains("emit-five")
        }),
      )
    },
  )
}

///|
async test "Task 5.4: shared Rego classifier fact and member-of containment fact agree across kb validate, read_resource_view, and read_scorecard" {
  let pack_yaml =
    #|pack: shared-facts
    #|classify:
    #|  - name: tag-shared
    #|    rego:
    #|      module: |
    #|        package shared.facts
    #|        facts := [
    #|          {"part": p.key, "key": "shared-tag", "value": "present"}
    #|          | some p in input.parts; p.kind == "section"; p.level == 2
    #|        ]
    #|  - name: tag-member
    #|    rego:
    #|      module: |
    #|        package shared.member
    #|        has_member if {
    #|          some _ in input.resource.facts["member-of"]
    #|        }
    #|        facts := [
    #|          {"part": p.key, "key": "member-tagged", "value": "yes"}
    #|          | has_member; some p in input.parts; p.kind == "section"; p.level == 2
    #|        ]
    #|rules:
    #|  - name: check-shared-tag
    #|    severity: error
    #|    weight: 10
    #|    select:
    #|      part:
    #|        shared-tag: present
    #|    parts:
    #|      of:
    #|        type: RequiredEvidence
    #|      min: 1
    #|    description: "shared tag section is missing required evidence"
    #|  - name: check-member-tag
    #|    severity: error
    #|    weight: 10
    #|    select:
    #|      part:
    #|        member-tagged: yes
    #|    parts:
    #|      of:
    #|        type: RequiredEvidence
    #|      min: 1
    #|    description: "member tagged section is missing required evidence"
    #|
  let live_path = "openspec/changes/add-shared/proposal.md"
  let live_md = "# Add Shared\n\nSummary.\n\n## Overview\n\nFORBIDDEN_SHARED and FORBIDDEN_MEMBER\n"
  let main_path = "openspec/specs/demo/spec.md"
  let main_md = "# Demo\n\n## Purpose\n\nFORBIDDEN_SHARED and FORBIDDEN_MEMBER\n"
  with_workspace_app(
    "sc-shared-facts",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      @fs.write_file(below(below(ws_dir, "rules"), "shared.yaml"), pack_yaml)
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [\"./rules/shared.yaml\"]\n",
      )
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-shared")
      mkdir_p(chg)
      @fs.write_file(below(chg, "proposal.md"), live_md)
      mkdir_p(below(below(ws_dir, "openspec"), "specs"))
      let sp = below(below(below(ws_dir, "openspec"), "specs"), "demo")
      mkdir_p(sp)
      @fs.write_file(below(sp, "spec.md"), main_md)
    },
    async fn(app, ws_ref, ws_dir) {
      // 1. read_resource_view: live doc has BOTH shared-tag and member-tagged; main spec has ONLY shared-tag.
      let live_rv : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: live_path, }.to_json(),
        ),
      )
      assert_true(
        live_rv.facts
        .iter()
        .any(f => f.key == "shared-tag" && f.value == "present"),
      )
      assert_true(
        live_rv.facts
        .iter()
        .any(f => f.key == "member-tagged" && f.value == "yes"),
      )

      let main_rv : @app.ResourceViewReply = @json.from_json(
        app.call(
          @app.read_resource_view.name(),
          @app.ReadResourceView::{ workspace: ws_ref, path: main_path, }.to_json(),
        ),
      )
      assert_true(
        main_rv.facts
        .iter()
        .any(f => f.key == "shared-tag" && f.value == "present"),
      )
      assert_false(main_rv.facts.iter().any(f => f.key == "member-tagged"))

      // 2. read_scorecard: live doc triggers BOTH check-shared-tag and check-member-tag!
      let live_sc : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path=live_path),
          }.to_json(),
        ),
      )
      let sc_rules : Array[String] = []
      for e in live_sc.entries {
        for f in e.findings {
          sc_rules.push(f.rule)
        }
      }
      assert_true(sc_rules.contains("check-shared-tag"))
      assert_true(sc_rules.contains("check-member-tag"))

      // 3. kb validate path (RulePlan::validate_with_selections exercising RulePlan::view_of directly with caller_facts):
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      let loaded = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
      )
      let os_b = loaded.bundles
        .iter()
        .find_first(b => b.root_rel == "openspec")
        .unwrap()
      let kb_policy = @core.build_server_policy_layer(
        loaded.effective_settings,
        openspec=@openspec.OpenSpecProfile(lexicon?=loaded.lexicon),
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
        ordered_root_sources=loaded.ordered_root_sources[:],
      )
      let kb_plan = @packs.RulePlan::merge(
        [okf_conformance_of(os_b.bundle), @knowledge.advisory()],
        kb_policy,
        [],
        caller_facts=(_b, d) => {
          match
            @core.live_intent_id_for_path(
              ws_ref.workspace,
              d.store_path().to_string(),
            ) {
            Some(id) =>
              match
                (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
                  _ => None
                }) {
                Some(container) => [@scoring.containment_fact(container)]
                None => []
              }
            None => []
          }
        },
        limits=loaded.limits,
      )
      let val = kb_plan.validate_with_selections(
        @okf.Knowledge([os_b.bundle]),
        @okf.FixedClock(@okf.Instant::of_millis(0L)),
      )
      let val_live_rules = val
        .report()
        .findings()
        .iter()
        .filter(f => {
          f.subject.path_text() == Some("/changes/add-shared/proposal.md")
        })
        .map(f => f.rule.to_string())
        .collect()
      assert_true(val_live_rules.contains("check-shared-tag"))
      assert_true(val_live_rules.contains("check-member-tag"))
      let val_main_rules = val
        .report()
        .findings()
        .iter()
        .filter(f => f.subject.path_text() == Some("/specs/demo/spec.md"))
        .map(f => f.rule.to_string())
        .collect()
      assert_true(val_main_rules.contains("check-shared-tag"))
      assert_false(val_main_rules.contains("check-member-tag"))
    },
  )
}

///|
async test "Task 5.5: server plan enforces ADMIT-1 before reading 262145-byte policy file or 257th source while keeping 2 MiB config limit" {
  // 1. Policy file of 262,145 bytes is refused WITHOUT reading, produces the
  //    exact same rule-pack-invalid message as kb validate, and lands in failed_root_sources().
  let big_bytes = "pack: big\nrules: []\n" + String::make(262145 - 20, '#')
  assert_eq(big_bytes.length(), 262145)
  // Committed project config file of 300,000 bytes (above 262,144, below 2 MiB) still loads!
  let big_toml = "[kb]\nuse = [\"./rules/big.yaml\"]\n" +
    String::make(300000, '#') +
    "\n"
  with_workspace_app(
    "sc-admit-size",
    async fn(ws_dir) {
      mkdir_p(below(ws_dir, "rules"))
      @fs.write_file(below(below(ws_dir, "rules"), "big.yaml"), big_bytes)
      @fs.write_file(below(ws_dir, "mission-control.toml"), big_toml)
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-a")
      mkdir_p(chg)
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Add A\n\nSummary.\n\nDetail.\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let read_paths : Array[String] = []
      app.on_policy_file_read.val = Some(p => read_paths.push(p))
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      let loaded = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
        on_policy_file_read=p => read_paths.push(p),
      )
      // 262,145-byte policy file was NEVER opened/read!
      assert_eq(read_paths, [])
      // Recorded in failed_root_sources()!
      assert_true(
        loaded.root_plan
        .failed_root_sources()
        .iter()
        .any(s => s.file == "./rules/big.yaml"),
      )
      // Exact same refusal message as @packs.load_plan_sources / kb validate!
      let direct_load : @packs.PlanLoadResult[Unit] = @packs.load_plan_sources(
        @packs.PlanSourceCandidates(root=[
          @packs.CandidateSource(
            origin=@packs.PackOrigin("./rules/big.yaml"),
            kind=YamlPack,
            size=@packs.SourceByteSize(262145L),
            read_text=() => Err("never read"),
          ),
        ]),
        (_, _, _) => Err("never compiled"),
      )
      let expected_msg = direct_load.refused[0].message()
      let sc : @app.ScorecardReply = @json.from_json(
        app.call(
          @app.read_scorecard.name(),
          @app.ReadScorecardRequest::{
            workspace: ws_ref,
            target: Document(path="openspec/changes/add-a/proposal.md"),
          }.to_json(),
        ),
      )
      assert_true(
        sc.problems.iter().any(p => p.contains(expected_msg)) ||
        sc.rule_problems.iter().any(rp => rp.message.contains(expected_msg)),
      )
      assert_eq(read_paths, [])
    },
  )

  // 2. 257 policy-root sources: 256 read, 257th NOT read, recorded in failed_root_sources().
  with_workspace_app(
    "sc-admit-257",
    async fn(ws_dir) {
      let rules_dir = below(ws_dir, "rules")
      mkdir_p(rules_dir)
      let use_entries : Array[String] = []
      for i in 1..<=257 {
        let name = "p\{i}.yaml"
        @fs.write_file(below(rules_dir, name), "pack: p\{i}\nrules: []\n")
        use_entries.push("\"./rules/\{name}\"")
      }
      @fs.write_file(
        below(ws_dir, "mission-control.toml"),
        "[kb]\nuse = [" + use_entries.join(", ") + "]\n",
      )
      mkdir_p(below(ws_dir, "openspec"))
      mkdir_p(below(below(ws_dir, "openspec"), "changes"))
      let chg = below(below(below(ws_dir, "openspec"), "changes"), "add-b")
      mkdir_p(chg)
      @fs.write_file(
        below(chg, "proposal.md"),
        "# Add B\n\nSummary.\n\nDetail.\n",
      )
    },
    async fn(_app, _ws_ref, ws_dir) {
      let read_paths : Array[String] = []
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      let loaded = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
        on_policy_file_read=p => read_paths.push(p),
      )
      assert_eq(read_paths.length(), 256)
      assert_false(read_paths.contains("./rules/p257.yaml"))
      assert_true(
        loaded.root_plan
        .failed_root_sources()
        .iter()
        .any(s => s.file == "./rules/p257.yaml"),
      )
    },
  )
}

///|
async test "adversarial fixes: double-BOM fingerprint equality, nested index bundle non-splitting, unresolved traversal refusal, and Windows UNC/drive paths" {
  // Finding #3: resolve_candidate_path preserves Windows UNC and rejects drive-relative paths.
  let unc_base = @core.FolderPath("\\\\server\\share\\repo", Windows)
  assert_eq(
    resolve_candidate_path(unc_base, "rules/a.yaml").map(p => p.to_string()),
    Some("\\\\server\\share\\repo\\rules\\a.yaml"),
  )
  let win_base = @core.FolderPath("C:\\repo", Windows)
  assert_eq(resolve_candidate_path(win_base, "C:a.yaml"), None)

  with_workspace_app(
    "sc-adv-fixes",
    async fn(ws_dir) {
      let docs = below(ws_dir, "docs")
      mkdir_p(docs)
      let sub = below(docs, "sub")
      mkdir_p(sub)
      @fs.write_file(
        below(docs, "index.md"),
        "---\nokf_version: \"0.3\"\ntitle: Docs\n---\n",
      )
      // Finding #8: nested sub/index.md must stay inside outer `docs` bundle.
      @fs.write_file(
        below(sub, "index.md"),
        "---\nokf_version: \"0.3\"\ntitle: Nested\n---\n",
      )
      // Finding #4: double BOM + \r\r\n must yield identical fingerprints in read_document_text and read_scorecard.
      @fs.write_file(
        below(docs, "bom.md"),
        "\u{FEFF}\u{FEFF}# Title\r\r\nBody\r\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      // Finding #8: only outer `docs` bundle discovered, NOT `docs/sub`.
      let (_, okf_roots) = discover_workspace_bundles_for_scoring(listings)
      assert_eq(okf_roots, ["docs"])

      // Finding #9: unresolved traversal refuses as OutsideRoot (never InspectMissing).
      let escaped = resolve_candidate_path(
        paths.root,
        "../../../../nonexistent-outside-policy.yaml",
      ).unwrap()
      let insp = inspect_policy_file_checked(
        display_path="../../../../nonexistent-outside-policy.yaml",
        escaped,
        paths.root,
        paths.real_root,
      )
      assert_true(insp is InspectRefused(_))

      // Finding #4: read_document_text and read_scorecard agree on fingerprint.
      let doc_req : @app.ReadDocumentText = {
        workspace: ws_ref,
        path: "docs/bom.md",
      }
      let doc_reply : @app.DocumentText = @json.from_json(
        app.call(@app.read_document_text.name(), doc_req.to_json()),
      )
      let sc_json = app.call(
        @app.read_scorecard.name(),
        @app.ReadScorecardRequest::{
          workspace: ws_ref,
          target: @app.ScorecardTarget::Document(path="docs/bom.md"),
        }.to_json(),
      )
      let sc_reply : @app.ScorecardReply = @json.from_json(sc_json)
      assert_eq(sc_reply.fingerprint, Some(doc_reply.fingerprint))
    },
  )
}

///|
async test "review fixes: per-bundle ADMIT-1 budgets, native OpenSpec bundle outside openspec/, and stale precomputed_views text guard" {
  // 1. Stale precomputed_views entry with mismatched text is ignored by OpenSpecIntentAdapter.
  let stale_text = @text.document_text(
    "## ADDED Requirements\n\n### Requirement: Old\nThe system SHALL old.\n",
  )
  let stale_outline = @view.Outline::empty_for(stale_text)
  let stale_view = @view.build_view(
    subject=@view.Subject::Unbound(
      at=@resource.Location::InWorkspace(
        @resource.WorkspacePath("openspec/changes/c/specs/cap/spec.md"),
      ),
    ),
    text=stale_text,
    outline=stale_outline,
  )
  let adapter = @core.OpenSpecIntentAdapter(
    context=@core.OpenSpecAdapterContext(precomputed_views=p => {
      if p == "openspec/changes/c/specs/cap/spec.md" {
        Some((stale_text, stale_view))
      } else {
        None
      }
    }),
  )
  let proj = adapter.project(workspace_urn="urn:mc:ws:stale-11223344", [
    (
      @intent.DocumentPath("openspec/changes/c/proposal.md"),
      "# C\n\n## Why\nWhy.\n",
    ),
    (
      @intent.DocumentPath("openspec/changes/c/specs/cap/spec.md"),
      "## ADDED Requirements\n\n### Requirement: Fresh\nThe system SHALL refresh.\n",
    ),
  ])
  assert_eq(proj.items().length(), 1)
  let spec_doc = proj.items()[0].packet().documents()[1]
  assert_eq(spec_doc.requirements().length(), 1)
  assert_eq(spec_doc.requirements()[0].title().as_str(), "Fresh")

  // 2. Native OpenSpec bundle outside `openspec/` gets OpenSpec classifiers in read_resource_view,
  //    and two bundles with >256 combined packs get independent ADMIT-1 budgets.
  with_workspace_app(
    "sc-per-bundle-admit",
    async fn(ws_dir) {
      let b1 = below(ws_dir, "bundle-a")
      let b2 = below(ws_dir, "bundle-b")
      mkdir_p(b1)
      mkdir_p(b2)
      mkdir_p(below(b1, "rules"))
      mkdir_p(below(b2, "rules"))
      let u1 : Array[String] = ["openspec"]
      let u2 : Array[String] = []
      for i in 1..<=130 {
        @fs.write_file(
          below(below(b1, "rules"), "p\{i}.yaml"),
          "pack: a\{i}\nrules: []\n",
        )
        u1.push("./rules/p\{i}.yaml")
        @fs.write_file(
          below(below(b2, "rules"), "p\{i}.yaml"),
          "pack: b\{i}\nrules: []\n",
        )
        u2.push("./rules/p\{i}.yaml")
      }
      @fs.write_file(
        below(b1, "index.md"),
        "---\nokf_version: \"0.3\"\ntitle: Bundle A\nx-mission-control:\n  use: [\{u1.join(", ")}]\n---\n",
      )
      @fs.write_file(
        below(b1, "req.md"),
        "---\ntype: Requirement\ntitle: Native Req\n---\n\nThe system SHALL work.\n\n#### Scenario: Ok\n\n- **WHEN** run\n- **THEN** ok\n",
      )
      @fs.write_file(
        below(b2, "index.md"),
        "---\nokf_version: \"0.3\"\ntitle: Bundle B\nx-mission-control:\n  use: [\{u2.join(", ")}]\n---\n",
      )
      @fs.write_file(below(b2, "doc.md"), "---\ntype: Note\n---\n# Doc\n")
    },
    async fn(app, ws_ref, ws_dir) {
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      let loaded = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
      )
      // Neither bundle-a nor bundle-b should have ADMIT-1 source-limit refusals (130 < 256 each).
      for b in loaded.bundles {
        assert_false(
          b.plan
          .issues()
          .iter()
          .any(p => p.1.message.contains("exceeds the limit of 256")),
        )
      }
      // Native OpenSpec document in `bundle-a/req.md` gets Scenario/EARS facts in read_resource_view.
      let rv_json = app.call(
        @app.read_resource_view.name(),
        @app.ReadResourceView::{ workspace: ws_ref, path: "bundle-a/req.md", }.to_json(),
      )
      let rv : @app.ResourceViewReply = @json.from_json(rv_json)
      assert_true(
        rv.facts.iter().any(f => f.key == "type" && f.value == "Scenario"),
      )
    },
  )
}

///|
async test "POSIX backslash directory symlink is refused by inspect_policy_file_checked" {
  // Backslashes are literal filename characters only on POSIX systems.
  if @async.platform is Windows {
    return
  }
  with_case(async fn(case) {
    let base = case.make("sc-posix-backslash")
    let ws_parent = below(base, "a")
    let ws_dir = below(ws_parent, "b")
    let evil_dir = below(base, "a\\b")
    mkdir_p(ws_parent)
    mkdir_p(ws_dir)
    mkdir_p(below(ws_dir, "rules"))
    mkdir_p(evil_dir)
    let evil_policy = below(evil_dir, "policy.yaml")
    @fs.write_file(evil_policy, "pack: evil\nrules: []\n")
    let link_path = below(below(ws_dir, "rules"), "escape.yaml")
    let code = @process.run("ln", ["-s", evil_policy, link_path])
    assert_eq(code, 0)
    let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
    let real_ws = real_path(ws_folder)
    let target_fp = @core.FolderPath::FolderPath(link_path, test_platform())
    let res = inspect_policy_file_checked(
      display_path="rules/escape.yaml",
      target_fp,
      ws_folder,
      real_ws,
    )
    match res {
      InspectRefused(msg) => assert_true(msg.contains("escapes"), msg~)
      InspectMissing => fail("expected InspectRefused, got InspectMissing")
      InspectTooLarge(..) =>
        fail("expected InspectRefused, got InspectTooLarge")
      InspectOk(..) => fail("expected InspectRefused, got InspectOk")
    }
  })
}

///|
async test "truncated openspec bundle discovery prioritizes live change deltas and reports truncation instead of complete score" {
  with_workspace_app(
    "sc-bundle-trunc-eval",
    async fn(ws_dir) {
      let os_dir = below(ws_dir, "openspec")
      let specs_dir = below(os_dir, "specs")
      let changes_dir = below(os_dir, "changes")
      let chg = below(changes_dir, "add-widget")
      let chg_specs = below(chg, "specs")
      let chg_cap = below(chg_specs, "widget")
      mkdir_p(os_dir)
      mkdir_p(specs_dir)
      mkdir_p(changes_dir)
      mkdir_p(chg)
      mkdir_p(chg_specs)
      mkdir_p(chg_cap)
      // Create shallower main specs that would fill a 4-file BFS cap before depth-4 delta spec.
      for i in 1..<=6 {
        let cap_dir = below(specs_dir, "cap0\{i}")
        mkdir_p(cap_dir)
        @fs.write_file(
          below(cap_dir, "spec.md"),
          "# Spec \{i}\n\n## Purpose\n\nCap \{i}.\n\n## Requirements\n\n### Requirement: R\{i}\n\nThe system SHALL work.\n\n#### Scenario: S\{i}\n\n- **WHEN** called\n- **THEN** works\n",
        )
      }
      @fs.write_file(below(chg, "proposal.md"), "# Proposal\n\nAdd widget.\n")
      @fs.write_file(below(chg, "design.md"), "# Design\n\nWidget design.\n")
      @fs.write_file(
        below(chg_cap, "spec.md"),
        "# Delta\n\n## ADDED Requirements\n\n### Requirement: Broken\n\nNo modal verb here.\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let ws_folder = @core.FolderPath::FolderPath(ws_dir, test_platform())
      let paths = CommentsPaths(ws_folder)
      let listings = Listings(paths)
      let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
      // 1. Cap at 4 files: Phase 1 loads live change files first (3 files including depth-4 delta),
      // then Phase 2 truncates on openspec/specs and reports truncation.
      let loaded4 = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=empty_dict,
        max_bundle_files=4,
      )
      assert_true(loaded4.bundles.length() == 1)
      let os_bundle = loaded4.bundles[0].bundle
      assert_true(
        os_bundle
        .documents()
        .iter()
        .any(d => {
          d.store_path().to_string() ==
          "openspec/changes/add-widget/specs/widget/spec.md"
        }),
      )
      assert_true(
        loaded4.root_extra_problems.iter().any(p => p.contains("scan limit")),
      )
      assert_true(
        loaded4.root_plan
        .plan_problems()
        .iter()
        .any(p => p.reason.contains("scan limit")),
      )

      // 2. Cap at 2 files so even the 3rd live packet doc (`specs/widget/spec.md`) is truncated:
      // evaluate_workspace_scorecards must return Unscored and fail allow/Error Findings gates.
      let trunc_loaded = load_workspace_rule_plans(
        paths,
        listings,
        dictionary=empty_dict,
        max_bundle_files=2,
      )
      let intent = answer(
        @core.inspect_workspace_intent(ws_ref.workspace, ws_folder),
        app.machine,
      )
      let dict = exec_list_workspace_dictionary_with_intent(
          app.in_process_analysis_runtime(ws_ref.workspace),
          ws_ref.workspace,
          ws_folder,
          intent,
        ).0.dictionary
      let workflow = read_workspace_workflow(paths, listings)
      let scored = @core.evaluate_workspace_scorecards(
        workspace=ws_ref.workspace,
        intent~,
        dict~,
        workflow~,
        root_plan=trunc_loaded.root_plan,
        bundles=trunc_loaded.bundles[:],
        root_extra_problems=trunc_loaded.root_extra_problems[:],
      )
      assert_true(scored.sdlc.evaluations.length() == 1)
      let ev = scored.sdlc.evaluations[0]
      assert_false(ev.gates_passed)
      assert_true(
        ev.gates.iter().any(g => g.name == "Error Findings" && !g.passed),
      )
      let item_card = scored.item_replies.get(ev.item_id).unwrap()
      assert_true(ev.rule_problems > 0)
      assert_true(ev.error_findings > 0)
      assert_true(item_card.rule_problems.length() > 0)
      assert_true(
        item_card.rule_problems
        .iter()
        .any(rp => {
          rp.message.contains("scan limit") || rp.message.contains("not loaded")
        }),
      )
      assert_true(
        item_card.problems
        .iter()
        .any(prob => prob.contains("scan limit") || prob.contains("not loaded")),
      )
    },
  )
}

///|
/// Runs `run` with an app, a workspace of six spec documents, the loaded rule
/// plans of the workspace and the number of its documents.
async fn with_view_build_case(
  case_name : String,
  run : async (App, @app.WorkspaceId, LoadedWorkspaceRulePlans, Int32) -> Unit,
) -> Unit {
  with_workspace_app(
    case_name,
    async fn(ws_dir) {
      for index in 0..<6 {
        write_below(
          ws_dir,
          "openspec/specs/cap-\{index}/spec.md",
          "# Spec\n\n## Requirements\n\n### Requirement: Read \{index}\nThe library SHALL read the file.\n\n#### Scenario: Read\n- **WHEN** a file is there\n- **THEN** the library reads it\n",
        )
      }
    },
    async fn(app, ws_ref, _ws_dir) {
      let paths = CommentsPaths(app.resolve_workspace_root(ws_ref))
      let loaded = load_workspace_rule_plans(
        paths,
        Listings(paths),
        dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
        limits=app.classifier_limits.val,
      )
      // A document that is in two bundles has one view.
      let documents : Map[String, Unit] = Map([])
      for entry in loaded.bundles {
        for doc in entry.bundle.documents() {
          documents[doc.store_path().to_string()] = ()
        }
      }
      assert_true(documents.length() >= 6)
      run(app, ws_ref.workspace, loaded, documents.length())
    },
  )
}

///|
/// The build of the views of a workspace must not stop the server: a large
/// workspace needs seconds of processor time, and a connection ends when the
/// server sends no message during that time.
async test "the build of the views gives other tasks a turn after each document" {
  with_view_build_case("sc-view-turns", async fn(
    app,
    workspace,
    loaded,
    documents,
  ) {
    let turns = Ref(0)
    let built : Ref[Int32?] = Ref(None)
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        let views = app.prebuild_request_views(workspace, loaded)
        built.val = Some(views.length())
      })
      while built.val is None {
        turns.val += 1
        @async.pause()
      }
    })
    assert_eq(built.val, Some(documents))
    assert_true(turns.val >= documents)
  })
}

///|
/// Two builds at the same time would take turns with each other after each
/// document, and each one would finish late.
async test "the build of the views waits for the build lock and frees it" {
  with_view_build_case("sc-view-lock", async fn(
    app,
    workspace,
    loaded,
    documents,
  ) {
    let built : Ref[Int32?] = Ref(None)
    app.view_build_lock.acquire()
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        let views = app.prebuild_request_views(workspace, loaded)
        built.val = Some(views.length())
      })
      for _ in 0..<(documents * 4) {
        @async.pause()
      }
      let before_release = built.val
      app.view_build_lock.release()
      assert_eq(before_release, None)
    })
    assert_eq(built.val, Some(documents))
    // The lock is free after the build.
    assert_true(app.view_build_lock.try_acquire())
    app.view_build_lock.release()
  })
}
