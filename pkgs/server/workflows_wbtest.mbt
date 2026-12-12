// Whitebox tests of the reads of the workflow files of a workspace (SRV-1,
// SRV-6) and of the save of the workflow settings. Each test names the scenario
// of the delta `app/scorecards-and-sdlc` of the change `add-workflow-contracts`
// that it covers.

///|
let wf_team_file : String = ".mission-control/workflows/team.yaml"

///|
let wf_team_strict_pack : String =
  #|workflow: team-strict
  #|title: Team strict
  #|extends: openspec-sdlc-v1
  #|stages:
  #|  - id: implement
  #|    requires:
  #|      - kind: design
  #|

///|
let wf_delivery_policy_pack : String =
  #|workflow: org-delivery
  #|extends: openspec-sdlc-v1
  #|score-floor: { value: 90, overridable: false }
  #|

///|
/// The live change `add-status` with a proposal and a proposed requirements
/// specification.
async fn write_add_status_change(ws_dir : String) -> Unit {
  write_below(
    ws_dir, "openspec/changes/add-status/proposal.md", "# Add status\n\nThe change adds a status line.\n\nMore detail.\n",
  )
  write_below(
    ws_dir, "openspec/changes/add-status/specs/status/spec.md", "# Delta\n\n## ADDED Requirements\n\n### Requirement: Status line\nThe system SHALL show a status line.\n\n#### Scenario: Status\n- **WHEN** a user opens the page\n- **THEN** the page shows the status line\n",
  )
}

///|
/// The workflow files that the server reads for the workspace folder.
async fn workflow_files_of(ws_dir : String) -> @core.WorkflowFiles {
  let paths = CommentsPaths(
    @core.FolderPath::FolderPath(ws_dir, test_platform()),
  )
  read_workspace_workflow_files(paths, Listings(paths))
}

///|
/// The names of the kinds that the stage requires in the effective workflow.
fn wf_required_kinds(
  workflow : @app.WireEffectiveWorkflow,
  stage : String,
) -> Array[String] raise {
  guard workflow.stage(@app.WireStageId::WireStageId(stage)) is Some(found) else {
    fail("the workflow \{workflow.name} has no stage \{stage}")
  }
  found.requires
  .iter()
  .map(entry => {
    let iri = entry.artifact_kind.iri.to_string()
    match iri.rev_find("#") {
      Some(at) => iri[at + 1:].to_owned()
      None => iri
    }
  })
  .collect()
}

///|
fn wf_problem_codes(workflow : @app.WireEffectiveWorkflow) -> Array[String] {
  workflow.problems.iter().map(problem => problem.code.to_string()).collect()
}

///|
async test "pack that a user edits: the second reply has the contract of the new content" {
  with_workspace_app(
    "wf-pack-edit",
    async fn(ws_dir) {
      write_add_status_change(ws_dir)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"team-strict\"\n",
      )
      write_below(ws_dir, wf_team_file, wf_team_strict_pack)
      write_below(ws_dir, ".mission-control/workflows/notes.md", "# Notes\n")
    },
    async fn(app, ws_ref, ws_dir) {
      let first = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(first.effective_workflow.name.to_string(), "team-strict")
      assert_eq(first.effective_workflow.title, "Team strict")
      assert_eq(first.effective_workflow.problems.length(), 0)
      assert_eq(first.workflow.preset, "team-strict")
      assert_eq(wf_required_kinds(first.effective_workflow, "implement"), [
        "requirements-specification", "task-list", "design",
      ])
      // The change `add-status` is in the stage `propose` of the workflow.
      assert_eq(first.evaluations.length(), 1)
      assert_eq(first.evaluations[0].stage, "propose")
      guard first.evaluations[0].contract is Evaluated(requires~, ..) else {
        fail("the stage propose has a contract")
      }
      assert_eq(requires.length(), 1)
      assert_eq(requires[0].status, Present)
      assert_eq(requires[0].artifacts.length(), 1)
      assert_eq(
        requires[0].artifacts[0].path,
        Some("openspec/changes/add-status/proposal.md"),
      )
      // The evaluation states the facts, and writes no binding of a resource.
      assert_false(
        @fs.exists(below(below(ws_dir, ".mission-control"), "resources.jsonl")),
      )
      write_below(
        ws_dir,
        wf_team_file,
        wf_team_strict_pack + "      - kind: owner-approval\n",
      )
      let second = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(wf_required_kinds(second.effective_workflow, "implement"), [
        "requirements-specification", "task-list", "design", "owner-approval",
      ])
    },
  )
}

///|
async test "settings file that changes: the next reply has the new score floor" {
  with_workspace_app(
    "wf-settings-edit",
    async fn(ws_dir) {
      write_add_status_change(ws_dir)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"openspec-sdlc-v1\"\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let first = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(first.effective_workflow.score_floor.value.to_int(), 85)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"openspec-sdlc-v1\"\nmin_scorecard = 90\n",
      )
      let second = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(second.effective_workflow.score_floor.value.to_int(), 90)
      assert_eq(second.workflow.min_scorecard, 90)
    },
  )
}

///|
async test "section workflow that changes: the next reply has the workflow of the policy root" {
  with_workspace_app(
    "wf-section-edit",
    async fn(ws_dir) {
      write_add_status_change(ws_dir)
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"openspec-sdlc-v1\"\nmin_scorecard = 90\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let first = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(first.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(first.evaluations[0].next_stage, Some("implement"))
      write_below(
        ws_dir, "mission-control.toml", "[workflow]\npreset = \"lid-v1\"\n",
      )
      let second = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(second.effective_workflow.name.to_string(), "lid-v1")
      // The workspace can raise the floor of the workflow of the policy root.
      assert_eq(second.effective_workflow.score_floor.value.to_int(), 90)
      assert_eq(wf_problem_codes(second.effective_workflow), ["OverrideRefused"])
      assert_eq(second.evaluations[0].contract, StageNotInWorkflow)
      assert_eq(second.evaluations[0].next_stage, None)
    },
  )
}

///|
async test "more than 64 files: the server reads the first 64 files in the order of the names" {
  with_workspace_app(
    "wf-pack-limit",
    async fn(ws_dir) {
      for index in 0..<70 {
        let number = index + 100
        write_below(
          ws_dir,
          ".mission-control/workflows/pack-\{number}.yaml",
          "workflow: pack-\{number}\nextends: openspec-sdlc-v1\n",
        )
      }
      write_below(ws_dir, ".mission-control/workflows/notes.md", "# Notes\n")
      write_below(
        ws_dir, ".mission-control/workflows/old.yml", "workflow: old\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let files = workflow_files_of(ws_dir)
      assert_eq(files.folder_file_count, Some(70))
      assert_eq(files.workspace_packs.length(), 64)
      assert_eq(
        files.workspace_packs[0].path(),
        ".mission-control/workflows/pack-100.yaml",
      )
      assert_eq(
        files.workspace_packs[63].path(),
        ".mission-control/workflows/pack-163.yaml",
      )
      assert_true(
        files.workspace_packs.iter().all(file => file is PackText(..)),
      )
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(wf_problem_codes(reply.effective_workflow), ["PackInvalid"])
      let message = reply.effective_workflow.problems[0].message
      assert_true(message.contains("`.mission-control/workflows`"))
      assert_true(message.contains("64"))
    },
  )
}

///|
async test "pack of the policy root that is larger than the limit: the server reads no content of the file" {
  with_workspace_app(
    "wf-pack-large",
    async fn(ws_dir) {
      write_below(
        ws_dir, "mission-control.toml", "[workflow]\nuse = [\"policies/delivery.yaml\"]\n",
      )
      write_below(
        ws_dir,
        "policies/delivery.yaml",
        wf_delivery_policy_pack +
        "# " +
        String::make(3 * 1024 * 1024, 'a') +
        "\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let files = workflow_files_of(ws_dir)
      assert_eq(files.policy_packs.length(), 1)
      guard files.policy_packs[0] is PackRefused(path~, reason~) else {
        fail("the server refuses the file that is larger than the limit")
      }
      assert_eq(path, "policies/delivery.yaml")
      assert_true(reason.contains("\{@packs.max_policy_file_bytes}"))
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      // The pack gives no change: the floor stays the floor of the preset.
      assert_eq(reply.effective_workflow.score_floor.value.to_int(), 85)
      assert_eq(wf_problem_codes(reply.effective_workflow), ["PackInvalid"])
      let problem = reply.effective_workflow.problems[0]
      assert_true(problem.message.contains("`policies/delivery.yaml`"))
      assert_true(problem.message.contains("\{@packs.max_policy_file_bytes}"))
      assert_eq(problem.source, Some(PackFile("policies/delivery.yaml")))
    },
  )
}

///|
async test "pack that is a link out of the workspace: the server reads no content of the file" {
  let mut linked = true
  with_workspace_app(
    "wf-pack-link",
    async fn(ws_dir) {
      let outside = ws_dir + "-outside.yaml"
      @fs.write_file(outside, wf_team_strict_pack)
      write_below(ws_dir, ".mission-control/workflows/keep.txt", "")
      linked = file_link(
        outside,
        below(
          below(below(ws_dir, ".mission-control"), "workflows"),
          "team.yaml",
        ),
      )
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"team-strict\"\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      guard linked else { return }
      let files = workflow_files_of(ws_dir)
      assert_eq(files.workspace_packs.length(), 1)
      guard files.workspace_packs[0] is PackRefused(path~, ..) else {
        fail("the server refuses the link out of the workspace")
      }
      assert_eq(path, wf_team_file)
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(wf_problem_codes(reply.effective_workflow), [
        "PackInvalid", "NotUsable",
      ])
      assert_true(
        reply.effective_workflow.problems[0].message.contains(
          "`\{wf_team_file}`",
        ),
      )
    },
  )
}

///|
async test "definition of the workspace that the policy root names: one pack of the policy root" {
  let org_file = ".mission-control/workflows/org-flow.yaml"
  let org_pack =
    #|workflow: org-flow
    #|title: Organization flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    requires:
    #|      - kind: proposal
    #|  - id: done
    #|    label: Done
    #|transitions:
    #|  - { from: propose, to: done }
    #|
  with_workspace_app(
    "wf-policy-folder",
    async fn(ws_dir) {
      write_add_status_change(ws_dir)
      write_below(
        ws_dir,
        "mission-control.toml",
        "[workflow]\npreset = \"org-flow\"\nuse = [\"\{org_file}\", \"./\{org_file}\"]\n",
      )
      write_below(ws_dir, org_file, org_pack)
      write_below(ws_dir, wf_team_file, wf_team_strict_pack)
    },
    async fn(app, ws_ref, ws_dir) {
      let files = workflow_files_of(ws_dir)
      // The list names the file two times, and the server gives it one time.
      assert_eq(files.policy_packs.map(file => file.path()).iter().collect(), [
        org_file,
      ])
      assert_eq(
        files.workspace_packs.map(file => file.path()).iter().collect(),
        [wf_team_file],
      )
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      let workflow = reply.effective_workflow
      assert_eq(workflow.name.to_string(), "org-flow")
      assert_eq(workflow.title, "Organization flow")
      assert_eq(workflow.problems.length(), 0)
      for stage in workflow.stages {
        for step in stage.steps {
          assert_eq(step.source, PackFile(org_file))
        }
      }
      assert_eq(reply.evaluations[0].next_stage, Some("done"))
    },
  )
}

///|
async test "local override file: the effective workflow does not use its section workflow" {
  with_workspace_app(
    "wf-local-override",
    async fn(ws_dir) {
      write_below(
        ws_dir, "mission-control.local.toml", "[workflow]\npreset = \"lid-v1\"\n",
      )
      write_below(
        ws_dir, ".config/mission-control/config.local.toml", "[workflow]\npreset = \"lid-v1\"\n",
      )
    },
    async fn(app, ws_ref, ws_dir) {
      assert_eq(
        workflow_files_of(ws_dir).policy,
        @core.CommittedWorkflowPolicy::none(),
      )
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(reply.effective_workflow.problems.length(), 0)
    },
  )
}

///|
/// A change pack of the workspace that gives the default workflow the score
/// floor 0.
let wf_team_loose_pack : String =
  #|workflow: team-loose
  #|extends: openspec-sdlc-v1
  #|score-floor: { value: 0 }
  #|

///|
async test "project configuration that the server cannot read: the workspace selects no workflow, and a workspace without the file selects its pack" {
  with_workspace_app(
    "wf-config-unreadable",
    async fn(ws_dir) {
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"team-loose\"\n",
      )
      write_below(
        ws_dir, ".mission-control/workflows/loose.yaml", wf_team_loose_pack,
      )
    },
    async fn(app, ws_ref, ws_dir) {
      // The workspace has no committed project configuration file: the policy
      // root states no workflow policy, and the workspace selects its pack.
      assert_eq(
        workflow_files_of(ws_dir).policy,
        @core.CommittedWorkflowPolicy::none(),
      )
      let free = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(free.effective_workflow.name.to_string(), "team-loose")
      assert_eq(free.effective_workflow.score_floor.value.to_int(), 0)
      assert_eq(wf_problem_codes(free.effective_workflow), [])
      // A key `workflow` that is a text and a number, a file that does not
      // parse, and a file that is larger than the limit.
      let large = "[workflow]\npreset = \"lid-v1\"\n# " +
        String::make(3 * 1024 * 1024, 'a') +
        "\n"
      let texts = [
        "workflow = \"x\"\n", "workflow = 1\n", "[workflow\npreset = \n", large,
      ]
      for text in texts {
        write_below(ws_dir, "mission-control.toml", text)
        let files = workflow_files_of(ws_dir)
        assert_true(
          files.policy is NotReadable(file="mission-control.toml", ..),
        )
        assert_false(files.accepts_preset("team-loose"))
        let reply = app.evaluate_workspace_sdlc(ws_ref)
        let workflow = reply.effective_workflow
        assert_eq(workflow.name.to_string(), "openspec-sdlc-v1")
        assert_eq(workflow.score_floor.value.to_int(), 85)
        assert_eq(wf_problem_codes(workflow), [
          "PackInvalid", "NotUsable", "OverrideRefused",
        ])
        assert_eq(
          workflow.problems[0].source,
          Some(Setting(file="mission-control.toml", key="workflow")),
        )
        assert_true(
          workflow.problems[0].message.contains("`mission-control.toml`"),
        )
        assert_true(workflow.problems[2].message.contains("`team-loose`"))
      }
      // The problem of the file that is larger than the limit has the limit.
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_true(
        reply.effective_workflow.problems[0].message.contains(
          "\{@packs.max_policy_file_bytes}",
        ),
      )
    },
  )
}

///|
async test "project configuration that is a folder: the workspace selects no workflow" {
  with_workspace_app(
    "wf-config-folder",
    async fn(ws_dir) {
      // The name of a committed project configuration file is the name of a
      // folder: the file is there, and the server cannot read it.
      write_below(ws_dir, "mission-control.toml/keep.txt", "")
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"team-loose\"\n",
      )
      write_below(
        ws_dir, ".mission-control/workflows/loose.yaml", wf_team_loose_pack,
      )
    },
    async fn(app, ws_ref, ws_dir) {
      let files = workflow_files_of(ws_dir)
      assert_true(files.policy is NotReadable(file="mission-control.toml", ..))
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(reply.effective_workflow.score_floor.value.to_int(), 85)
      assert_eq(wf_problem_codes(reply.effective_workflow), [
        "PackInvalid", "NotUsable", "OverrideRefused",
      ])
    },
  )
}

///|
async test "workspace without workflow files: the files are none, and the reply has the default workflow" {
  with_workspace_app(
    "wf-none",
    async fn(ws_dir) { write_add_status_change(ws_dir) },
    async fn(app, ws_ref, ws_dir) {
      assert_eq(
        workflow_files_of(ws_dir).digest(),
        @core.WorkflowFiles::none().digest(),
      )
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      assert_eq(reply.effective_workflow.name.to_string(), "openspec-sdlc-v1")
      assert_eq(reply.workflow, {
        preset: "openspec-sdlc-v1",
        min_scorecard: 85,
        require_security_gate: false,
        source_origin: "default",
      })
      assert_eq(reply.effective_workflow.gates.length(), 5)
      assert_eq(reply.evaluations[0].next_stage, Some("implement"))
      // The reply has the wire form that a client of this release reads.
      let decoded : @app.WorkspaceSdlc = @json.from_json(reply.to_json())
      assert_eq(decoded, reply)
    },
  )
}

///|
async test "P2-3: workflow.use with more than 64 entries bounds reads and reports PackInvalid" {
  with_workspace_app(
    "wf-use-limit",
    async fn(ws_dir) {
      let uses : Array[String] = []
      for i in 0..<70 {
        let rel = "policies/p-\{i}.yaml"
        uses.push("\"\{rel}\"")
        write_below(
          ws_dir,
          rel,
          "workflow: p-\{i}\nextends: openspec-sdlc-v1\n",
        )
      }
      write_below(
        ws_dir,
        "mission-control.toml",
        "[workflow]\nuse = [" + uses.join(", ") + "]\n",
      )
      write_add_status_change(ws_dir)
    },
    async fn(app, ws_ref, ws_dir) {
      let files = workflow_files_of(ws_dir)
      assert_eq(files.policy_packs.length(), @core.max_workflow_pack_files)
      assert_eq(files.policy_packs[0].path(), "policies/p-0.yaml")
      assert_eq(files.policy_packs[63].path(), "policies/p-63.yaml")
      let reply = app.evaluate_workspace_sdlc(ws_ref)
      let workflow = reply.effective_workflow
      assert_eq(wf_problem_codes(workflow), ["PackInvalid"])
      assert_eq(
        workflow.problems[0].source,
        Some(Setting(file="mission-control.toml", key="workflow.use")),
      )
      assert_true(workflow.problems[0].message.contains("70"))
      assert_true(
        workflow.problems[0].message.contains(
          "\{@core.max_workflow_pack_files}",
        ),
      )
    },
  )
}

///|
async test "WIRE-1: server workflow handlers list, show, validate, inspect, and handle unavailable" {
  with_workspace_app(
    "wf-shared-commands",
    async fn(ws_dir) {
      write_below(
        ws_dir, ".mission-control/workflow.toml", "[workflow]\npreset = \"product-lifecycle-v1\"\n",
      )
      write_below(ws_dir, wf_team_file, wf_team_strict_pack)
    },
    async fn(app, ws_ref, _ws_dir) {
      guard app.list_workflows(ws_ref) is Ready(active_workflow~, packs~, ..) else {
        fail("expected Ready from list_workflows")
      }
      assert_eq(active_workflow.to_string(), "product-lifecycle-v1")
      assert_true(packs.iter().any(p => p.name.to_string() == "team-strict"))
      guard app.show_workflow({
          workspace: ws_ref,
          name: @app.WireWorkflowName::WireWorkflowName("product-lifecycle-v1"),
        })
        is Ready(pack~, ..) else {
        fail("expected Ready from show_workflow")
      }
      assert_eq(pack.stages.length(), 6)
      guard app.show_workflow({
          workspace: ws_ref,
          name: @app.WireWorkflowName::WireWorkflowName("missing-pack"),
        })
        is NotFound(..) else {
        fail("expected NotFound for missing-pack")
      }
      guard app.validate_workflows(ws_ref)
        is Ready(packs_checked~, findings~, ..) else {
        fail("expected Ready from validate_workflows")
      }
      assert_eq(packs_checked, 1)
      assert_eq(findings.length(), 0)
      guard app.inspect_effective_workflow({
          workspace: ws_ref,
          preset: Some(@app.WireWorkflowName::WireWorkflowName("team-strict")),
        })
        is Ready(workflow~, applied~, ..) else {
        fail("expected Ready from inspect_effective_workflow")
      }
      assert_eq(workflow.name.to_string(), "team-strict")
      assert_eq(applied.length(), 2)
      // Unknown project returns Unavailable instead of crashing
      let bad_ref : @app.WorkspaceRef = {
        project: @app.ProjectId::ProjectId("urn:mc:proj:unknown-00000000"),
        workspace: ws_ref.workspace,
      }
      guard app.list_workflows(bad_ref) is Unavailable(..) else {
        fail("expected Unavailable for unknown project")
      }
      guard app.validate_workflows(bad_ref) is Unavailable(..) else {
        fail("expected Unavailable from validate_workflows")
      }
    },
  )
}
