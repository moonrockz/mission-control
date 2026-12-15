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
  setup.given2(
    "the workspace has complete refine artifacts for {string} under {string}",
    (intent_id : String, dir : String) => {
      world.step(env => env.write_complete_refine_artifacts(intent_id, dir))
    },
  )
  setup.when1("I run CLI:", (doc : @moonspec.DocString) => {
    world.step(env => env.run_cli(doc.content))
  })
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
