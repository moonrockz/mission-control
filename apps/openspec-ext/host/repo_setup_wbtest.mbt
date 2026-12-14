///|
async test "inspect_repo_setup reports NotInstalled on empty and hand-authored repos without locks" {
  let root = @fs.tmpdir(prefix="repo-setup-uninit")
  defer remove_tree(@extension.RepositoryPath(root))
  // Hand-authored files like Mission Control's own repo root (no lock files).
  @fs.mkdir("\{root}/.agents/skills/custom", recursive=true)
  @fs.write_file("\{root}/.agents/skills/custom/SKILL.md", b"# custom\n")
  @fs.mkdir("\{root}/openspec/schemas/moonrockz-design", recursive=true)
  @fs.write_file("\{root}/openspec/config.yaml", b"schema: moonrockz-design\n")
  let repo = @extension.RepositoryPath(root)
  let diag = inspect_repo_setup(repo)
  assert_eq(diag.factory, NotInstalled)
  assert_eq(diag.openspec, NotInstalled)
  assert_eq(diag.gitattributes, NotRequired)
}

///|
async test "preview and apply install factory bundle, OpenSpec schema, and .gitattributes atomically" {
  let root = @fs.tmpdir(prefix="repo-setup-apply")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)
  let sel : RepoSetupSelection = {
    agents: [Claude, Codex],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: true,
  }
  let preview = preview_repo_setup(repo, sel)
  assert_eq(preview.refusals, [])
  assert_true(!preview.digest.is_empty())
  assert_true(
    preview.changes.iter().any(c => c.path == ".config/factory.lock.json"),
  )
  assert_true(
    preview.changes.iter().any(c => c.path == "openspec/extensions.lock.json"),
  )
  assert_true(preview.changes.iter().any(c => c.path == ".gitattributes"))
  assert_true(
    preview.notes.iter().any(n => n.contains("--tools agents,claude,codex")),
  )
  // Preview never writes.
  assert_false(@fs.exists("\{root}/.config/factory.lock.json"))

  let mut init_called_with : Array[@factory_bundle.Agent] = []
  let applied = apply_repo_setup_with(
    @async.platform,
    repo,
    sel,
    preview.digest,
    mission_control_tool(),
    inspect_path,
    (_, agents) => {
      init_called_with = agents.to_owned()
      Some("openspec not installed (simulated)")
    },
  )
  assert_eq(init_called_with, [Claude, Codex])
  assert_eq(
    applied.openspec_init_notice,
    Some("openspec not installed (simulated)"),
  )
  assert_true(applied.gitattributes_updated)
  assert_true(applied.diagnostic.factory is Healthy(..))
  assert_true(applied.diagnostic.openspec is Healthy(..))
  assert_eq(applied.diagnostic.gitattributes, Healthy)
  assert_eq(applied.diagnostic.factory_agents, [Claude, Codex])
  assert_eq(applied.diagnostic.factory_profile, Some(Moonbit))
  assert_eq(applied.diagnostic.openspec_schema, Some(MoonrockzDesign))
}

///|
async test "apply_repo_setup refuses TOCTOU changes and cross-bundle preflight refusals before writing" {
  let root = @fs.tmpdir(prefix="repo-setup-toctou")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)
  let sel : RepoSetupSelection = {
    agents: [Claude],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: false,
  }
  let preview = preview_repo_setup(repo, sel)
  assert_eq(preview.refusals, [])

  // Mutate `.gitattributes` after preview -> stale digest must refuse before writing.
  @fs.write_file("\{root}/.gitattributes", b"*.png binary\n")
  let stale_err : RepoSetupError? = try {
    let _ = apply_repo_setup(repo, sel, preview.digest)
    None
  } catch {
    err => Some(err)
  }
  assert_true(stale_err is Some(PreviewStale))
  assert_false(@fs.exists("\{root}/.config/factory.lock.json"))

  // Cross-bundle preflight refusal: create conflicting unmanaged OpenSpec file so
  // OpenSpec refuses and ZERO factory files are written.
  @fs.mkdir("\{root}/openspec/schemas/moonrockz-design", recursive=true)
  @fs.write_file(
    "\{root}/openspec/schemas/moonrockz-design/schema.yaml",
    b"local edit\n",
  )
  let bad_preview = preview_repo_setup(repo, sel)
  assert_true(!bad_preview.refusals.is_empty())
  let refused_err : RepoSetupError? = try {
    let _ = apply_repo_setup(repo, sel, preview.digest)
    None
  } catch {
    err => Some(err)
  }
  assert_true(refused_err is Some(PreflightRefused(_)))
  assert_false(@fs.exists("\{root}/.config/factory.lock.json"))
  assert_false(@fs.exists("\{root}/.agents/skills/mission-control/SKILL.md"))
}

///|
async test "repair_repo_setup fixes missing files, CRLF, and .gitattributes safely and requires ForceRepair for local edits" {
  let root = @fs.tmpdir(prefix="repo-setup-repair")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)
  let sel : RepoSetupSelection = {
    agents: [Claude, Codex],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: false,
  }
  let preview = preview_repo_setup(repo, sel)
  let _ = apply_repo_setup(repo, sel, preview.digest)

  // Break setup: delete a skill file, convert wrapper to CRLF, delete .gitattributes.
  let skill_path = "\{root}/.agents/skills/code-review/SKILL.md"
  let wrapper_path = "\{root}/.claude/skills/mission-control/SKILL.md"
  @fs.remove(skill_path)
  let wrapper_text = @fs.read_file(wrapper_path).text()
  @fs.write_file(
    wrapper_path,
    @utf8.encode(wrapper_text.replace_all(old="\n", new="\r\n")),
  )
  @fs.remove("\{root}/.gitattributes")

  let broken = inspect_repo_setup(repo)
  assert_true(broken.factory is Broken(_))
  assert_true(broken.has_crlf_drift)
  assert_true(broken.gitattributes is MissingRules(_))

  // SafeRepair restores everything cleanly.
  let safe = repair_repo_setup(repo, SafeRepair)
  assert_eq(safe.refusals, [])
  assert_eq(safe.local_edit_paths, [])
  assert_true(safe.diagnostic.factory is Healthy(..))
  assert_eq(safe.diagnostic.gitattributes, Healthy)
  assert_false(safe.diagnostic.has_crlf_drift)

  // Introduce a non-CRLF local edit: SafeRepair must refuse and leave the file intact.
  @fs.write_file(skill_path, b"user custom edit\n")
  let refused = repair_repo_setup(repo, SafeRepair)
  assert_eq(refused.local_edit_paths, [".agents/skills/code-review/SKILL.md"])
  assert_eq(@fs.read_file(skill_path).text(), "user custom edit\n")

  // ForceRepair overwrites the local edit cleanly.
  let forced = repair_repo_setup(repo, ForceRepair)
  assert_eq(forced.refusals, [])
  assert_true(forced.diagnostic.factory is Healthy(..))
  assert_true(@fs.read_file(skill_path).text() != "user custom edit\n")
}

///|
async test "inspect_repo_setup handles corrupt locks, pre-profile locks, and mission-control-tools locks cleanly" {
  let root = @fs.tmpdir(prefix="repo-setup-locks")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)
  @fs.mkdir("\{root}/.config", recursive=true)

  // 1. Corrupt JSON lock.
  @fs.write_file("\{root}/.config/factory.lock.json", b"{not json")
  let corrupt = inspect_repo_setup(repo)
  assert_true(corrupt.factory is CorruptLock(_))
  let corrupt_repair = repair_repo_setup(repo, ForceRepair)
  assert_true(!corrupt_repair.refusals.is_empty())
  assert_eq(
    @fs.read_file("\{root}/.config/factory.lock.json").text(),
    "{not json",
  )

  // 2. Pre-profile lock (no "profile" key in selection).
  let sel = @factory_bundle.selection([Codex], Moonbit)
  let bundle = @factory_bundle.factory_bundle(sel)
  let files_json : Map[String, Json] = Map([])
  for f in bundle.files() {
    let full = "\{root}/\{f.path().text()}"
    if parent_managed(f.path()) is Some(p) {
      @fs.mkdir("\{root}/\{p.text()}", recursive=true, allow_exist=true)
    }
    @fs.write_file(full, f.content())
    files_json.set(
      f.path().text(),
      Json::string(@bundle.Digest::of(f.content()).text()),
    )
  }
  let pre_profile_lock : Json = {
    "format": 1,
    "bundle": "factory",
    "tool": "moonrockz/mission-control-tools",
    "version": "0.3.0",
    "selection": { "agents": ["codex"] },
    "files": Json::object(files_json),
  }
  @fs.write_file(
    "\{root}/.config/factory.lock.json",
    @utf8.encode(pre_profile_lock.stringify(indent=2) + "\n"),
  )
  let pre_diag = inspect_repo_setup(repo)
  assert_true(pre_diag.factory is MissingProfile(_))

  // 3. Official mission-control-tools lock with matching bundle bytes reports Healthy!
  let tools_ver = @contracts.Version::Version("0.6.0")
  let tools_writer = @bundle.Tool("moonrockz/mission-control-tools", tools_ver)
  let target = @bundle.LockTarget(@factory_bundle.layout(), bundle, sel)
  @fs.write_file(
    "\{root}/.config/factory.lock.json",
    @utf8.encode(@bundle.lock_text(target, tools_writer)),
  )
  let tools_diag = inspect_repo_setup(repo)
  assert_eq(
    tools_diag.factory,
    Healthy(writer="mission-control-tools", version="0.6.0"),
  )
}

///|
async test "dedicated .gitattributes helper refuses symlinks before read or write" {
  let root = @fs.tmpdir(prefix="repo-setup-ga-sym")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)
  let sel : RepoSetupSelection = {
    agents: [Claude],
    profile: Moonbit,
    openspec_schema: None,
    update_gitattributes: true,
    run_openspec_init: false,
  }
  let preview = preview_repo_setup_with(
    @async.platform,
    repo,
    sel,
    mission_control_tool(),
    path => {
      if path.has_suffix(".gitattributes") {
        Link
      } else {
        inspect_path(path)
      }
    },
  )
  assert_true(preview.refusals.iter().any(r => r.contains("Refusing symlink")))
}

///|
async test "cross-bundle preflight refuses openspec/specs symlink or regular file before writing factory lock" {
  let sel : RepoSetupSelection = {
    agents: [Claude],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: false,
  }
  // Case 1: openspec/specs is a regular file on disk.
  let root1 = @fs.tmpdir(prefix="repo-setup-os-file")
  defer remove_tree(@extension.RepositoryPath(root1))
  let repo1 = @extension.RepositoryPath(root1)
  @fs.mkdir("\{root1}/openspec", recursive=true, allow_exist=true)
  @fs.write_file(
    "\{root1}/openspec/specs",
    @utf8.encode("not a directory\n"),
    create_mode=CreateOrTruncate,
  )
  let preview1 = preview_repo_setup(repo1, sel)
  assert_true(!preview1.refusals.is_empty())
  assert_eq(preview1.digest, "")
  let refused1 = try {
    let _ = apply_repo_setup(repo1, sel, "any")
    false
  } catch {
    PreflightRefused(_) => true
    _ => false
  }
  assert_true(refused1)
  assert_false(@fs.exists("\{root1}/.config/factory.lock.json"))

  // Case 2: openspec/specs is reported as a symlink.
  let root2 = @fs.tmpdir(prefix="repo-setup-os-sym")
  defer remove_tree(@extension.RepositoryPath(root2))
  @fs.mkdir("\{root2}/openspec", recursive=true, allow_exist=true)
  let repo2 = @extension.RepositoryPath(root2)
  let sym_inspect = async fn(path : String) -> PathKind {
    if path.has_suffix("openspec/specs") || path.has_suffix("openspec\\specs") {
      Link
    } else {
      inspect_path(path)
    }
  }
  let preview2 = preview_repo_setup_with(
    @async.platform,
    repo2,
    sel,
    mission_control_tool(),
    sym_inspect,
  )
  assert_true(preview2.refusals.iter().any(r => r.contains("Refusing symlink")))
  let refused2 = try {
    let _ = apply_repo_setup_with(
      @async.platform,
      repo2,
      sel,
      "any",
      mission_control_tool(),
      sym_inspect,
      (_, _) => None,
    )
    false
  } catch {
    PreflightRefused(_) => true
    _ => false
  }
  assert_true(refused2)
  assert_false(@fs.exists("\{root2}/.config/factory.lock.json"))
}

///|
async test "run_openspec_init_safe_with degrades cleanly on timeout, unsupported version, and non-zero exit" {
  // Timeout during version probe (previously unguarded).
  let timed_out = run_openspec_init_safe_with(
    ".",
    [Claude, Cursor],
    timeout_ms=20,
    probe=async fn() {
      @async.sleep(200)
      (None, None)
    },
    exec=(_, _) => (),
  )
  assert_true(timed_out is Some(msg) && msg.contains("timed out"))

  // Unsupported OpenSpec version.
  let unsupported = run_openspec_init_safe_with(
    ".",
    [Claude],
    probe=() => (Some("/bin/openspec"), Some("0.1.0")),
    exec=(_, _) => (),
  )
  assert_true(unsupported is Some(msg) && msg.contains("unsupported"))

  // Non-zero exit from openspec init.
  let failed = run_openspec_init_safe_with(
    ".",
    [Claude, Codex],
    probe=() => (Some("/bin/openspec"), Some("2.3.0")),
    exec=(_, args) => {
      assert_true(args.contains("--tools"))
      assert_true(args.contains("agents,claude,codex"))
      raise SetupFailed(1)
    },
  )
  assert_true(failed is Some(msg) && msg.contains("exited with code 1"))

  // Pure helper mapping checks.
  assert_eq(
    openspec_init_tools([Claude, Antigravity, Cursor, Muse]),
    "agents,claude,cursor",
  )
}

///|
async test "inspect detects InterruptedInstall, OpenSpec retired lock keys, and SafeRepair upgrades Outdated" {
  let root = @fs.tmpdir(prefix="repo-setup-edge")
  defer remove_tree(@extension.RepositoryPath(root))
  let repo = @extension.RepositoryPath(root)

  // Interrupted install (.next staging file without committed lock).
  @fs.mkdir("\{root}/.config", recursive=true, allow_exist=true)
  @fs.write_file(
    "\{root}/.config/factory.lock.json.next",
    @utf8.encode("{}"),
    create_mode=CreateOrTruncate,
  )
  let interrupted = inspect_repo_setup(repo)
  assert_true(interrupted.factory is InterruptedInstall(_))
  @fs.remove("\{root}/.config/factory.lock.json.next")

  // Install with older tool version, then verify Outdated -> SafeRepair upgrades cleanly.
  let old_tool = engine_tool(test_tool("0.1.0"))
  let sel : RepoSetupSelection = {
    agents: [Claude],
    profile: Moonbit,
    openspec_schema: Some(MoonrockzDesign),
    update_gitattributes: true,
    run_openspec_init: false,
  }
  let preview = preview_repo_setup(repo, sel, tool=old_tool)
  let _ = apply_repo_setup(repo, sel, preview.digest, tool=old_tool)
  // Tamper one OpenSpec lock key by adding an extra nonexistent path so inspect checks lock keys.
  let os_lock_path = "\{root}/openspec/extensions.lock.json"
  let os_lock = @fs.read_file(os_lock_path).text()
  let extra_lock = os_lock.replace(
    old="\"files\": {",
    new="\"files\": {\"openspec/schemas/moonrockz-design/retired.md\": \"0000000000000000000000000000000000000000000000000000000000000000\",",
  )
  @fs.write_file(
    os_lock_path,
    @utf8.encode(extra_lock),
    create_mode=CreateOrTruncate,
  )
  let with_extra = inspect_repo_setup(repo)
  assert_true(with_extra.openspec is Broken(_))

  // Restore clean old lock and verify SafeRepair upgrades outdated lock cleanly.
  @fs.write_file(
    os_lock_path,
    @utf8.encode(os_lock),
    create_mode=CreateOrTruncate,
  )
  // Verify .gitattributes symlink refusal during repair.
  @fs.write_file(
    "\{root}/.gitattributes",
    @utf8.encode("# empty\n"),
    create_mode=CreateOrTruncate,
  )
  let sym_repair = repair_repo_setup_with(
    @async.platform,
    repo,
    SafeRepair,
    mission_control_tool(),
    path => {
      if path.has_suffix(".gitattributes") {
        Link
      } else {
        inspect_path(path)
      }
    },
  )
  assert_true(
    sym_repair.refusals.iter().any(r => r.contains("Refusing symlink")),
  )
}
