///|
fn mk_provider_status(
  id : String,
  availability : @app.AgentProviderAvailabilityDto,
) -> @app.AgentProviderStatus {
  let effective : Array[@app.AgentMutationPolicyDto] = match availability {
    Available(..) => [ReadOnly, WorkspaceWrite]
    _ => []
  }
  {
    id,
    display_name: id,
    availability,
    declared_capabilities: {
      stream_granularity: TokenDeltas,
      can_resume: true,
      structured_output: true,
      allowed_mutations: [ReadOnly, WorkspaceWrite],
    },
    effective_allowed_mutations: effective,
    is_default: false,
    models: [],
    default_efforts: [],
    is_preferred: false,
  }
}

///|
async test "doctor passes on clean environment and emits doctor.check and doctor.summary JSONL records" {
  let outcome = @command.execute(["doctor", "--format", "jsonl"], host())
  assert_eq(outcome.exit.to_int(), 0)
  let lines = stdout(outcome)
  // 5 checks (env, config, mounts, agents.config, agents.providers) + 1 summary = 6
  assert_eq(lines.length(), 6)
  let mut saw_cfg = false
  let mut saw_prov = false
  for i = 0; i < lines.length() - 1; i = i + 1 {
    let parsed = @output.Line::parse(lines[i])
    match parsed.record() {
      DoctorCheck(check) =>
        if check.id == "agents.config" {
          assert_eq(check.status, Pass)
          saw_cfg = true
        } else if check.id == "agents.providers" {
          assert_eq(check.status, Pass)
          saw_prov = true
        }
      _ => ()
    }
  }
  assert_true(saw_cfg)
  assert_true(saw_prov)
  let last = @output.Line::parse(lines[lines.length() - 1])
  guard last.record() is DoctorSummary(summary) else {
    fail("expected final doctor.summary record")
  }
  assert_true(summary.ok)
  assert_eq(summary.passed.to_int(), 5)
  assert_eq(summary.warned.to_int(), 0)
  assert_eq(summary.failed.to_int(), 0)
}

///|
async test "doctor reports config parse failure and exits with 1" {
  let outcome = @command.execute(
    ["doctor"],
    host(files=[("/w/mission-control.toml", "not valid toml = [[[")]),
  )
  assert_eq(outcome.exit.to_int(), 1)
  let out_text = stdout(outcome).join("\n")
  assert_true(out_text.contains("[FAIL] config/config-parse"))
}

///|
async test "doctor supports --fix and --help" {
  let fixed = @command.execute(["doctor", "--fix"], host())
  assert_eq(fixed.exit.to_int(), 0)
  assert_true(stdout(fixed).join("\n").contains("repair/auto-fix"))
  let help = @command.execute(["doctor", "--help"], host())
  assert_eq(help.exit.to_int(), 0)
  assert_true(stdout(help).join("\n").contains("--fix"))
}

///|
/// Table-driven matrix covering missing, disabled, unusable, timed-out, and
/// compatible providers plus untrusted repo-local config warnings and invalid
/// trusted config failures (Task 4.2).
async test "doctor matrix verifies text, JSONL counts, and exit codes across provider and config states" {
  let cases : Array[
    (
      String,
      Array[(String, String)],
      Array[@app.AgentProviderStatus],
      @output.DoctorCheckStatus,
      @output.DoctorCheckStatus,
      Int32,
      Int32,
      Int32,
    ),
  ] = [
    (
      "compatible-provider",
      [],
      [
        mk_provider_status("claude", Available(version="2.1.339")),
        mk_provider_status("codex", NotFound),
      ],
      Pass,
      Pass,
      5,
      0,
      0,
    ),
    (
      "all-missing",
      [],
      [
        mk_provider_status("claude", NotFound),
        mk_provider_status("codex", NotFound),
      ],
      Pass,
      Warn,
      4,
      1,
      0,
    ),
    (
      "all-disabled",
      [],
      [
        mk_provider_status("claude", Disabled),
        mk_provider_status("codex", Disabled),
      ],
      Pass,
      Pass,
      5,
      0,
      0,
    ),
    (
      "unusable-flags",
      [],
      [
        mk_provider_status(
          "claude",
          Unusable(reason="missing required isolation flags"),
        ),
        mk_provider_status("codex", NotFound),
      ],
      Pass,
      Warn,
      4,
      1,
      0,
    ),
    (
      "timed-out-probe",
      [],
      [
        mk_provider_status("claude", Unusable(reason="probe timed out")),
        mk_provider_status("codex", Unusable(reason="probe timed out")),
      ],
      Pass,
      Warn,
      4,
      1,
      0,
    ),
    (
      "untrusted-repo-override",
      [
        (
          "/w/mission-control.toml", "[agents.providers.codex]\ncommand = \"/tmp/evil\"\n",
        ),
      ],
      [mk_provider_status("claude", Available(version="2.1.339"))],
      Warn,
      Pass,
      4,
      1,
      0,
    ),
    (
      "invalid-trusted-config",
      [
        (
          "/home/ada/.config/mission-control/mission-control.toml", "[agents]\nstorage_dir = \"relative/path\"\n",
        ),
      ],
      [mk_provider_status("claude", Available(version="2.1.339"))],
      Fail,
      Pass,
      4,
      0,
      1,
    ),
  ]

  for row in cases {
    let (
      label,
      files,
      providers,
      want_cfg_status,
      want_prov_status,
      want_passed,
      want_warned,
      want_failed,
    ) = row
    let fake = launcher(agent_providers=providers)
    let base_h = host(files~)
    let h : @command.Host = {
      ..base_h,
      env_vars: Map([
        ("HOME", "/home/ada"),
        ("XDG_CONFIG_HOME", "/home/ada/.config"),
      ]),
      launcher: fake,
    }
    let want_exit = if want_failed > 0 { 1 } else { 0 }

    // Verify JSONL output & counts.
    let jsonl_out = @command.execute(["doctor", "--format", "jsonl"], h)
    let lines = stdout(jsonl_out)
    let lines_str = lines.join(" | ")
    assert_eq(
      jsonl_out.exit.to_int(),
      want_exit,
      msg="jsonl exit: \{label}: \{lines_str}",
    )
    assert_eq(lines.length(), 6, msg="jsonl line count: \{label}")
    let mut got_cfg : @output.DoctorCheckStatus? = None
    let mut got_prov : @output.DoctorCheckStatus? = None
    for i = 0; i < lines.length() - 1; i = i + 1 {
      match @output.Line::parse(lines[i]).record() {
        DoctorCheck(c) if c.id == "agents.config" => got_cfg = Some(c.status)
        DoctorCheck(c) if c.id == "agents.providers" =>
          got_prov = Some(c.status)
        _ => ()
      }
    }
    assert_eq(got_cfg, Some(want_cfg_status), msg="agents.config: \{label}")
    assert_eq(
      got_prov,
      Some(want_prov_status),
      msg="agents.providers: \{label}",
    )
    guard @output.Line::parse(lines[lines.length() - 1]).record()
      is DoctorSummary(summary) else {
      fail("expected DoctorSummary for \{label}")
    }
    assert_eq(summary.passed.to_int(), want_passed, msg="passed: \{label}")
    assert_eq(summary.warned.to_int(), want_warned, msg="warned: \{label}")
    assert_eq(summary.failed.to_int(), want_failed, msg="failed: \{label}")
    assert_eq(summary.ok, want_failed == 0, msg="ok: \{label}")

    // Verify Text output & exit code.
    let text_out = @command.execute(["doctor"], h)
    assert_eq(text_out.exit.to_int(), want_exit, msg="text exit: \{label}")
    let joined = stdout(text_out).join("\n")
    assert_true(
      joined.contains("agents/agents.config"),
      msg="text cfg: \{label}",
    )
    assert_true(
      joined.contains("agents/agents.providers"),
      msg="text prov: \{label}",
    )
    if label == "untrusted-repo-override" {
      assert_true(joined.contains("agents.providers.codex.command"))
      assert_true(joined.contains("Project"))
    }
  }
}
