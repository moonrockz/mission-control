///|
priv enum Pass {
  Record(Array[Scenario])
  Report(Iter[Scenario])
}

///|
priv struct Scenario {
  name : String
  actions : Array[async (SyncEnv) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv struct IntentSyncWorld {
  pass : Pass
  mut scenario : Scenario?
  mut next_step : Int32
}

///|
fn IntentSyncWorld::step(
  self : IntentSyncWorld,
  action : async (SyncEnv) -> Unit,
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
fn configure_sync_steps(
  world : IntentSyncWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given3("the {string} workspace has file {string}:", (
    side : String,
    path : String,
    doc : @moonspec.DocString,
  ) => world.step(env => env.write_file(side, path, doc.content)))
  setup.given1("the {string} workspace is registered", (side : String) => {
    world.step(env => ignore(env.ensure_registered(side)))
  })
  setup.when4(
    "I materialize {string} as {string} slug {string} into the {string} workspace",
    (product_intent : String, fw : String, slug : String, target_side : String) => {
      world.step(env => {
        let prod_ws = env.ensure_registered("product")
        let target_ws : @app.WorkspaceRef? = if target_side == "product" {
          None
        } else {
          Some(env.ensure_registered(target_side))
        }
        let reply = env.server.call(@app.materialize_intent, {
          workspace: prod_ws,
          product_intent,
          framework: parse_adapter_id(fw),
          slug,
          target_workspace: target_ws,
          capability: Some("billing/alerts"),
          date: Some("2026-12-10"),
          dry_run: false,
        })
        env.last_materialize = Some(reply)
      })
    },
  )
  setup.when4(
    "I materialize {string} as {string} slug {string} with date {string}",
    (product_intent : String, fw : String, slug : String, date : String) => {
      world.step(env => {
        let prod_ws = env.ensure_registered("product")
        let reply = env.server.call(@app.materialize_intent, {
          workspace: prod_ws,
          product_intent,
          framework: parse_adapter_id(fw),
          slug,
          target_workspace: None,
          capability: None,
          date: Some(date),
          dry_run: false,
        })
        env.last_materialize = Some(reply)
      })
    },
  )
  setup.when3(
    "I adopt {string} from the {string} workspace into bundle {string}",
    (framework_path : String, source_side : String, bundle : String) => {
      world.step(env => {
        let prod_ws = env.ensure_registered("product")
        let src_ws : @app.WorkspaceRef? = if source_side == "product" {
          None
        } else {
          Some(env.ensure_registered(source_side))
        }
        let reply = env.server.call(@app.adopt_intent, {
          workspace: prod_ws,
          framework_path,
          bundle,
          framework: None,
          source_workspace: src_ws,
          intent_id: None,
          dry_run: false,
        })
        env.last_adopt = Some(reply)
      })
    },
  )
  setup.when0("I check intent sync status", () => {
    world.step(env => {
      let prod_ws = env.ensure_registered("product")
      let reply = env.server.call(@app.intent_sync_status, {
        workspace: prod_ws,
        item: None,
      })
      env.last_status = Some(reply)
    })
  })
  setup.when1("I plan reconcile for {string}", (product_intent : String) => {
    world.step(env => {
      let prod_ws = env.ensure_registered("product")
      let reply = env.server.call(@app.plan_intent_reconcile, {
        workspace: prod_ws,
        product_intent,
        resolutions: [],
      })
      env.last_draft = Some(reply)
    })
  })
  setup.when2("I plan reconcile for {string} with resolution {string}", (
    product_intent : String,
    resolution : String,
  ) => {
    world.step(env => {
      let prod_ws = env.ensure_registered("product")
      let res = parse_resolution(resolution)
      let reply = env.server.call(@app.plan_intent_reconcile, {
        workspace: prod_ws,
        product_intent,
        resolutions: [
          { section: Purpose, resolution: res, },
          { section: Scope, resolution: res, },
          { section: Requirements, resolution: res, },
        ],
      })
      env.last_draft = Some(reply)
    })
  })
  setup.when2(
    "I apply the reviewed reconcile for {string} with resolution {string}",
    (product_intent : String, resolution : String) => {
      world.step(env => {
        let prod_ws = env.ensure_registered("product")
        guard env.last_draft
          is Some(
            Draft(
              draft_digest~,
              product_exact_digest~,
              framework_exact_digest~,
              expected_tokens~,
              ..
            ),
          ) else {
          fail("expected a reviewed reconcile draft before apply")
        }
        let res = parse_resolution(resolution)
        let reply = env.server.call(@app.apply_intent_reconcile, {
          workspace: prod_ws,
          product_intent,
          approved: true,
          draft_digest,
          expected_product_digest: product_exact_digest,
          expected_framework_digest: framework_exact_digest,
          expected_tokens,
          resolutions: [
            { section: Purpose, resolution: res, },
            { section: Scope, resolution: res, },
            { section: Requirements, resolution: res, },
          ],
        })
        env.last_apply = Some(reply)
      })
    },
  )
  setup.when1("I unregister the {string} workspace", (side : String) => {
    world.step(env => {
      let ws = env.ensure_registered(side)
      ignore(env.server.call(@app.remove_project, ws.project))
      if side == "component" {
        env.component_ws = None
      } else {
        env.product_ws = None
      }
    })
  })
  setup.then0("materialization succeeds", () => {
    world.step(env => {
      guard env.last_materialize is Some(Materialized(..)) else {
        fail(
          "expected Materialized, got \{@debug.to_string(env.last_materialize)}",
        )
      }
    })
  })
  setup.then1("materialization is refused with {string}", (variant : String) => {
    world.step(env => {
      let ok = match (variant, env.last_materialize) {
        ("NotReady", Some(NotReady(..))) => true
        ("Failed", Some(Failed(..))) => true
        ("AlreadyLinked", Some(AlreadyLinked(..))) => true
        _ => false
      }
      @expect.expect(
        ok,
        label="materialize reply \{@debug.to_string(env.last_materialize)}",
      ).to_equal(true)
    })
  })
  setup.then0("adoption succeeds", () => {
    world.step(env => {
      guard env.last_adopt is Some(Adopted(..)) else {
        fail("expected Adopted, got \{@debug.to_string(env.last_adopt)}")
      }
    })
  })
  setup.then1("adoption is refused with {string}", (variant : String) => {
    world.step(env => {
      let ok = match (variant, env.last_adopt) {
        ("AlreadyLinked", Some(AlreadyLinked(..))) => true
        _ => false
      }
      @expect.expect(
        ok,
        label="adopt reply \{@debug.to_string(env.last_adopt)}",
      ).to_equal(true)
    })
  })
  setup.then0("reconcile apply succeeds", () => {
    world.step(env => {
      guard env.last_apply is Some(Applied(..)) else {
        fail("expected Applied, got \{@debug.to_string(env.last_apply)}")
      }
    })
  })
  setup.then1("reconcile apply is refused with {string}", (variant : String) => {
    world.step(env => {
      let ok = match (variant, env.last_apply) {
        ("StaleInput", Some(StaleInput(..))) => true
        ("DraftDigestMismatch", Some(DraftDigestMismatch(..))) => true
        ("ApprovalRequired", Some(ApprovalRequired(..))) => true
        _ => false
      }
      @expect.expect(
        ok,
        label="apply reply \{@debug.to_string(env.last_apply)}",
      ).to_equal(true)
    })
  })
  setup.then1("the reconcile draft has drift {string}", (expected : String) => {
    world.step(env => {
      guard env.last_draft is Some(Draft(drift~, ..)) else {
        fail("expected Draft, got \{@debug.to_string(env.last_draft)}")
      }
      @expect.expect(drift.label()).to_equal(expected)
    })
  })
  setup.then1("the sync status reports drift {string}", (expected : String) => {
    world.step(env => {
      guard env.last_status is Some(Status(items~, ..)) else {
        fail("expected Status, got \{@debug.to_string(env.last_status)}")
      }
      @expect.expect(items.length() >= 1).to_equal(true)
      @expect.expect(items[0].drift.label()).to_equal(expected)
    })
  })
  setup.then3("the {string} file {string} contains {string}", (
    side : String,
    path : String,
    needle : String,
  ) => {
    world.step(env => {
      let text = env.read_file(side, path)
      @expect.expect(text.contains(needle), label="\{side}:\{path}").to_equal(
        true,
      )
    })
  })
  setup.then2(
    "the {string} workspace OpenSpec change {string} passes strict OpenSpec and OKF profile validation",
    (side : String, slug : String) => {
      world.step(env => {
        let root = env.workspace_root(side).to_string()
        let openspec_dir = "\{root}/openspec"
        // 1. Validate with OKF OpenSpecProfile.
        let docs = load_folder_document_set(openspec_dir, "openspec")
        let root_dir = @okf.StoreDir("openspec")
        let profiles : Array[&@knowledge.Profile] = [
          @openspec.OpenSpecProfile::of_tree(docs, root_dir),
        ]
        let bundle = @knowledge.load_bundle(docs, root=root_dir, profiles~)
        let report = @knowledge.validate(
          @okf.Knowledge([bundle]),
          [@knowledge.okf_v02_conformance()],
          @okf.FixedClock(@okf.Instant::of_millis(0L)),
          profiles~,
        )
        let errors = report.findings().filter(f => f.severity is Error)
        @expect.expect(
          errors.length(),
          label="OKF OpenSpecProfile errors: \{@debug.to_string(errors)}",
        ).to_equal(0)

        // 2. Validate with real `openspec validate <slug> --type change --strict`.
        let (code, out, err) = run_openspec_validate_strict(root, slug)
        @expect.expect(
          code,
          label="openspec validate --strict stdout=\{out} stderr=\{err}",
        ).to_equal(0)
      })
    },
  )
  setup.then2(
    "the {string} product bundle {string} passes OKF validation with zero unknown-key warnings",
    (side : String, bundle_dir : String) => {
      world.step(env => {
        let root = env.workspace_root(side).to_string()
        let full_bundle_dir = "\{root}/\{bundle_dir}"
        let docs = load_folder_document_set(full_bundle_dir, bundle_dir)
        let root_dir = @okf.StoreDir(bundle_dir)
        let bundle = @okf.load_bundle(docs, root=root_dir)
        let report = @knowledge.validate(
          @okf.Knowledge([bundle]),
          [@knowledge.okf_v02_conformance()],
          @okf.FixedClock(@okf.Instant::of_millis(0L)),
        )
        let unknown_key_findings = report
          .findings()
          .filter(f => {
            f.rule.to_string().contains("unknown") || f.severity is Error
          })
        @expect.expect(
          unknown_key_findings.length(),
          label="OKF bundle findings: \{@debug.to_string(unknown_key_findings)}",
        ).to_equal(0)
      })
    },
  )
}

///|
impl @moonspec.World for IntentSyncWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.scenario = Some(
      match self.pass {
        Record(scenarios) => {
          let scenario = { name, actions: [], results: [], }
          scenarios.push(scenario)
          scenario
        }
        Report(scenarios) => {
          guard scenarios.next() is Some(scenario) else {
            fail("No result for \{name}")
          }
          @expect.expect(scenario.name).to_equal(name)
          scenario
        }
      },
    )
  })
  configure_sync_steps(self, setup)
}

///|
async test "intent synchronization acceptance scenarios" {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File(
      "intent-sync-acceptance/features/intent_sync.feature",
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
      with_sync_env(env => {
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
