///|
fn doctor_status_label(status : @output.DoctorCheckStatus) -> String {
  match status {
    Pass => "PASS"
    Warn => "WARN"
    Fail => "FAIL"
  }
}

///|
fn format_doctor_check_line(check : @output.DoctorCheckRecord) -> String {
  let tag = doctor_status_label(check.status)
  match check.remediation {
    Some(fix) =>
      "[\{tag}] \{check.category}/\{check.id}: \{check.summary} (fix: \{fix})"
    None => "[\{tag}] \{check.category}/\{check.id}: \{check.summary}"
  }
}

///|
/// `doctor`: inspects host environment, configuration layers, workspace mount
/// policy, and workspace readiness without mutating external host state.
async fn doctor_run(host : Host, request : @request.DoctorRequest) -> Outcome {
  let out = Writer::new(request.format)
  let place = host.search_place()
  let checks : Array[@output.DoctorCheckRecord] = []

  // 1. Environment check: platform + working folder.
  let platform_label = match host.platform {
    Some(MacOs) => "macOS"
    Some(Linux) => "Linux"
    Some(Windows) => "Windows"
    None => "unknown"
  }
  if host.working_dir.trim().is_empty() {
    checks.push({
      id: "working-directory",
      category: "environment",
      status: Fail,
      summary: "Working directory is empty.",
      remediation: Some("Run mission-control from a valid directory."),
    })
  } else {
    checks.push({
      id: "working-directory",
      category: "environment",
      status: Pass,
      summary: "Host platform \{platform_label}, working directory \{host.working_dir}.",
      remediation: None,
    })
  }

  // 2. Configuration layers check.
  let config_ok : Result[Unit, @config.ConfigError] = try {
    let _ = load_config(host)
    Ok(())
  } catch {
    err => Err(err)
  }
  match config_ok {
    Err(err) =>
      checks.push({
        id: "config-parse",
        category: "config",
        status: Fail,
        summary: "Configuration failed to load: \{err.message()}",
        remediation: Some(
          "Fix syntax or value errors in mission-control.toml and re-run `mission-control config show`.",
        ),
      })
    Ok(_) => {
      let app_res : Result[@settings.AppConfig, @config.ConfigError] = Ok(
        @settings.AppConfig::load(host.config_files, place),
      ) catch {
        err => Err(err)
      }
      match app_res {
        Err(err) =>
          checks.push({
            id: "app-config",
            category: "config",
            status: Fail,
            summary: "App configuration error: \{err.message()}",
            remediation: Some(
              "Inspect host app settings with `mission-control config show`.",
            ),
          })
        Ok(app_cfg) => {
          let (app_errors, app_warnings) = app_cfg.problems()
          if !app_errors.is_empty() {
            let text = app_errors
              .iter()
              .map(e => place.format_problem(e))
              .join("; ")
            checks.push({
              id: "app-config",
              category: "config",
              status: Fail,
              summary: "App settings have errors: \{text}",
              remediation: Some(
                "Correct invalid keys in host mission-control.toml.",
              ),
            })
          } else if !app_warnings.is_empty() {
            let text = app_warnings
              .iter()
              .map(w => place.format_problem(w))
              .join("; ")
            checks.push({
              id: "app-config",
              category: "config",
              status: Warn,
              summary: "App settings reported warnings: \{text}",
              remediation: Some(
                "Review ignored app settings with `mission-control config show`.",
              ),
            })
          } else {
            checks.push({
              id: "config-layers",
              category: "config",
              status: Pass,
              summary: "Merged configuration layers parsed cleanly.",
              remediation: None,
            })
          }
        }
      }
    }
  }

  // 3. Workspace mounts policy check.
  let mounts = @settings.WorkspaceMountsConfig::load(host.config_files, place)
  let (mount_errors, mount_warnings) = mounts.problems()
  if !mount_errors.is_empty() {
    let text = mount_errors.iter().map(e => place.format_problem(e)).join("; ")
    checks.push({
      id: "workspace-mounts",
      category: "mounts",
      status: Fail,
      summary: "Workspace mounts have errors: \{text}",
      remediation: Some(
        "Review [workspace.mounts.*] definitions and trust tier rules.",
      ),
    })
  } else if !mount_warnings.is_empty() {
    let text = mount_warnings
      .iter()
      .map(w => place.format_problem(w))
      .join("; ")
    checks.push({
      id: "workspace-mounts",
      category: "mounts",
      status: Warn,
      summary: "Workspace mounts reported warnings: \{text}",
      remediation: Some(
        "Run `mission-control workspace sources` to inspect mount status.",
      ),
    })
  } else {
    checks.push({
      id: "workspace-mounts",
      category: "mounts",
      status: Pass,
      summary: "Workspace mount configuration is valid (\{mounts.settings().length()} entry setting(s)).",
      remediation: None,
    })
  }

  // 4. Agents trust-tiered configuration check (`agents.config`).
  let agents_cfg = @settings.load_agents_config(host.config_files, place)
  let agent_cfg_errors = agents_cfg.errors()
  let agent_cfg_warnings = agents_cfg.warnings()
  if !agent_cfg_errors.is_empty() || !agents_cfg.problems.is_empty() {
    let parts : Array[String] = []
    for err in agent_cfg_errors {
      parts.push("\{err.key}: \{err.message}")
    }
    for prob in agents_cfg.problems {
      parts.push(@debug.to_string(prob))
    }
    let joined = parts.join("; ")
    checks.push({
      id: "agents.config",
      category: "agents",
      status: Fail,
      summary: "Trusted [agents] configuration has errors: \{joined}",
      remediation: Some(
        "Fix invalid [agents] keys in system or user mission-control.toml.",
      ),
    })
  } else if !agent_cfg_warnings.is_empty() {
    let parts : Array[String] = []
    for w in agent_cfg_warnings {
      parts.push("\{w.key}: \{w.message}")
    }
    let joined = parts.join("; ")
    checks.push({
      id: "agents.config",
      category: "agents",
      status: Warn,
      summary: "Agent configuration reported warnings: \{joined}",
      remediation: Some(
        "Move privileged [agents] settings to user or system configuration.",
      ),
    })
  } else {
    checks.push({
      id: "agents.config",
      category: "agents",
      status: Pass,
      summary: "Trusted [agents] configuration is valid (scope: \{agents_cfg.trusted.session_scope.wire_name()}).",
      remediation: None,
    })
  }

  // 5. Built-in CLI agent provider availability check (`agents.providers`).
  let providers = host.launcher.probe_agent_providers(agents_cfg)
  let available_names : Array[String] = []
  let unusable_details : Array[String] = []
  let mut enabled_count = 0
  let mut disabled_count = 0
  for p in providers {
    match p.availability {
      Available(version~) => {
        enabled_count += 1
        available_names.push("\{p.id} (\{version})")
      }
      Disabled => disabled_count += 1
      NotFound => enabled_count += 1
      Unusable(reason~) => {
        enabled_count += 1
        unusable_details.push("\{p.id}: \{reason}")
      }
    }
  }
  if !available_names.is_empty() {
    let names_joined = available_names.join(", ")
    checks.push({
      id: "agents.providers",
      category: "agents",
      status: Pass,
      summary: "Available CLI agent provider(s): \{names_joined}.",
      remediation: None,
    })
  } else if enabled_count == 0 && disabled_count > 0 {
    checks.push({
      id: "agents.providers",
      category: "agents",
      status: Pass,
      summary: "All CLI agent providers are explicitly disabled in trusted configuration.",
      remediation: None,
    })
  } else {
    let detail = if !unusable_details.is_empty() {
      let reasons = unusable_details.join("; ")
      " (\{reasons})"
    } else {
      ""
    }
    checks.push({
      id: "agents.providers",
      category: "agents",
      status: Warn,
      summary: "No compatible CLI agent providers (claude or codex) are available\{detail}.",
      remediation: Some(
        "Install a supported Claude Code or Codex CLI on PATH, or disable providers in trusted [agents.providers.<id>] configuration.",
      ),
    })
  }

  // 6. Repair mode reporting when `--fix` is requested.
  if request.fix {
    let has_failures = checks.iter().any(c => c.status is Fail)
    if has_failures {
      checks.push({
        id: "auto-fix",
        category: "repair",
        status: Warn,
        summary: "No automatic repair is available for the reported configuration errors; manual edits are required.",
        remediation: Some(
          "Fix the failing configuration files reported above and re-run `mission-control doctor`.",
        ),
      })
    } else {
      checks.push({
        id: "auto-fix",
        category: "repair",
        status: Pass,
        summary: "No automatic repairs were needed; all diagnostic checks are healthy.",
        remediation: None,
      })
    }
  }

  let mut passed = 0
  let mut warned = 0
  let mut failed = 0
  for check in checks {
    match check.status {
      Pass => passed += 1
      Warn => warned += 1
      Fail => failed += 1
    }
    out.record(DoctorCheck(check), format_doctor_check_line(check))
  }
  let ok = failed == 0
  let summary_rec : @output.DoctorSummaryRecord = {
    passed: @output.Count::Count(passed) catch {
      _ => abort("passed count is non-negative")
    },
    warned: @output.Count::Count(warned) catch {
      _ => abort("warned count is non-negative")
    },
    failed: @output.Count::Count(failed) catch {
      _ => abort("failed count is non-negative")
    },
    ok,
  }
  out.record(
    DoctorSummary(summary_rec),
    "Doctor summary: \{passed} passed, \{warned} warned, \{failed} failed.",
  )
  out.done(if ok { ExitCode::success() } else { ExitCode::failure() })
}
