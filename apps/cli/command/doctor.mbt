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
fn repo_bundle_check(
  id : String,
  label : String,
  state : RepoBundleCheckState,
  uninitialized_summary~ : String,
) -> @output.DoctorCheckRecord {
  match state {
    NotInstalled =>
      {
        id,
        category: "setup",
        status: Pass,
        summary: uninitialized_summary,
        remediation: None,
      }
    Healthy(detail) =>
      {
        id,
        category: "setup",
        status: Pass,
        summary: "\{label} is healthy (\{detail}).",
        remediation: None,
      }
    Outdated(detail) =>
      {
        id,
        category: "setup",
        status: Warn,
        summary: "\{label} snapshot is intact but outdated (\{detail}).",
        remediation: Some(
          "Run `mission-control doctor --fix` to update managed files to this binary's bundle.",
        ),
      }
    MissingProfile(msg) =>
      {
        id,
        category: "setup",
        status: Warn,
        summary: msg,
        remediation: Some(
          "Run `mission-control setup` or `mission-control-tools factory install --profile <profile>`.",
        ),
      }
    InterruptedInstall(msg) =>
      {
        id,
        category: "setup",
        status: Fail,
        summary: msg,
        remediation: Some(
          "Re-run `mission-control setup` or remove the leftover staging file.",
        ),
      }
    CorruptLock(msg) =>
      {
        id,
        category: "setup",
        status: Fail,
        summary: msg,
        remediation: Some(
          "Restore the lock file from version control or re-run `mission-control setup`.",
        ),
      }
    Broken(problems) => {
      let joined = problems.iter().join("; ")
      {
        id,
        category: "setup",
        status: Fail,
        summary: "\{label} has broken setup: \{joined}",
        remediation: Some(
          "Run `mission-control doctor --fix` (add `--force` to overwrite locally edited managed files).",
        ),
      }
    }
    SymlinkBlocked(msg) =>
      {
        id,
        category: "setup",
        status: Fail,
        summary: msg,
        remediation: Some(
          "Replace the symlinked path with a regular file or directory.",
        ),
      }
  }
}

///|
fn repo_gitattributes_check(
  state : RepoGitattributesState,
  has_crlf_drift : Bool,
) -> @output.DoctorCheckRecord {
  match state {
    NotRequired =>
      {
        id: "setup.gitattributes",
        category: "setup",
        status: Pass,
        summary: "No managed bundle LF rules required in .gitattributes.",
        remediation: None,
      }
    Healthy =>
      {
        id: "setup.gitattributes",
        category: "setup",
        status: Pass,
        summary: ".gitattributes covers LF line endings for all installed managed paths.",
        remediation: None,
      }
    MissingRules(lines) => {
      let joined = lines.iter().join("; ")
      {
        id: "setup.gitattributes",
        category: "setup",
        status: if has_crlf_drift {
          Fail
        } else {
          Warn
        },
        summary: ".gitattributes is missing LF rules for managed paths: \{joined}",
        remediation: Some(
          "Run `mission-control doctor --fix` to append the missing LF rules to .gitattributes.",
        ),
      }
    }
    SymlinkBlocked(msg) =>
      {
        id: "setup.gitattributes",
        category: "setup",
        status: Fail,
        summary: msg,
        remediation: Some(
          "Replace symlinked .gitattributes with a regular file.",
        ),
      }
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

  // 6. Managed repository setup checks (skills/factory, OpenSpec, .gitattributes)
  //    and optional `--fix [--force]` repair.
  let has_host_failures = checks.iter().any(c => c.status is Fail)
  let (repo_snapshot, repair_outcome) : (
    RepoSetupSnapshot,
    RepoSetupRepairOutcome?,
  ) = if host.working_dir.trim().is_empty() {
    (RepoSetupSnapshot::uninitialized(), None)
  } else {
    match request.mode {
      Check => (host.repo_setup.inspect_repo(host.working_dir), None)
      FixSafe => {
        let outcome = host.repo_setup.repair_repo(host.working_dir, Safe)
        (outcome.after, Some(outcome))
      }
      FixForce => {
        let outcome = host.repo_setup.repair_repo(host.working_dir, Force)
        (outcome.after, Some(outcome))
      }
    }
  }

  checks.push(
    repo_bundle_check(
      "setup.factory",
      "Factory bundle",
      repo_snapshot.factory,
      uninitialized_summary="No managed factory bundle lock found (run `mission-control setup` to add skills and software factory tooling).",
    ),
  )
  checks.push(
    repo_bundle_check(
      "setup.openspec",
      "OpenSpec schema",
      repo_snapshot.openspec,
      uninitialized_summary="No managed OpenSpec schema lock found.",
    ),
  )
  checks.push(
    repo_gitattributes_check(
      repo_snapshot.gitattributes,
      repo_snapshot.has_crlf_drift,
    ),
  )

  // 7. Repair mode reporting when `--fix` is requested.
  if !(request.mode is Check) {
    match repair_outcome {
      Some(outcome) if !outcome.refusals.is_empty() => {
        let joined = outcome.refusals.iter().join("; ")
        let rem = if !outcome.local_edit_paths.is_empty() {
          "Move locally edited managed files aside or re-run `mission-control doctor --fix --force`."
        } else {
          "Restore corrupt locks from version control or re-run `mission-control setup`."
        }
        checks.push({
          id: "auto-fix",
          category: "repair",
          status: Fail,
          summary: "Automatic repair could not complete: \{joined}",
          remediation: Some(rem),
        })
      }
      Some(outcome) if !outcome.repaired_actions.is_empty() => {
        let joined = outcome.repaired_actions.iter().join("; ")
        if has_host_failures {
          checks.push({
            id: "auto-fix",
            category: "repair",
            status: Warn,
            summary: "Applied setup repairs (\{joined}), but host configuration errors require manual edits.",
            remediation: Some(
              "Fix the failing configuration files reported above and re-run `mission-control doctor`.",
            ),
          })
        } else {
          checks.push({
            id: "auto-fix",
            category: "repair",
            status: Pass,
            summary: "Applied automatic setup repairs: \{joined}.",
            remediation: None,
          })
        }
      }
      _ =>
        if has_host_failures {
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
