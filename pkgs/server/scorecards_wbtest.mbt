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
) -> Unit {
  with_case(async fn(case) {
    let platform = test_platform()
    let ws_dir = case.make(case_name)
    setup(ws_dir)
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
        publish=(_, _) => (),
        has_view=_ => false,
        stop=() => (),
        now=case.app.now,
      )
      let ws_ref : @app.WorkspaceRef = { project: proj_id, workspace: ws_id, }
      run(app, ws_ref, ws_dir)
    })
  })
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
      assert_eq(sc_reply.outcome, Scored(score=dec_wb("100"), grade="A"))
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
      assert_eq(spec_reply.outcome, Scored(score=dec_wb("80"), grade="B"))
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
      assert_eq(broken_reply.outcome, Scored(score=dec_wb("92"), grade="A"))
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
          rp.message.contains("2 MiB")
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
