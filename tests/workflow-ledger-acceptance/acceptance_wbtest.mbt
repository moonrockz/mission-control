///|
priv enum Pass {
  Record(Array[Scenario])
  Report(Iter[Scenario])
}

///|
priv struct Scenario {
  name : String
  actions : Array[async (LedgerEnv) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv struct WorkflowLedgerWorld {
  pass : Pass
  mut scenario : Scenario?
  mut next_step : Int32
}

///|
fn WorkflowLedgerWorld::step(
  self : WorkflowLedgerWorld,
  action : async (LedgerEnv) -> Unit,
) -> Unit raise {
  guard self.scenario is Some(scenario) else { fail("No scenario began") }
  match self.pass {
    Record(_) => scenario.actions.push(action)
    Report(_) => {
      guard scenario.results.get(self.next_step) is Some(result) else {
        fail("The step did not run")
      }
      self.next_step += 1
      if result is Err(error) {
        raise error
      }
    }
  }
}

///|
fn configure_ledger_steps(
  world : WorkflowLedgerWorld,
  setup : @moonspec.Setup,
) -> Unit {
  configure_planning_link_steps(world, setup)
  setup.given("a registered project folder without Git", _ => {
    world.step(env => env.setup_project_without_git())
  })
  setup.given("a registered Git project configured with product-lifecycle-v1", _ => {
    world.step(env => env.setup_git_project_with_lifecycle())
  })
  setup.given2("the workspace has file {string}:", (
    path : String,
    doc : @moonspec.DocString,
  ) => world.step(env => env.write_file(path, doc.content)))
  setup.given1("the workspace no longer has file {string}", (path : String) => {
    world.step(env => {
      @fs.remove(env.project_root.join_tree(@app.TreePath(path)).to_string())
    })
  })
  setup.given2(
    "the workspace has complete refine artifacts for {string} under {string}",
    (intent_id : String, dir : String) => {
      world.step(env => env.write_complete_refine_artifacts(intent_id, dir))
    },
  )
  setup.when1("I run CLI:", (doc : @moonspec.DocString) => {
    world.step(env => env.run_cli(doc.content))
  })
  setup.when1("I run these CLI commands:", (doc : @moonspec.DocString) => {
    world.step(env => env.run_cli_commands(doc.content))
  })
  setup.then1("the CLI output has these lines:", (doc : @moonspec.DocString) => {
    world.step(env => env.expect_lines(doc.content))
  })
  setup.given("the private links of the project are damaged", _ => {
    world.step(env => env.damage_private_links())
  })
  setup.given("the files of the workspace are on the shared origin", _ => {
    world.step(env => {
      ignore(env.git(["add", "."]))
      ignore(env.git(["commit", "--quiet", "-m", "docs: write the plan"]))
      ignore(env.git(["push", "--quiet", "origin", "main"]))
    })
  })
  setup.then2("a second clone prints for {string} these lines:", (
    command : String,
    doc : @moonspec.DocString,
  ) => {
    world.step(env => {
      env.with_second_clone(clone => {
        // A command never fetches, so the clone synchronizes first.
        clone.run_cli_commands("ledger publish sync --format jsonl\n\{command}")
        clone.expect_lines(doc.content)
      })
    })
  })
  setup.when("I retract the latest outcome", _ => {
    world.step(env => {
      env.run_cli("ledger links --format jsonl")
      let facts : Array[String] = []
      for record in env.parse_jsonl_links_records() {
        for entry in record.observations {
          if entry.observation is OutcomeAssessed(..) {
            facts.push(entry.fact_id.to_string())
          }
        }
      }
      guard facts is [.., latest] else { fail("no outcome") }
      env.run_cli(
        "ledger correct \{latest} --resolution retracted --producer pm:alex --rationale \"Not correct\"",
      )
    })
  })
  setup.then("the planning records have the data of the server", _ => {
    world.step(env => env.expect_planning_records())
  })
  setup.when1("I run CLI on the files of the project:", (
    doc : @moonspec.DocString,
  ) => world.step(env => env.run_cli(doc.content, real_files=true)))
  setup.then(
    "the Problems panel has the same findings about documents as the last validation",
    _ => {
      world.step(env => {
        let validated = env.validation_findings(about="document")
        assert_false(validated.is_empty())
        assert_eq(env.panel_findings(), validated)
      })
    },
  )
  for entry in [("a", true), ("no", false)] {
    let (word, expected) = entry
    setup.then1(
      "the Problems panel has \{word} problem with the text {string}",
      (text : String) => {
        world.step(env => {
          let panel = env.server.call(
            @app.list_workspace_problems,
            env.main_workspace(),
          )
          assert_eq(
            panel.problems.iter().any(p => p.message.to_string().contains(text)),
            expected,
          )
        })
      },
    )
  }
  setup.then(
    "the dictionary has the same problems of declared types as the last validation",
    _ => {
      world.step(env => {
        let validated = env.validation_findings(about="config")
        assert_false(validated.is_empty())
        let dictionary = env.server.call(
          @app.list_workspace_dictionary,
          env.main_workspace(),
        )
        assert_eq(
          dictionary.problems
          .iter()
          .map(text => "declared-type-invalid: \{text}")
          .collect(),
          validated,
        )
      })
    },
  )
  setup.then2(
    "the catalog shows {string} as a suite with the declared type {string}",
    (title : String, label : String) => {
      world.step(env => {
        let products = env.catalog()
        guard products.iter().find_first(p => p.title == title) is Some(product) else {
          fail("no product \{title}")
        }
        assert_true(product.kind is Suite)
        assert_eq(product.declared_type.map(t => t.label), Some(label))
      })
    },
  )
  setup.then2(
    "the catalog shows {string} as a component with the declared type {string}",
    (title : String, label : String) => {
      world.step(env => {
        let products = env.catalog()
        guard products
          .iter()
          .flat_map(p => p.components.iter())
          .find_first(c => c.title == title)
          is Some(component) else {
          fail("no component \{title}")
        }
        assert_eq(component.declared_type.map(t => t.label), Some(label))
      })
    },
  )
  setup.then1("the CLI exits with {int}", (expected : Int32) => {
    world.step(env => {
      guard env.last_outcome is Some(outcome) else {
        fail("no CLI command ran")
      }
      let stderr_joined = env.stderr_lines().join("\n")
      @expect.expect(outcome.exit.to_int(), label=stderr_joined).to_equal(
        expected,
      )
    })
  })
  setup.then1("CLI stdout contains {string}", (needle : String) => {
    world.step(env => {
      let text = env.stdout_lines().join("\n")
      @expect.expect(text.contains(needle), label="stdout:\n\{text}").to_be_true()
    })
  })
  setup.then1("CLI stdout does not contain {string}", (needle : String) => {
    world.step(env => {
      let text = env.stdout_lines().join("\n")
      @expect.expect(text).not().to_contain(needle)
    })
  })
  setup.then1("CLI stderr contains {string}", (needle : String) => {
    world.step(env => {
      let text = env.stderr_lines().join("\n")
      @expect.expect(text.contains(needle), label="stderr:\n\{text}").to_be_true()
    })
  })
  setup.then5(
    "the JSONL ledger record for {string} has lifecycle {string}, {int} revisions, {int} handoffs, and {int} decisions",
    (
      discovery_id : String,
      lifecycle : String,
      rev_count : Int32,
      handoff_count : Int32,
      decision_count : Int32,
    ) => {
      world.step(env => {
        let recs = env.parse_jsonl_records()
        guard recs.length() == 1 else {
          fail("expected 1 ledger JSONL record, got \{recs.length()}")
        }
        let rec = recs[0]
        @expect.expect_all(s => {
          s.expect(rec.discovery_id.to_string()).to_equal(discovery_id)
          s.expect(rec.lifecycle.label()).to_equal(lifecycle)
          s.expect(rec.revision_count.to_int()).to_equal(rev_count)
          s.expect(rec.handoff_count.to_int()).to_equal(handoff_count)
          s.expect(rec.decisions.length()).to_equal(decision_count)
          s.expect(rec.freshness.journal_configured).to_equal(false)
          s
          .expect(rec.freshness.publication_state)
          .to_equal(@app.WirePublicationState::LocalOnly)
        })
      })
    },
  )
  setup.then1("the project has {int} live runs", (expected : Int32) => {
    world.step(env => {
      guard env.project_id is Some(pid) else { fail("project not registered") }
      let runs_reply = env.server.call(@app.list_runs, pid)
      let live_count = match runs_reply {
        Available(report) =>
          match report.live_runs {
            Known(items) => items.length()
            Unavailable(_) => 0
          }
        Unavailable(_) => 0
      }
      @expect.expect(live_count).to_equal(expected)
    })
  })
  setup.then("the project folder contains no ledger files", _ => {
    world.step(env => {
      let in_proj = @fs.exists(
        env.project_root.child("workflow-ledger").to_string(),
      )
      let in_private = @fs.exists(
        env.instance.workflow_ledger_dir().to_string(),
      )
      @expect.expect_all(s => {
        s.expect(in_proj).to_equal(false)
        s.expect(in_private).to_be_true()
      })
    })
  })
  setup.then3(
    "the JSONL ledger list contains {string} with current revision {int} and latest handoff revision {int}",
    (discovery_id : String, cur_rev : Int32, ho_rev : Int32) => {
      world.step(env => {
        let recs = env.parse_jsonl_records()
        let found = recs
          .iter()
          .find_first(r => r.discovery_id.to_string() == discovery_id)
        guard found is Some(rec) else {
          fail("discovery '\{discovery_id}' not found in ledger list")
        }
        @expect.expect_all(s => {
          s
          .expect(rec.current_revision.map(r => r.to_int()))
          .to_equal(Some(cur_rev))
          s
          .expect(rec.latest_handoff_revision.map(r => r.to_int()))
          .to_equal(Some(ho_rev))
        })
      })
    },
  )
  setup.then1(
    "the JSONL ledger record for {string} has revision 3 handed off intact and revision 4 superseding 3 without a handoff",
    (discovery_id : String) => {
      world.step(env => {
        let recs = env.parse_jsonl_records()
        guard recs.length() == 1 else {
          fail("expected 1 ledger JSONL record, got \{recs.length()}")
        }
        let rec = recs[0]
        let rev3 = rec.revisions
          .iter()
          .find_first(r => r.revision.to_int() == 3)
        let rev4 = rec.revisions
          .iter()
          .find_first(r => r.revision.to_int() == 4)
        guard rev3 is Some(r3) && rev4 is Some(r4) else {
          fail("expected both revision 3 and revision 4 in detail record")
        }
        @expect.expect_all(s => {
          s.expect(rec.discovery_id.to_string()).to_equal(discovery_id)
          s.expect(rec.revision_count.to_int()).to_equal(4)
          s.expect(rec.handoff_count.to_int()).to_equal(1)
          s.expect(r3.handoff is Some(_)).to_be_true()
          s.expect(r4.supersedes.map(v => v.to_int())).to_equal(Some(3))
          s.expect(r4.handoff is None).to_be_true()
          s.expect(r3.source_digest != r4.source_digest).to_be_true()
        })
      })
    },
  )
  setup.then("Git references and live runs remain unchanged", _ => {
    world.step(env => {
      let current_refs = if env.has_git {
        Some(env.git(["show-ref"]))
      } else {
        None
      }
      guard env.project_id is Some(pid) else { fail("project not registered") }
      let runs_reply = env.server.call(@app.list_runs, pid)
      let live_count = match runs_reply {
        Available(report) =>
          match report.live_runs {
            Known(items) => items.length()
            Unavailable(_) => 0
          }
        Unavailable(_) => 0
      }
      @expect.expect_all(s => {
        if current_refs is Some(refs) {
          s.expect(refs).to_equal(env.initial_git_refs)
        }
        s.expect(live_count).to_equal(0)
      })
    })
  })
  setup.then4(
    "the JSONL links record for effort {string} has {int} distinct runs, {int} distinct PRs, and {int} merged PRs",
    (
      effort_id : String,
      expected_runs : Int32,
      expected_prs : Int32,
      expected_merged : Int32,
    ) => {
      world.step(env => {
        let recs = env.parse_jsonl_links_records()
        guard recs.length() == 1 else {
          fail("expected 1 links JSONL record, got \{recs.length()}")
        }
        let rec = recs[0]
        let found = rec.efforts
          .iter()
          .find_first(e => e.effort_id.to_string() == effort_id)
        guard found is Some(eff) else {
          fail("effort '\{effort_id}' not found in links view")
        }
        @expect.expect_all(s => {
          s.expect(eff.distinct_run_count).to_equal(expected_runs)
          s.expect(eff.distinct_pull_request_count).to_equal(expected_prs)
          s.expect(eff.distinct_merged_pr_count).to_equal(expected_merged)
        })
      })
    },
  )
  setup.then2(
    "the JSONL links record preserves removed link {string} and has {int} active links",
    (link_id : String, expected_active : Int32) => {
      world.step(env => {
        let recs = env.parse_jsonl_links_records()
        guard recs.length() == 1 else {
          fail("expected 1 links JSONL record, got \{recs.length()}")
        }
        let rec = recs[0]
        let removed = rec.links
          .iter()
          .any(l => {
            l.link_id.to_string() == link_id && l.lifecycle is Removed(..)
          })
        @expect.expect_all(s => {
          s.expect(removed).to_be_true()
          s.expect(rec.active_link_count.to_int()).to_equal(expected_active)
        })
      })
    },
  )
  setup.then3(
    "the JSONL links record shows release {string} with outcome {string} and feedback discovery {string}",
    (release_tag : String, expected_outcome : String, followup : String) => {
      world.step(env => {
        let recs = env.parse_jsonl_links_records()
        guard recs.length() == 1 else {
          fail("expected 1 links JSONL record, got \{recs.length()}")
        }
        let rec = recs[0]
        let found = rec.releases
          .iter()
          .find_first(r => r.release.display().contains(release_tag))
        guard found is Some(rel) else {
          fail("release '\{release_tag}' not found in links view")
        }
        let has_fb = rel.feedback_discoveries
          .iter()
          .any(d => d.to_string() == followup)
        @expect.expect_all(s => {
          s.expect(rel.outcome.label()).to_equal(expected_outcome)
          s.expect(has_fb).to_be_true()
        })
      })
    },
  )
  setup.when1(
    "I attempt a Ready handoff for {string} revision 1 citing the disputed claim fact as evidence",
    (discovery_id : String) => {
      world.step(env => {
        let recs = env.parse_jsonl_links_records()
        guard recs.length() == 1 && !recs[0].discrepancies.is_empty() else {
          fail("expected a discrepancy in the previous JSONL links record")
        }
        let disc = recs[0].discrepancies[0]
        @expect.expect(disc.can_authorize_gate).to_be_false()
        let claim_fact = disc.claim_fact_id.to_string()
        env.run_cli(
          "ledger handoff \{discovery_id} --revision 1 --evidence \{claim_fact} --producer pm:alex --rationale \"Attempt handoff with disputed merge claim\"",
        )
      })
    },
  )
  setup.given(
    "a registered Git project with a bare origin, seeded factory-ledger, and opt-in workflow-ledger branch",
    _ => world.step(env => env.setup_git_project_with_origin_and_journal()),
  )
  setup.then2(
    "the JSONL publication preview excludes {int} facts, leaks no {string}, and saves the confirmation digest",
    (expected_excluded : Int32, canary : String) => {
      world.step(env => {
        let raw_stdout = env.stdout_lines().join("\n")
        let recs = env.parse_jsonl_pub_preview_records()
        guard recs.length() == 1 else {
          fail("expected 1 publication preview record, got \{recs.length()}")
        }
        let rec = recs[0]
        env.saved_preview_digest = rec.selection_digest.to_string()
        @expect.expect_all(s => {
          s.expect(raw_stdout.contains(canary)).to_be_false()
          s.expect(rec.excluded_count.to_int()).to_equal(expected_excluded)
          s.expect(rec.batch_count.to_int() >= 1).to_be_true()
        })
      })
    },
  )
  setup.when("I confirm publication with the saved preview digest", _ => {
    world.step(env => {
      let dig = env.saved_preview_digest
      env.run_cli("ledger publish confirm --digest \{dig} --format jsonl")
    })
  })
  setup.then2(
    "the JSONL publication status is {string} with at least {int} published fact",
    (expected_state : String, min_facts : Int32) => {
      world.step(env => {
        let recs = env.parse_jsonl_pub_status_records()
        guard recs.length() == 1 else {
          fail("expected 1 publication status record, got \{recs.length()}")
        }
        let rec = recs[0]
        @expect.expect_all(s => {
          s.expect(rec.publication_state.label()).to_equal(expected_state)
          s.expect(rec.published_fact_count.to_int() >= min_facts).to_be_true()
          s.expect(rec.published_commit_id is Some(_)).to_be_true()
        })
      })
    },
  )
  setup.then1(
    "the shared origin workflow-ledger branch contains no {string} and leaves factory-ledger, main, and issues unchanged",
    (canary : String) => {
      world.step(env => {
        guard env.origin_dir is Some(origin_dir) else {
          fail("origin_dir not initialized")
        }
        let files = env.git_in(origin_dir, [
          "ls-tree", "-r", "--name-only", "refs/heads/workflow-ledger",
        ])
        let mut leaked = false
        for line in files.split("\n") {
          let name = line.trim().to_owned()
          if name.is_empty() {
            continue
          }
          let blob = env.git_in(origin_dir, [
            "show",
            "refs/heads/workflow-ledger:\{name}",
          ])
          if blob.contains(canary) {
            leaked = true
          }
        }
        let main_sha = env
          .git_in(origin_dir, ["rev-parse", "refs/heads/main"])
          .trim()
          .to_owned()
        let factory_sha = env
          .git_in(origin_dir, ["rev-parse", "refs/heads/factory-ledger"])
          .trim()
          .to_owned()
        let issues_after = @fs.read_file(
          env.project_root.child(".beads").child("issues.jsonl").to_string(),
        ).text()
        @expect.expect_all(s => {
          s.expect(leaked).to_be_false()
          s.expect(main_sha).to_equal(env.initial_main_sha)
          s.expect(factory_sha).to_equal(env.initial_factory_sha)
          s.expect(issues_after).to_equal(env.initial_issues_content)
        })
      })
    },
  )
  setup.then(
    "read-only ledger queries leave origin refs, factory-ledger, and issues unchanged",
    _ => {
      world.step(env => {
        guard env.origin_dir is Some(origin_dir) else {
          fail("origin_dir not initialized")
        }
        let refs_before = env.git_in(origin_dir, ["show-ref"])
        env.run_cli("ledger show offline-search --format text")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger list --format jsonl")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger links --format jsonl")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger publish status --format jsonl")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger publish preview --format jsonl")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        let refs_after = env.git_in(origin_dir, ["show-ref"])
        let issues_after = @fs.read_file(
          env.project_root.child(".beads").child("issues.jsonl").to_string(),
        ).text()
        @expect.expect_all(s => {
          s.expect(refs_after).to_equal(refs_before)
          s.expect(issues_after).to_equal(env.initial_issues_content)
        })
      })
    },
  )
  setup.when1("I publish only the withdrawal of the link {string}", (
    link : String,
  ) => {
    world.step(env => {
      env.run_cli("ledger links --format jsonl")
      let found : Array[String] = []
      for record in env.parse_jsonl_links_records() {
        for entry in record.links {
          if entry.link_id.to_string() == link &&
            entry.lifecycle is Removed(removed_fact_id~, ..) {
            found.push(removed_fact_id.to_string())
          }
        }
      }
      guard found is [fact] else {
        fail("expected one withdrawal of \{link}, got \{found.length()}")
      }
      env.publish("--fact \{fact}")
    })
  })
  setup.when("I publish the other records", _ => {
    world.step(env => env.publish(""))
  })
  setup.then2(
    "the published {word} report of a second clone contains {string}",
    (report : String, needle : String) => {
      world.step(env => {
        env.with_second_clone(clone => {
          // A report never fetches, so the clone synchronizes first.
          clone.run_cli("ledger publish sync --format jsonl")
          @expect.expect(clone.last_outcome.map(o => o.exit.to_int())).to_equal(
            Some(0),
          )
          clone.run_cli(
            "ledger report \{report} --scope published --format text",
          )
          @expect.expect_all(s => {
            s
            .expect(clone.last_outcome.map(o => o.exit.to_int()))
            .to_equal(Some(0))
            s.expect((try! clone.stdout_lines()).join("\n")).to_contain(needle)
          })
        })
      })
    },
  )
  setup.then(
    "a second isolated clone publishes an independent discovery while keeping its conflicting withdrawal out of origin",
    _ => {
      world.step(env => {
        guard env.origin_dir is Some(origin_dir) else {
          fail("origin_dir not initialized")
        }
        let clone_b = env.temp_root.child("clone-b")
        ignore(
          env.git_in(env.temp_root, [
            "clone",
            "--branch",
            "main",
            origin_dir.to_string(),
            clone_b.to_string(),
          ]),
        )
        let home_b = env.temp_root.child("home-b")
        let inst_b = @core.BaseFolder::of_env(env.platform, {
          "MISSION_CONTROL_HOME": home_b.to_string(),
        }).instance(@app.InstanceName::dev())
        let ready_b = @aqueue.Queue(kind=Unbounded)
        @async.with_task_group(group => {
          let serving_b = group.spawn(no_wait=true, () => {
            @server.serve(
              { folder: inst_b, port: Free, version: @contracts.version(), },
              running => ignore(ready_b.try_put(running) catch { _ => false }),
              reads=group,
            )
          })
          let server_b = ready_b.get()
          let _ = server_b.call(@app.add_project, {
            path: clone_b.to_string(),
            title: Some(@app.ProjectTitle("Search Clone B")),
            caption: None,
          })
          let o1 = env.run_cli_in(
            clone_b, home_b, server_b, "ledger discover mobile-cache --title \"Mobile Cache\" --producer researcher:sam --source notes/mobile-cache.md --rationale \"Offline discovery from clone B\"",
          )
          let o2 = env.run_cli_in(
            clone_b, home_b, server_b, "ledger discover offline-search --title \"Offline Search\" --producer pm:bob --source notes/offline-search.md --rationale \"Clone B offline copy\"",
          )
          let o3 = env.run_cli_in(
            clone_b, home_b, server_b, "ledger withdraw offline-search --producer pm:bob --rationale \"REJECTED_CLONE_B_WITHDRAWAL\"",
          )
          let prev_out = env.run_cli_in(
            clone_b, home_b, server_b, "ledger publish preview --format jsonl",
          )
          let mut dig_b = ""
          for line in prev_out.lines {
            if line is Stdout(txt) {
              let parsed = @output.Line::parse(txt)
              if parsed.record() is WorkflowLedgerPublicationPreview(p) {
                dig_b = p.selection_digest.to_string()
              }
            }
          }
          let conf_out = env.run_cli_in(
            clone_b,
            home_b,
            server_b,
            "ledger publish confirm --digest \{dig_b} --format jsonl",
          )
          let mut status_b : @output.WorkflowLedgerPublicationStatusRecord? = None
          for line in conf_out.lines {
            if line is Stdout(txt) {
              let parsed = @output.Line::parse(txt)
              if parsed.record() is WorkflowLedgerPublicationStatus(st) {
                status_b = Some(st)
              }
            }
          }
          server_b.stop()
          serving_b.wait()
          let files = env.git_in(origin_dir, [
            "ls-tree", "-r", "--name-only", "refs/heads/workflow-ledger",
          ])
          let mut leaked_withdrawal = false
          for line in files.split("\n") {
            let name = line.trim().to_owned()
            if name.is_empty() {
              continue
            }
            let blob = env.git_in(origin_dir, [
              "show",
              "refs/heads/workflow-ledger:\{name}",
            ])
            if blob.contains("REJECTED_CLONE_B_WITHDRAWAL") {
              leaked_withdrawal = true
            }
          }
          @expect.expect_all(s => {
            s.expect(o1.exit.to_int()).to_equal(0)
            s.expect(o2.exit.to_int()).to_equal(0)
            s.expect(o3.exit.to_int()).to_equal(0)
            s.expect(prev_out.exit.to_int()).to_equal(0)
            s.expect(conf_out.exit.to_int()).to_equal(0)
            s
            .expect(
              match status_b {
                Some(st) =>
                  st.publication_state == Conflict &&
                  st.conflicts.length() == 1 &&
                  st.published_stream_count.to_int() >= 2
                None => false
              },
            )
            .to_be_true()
            s.expect(leaked_withdrawal).to_be_false()
          })
        })
      })
    },
  )
  setup.then3(
    "the JSONL handoffs report shows ready backlog revision {int} on backend {string} with coverage {string}",
    (expected_rev : Int32, expected_backend : String, expected_cov : String) => {
      world.step(env => {
        let mut found : @app.WireHandoffReportView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportHandoffs(r) {
            found = Some(r)
          }
        }
        guard found is Some(rep) else {
          fail("expected workflow.ledger_report_handoffs JSONL record")
        }
        let cov_label = match rep.freshness.coverage {
          Complete => "Complete"
          Incomplete(..) => "Incomplete"
          Stale(..) => "Stale"
        }
        @expect.expect_all(s => {
          s
          .expect(
            rep.ready_backlog
            .iter()
            .any(b => b.revision.to_int() == expected_rev),
          )
          .to_be_true()
          s
          .expect(rep.freshness.index_backend.label())
          .to_equal(expected_backend)
          s.expect(cov_label).to_equal(expected_cov)
        })
      })
    },
  )
  setup.then3(
    "the JSONL progress report for {string} shows {int} distinct PR with {int} attribution paths",
    (eff : String, expected_prs : Int32, expected_paths : Int32) => {
      world.step(env => {
        let mut found : @app.WireProgressReportView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportProgress(r) {
            found = Some(r)
          }
        }
        guard found is Some(rep) else {
          fail("expected workflow.ledger_report_progress JSONL record")
        }
        let item = rep.efforts
          .iter()
          .find_first(e => e.effort_id.to_string() == eff)
        guard item is Some(ep) else {
          fail("effort \{eff} missing from progress report")
        }
        @expect.expect_all(s => {
          s.expect(ep.distinct_pr_count).to_equal(expected_prs)
          s.expect(ep.distinct_prs.length()).to_equal(expected_prs)
          s.expect(ep.distinct_prs[0].paths.length()).to_equal(expected_paths)
        })
      })
    },
  )
  setup.then3(
    "the JSONL outcomes report shows release {string} with status {string}, missing evidence, and followup {string}",
    (tag : String, expected_status : String, expected_followup : String) => {
      world.step(env => {
        let mut found : @app.WireOutcomeReportView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportOutcomes(r) {
            found = Some(r)
          }
        }
        guard found is Some(rep) else {
          fail("expected workflow.ledger_report_outcomes JSONL record")
        }
        let rel = rep.releases
          .iter()
          .find_first(r => r.release.tag.to_string() == tag)
        guard rel is Some(ro) else {
          fail("release \{tag} missing from outcomes report")
        }
        @expect.expect_all(s => {
          s.expect(ro.goal_status.label()).to_equal(expected_status)
          s.expect(ro.missing_evidence.length() > 0).to_be_true()
          s
          .expect(
            ro.feedback
            .iter()
            .any(fb => fb.followup_discovery.to_string() == expected_followup),
          )
          .to_be_true()
        })
      })
    },
  )
  setup.then2(
    "the JSONL history report for {string} has timeline entries and backend {string}",
    (did : String, expected_backend : String) => {
      world.step(env => {
        let mut found : @app.WireHistoryReportView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportHistory(r) {
            found = Some(r)
          }
        }
        guard found is Some(rep) else {
          fail("expected workflow.ledger_report_history JSONL record")
        }
        @expect.expect_all(s => {
          s
          .expect(
            rep.discoveries.iter().any(d => d.discovery_id.to_string() == did),
          )
          .to_be_true()
          s.expect(rep.timeline.length() > 0).to_be_true()
          s
          .expect(rep.freshness.index_backend.label())
          .to_equal(expected_backend)
        })
      })
    },
  )
  setup.then2(
    "the JSONL report index status shows rebuilt on backend {string} with coverage {string}",
    (expected_backend : String, expected_cov : String) => {
      world.step(env => {
        let mut found : @app.WireReportIndexStatusView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportIndex(st) {
            found = Some(st)
          }
        }
        guard found is Some(st) else {
          fail("expected workflow.ledger_report_index JSONL record")
        }
        let cov_label = match st.freshness.coverage {
          Complete => "Complete"
          Incomplete(..) => "Incomplete"
          Stale(..) => "Stale"
        }
        @expect.expect_all(s => {
          s.expect(st.rebuilt).to_be_true()
          s.expect(st.index_backend.label()).to_equal(expected_backend)
          s.expect(cov_label).to_equal(expected_cov)
          s.expect(st.processed_fact_count > 0).to_be_true()
        })
      })
    },
  )
  setup.then2(
    "the JSONL published history report leaks no {string} and has coverage {string}",
    (canary : String, expected_cov : String) => {
      world.step(env => {
        let mut found : @app.WireHistoryReportView? = None
        let mut raw_text = ""
        for line in env.stdout_lines() {
          raw_text = raw_text + line
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerReportHistory(r) {
            found = Some(r)
          }
        }
        guard found is Some(rep) else {
          fail("expected published workflow.ledger_report_history JSONL record")
        }
        let cov_label = match rep.freshness.coverage {
          Complete => "Complete"
          Incomplete(..) => "Incomplete"
          Stale(..) => "Stale"
        }
        @expect.expect_all(s => {
          s
          .expect(rep.freshness.scope)
          .to_equal(@app.WireReportScope::Published)
          s.expect(cov_label).to_equal(expected_cov)
          s.expect(raw_text.contains(canary)).to_be_false()
          s.expect(rep.discoveries.length() >= 1).to_be_true()
        })
      })
    },
  )
  setup.then(
    "read-only ledger report queries leave origin refs, factory-ledger, and issues unchanged",
    _ => {
      world.step(env => {
        guard env.origin_dir is Some(origin_dir) else {
          fail("origin_dir not initialized")
        }
        let before_refs = env.git_in(origin_dir, ["show-ref"])
        env.run_cli("ledger report handoffs --format text")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger report progress --format text")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger report outcomes --format text")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        env.run_cli("ledger report history --format text")
        @expect.expect(env.last_outcome.map(o => o.exit.to_int())).to_equal(
          Some(0),
        )
        let after_refs = env.git_in(origin_dir, ["show-ref"])
        let issues_after = @fs.read_file(
          env.project_root.child(".beads").child("issues.jsonl").to_string(),
        ).text()
        @expect.expect_all(s => {
          s.expect(after_refs).to_equal(before_refs)
          s.expect(issues_after).to_equal(env.initial_issues_content)
        })
      })
    },
  )
  setup.then3(
    "the JSONL archive preview shows policy_configured {word} and blocker {string} for {string}",
    (want_cfg_word : String, want_blocker : String, want_sub : String) => {
      let want_cfg = want_cfg_word == "true"
      world.step(env => {
        let mut found : @app.WireRetentionPreviewView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchivePreview(p) {
            found = Some(p)
          }
        }
        guard found is Some(prev) else {
          fail("expected workflow.ledger_archive_preview JSONL record")
        }
        let mut cand_opt : @app.WireRetentionCandidatePreview? = None
        for c in prev.candidates {
          if c.subject.key() == want_sub {
            cand_opt = Some(c)
          }
        }
        guard cand_opt is Some(cand) else {
          fail("candidate '\{want_sub}' not found in archive preview")
        }
        let has_blocker = match cand.eligibility {
          Blocked(blockers~) =>
            blockers
            .iter()
            .any(b => {
              match (want_blocker, b) {
                ("NoPolicy", NoPolicy(..)) => true
                ("ActiveHold", ActiveHold(..)) => true
                ("OpenChildEffort", OpenChildEffort(..)) => true
                _ => false
              }
            })
          Eligible(..) => false
        }
        @expect.expect_all(s => {
          s.expect(prev.policy_configured).to_equal(want_cfg)
          s.expect(has_blocker).to_be_true()
        })
      })
    },
  )
  setup.then1(
    "the JSONL archive preview is eligible for {string} and saves the archive preview digest",
    (want_sub : String) => {
      world.step(env => {
        let mut found : @app.WireRetentionPreviewView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchivePreview(p) {
            found = Some(p)
          }
        }
        guard found is Some(prev) else {
          fail("expected workflow.ledger_archive_preview JSONL record")
        }
        let mut cand_opt : @app.WireRetentionCandidatePreview? = None
        for c in prev.candidates {
          if c.subject.key() == want_sub {
            cand_opt = Some(c)
          }
        }
        guard cand_opt is Some(cand) else {
          fail("candidate '\{want_sub}' not found in archive preview")
        }
        @expect.expect(cand.eligibility is Eligible(..)).to_be_true()
        env.saved_preview_digest = cand.preview_digest.to_string()
      })
    },
  )
  setup.then1(
    "the JSONL archive preview is compaction-eligible for {string} and saves the archive preview digest",
    (want_sub : String) => {
      world.step(env => {
        let mut found : @app.WireRetentionPreviewView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchivePreview(p) {
            found = Some(p)
          }
        }
        guard found is Some(prev) else {
          fail("expected workflow.ledger_archive_preview JSONL record")
        }
        let mut cand_opt : @app.WireRetentionCandidatePreview? = None
        for c in prev.candidates {
          if c.subject.key() == want_sub {
            cand_opt = Some(c)
          }
        }
        guard cand_opt is Some(cand) else {
          fail("candidate '\{want_sub}' not found in compaction preview")
        }
        @expect.expect(cand.compaction.is_eligible()).to_be_true()
        env.saved_preview_digest = cand.preview_digest.to_string()
      })
    },
  )
  setup.when1(
    "I confirm archiving effort {string} with the saved preview digest and retained snapshot",
    (eff : String) => {
      world.step(env => {
        env.run_cli(
          "ledger archive confirm --effort \{eff} --scope private --expected-digest \{env.saved_preview_digest} --retain-snapshot --format jsonl",
        )
      })
    },
  )
  setup.then2(
    "the JSONL archive summary saves the archive id, digest, and first decision fact id with {int} PR and {int} run",
    (want_prs : Int32, want_runs : Int32) => {
      world.step(env => {
        let mut found : @app.WireArchiveSummaryRecord? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchiveSummary(s) {
            found = Some(s)
          }
        }
        guard found is Some(sum) else {
          fail("expected workflow.ledger_archive_summary JSONL record")
        }
        @expect.expect_all(s => {
          s.expect(sum.distinct_pull_requests.length()).to_equal(want_prs)
          s.expect(sum.distinct_runs.length()).to_equal(want_runs)
          s.expect(sum.decision_fact_ids.length() >= 1).to_be_true()
        })
        env.saved_archive_id = sum.archive_id.to_string()
        env.saved_summary_digest = sum.summary_digest.to_string()
        env.saved_decision_fact_id = sum.decision_fact_ids[0].to_string()
      })
    },
  )
  setup.when("I compact the saved archive with the saved preview digest", _ => {
    world.step(env => {
      env.run_cli(
        "ledger archive compact \{env.saved_archive_id} --detail-class local-attempt-detail --expected-digest \{env.saved_preview_digest} --format jsonl",
      )
    })
  })
  setup.then(
    "the JSONL archive compaction reports remote_storage_reclaimed false and trial_rebuild_verified true",
    _ => {
      world.step(env => {
        let mut found : @app.WireCompactionScopeReport? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchiveCompaction(c) {
            found = Some(c)
          }
        }
        guard found is Some(rep) else {
          fail("expected workflow.ledger_archive_compaction JSONL record")
        }
        @expect.expect_all(s => {
          s.expect(rep.remote_storage_reclaimed).to_be_false()
          s.expect(rep.trial_rebuild_verified).to_be_true()
          s.expect(rep.local_detail_removed.is_empty()).to_be_false()
        })
      })
    },
  )
  setup.when("I show the saved archive with attempts", _ => {
    world.step(env => {
      env.run_cli(
        "ledger archive show \{env.saved_archive_id} --include-attempts --format jsonl",
      )
    })
  })
  setup.when("I show the saved archive without attempts", _ => {
    world.step(env => {
      env.run_cli("ledger archive show \{env.saved_archive_id} --format jsonl")
    })
  })
  setup.then1(
    "the JSONL archive detail has stage {string}, unchanged summary digest, and unavailable attempts",
    (want_stage : String) => {
      world.step(env => {
        let mut found : @app.WireArchiveDetailView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchiveDetail(d) {
            found = Some(d)
          }
        }
        guard found is Some(det) else {
          fail("expected workflow.ledger_archive_detail JSONL record")
        }
        @expect.expect_all(s => {
          s.expect(det.summary.stage.label()).to_equal(want_stage)
          s
          .expect(det.summary.summary_digest.to_string())
          .to_equal(env.saved_summary_digest)
          s
          .expect(det.detail_availability is DetailUnavailable(..))
          .to_be_true()
        })
      })
    },
  )
  setup.when("I remove the local SQLite report index for this project", _ => {
    world.step(env => {
      let projects_dir = @core.FolderPath(env.instance.path(), env.platform)
        .child("workflow-ledger")
        .child("projects")
      if @fs.exists(projects_dir.to_string()) {
        let dir = @fs.opendir(projects_dir.to_string())
        defer dir.close()
        for entry in dir.read_all() {
          let idx = projects_dir
            .child(entry)
            .child("reports_index.sqlite")
            .to_string()
          if @fs.exists(idx) {
            @fs.remove(idx)
          }
        }
      }
    })
  })
  setup.when("I restore the saved archive detail", _ => {
    world.step(env => {
      env.run_cli(
        "ledger archive restore \{env.saved_archive_id} --format jsonl",
      )
    })
  })
  setup.then1("the JSONL archive detail has {int} available attempt", (
    want_count : Int32,
  ) => {
    world.step(env => {
      let mut found : @app.WireArchiveDetailView? = None
      for line in env.stdout_lines() {
        let parsed = @output.Line::parse(line)
        if parsed.record() is WorkflowLedgerArchiveDetail(d) {
          found = Some(d)
        }
      }
      guard found is Some(det) else {
        fail("expected workflow.ledger_archive_detail JSONL record")
      }
      guard det.detail_availability is Available(attempts~) else {
        fail("expected Available attempts")
      }
      @expect.expect(attempts.length()).to_equal(want_count)
    })
  })
  setup.when("I record a late correction against the saved decision fact id", _ => {
    world.step(env => {
      env.run_cli(
        "ledger correct \{env.saved_decision_fact_id} --resolution superseded --producer auditor:lee --source audit --rationale \"Post-archive audit correction\" --format jsonl",
      )
    })
  })
  setup.then1(
    "the JSONL archive detail has unchanged summary digest and {int} late correction",
    (want_count : Int32) => {
      world.step(env => {
        let mut found : @app.WireArchiveDetailView? = None
        for line in env.stdout_lines() {
          let parsed = @output.Line::parse(line)
          if parsed.record() is WorkflowLedgerArchiveDetail(d) {
            found = Some(d)
          }
        }
        guard found is Some(det) else {
          fail("expected workflow.ledger_archive_detail JSONL record")
        }
        @expect.expect_all(s => {
          s
          .expect(det.summary.summary_digest.to_string())
          .to_equal(env.saved_summary_digest)
          s.expect(det.late_corrections.length()).to_equal(want_count)
        })
      })
    },
  )
}

///|
impl @moonspec.World for WorkflowLedgerWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.next_step = 0
    self.scenario = Some(
      match self.pass {
        Record(scenarios) => {
          let scenario : Scenario = { name, actions: [], results: [], }
          scenarios.push(scenario)
          scenario
        }
        Report(results) => {
          guard results.next() is Some(scenario) else {
            fail("Missing result for scenario \{name}")
          }
          @expect.expect(scenario.name).to_equal(name)
          scenario
        }
      },
    )
  })
  configure_ledger_steps(self, setup)
}

///|
async test "workflow ledger acceptance scenarios" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/workflow_ledger.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/declared_effort_kinds.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/declared_types.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/planning.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/milestones.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/planning_list.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/planning_links.feature",
    ),
    @moonspec.FeatureSource::File(
      "workflow-ledger-acceptance/features/first_plan.feature",
    ),
  ])
  let scenarios = []
  @moonspec.run_or_fail(
    () => { pass: Record(scenarios), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(60_000, () => {
      with_ledger_env(env => {
        for action in scenario.actions {
          try action(env) catch {
            error => {
              scenario.results.push(Err(error))
              break
            }
          } noraise {
            _ => scenario.results.push(Ok(()))
          }
        }
      })
    })
  }
  let results = scenarios.iter()
  @moonspec.run_or_fail(
    () => { pass: Report(results), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(results.next() is None).to_equal(true)
}
