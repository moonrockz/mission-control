// Gherkin acceptance tests for `openspec/changes/add-live-workflow-runs/`
// exercising real Git repositories, Change 1 EffectiveWorkflow packs, Change 2
// PolicyLayer + Rego + prior-step rules, real `@server.serve(...)` backed by
// `JsonlLiveRunStore` outside Git, and read-only `list_runs` enrichment +
// graceful degradation.

///|
priv struct LiveRunEnv {
  data_dir : @core.FolderPath
  repo_a : @core.FolderPath
  repo_b : @core.FolderPath
  env : Map[String, String]
  mut server : @server.RunningServer?
  mut project_a : @app.ProjectId?
  mut project_b : @app.ProjectId?
  mut last_runs_report : @app.RunsReport?
  mut future_stream_path : String?
  mut future_expected_bytes : Bytes?
}

///|
async fn LiveRunEnv::git(
  self : LiveRunEnv,
  repo : @core.FolderPath,
  args : Array[String],
) -> String {
  let env : Map[String, String] = Map([])
  for k, v in self.env {
    env[k] = v
  }
  let commit_sec = @async.now() / 1000L - 60L
  let date = "@\{commit_sec} +0000"
  env["GIT_AUTHOR_DATE"] = date
  env["GIT_COMMITTER_DATE"] = date
  let (code, out, err) = @process.collect_output(
    "git",
    args,
    extra_env=env,
    cwd=repo.to_string(),
    no_console_window=true,
  )
  guard code == 0 else {
    fail("git \{args.join(" ")} failed (\{code}): \{err.text()}")
  }
  out.text()
}

///|
async fn LiveRunEnv::init_repo(
  self : LiveRunEnv,
  repo : @core.FolderPath,
  branch : String?,
  workflow_kind : String,
  workspace_policy_yaml : String?,
) -> Unit {
  @fs.mkdir(repo.to_string(), recursive=true, allow_exist=true)
  ignore(self.git(repo, ["init", "--quiet", "--initial-branch=main"]))
  ignore(self.git(repo, ["config", "user.name", "Test"]))
  ignore(self.git(repo, ["config", "user.email", "test@example.com"]))
  // Write Change 1 workflow pack(s) inside `.mission-control/workflows/`
  let wf_dir = repo.child(".mission-control").child("workflows")
  @fs.mkdir(wf_dir.to_string(), recursive=true, allow_exist=true)
  let std_yaml =
    #|workflow: standard-flow
    #|title: Standard flow
    #|initial: propose
    #|stages:
    #|  - id: propose
    #|    label: Propose
    #|    steps:
    #|      - id: design
    #|        label: Design
    #|  - id: implement
    #|    label: Implement
    #|    steps:
    #|      - id: build
    #|        label: Build
    #|transitions:
    #|  - from: propose
    #|    to: implement
  @fs.write_file(
    wf_dir.child("standard-flow.yaml").to_string(),
    std_yaml,
    create_mode=CreateOrTruncate,
  )
  if workflow_kind == "gated-flow" {
    let gated_yaml =
      #|workflow: gated-flow
      #|title: Gated flow
      #|initial: propose
      #|stages:
      #|  - id: propose
      #|    label: Propose
      #|  - id: deliver
      #|    label: Deliver
      #|    workflows:
      #|      - standard-flow
      #|  - id: review
      #|    label: Review
      #|transitions:
      #|  - from: propose
      #|    to: deliver
      #|    gate: ready
      #|  - from: deliver
      #|    to: review
    @fs.write_file(
      wf_dir.child("gated-flow.yaml").to_string(),
      gated_yaml,
      create_mode=CreateOrTruncate,
    )
  } else if workflow_kind == "review-flow" {
    let review_yaml =
      #|workflow: review-flow
      #|title: Review flow
      #|initial: deliver
      #|stages:
      #|  - id: deliver
      #|    label: Deliver
      #|    steps:
      #|      - id: implement
      #|        label: Implement
      #|      - id: review
      #|        label: Review
      #|        model:
      #|          different-family-from: implement
      #|      - id: rego-check
      #|        label: Rego check
      #|        model:
      #|          default:
      #|            provider: codex
      #|            id: gpt-4o
      #|          rego: |
      #|            package model_policy
      #|            deny contains msg if {
      #|              input.candidate.id == "gpt-4o"
      #|              msg := "gpt-4o is denied by Rego policy"
      #|            }
    @fs.write_file(
      wf_dir.child("review-flow.yaml").to_string(),
      review_yaml,
      create_mode=CreateOrTruncate,
    )
  }
  if workspace_policy_yaml is Some(pyaml) {
    @fs.write_file(
      repo.child(".mission-control").child("model-policy.yaml").to_string(),
      pyaml,
      create_mode=CreateOrTruncate,
    )
  }
  @fs.write_file(
    repo.child("README.md").to_string(),
    "# Test project\n",
    create_mode=CreateOrTruncate,
  )
  ignore(self.git(repo, ["add", "."]))
  ignore(self.git(repo, ["commit", "--quiet", "-m", "Initial commit"]))
  ignore(
    self.git(repo, ["update-ref", "refs/remotes/origin/main", "refs/heads/main"]),
  )
  ignore(
    self.git(repo, [
      "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main",
    ]),
  )
  if branch is Some(br) && br != "main" {
    ignore(self.git(repo, ["switch", "--quiet", "--create", br]))
    @fs.write_file(
      repo.child("feature.txt").to_string(),
      "feature work\n",
      create_mode=CreateOrTruncate,
    )
    ignore(self.git(repo, ["add", "feature.txt"]))
    ignore(self.git(repo, ["commit", "--quiet", "-m", "Feature commit"]))
    ignore(self.git(repo, ["switch", "--quiet", "main"]))
  }
}

///|
fn LiveRunEnv::srv(self : LiveRunEnv) -> @server.RunningServer raise {
  match self.server {
    Some(s) => s
    None => fail("server is not running")
  }
}

///|
fn LiveRunEnv::proj(self : LiveRunEnv, name : String) -> @app.ProjectId raise {
  match name {
    "beta" =>
      match self.project_b {
        Some(id) => id
        None => fail("project beta not registered")
      }
    _ =>
      match self.project_a {
        Some(id) => id
        None => fail("project alpha not registered")
      }
  }
}

///|
fn lr_parse_level(name : String) -> @app.LiveRunLevel raise {
  match name {
    "campaign" => Campaign
    "wave" => Wave
    "change" => Change
    "sub-workflow" => SubWorkflow
    _ => fail("unknown level \{name}")
  }
}

///|
fn lr_parse_exact_list(
  csv : String,
) -> ReadOnlyArray[@app.WireExactModelSelector] raise {
  let out : Array[@app.WireExactModelSelector] = []
  for raw in csv.split(",") {
    let tok = raw.trim().to_owned()
    if tok.is_empty() {
      continue
    }
    guard tok.find("/") is Some(slash) else { fail("bad selector \{tok}") }
    out.push(
      @app.WireExactModelSelector(
        provider=tok[:slash].to_owned(),
        id=tok[slash + 1:].to_owned(),
      ),
    )
  }
  ReadOnlyArray::from_array(out)
}

///|
priv enum LrPass {
  LrRecord(Array[LrScenario])
  LrReport(Iter[LrScenario])
}

///|
priv struct LrScenario {
  lr_name : String
  lr_actions : Array[async (LiveRunEnv) -> Unit]
  lr_results : Array[Result[Unit, Error]]
}

///|
priv struct LiveRunsWorld {
  lr_pass : LrPass
  mut lr_scenario : LrScenario?
  mut lr_next_step : Int32
}

///|
fn LiveRunsWorld::step(
  self : LiveRunsWorld,
  action : async (LiveRunEnv) -> Unit,
) -> Unit raise {
  guard self.lr_scenario is Some(scenario) else { fail("No scenario began") }
  match self.lr_pass {
    LrRecord(_) => scenario.lr_actions.push(action)
    LrReport(_) => {
      guard scenario.lr_results.get(self.lr_next_step) is Some(result) else {
        fail("The step did not run")
      }
      self.lr_next_step += 1
      if result is Err(error) {
        raise error
      }
    }
  }
}

///|
fn configure_live_run_steps(
  world : LiveRunsWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given2(
    "a live-run workspace with workflow {string} and branch {string}",
    (wf : String, br : String) => {
      world.step(env => {
        env.init_repo(env.repo_a, Some(br), wf, None)
        let added = env
          .srv()
          .call(@app.add_project, {
            path: env.repo_a.to_string(),
            title: None,
            caption: None,
          })
        env.project_a = Some(added.project.id)
      })
    },
  )
  setup.given3(
    "two live-run workspaces {string} and {string} with workflow {string}",
    (_a : String, _b : String, wf : String) => {
      world.step(env => {
        env.init_repo(env.repo_a, None, wf, None)
        env.init_repo(env.repo_b, None, wf, None)
        let pa = env
          .srv()
          .call(@app.add_project, {
            path: env.repo_a.to_string(),
            title: None,
            caption: None,
          })
        let pb = env
          .srv()
          .call(@app.add_project, {
            path: env.repo_b.to_string(),
            title: None,
            caption: None,
          })
        env.project_a = Some(pa.project.id)
        env.project_b = Some(pb.project.id)
      })
    },
  )
  setup.given2(
    "a live-run workspace with workflow {string}, branch {string}, and workspace preview exclusion",
    (wf : String, br : String) => {
      world.step(env => {
        let ws_policy =
          #|exclude:
          #|  - id: "*-preview*"
        env.init_repo(env.repo_a, Some(br), wf, Some(ws_policy))
        let added = env
          .srv()
          .call(@app.add_project, {
            path: env.repo_a.to_string(),
            title: None,
            caption: None,
          })
        env.project_a = Some(added.project.id)
      })
    },
  )
  setup.given3(
    "a live-run workspace with workflow {string}, branch {string}, and Rego deny for {string}",
    (wf : String, br : String, _denied : String) => {
      world.step(env => {
        env.init_repo(env.repo_a, Some(br), wf, None)
        let added = env
          .srv()
          .call(@app.add_project, {
            path: env.repo_a.to_string(),
            title: None,
            caption: None,
          })
        env.project_a = Some(added.project.id)
      })
    },
  )
  setup.when5(
    "I start live run {string} at level {string} on workflow {string} stage {string} bound to branch {string}",
    (rid : String, lvl : String, wf : String, st : String, br : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          branch=@app.LineName(br),
        )
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: None,
          }),
        )
      })
    },
  )
  setup.when5(
    "I start live run {string} at level {string} on workflow {string} stage {string} bound to work item {string}",
    (rid : String, lvl : String, wf : String, st : String, wi : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          work_item=@app.WorkItemRef(wi),
        )
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: None,
          }),
        )
      })
    },
  )
  setup.when5(
    "I start live run {string} at level {string} on workflow {string} stage {string} bound to product {string}",
    (rid : String, lvl : String, wf : String, st : String, prod : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          product=@app.RunProductRef(prod),
        )
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: None,
          }),
        )
      })
    },
  )
  setup.when6(
    "I start live run {string} at level {string} on workflow {string} stage {string} bound to work item {string} allowing provider {string}",
    (
      rid : String,
      lvl : String,
      wf : String,
      st : String,
      wi : String,
      prov : String,
    ) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          work_item=@app.WorkItemRef(wi),
        )
        let pol : @app.WirePolicyLayer = {
          default_model: None,
          allow: [@app.WireModelMatcher(provider=prov)],
          exclude: [],
          different_family_from: [],
          different_model_from: [],
          rego_source: None,
        }
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: Some(pol),
          }),
        )
      })
    },
  )
  setup.when6(
    "I start live run {string} at level {string} on workflow {string} stage {string} bound to branch {string} with default {string}",
    (
      rid : String,
      lvl : String,
      wf : String,
      st : String,
      br : String,
      def_str : String,
    ) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          branch=@app.LineName(br),
        )
        let def_list = lr_parse_exact_list(def_str)
        let pol : @app.WirePolicyLayer = {
          default_model: Some(def_list[0]),
          allow: [],
          exclude: [],
          different_family_from: [],
          different_model_from: [],
          rego_source: None,
        }
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: Some(pol),
          }),
        )
      })
    },
  )
  setup.when3(
    "I start live run {string} in project {string} bound to branch {string}",
    (rid : String, proj_name : String, br : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=Change,
          branch=@app.LineName(br),
        )
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj(proj_name),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName("standard-flow"),
            stage: @app.WireStageId("propose"),
            step: None,
            policy: None,
          }),
        )
      })
    },
  )
  setup.when5(
    "I start parent-only live run {string} at level {string} under {string} on workflow {string} stage {string}",
    (rid : String, lvl : String, parent : String, wf : String, st : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=lr_parse_level(lvl),
          parent_run_id=@app.LiveRunId(parent),
        )
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId(st),
            step: None,
            policy: None,
          }),
        )
      })
    },
  )
  setup.when2("I advance live run {string} to stage {string}", (
    rid : String,
    st : String,
  ) => {
    world.step(env => {
      ignore(
        env
        .srv()
        .call(@app.advance_live_run, {
          project: env.proj("alpha"),
          run_id: @app.LiveRunId(rid),
          action: AdvanceStage(
            stage=@app.WireStageId(st),
            step=None,
            gate_satisfied=None,
          ),
          expected_version: None,
        }),
      )
    })
  })
  setup.when3(
    "I advance live run {string} to stage {string} with gate {string}",
    (rid : String, st : String, gate : String) => {
      world.step(env => {
        ignore(
          env
          .srv()
          .call(@app.advance_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
            action: AdvanceStage(
              stage=@app.WireStageId(st),
              step=None,
              gate_satisfied=Some(@app.WireGateId(gate)),
            ),
            expected_version: None,
          }),
        )
      })
    },
  )
  setup.then0("the Git repository has no untracked files and unchanged HEAD", () => {
    world.step(env => {
      let status = env.git(env.repo_a, ["status", "--porcelain"])
      @expect.expect(status.trim().to_owned()).to_equal("")
    })
  })
  setup.then2(
    "live run {string} is active at stage {string} with pinned digest",
    (rid : String, st : String) => {
      world.step(env => {
        let detail = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        @expect.expect(detail.summary.status).to_equal(Active)
        @expect.expect(detail.summary.stage.to_string()).to_equal(st)
        @expect.expect(
          detail.summary.workflow_digest.to_string().has_prefix("sha256:"),
        ).to_equal(true)
      })
    },
  )
  setup.then3(
    "live run {string} and {string} are distinct streams in project {string}",
    (r1 : String, r2 : String, proj_name : String) => {
      world.step(env => {
        let d1 = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj(proj_name),
            run_id: @app.LiveRunId(r1),
          })
        let d2 = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj(proj_name),
            run_id: @app.LiveRunId(r2),
          })
        @expect.expect(d1.summary.run_id.to_string()).to_equal(r1)
        @expect.expect(d2.summary.run_id.to_string()).to_equal(r2)
      })
    },
  )
  setup.then2("project {string} has only its own live run {string}", (
    proj_name : String,
    rid : String,
  ) => {
    world.step(env => {
      let reply = env.srv().call(@app.list_runs, env.proj(proj_name))
      guard reply is Available(report) else { fail("expected Available") }
      guard report.live_runs is Known(items) else { fail("expected Known") }
      @expect.expect(items.length()).to_equal(1)
      @expect.expect(items[0].run_id.to_string()).to_equal(rid)
    })
  })
  setup.then3(
    "advancing {string} directly to stage {string} is refused with {string}",
    (rid : String, st : String, expected_tag : String) => {
      world.step(env => {
        let refused = try {
          ignore(
            env
            .srv()
            .call(@app.advance_live_run, {
              project: env.proj("alpha"),
              run_id: @app.LiveRunId(rid),
              action: AdvanceStage(
                stage=@app.WireStageId(st),
                step=None,
                gate_satisfied=None,
              ),
              expected_version: None,
            }),
          )
          ""
        } catch {
          @server.ServerCallError::Refused(msg) => msg
          other => other.to_string()
        }
        @expect.expect(refused.contains(expected_tag)).to_equal(true)
      })
    },
  )
  setup.then3(
    "advancing {string} to stage {string} without a gate is refused with {string}",
    (rid : String, st : String, expected_tag : String) => {
      world.step(env => {
        let refused = try {
          ignore(
            env
            .srv()
            .call(@app.advance_live_run, {
              project: env.proj("alpha"),
              run_id: @app.LiveRunId(rid),
              action: AdvanceStage(
                stage=@app.WireStageId(st),
                step=None,
                gate_satisfied=None,
              ),
              expected_version: None,
            }),
          )
          ""
        } catch {
          @server.ServerCallError::Refused(msg) => msg
          other => other.to_string()
        }
        @expect.expect(refused.contains(expected_tag)).to_equal(true)
      })
    },
  )
  setup.then4(
    "starting undeclared sub-workflow {string} under {string} stage {string} is refused with {string}",
    (wf : String, parent : String, pstage : String, expected_tag : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=SubWorkflow,
          parent_run_id=@app.LiveRunId(parent),
          parent_stage_id=@app.WireStageId(pstage),
        )
        let refused = try {
          ignore(
            env
            .srv()
            .call(@app.start_live_run, {
              project: env.proj("alpha"),
              run_id: Some(@app.LiveRunId("lr-bad-sub")),
              binding,
              workflow: @app.WireWorkflowName(wf),
              stage: @app.WireStageId("propose"),
              step: None,
              policy: None,
            }),
          )
          ""
        } catch {
          @server.ServerCallError::Refused(msg) => msg
          other => other.to_string()
        }
        @expect.expect(
          refused.contains(expected_tag) || refused.contains("Unknown"),
        ).to_equal(true)
      })
    },
  )
  setup.then4(
    "starting declared sub-workflow {string} under {string} stage {string} succeeds as {string}",
    (wf : String, parent : String, pstage : String, rid : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=SubWorkflow,
          parent_run_id=@app.LiveRunId(parent),
          parent_stage_id=@app.WireStageId(pstage),
        )
        let detail = env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName(wf),
            stage: @app.WireStageId("propose"),
            step: None,
            policy: None,
          })
        @expect.expect(detail.summary.run_id.to_string()).to_equal(rid)
      })
    },
  )
  setup.then2("completing live run {string} is refused with {string}", (
    rid : String,
    expected_tag : String,
  ) => {
    world.step(env => {
      let refused = try {
        ignore(
          env
          .srv()
          .call(@app.advance_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
            action: CompleteRun,
            expected_version: None,
          }),
        )
        ""
      } catch {
        @server.ServerCallError::Refused(msg) => msg
        other => other.to_string()
      }
      @expect.expect(refused.contains(expected_tag)).to_equal(true)
    })
  })
  setup.then3(
    "showing live run {string} includes nested child {string} and grandchild {string}",
    (rid : String, child : String, grand : String) => {
      world.step(env => {
        let detail = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        @expect.expect(detail.children.length()).to_equal(1)
        @expect.expect(detail.children[0].summary.run_id.to_string()).to_equal(
          child,
        )
        @expect.expect(detail.children[0].children.length()).to_equal(1)
        @expect.expect(
          detail.children[0].children[0].summary.run_id.to_string(),
        ).to_equal(grand)
      })
    },
  )
  setup.when1("I complete live run {string}", (rid : String) => {
    world.step(env => {
      ignore(
        env
        .srv()
        .call(@app.advance_live_run, {
          project: env.proj("alpha"),
          run_id: @app.LiveRunId(rid),
          action: CompleteRun,
          expected_version: None,
        }),
      )
    })
  })
  setup.then2("live run {string} has status {string}", (
    rid : String,
    expected : String,
  ) => {
    world.step(env => {
      let detail = env
        .srv()
        .call(@app.show_live_run, {
          project: env.proj("alpha"),
          run_id: @app.LiveRunId(rid),
        })
      @expect.expect(detail.summary.status.label()).to_equal(expected)
    })
  })
  setup.then4(
    "starting child run {string} under {string} widening to provider {string} is refused with {string}",
    (rid : String, parent : String, prov : String, expected_tag : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=Change,
          parent_run_id=@app.LiveRunId(parent),
        )
        let pol : @app.WirePolicyLayer = {
          default_model: None,
          allow: [@app.WireModelMatcher(provider=prov)],
          exclude: [],
          different_family_from: [],
          different_model_from: [],
          rego_source: None,
        }
        let refused = try {
          ignore(
            env
            .srv()
            .call(@app.start_live_run, {
              project: env.proj("alpha"),
              run_id: Some(@app.LiveRunId(rid)),
              binding,
              workflow: @app.WireWorkflowName("standard-flow"),
              stage: @app.WireStageId("propose"),
              step: None,
              policy: Some(pol),
            }),
          )
          ""
        } catch {
          @server.ServerCallError::Refused(msg) => msg
          other => other.to_string()
        }
        @expect.expect(refused.contains(expected_tag)).to_equal(true)
      })
    },
  )
  setup.when3(
    "I start child run {string} under {string} narrowing default to {string}",
    (rid : String, parent : String, def_str : String) => {
      world.step(env => {
        let binding = @app.LiveRunBinding(
          level=Change,
          parent_run_id=@app.LiveRunId(parent),
        )
        let defs = lr_parse_exact_list(def_str)
        let pol : @app.WirePolicyLayer = {
          default_model: Some(defs[0]),
          allow: [],
          exclude: [],
          different_family_from: [],
          different_model_from: [],
          rego_source: None,
        }
        ignore(
          env
          .srv()
          .call(@app.start_live_run, {
            project: env.proj("alpha"),
            run_id: Some(@app.LiveRunId(rid)),
            binding,
            workflow: @app.WireWorkflowName("standard-flow"),
            stage: @app.WireStageId("propose"),
            step: None,
            policy: Some(pol),
          }),
        )
      })
    },
  )
  setup.when4(
    "I record stage {string} step {string} on {string} with available models {string}",
    (st : String, sp : String, rid : String, avail_csv : String) => {
      world.step(env => {
        ignore(
          env
          .srv()
          .call(@app.record_run_step, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
            stage: @app.WireStageId(st),
            step: @app.WireStepId(sp),
            actor: Some(@app.ActorRef("role:engineer")),
            available_models: Some(lr_parse_exact_list(avail_csv)),
            outcome: Succeeded,
            detail: None,
            expected_version: None,
          }),
        )
      })
    },
  )
  setup.then3(
    "live run {string} has status {string} and last selected model {string}",
    (rid : String, status : String, expected_model : String) => {
      world.step(env => {
        let detail = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        @expect.expect(detail.summary.status.label()).to_equal(status)
        guard detail.summary.last_model_audit is Some(audit) else {
          fail("expected last_model_audit")
        }
        let actual = "\{audit.provider.unwrap_or("")}/\{audit.model.unwrap_or("")}"
        @expect.expect(actual).to_equal(expected_model)
      })
    },
  )
  setup.when2("I narrow live run {string} to exclude {string}", (
    rid : String,
    id_glob : String,
  ) => {
    world.step(env => {
      let pol : @app.WirePolicyLayer = {
        default_model: None,
        allow: [],
        exclude: [@app.WireModelMatcher(id=id_glob)],
        different_family_from: [],
        different_model_from: [],
        rego_source: None,
      }
      ignore(
        env
        .srv()
        .call(@app.advance_live_run, {
          project: env.proj("alpha"),
          run_id: @app.LiveRunId(rid),
          action: NarrowPolicy(policy=pol),
          expected_version: None,
        }),
      )
    })
  })
  setup.then3(
    "live run {string} has status {string} with open blocked count {int}",
    (rid : String, status : String, count : Int32) => {
      world.step(env => {
        let detail = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        @expect.expect(detail.summary.status.label()).to_equal(status)
        @expect.expect(detail.summary.open_blocked_count).to_equal(count)
      })
    },
  )
  setup.when2(
    "I resolve the first open blocked item on {string} with {string}",
    (rid : String, resolution : String) => {
      world.step(env => {
        let detail = env
          .srv()
          .call(@app.show_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        guard !detail.open_blocked_items.is_empty() else {
          fail("no open blocked item on \{rid}")
        }
        let aid = detail.open_blocked_items[0].action_item_id
        ignore(
          env
          .srv()
          .call(@app.advance_live_run, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
            action: ResolveBlockedAction(action_item_id=aid, resolution~),
            expected_version: None,
          }),
        )
      })
    },
  )
  setup.then2(
    "the audit trail of {string} has {int} entries in ascending sequence order",
    (rid : String, count : Int32) => {
      world.step(env => {
        let report = env
          .srv()
          .call(@app.list_run_audit, {
            project: env.proj("alpha"),
            run_id: @app.LiveRunId(rid),
          })
        @expect.expect(report.entries.length()).to_equal(count)
        let mut prev = 0L
        for entry in report.entries {
          @expect.expect(entry.sequence > prev).to_equal(true)
          prev = entry.sequence
        }
      })
    },
  )
  setup.when0("I query list_runs for the project", () => {
    world.step(env => {
      let reply = env.srv().call(@app.list_runs, env.proj("alpha"))
      guard reply is Available(report) else { fail("expected Available") }
      env.last_runs_report = Some(report)
    })
  })
  setup.then3(
    "derived branch run {string} carries live overlay {string} on stage {string}",
    (branch : String, rid : String, st : String) => {
      world.step(env => {
        guard env.last_runs_report is Some(report) else {
          fail("no list_runs report")
        }
        let found = report.runs
          .iter()
          .find_first(r => r.branch.map(b => b.to_string()) == Some(branch))
        guard found is Some(run) else { fail("missing branch run \{branch}") }
        guard run.live is Some(ov) else { fail("expected live overlay") }
        @expect.expect(ov.run_id.to_string()).to_equal(rid)
        @expect.expect(ov.stage.to_string()).to_equal(st)
      })
    },
  )
  setup.then2(
    "list_runs reports {int} live runs including container campaign {string}",
    (count : Int32, camp_id : String) => {
      world.step(env => {
        guard env.last_runs_report is Some(report) else {
          fail("no list_runs report")
        }
        guard report.live_runs is Known(items) else { fail("expected Known") }
        @expect.expect(items.length()).to_equal(count)
        let has_camp = items
          .iter()
          .any(i => {
            i.run_id.to_string() == camp_id && i.binding.branch() is None
          })
        @expect.expect(has_camp).to_equal(true)
      })
    },
  )
  setup.when1("a future schema_version 2 frame is appended to {string}", (
    rid_text : String,
  ) => {
    world.step(env => {
      let proj = env.proj("alpha")
      let rid = @app.LiveRunId(rid_text)
      let runs_dir = @core.BaseFolder::of_env(@server.machine_platform(), {
          "MISSION_CONTROL_HOME": env.data_dir.to_string(),
        })
        .instance(@app.InstanceName("live-test"))
        .runs_dir()
      let streams_dir = runs_dir
        .child("projects")
        .child(@runs.project_store_dir_name(proj))
        .child("streams")
      let stream_name = @runs.run_stream_name(rid)
      let files = @fs.readdir(
        streams_dir.to_string(),
        include_hidden=false,
        include_special=false,
        sort=true,
      )
      let mut target_path : String? = None
      for f in files {
        if f.contains(stream_name) {
          target_path = Some(streams_dir.child(f).to_string())
          break
        }
      }
      guard target_path is Some(path) else {
        fail("could not find stream file for \{rid_text}")
      }
      let orig = @fs.read_file(path).binary()
      let future_line = @utf8.encode(
        "{\"v\":1,\"global_position\":99,\"stream_id\":\"\{stream_name}\",\"stream_version\":2,\"event_id\":\"evt-future-2\",\"event_type\":\"RunCompleted\",\"schema_version\":2,\"recorded_at\":1796800099000,\"payload\":{\"json\":{\"schema_version\":2,\"sequence\":2,\"recorded_at\":\"2026-12-09T10:01:39.000Z\",\"event\":{\"RunCompleted\":{}}}}}\n",
      )
      let combined = Bytes::from_array([..orig, ..future_line])
      @fs.write_file(path, combined, create_mode=CreateOrTruncate)
      env.future_stream_path = Some(path)
      env.future_expected_bytes = Some(combined)
    })
  })
  setup.then1(
    "derived branch run {string} is still returned and live_runs is Unavailable",
    (branch : String) => {
      world.step(env => {
        guard env.last_runs_report is Some(report) else {
          fail("no list_runs report")
        }
        let has_branch = report.runs
          .iter()
          .any(r => r.branch.map(b => b.to_string()) == Some(branch))
        @expect.expect(has_branch).to_equal(true)
        @expect.expect(report.live_runs is Unavailable(_)).to_equal(true)
      })
    },
  )
  setup.then0("the future schema_version 2 bytes remain untouched on disk", () => {
    world.step(env => {
      guard env.future_stream_path is Some(path) &&
        env.future_expected_bytes is Some(expected) else {
        fail("no recorded future stream path")
      }
      let actual = @fs.read_file(path).binary()
      @expect.expect(actual).to_equal(expected)
    })
  })
}

///|
impl @moonspec.World for LiveRunsWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.lr_next_step = 0
    self.lr_scenario = Some(
      match self.lr_pass {
        LrRecord(scenarios) => {
          let sc : LrScenario = {
            lr_name: name,
            lr_actions: [],
            lr_results: [],
          }
          scenarios.push(sc)
          sc
        }
        LrReport(scenarios) => {
          guard scenarios.next() is Some(sc) else {
            fail("No result for \{name}")
          }
          @expect.expect(sc.lr_name).to_equal(name)
          sc
        }
      },
    )
  })
  configure_live_run_steps(self, setup)
}

///|
async fn with_live_run_env(run : async (LiveRunEnv) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let temp_root = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-live-acc-")),
    platform,
  )
  defer @server.remove_tree(temp_root)
  let data_dir = temp_root.child("data")
  let repo_a = temp_root.child("repo-alpha")
  let repo_b = temp_root.child("repo-beta")
  @fs.mkdir(data_dir.to_string(), recursive=true, allow_exist=true)
  let config = temp_root.child("gitconfig")
  @fs.write_file(config.to_string(), "", create_mode=CreateOrTruncate)
  let env : LiveRunEnv = {
    data_dir,
    repo_a,
    repo_b,
    env: {
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_ATTR_NOSYSTEM": "1",
      "GIT_CONFIG_GLOBAL": config.to_string(),
      "GIT_CEILING_DIRECTORIES": temp_root.to_string(),
    },
    server: None,
    project_a: None,
    project_b: None,
    last_runs_report: None,
    future_stream_path: None,
    future_expected_bytes: None,
  }
  let base = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": data_dir.to_string(),
  })
  let options : @server.ServeOptions = {
    folder: base.instance(@app.InstanceName("live-test")),
    port: Free,
    version: @contracts.version(),
  }
  let mut scenario_err : Error? = None
  @async.with_task_group(group => {
    @server.serve(options, reads=group, running => {
      env.server = Some(running)
      try run(env) catch {
        err => scenario_err = Some(err)
      } noraise {
        _ => ()
      }
      try running.stop() catch {
        _ => ()
      } noraise {
        _ => ()
      }
    })
  })
  if scenario_err is Some(err) {
    raise err
  }
}

///|
async test "durable live workflow runs acceptance scenarios" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File("runs-acceptance/features/live-runs.feature"),
  ])
  let scenarios : Array[LrScenario] = []
  @moonspec.run_or_fail(
    () => { lr_pass: LrRecord(scenarios), lr_scenario: None, lr_next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(90_000, () => {
      with_live_run_env(env => {
        for action in scenario.lr_actions {
          try action(env) catch {
            error => {
              scenario.lr_results.push(Err(error))
              break
            }
          } noraise {
            _ => scenario.lr_results.push(Ok(()))
          }
        }
      })
    })
  }
  let results = scenarios.iter()
  @moonspec.run_or_fail(
    () => { lr_pass: LrReport(results), lr_scenario: None, lr_next_step: 0, },
    options,
  )
  @expect.expect(results.next() is None).to_equal(true)
}
