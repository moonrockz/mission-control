// CLI tests for `planning list` counterparts and `planning map`/`unmap`/`counterparts`
// (`map-github-milestones`, tasks 5.1 and 5.2).

///|
fn planning_host(
  handler : (String, Json) -> Result[Json, @command.LaunchFailure]?,
) -> (FakeLauncher, @command.Host) {
  let proj = project("billing1", "/w", title="Billing")
  let fake = launcher(projects=[proj], planning_handler=handler)
  (fake, fake.host(working_dir="/w"))
}

///|
fn sample_planning_report(
  counterparts : ReadOnlyArray[@app.PlanningCounterpart],
  work_items~ : Int32 = 2,
) -> @app.PlanningReport {
  let ws : @app.WorkspaceRef = {
    project: pid("billing1"),
    workspace: wid("00000001"),
  }
  let doc : @app.PlanningDocument = {
    title: "Self-corrections",
    name: "kb/plans:/self-corrections.md",
    bundle_label: "kb/plans",
    document_path: "/self-corrections.md",
    owner: Some("Billing team"),
    declared_type: None,
  }
  {
    workspace: ws,
    scope: Private,
    today: "2026-12-17",
    ledger: Read(
      missing=[],
      shared_has_records=false,
      set_aside_records=0,
      set_aside_discoveries=0,
    ),
    roadmaps: [],
    milestones: [
      {
        document: doc,
        id: Some("self-corrections"),
        target: Some("2027-02"),
        conditions: ["A user can fix a mistake."],
        workstream: None,
        products: [],
        roadmaps: [],
        status: Open,
        outcome: None,
        work: Counted({
          efforts: [],
          work_items,
          pull_requests: 5,
          merged_pull_requests: 4,
        }),
        attached: [],
        counterparts,
      },
    ],
    workstreams: [],
    subtypes: [],
    problems: [],
  }
}

///|
async test "planning list refreshes counterparts, prints facts and emits JSONL 0.1.1" {
  let addr = "https://github.com/acme/billing/milestone/7"
  let before = sample_planning_report(
    [
      {
        address: addr,
        platform: Some("GitHub milestone"),
        reading: NotReadYet,
      },
    ],
    work_items=2,
  )
  let after = sample_planning_report(
    [
      {
        address: addr,
        platform: Some("GitHub milestone"),
        reading: Read({
          title: "Q1 Billing Fixes",
          address: addr,
          state: Open,
          totals: {
            work_items: 14,
            closed_work_items: 9,
            pull_requests: 5,
            merged_pull_requests: 4,
          },
          read_at: @app.UnixMillis(1_765_000_000_000L) catch {
            _ => panic()
          },
          uncounted: None,
          problem: None,
        }),
      },
    ],
    work_items=14,
  )
  let refreshed = Ref(false)
  let (fake, h) = planning_host((name, _) => {
    match name {
      "list_planning" =>
        Some(
          Ok(
            @app.WorkspacePlanning::Available(
              if refreshed.val {
                after
              } else {
                before
              },
            ).to_json(),
          ),
        )
      "refresh_counterparts" => {
        refreshed.val = true
        Some(Ok(@app.CounterpartsRefreshed::Done.to_json()))
      }
      _ => None
    }
  })
  let outcome = @command.execute(["planning", "list"], h)
  assert_eq(outcome.exit.to_int(), 0)
  let out = stdout(outcome).join("\n")
  assert_true(out.contains("Counterparts"))
  assert_true(out.contains("GitHub milestone"))
  assert_true(out.contains("Q1 Billing Fixes"))
  assert_true(out.contains("open"))
  assert_true(out.contains("9 of 14 issues closed"))
  assert_true(out.contains("4 of 5 pull requests merged"))
  assert_true(
    fake.calls.iter().any(call => call.has_prefix("refresh_counterparts ")),
  )
  // JSONL mode writes version 0.1.1 with counterparts and no prose on stdout.
  let jsonl = @command.execute(["planning", "list", "--format", "jsonl"], h)
  assert_eq(jsonl.exit.to_int(), 0)
  guard stdout(jsonl) is [line] else { fail("expected one JSONL line") }
  assert_true(line.contains("\"v\":\"0.1.1\""))
  assert_true(line.contains("\"counterparts\""))
  assert_true(line.contains("Q1 Billing Fixes"))
}

///|
async test "planning list handles no mapping, earlier server, and slow platform with exit 0" {
  // 1. No mapping: no counterpart lines.
  let plain = sample_planning_report([])
  let (_, h_plain) = planning_host((name, _) => {
    match name {
      "list_planning" =>
        Some(Ok(@app.WorkspacePlanning::Available(plain).to_json()))
      "refresh_counterparts" =>
        Some(Ok(@app.CounterpartsRefreshed::Done.to_json()))
      _ => None
    }
  })
  let plain_out = @command.execute(["planning", "list"], h_plain)
  assert_eq(plain_out.exit.to_int(), 0)
  assert_false(stdout(plain_out).join("\n").contains("Counterparts"))

  // 2. Earlier server returns UnsupportedCommand on refresh_counterparts: print plan, note, exit 0.
  let (_, h_old) = planning_host((name, _) => {
    match name {
      "list_planning" =>
        Some(Ok(@app.WorkspacePlanning::Available(plain).to_json()))
      "refresh_counterparts" =>
        Some(
          Err(
            @command.LaunchFailure::UnsupportedCommand(
              "This server cannot read counterparts. Upgrade and restart the Mission Control server.",
            ),
          ),
        )
      _ => None
    }
  })
  let old_out = @command.execute(["planning", "list"], h_old)
  assert_eq(old_out.exit.to_int(), 0)
  assert_true(stdout(old_out).join("\n").contains("Self-corrections"))
  assert_true(stderr(old_out).join("\n").contains("cannot read counterparts"))

  // 3. Slow / unreachable platform: print plan, name counterpart + reason, exit 0.
  let addr = "https://github.com/acme/billing/milestone/7"
  let slow = sample_planning_report([
    {
      address: addr,
      platform: Some("GitHub milestone"),
      reading: NotRead(
        "The platform did not answer in time. Refresh to try again.",
      ),
    },
  ])
  let (_, h_slow) = planning_host((name, _) => {
    match name {
      "list_planning" =>
        Some(Ok(@app.WorkspacePlanning::Available(slow).to_json()))
      "refresh_counterparts" =>
        Some(Ok(@app.CounterpartsRefreshed::Done.to_json()))
      _ => None
    }
  })
  let slow_out = @command.execute(["planning", "list"], h_slow)
  assert_eq(slow_out.exit.to_int(), 0)
  assert_true(stdout(slow_out).join("\n").contains("Self-corrections"))
  assert_true(stdout(slow_out).join("\n").contains(addr))
  assert_true(stderr(slow_out).join("\n").contains("did not answer in time"))
}

///|
async test "planning map previews, confirms with fingerprint, rejects stale fingerprint, and rejects unknown milestone" {
  let addr = "https://github.com/acme/billing/milestone/7"
  let report = sample_planning_report([])
  let preview : @app.MilestoneMappingPreview = {
    file: "kb/plans/self-corrections.md",
    fingerprint: "sha256-abc123",
    before: [],
    after: ["maps_to: [\"\{addr}\"]"],
    added: [
      {
        address: addr,
        platform: Some("GitHub milestone"),
        check: Found(title="Q1 Billing Fixes", state=Open),
      },
    ],
  }
  let next_preview : @app.MilestoneMappingPreview = {
    ..preview,
    fingerprint: "sha256-def456",
  }
  let (fake, h) = planning_host((name, req) => {
    match name {
      "list_planning" =>
        Some(Ok(@app.WorkspacePlanning::Available(report).to_json()))
      "preview_milestone_mapping" =>
        Some(Ok(@app.MilestoneMapping::Ready(preview).to_json()))
      "save_milestone_mapping" =>
        match req {
          { "expected_fingerprint": String("sha256-abc123"), .. } =>
            Some(Ok(@app.MilestoneMappingSaved::Saved(preview.file).to_json()))
          _ =>
            Some(
              Ok(
                @app.MilestoneMappingSaved::NotSaved(Ready(next_preview)).to_json(),
              ),
            )
        }
      _ => None
    }
  })

  // Preview only: no save called, complete command printed.
  let look = @command.execute(["planning", "map", "self-corrections", addr], h)
  assert_eq(look.exit.to_int(), 0)
  let look_text = stdout(look).join("\n")
  assert_true(look_text.contains("kb/plans/self-corrections.md"))
  assert_true(look_text.contains("maps_to:"))
  assert_true(look_text.contains("Q1 Billing Fixes"))
  assert_true(
    look_text.contains(
      "mission-control planning map self-corrections \{addr} --expected-fingerprint sha256-abc123",
    ),
  )
  assert_false(
    fake.calls.iter().any(call => call.has_prefix("save_milestone_mapping ")),
  )

  let literal = "https://tracker.example/$version?a=1&b=2"
  let quoted = @command.execute(
    ["planning", "map", "self-corrections", literal],
    h,
  )
  assert_true(
    stdout(quoted).join("\n").contains("'\{literal}' --expected-fingerprint"),
  )
  // Confirm with matching fingerprint: saves.
  let save = @command.execute(
    [
      "planning", "map", "self-corrections", addr, "--expected-fingerprint", "sha256-abc123",
    ],
    h,
  )
  assert_eq(save.exit.to_int(), 0)
  assert_true(
    stdout(save).join("\n").contains("Updated kb/plans/self-corrections.md"),
  )

  // Confirm with stale fingerprint: fails and prints new preview.
  let stale = @command.execute(
    [
      "planning", "map", "self-corrections", addr, "--expected-fingerprint", "sha256-old",
    ],
    h,
  )
  assert_eq(stale.exit.to_int(), 1)
  assert_true(stdout(stale).join("\n").contains("sha256-def456"))
  assert_true(
    stderr(stale).join("\n").contains("document changed after the preview"),
  )

  // Unknown milestone: names existing milestones and exits with usage error 2.
  let unknown = @command.execute(["planning", "map", "missing-ms", addr], h)
  assert_eq(unknown.exit.to_int(), 2)
  assert_true(stderr(unknown).join("\n").contains("self-corrections"))
}

///|
async test "planning counterparts prints open choices and names --from when no GitHub repo" {
  let (_, h_ok) = planning_host((name, _) => {
    match name {
      "list_counterpart_choices" =>
        Some(
          Ok(
            @app.CounterpartChoices::Platforms([
              {
                platform: "GitHub milestone",
                offer: Offered(
                  place="acme/billing",
                  choices=[
                    {
                      address: "https://github.com/acme/billing/milestone/7",
                      title: "Q1 Billing Fixes",
                      due: Some("2027-02-28"),
                    },
                  ],
                  more=false,
                ),
              },
            ]).to_json(),
          ),
        )
      _ => None
    }
  })
  let ok_out = @command.execute(["planning", "counterparts"], h_ok)
  assert_eq(ok_out.exit.to_int(), 0)
  let ok_text = stdout(ok_out).join("\n")
  assert_true(ok_text.contains("GitHub milestone (acme/billing)"))
  assert_true(ok_text.contains("https://github.com/acme/billing/milestone/7"))
  assert_true(ok_text.contains("Q1 Billing Fixes"))
  assert_true(ok_text.contains("2027-02-28"))

  let (_, h_none) = planning_host((name, _) => {
    match name {
      "list_counterpart_choices" =>
        Some(
          Ok(
            @app.CounterpartChoices::Platforms([
              {
                platform: "GitHub milestone",
                offer: NotOffered(
                  "The project has no remote `origin` on GitHub. Give the repository as `<owner>/<name>`.",
                ),
              },
            ]).to_json(),
          ),
        )
      _ => None
    }
  })
  let none_out = @command.execute(["planning", "counterparts"], h_none)
  assert_eq(none_out.exit.to_int(), 0)
  let none_text = stdout(none_out).join("\n")
  assert_true(none_text.contains("no remote `origin` on GitHub"))
  assert_true(none_text.contains("--from"))
}
