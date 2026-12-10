///|
fn[T] run_ui_inquiry(
  inquiry : @core.Inquiry[T],
  files : Map[String, String],
) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let answer : @core.FileText = match files.get(path.to_string()) {
          Some(text) => Found(text)
          None => Missing
        }
        step = resume_fn(answer)
      }
      Names(dir, resume_fn) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        let listing : @core.Listing = if entries.is_empty() {
          Missing
        } else {
          Entries(ReadOnlyArray::from_array(entries))
        }
        step = resume_fn(listing)
      }
      Look(_, resume_fn) => step = resume_fn(Missing)
      RealPath(path, resume_fn) => step = resume_fn(Resolved(path))
      Run(_, resume_fn) => step = resume_fn(NotInstalled)
    }
  }
  panic()
}

///|
test "resolve_ui_config defaults to LeftNav when no files exist" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/alice")],
  }
  let resolved = run_ui_inquiry(
    @core.resolve_ui_config(Some(ws), host_env),
    Map([]),
  )
  assert_eq(resolved.wire.nav_panel, LeftNav)
  assert_eq(resolved.wire.source_kind, Default)
  assert_eq(resolved.wire.source_origin, None)
  assert_eq(
    resolved.local_target.map(p => p.to_string()),
    Some("/work/demo/mission-control.toml"),
  )
  assert_eq(
    resolved.user_target.map(p => p.to_string()),
    Some("/home/alice/.config/mission-control/mission-control.toml"),
  )
  assert_eq(
    resolved.global_target.map(p => p.to_string()),
    Some("/etc/mission-control/mission-control.toml"),
  )
}

///|
test "resolve_ui_config honors full moon-lander-config precedence" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let base_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/alice")],
  }
  let sys_path = "/etc/mission-control/mission-control.toml"
  let user_path = "/home/alice/.config/mission-control/mission-control.toml"
  let proj_path = "/work/demo/mission-control.toml"
  let local_path = "/work/demo/mission-control.local.toml"

  // 1. Global only
  let files : Map[String, String] = Map([
    (sys_path, "[ui]\nnav_panel = \"right-secondary\"\n"),
  ])
  let r1 = run_ui_inquiry(@core.resolve_ui_config(Some(ws), base_env), files)
  assert_eq(r1.wire.nav_panel, RightSecondary)
  assert_eq(r1.wire.source_kind, GlobalFile)

  // 2. User overrides Global
  files[user_path] = "[ui]\nnav_panel = \"right-nav\"\n"
  let r2 = run_ui_inquiry(@core.resolve_ui_config(Some(ws), base_env), files)
  assert_eq(r2.wire.nav_panel, RightNav)
  assert_eq(r2.wire.source_kind, UserFile)

  // 3. Project overrides User
  files[proj_path] = "[ui]\nnav_panel = \"right-secondary\"\n"
  let r3 = run_ui_inquiry(@core.resolve_ui_config(Some(ws), base_env), files)
  assert_eq(r3.wire.nav_panel, RightSecondary)
  assert_eq(r3.wire.source_kind, ProjectFile)

  // 4. Local Project override overrides Project (and target follows the override)
  files[local_path] = "[ui]\nnav_panel = \"left-nav\"\n"
  let r4 = run_ui_inquiry(@core.resolve_ui_config(Some(ws), base_env), files)
  assert_eq(r4.wire.nav_panel, LeftNav)
  assert_eq(r4.wire.source_kind, LocalProjectFile)
  assert_eq(
    r4.local_target.map(p => p.to_string()),
    Some("/work/demo/mission-control.local.toml"),
  )

  // 5. Env var overrides Local Project
  let env_override : @core.HostEnv = {
    ..base_env,
    env_vars: [
      ("HOME", "/home/alice"),
      ("MISSION_CONTROL__UI__NAV_PANEL", "right-nav"),
    ],
  }
  let r5 = run_ui_inquiry(
    @core.resolve_ui_config(Some(ws), env_override),
    files,
  )
  assert_eq(r5.wire.nav_panel, RightNav)
  assert_eq(r5.wire.source_kind, Environment)
  assert_eq(
    r5.wire.source_origin.map(o => o.to_string()),
    Some("MISSION_CONTROL__UI__NAV_PANEL"),
  )
}

///|
test "resolve_ui_config resolves macOS and Windows target paths" {
  let mac_env : @core.HostEnv = {
    platform: MacOs,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/Users/alice")],
  }
  let mac_res = run_ui_inquiry(@core.resolve_ui_config(None, mac_env), Map([]))
  assert_eq(mac_res.local_target, None)
  assert_eq(
    mac_res.user_target.map(p => p.to_string()),
    Some(
      "/Users/alice/Library/Application Support/mission-control/mission-control.toml",
    ),
  )
  assert_eq(
    mac_res.global_target.map(p => p.to_string()),
    Some("/etc/mission-control/mission-control.toml"),
  )

  let win_env : @core.HostEnv = {
    platform: Windows,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [
      ("APPDATA", "C:\\Users\\alice\\AppData\\Roaming"),
      ("PROGRAMDATA", "C:\\ProgramData"),
    ],
  }
  let win_res = run_ui_inquiry(@core.resolve_ui_config(None, win_env), Map([]))
  assert_eq(
    win_res.user_target.map(p => p.to_string()),
    Some(
      "C:\\Users\\alice\\AppData\\Roaming\\mission-control\\mission-control.toml",
    ),
  )
  assert_eq(
    win_res.global_target.map(p => p.to_string()),
    Some("C:\\ProgramData\\mission-control\\mission-control.toml"),
  )
}

///|
test "resolve_ui_config reports invalid value and falls back cleanly" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/alice")],
  }
  let files : Map[String, String] = Map([
    (
      "/home/alice/.config/mission-control/mission-control.toml", "[ui]\nnav_panel = \"right-nav\"\n",
    ),
    ("/work/demo/mission-control.toml", "[ui]\nnav_panel = \"sideways\"\n"),
  ])
  let res = run_ui_inquiry(@core.resolve_ui_config(Some(ws), host_env), files)
  assert_eq(res.wire.nav_panel, RightNav)
  assert_eq(res.wire.source_kind, UserFile)
  assert_eq(res.wire.problems.length(), 1)
}

///|
test "upsert_ui_nav_panel_toml preserves existing sections and updates idempotently" {
  assert_eq(
    @core.upsert_ui_nav_panel_toml("", RightNav),
    "[ui]\nnav_panel = \"right-nav\"\n",
  )

  let existing = "# Team config\n[kb]\nuse = [\"./docs\"]\n"
  let appended = @core.upsert_ui_nav_panel_toml(existing, RightSecondary)
  assert_eq(
    appended, "# Team config\n[kb]\nuse = [\"./docs\"]\n\n[ui]\nnav_panel = \"right-secondary\"\n",
  )

  let updated = @core.upsert_ui_nav_panel_toml(appended, LeftNav)
  assert_eq(
    updated, "# Team config\n[kb]\nuse = [\"./docs\"]\n\n[ui]\nnav_panel = \"left-nav\"\n",
  )

  let existing_ui = "[ui]\ntheme = \"dark\"\n\n[logging]\nlevel = \"debug\"\n"
  let inserted = @core.upsert_ui_nav_panel_toml(existing_ui, RightNav)
  assert_eq(
    inserted, "[ui]\ntheme = \"dark\"\nnav_panel = \"right-nav\"\n\n[logging]\nlevel = \"debug\"\n",
  )

  // Dotted top-level key update
  let dotted = "ui.nav_panel = \"right-secondary\"\n[logging]\nlevel = \"info\"\n"
  assert_eq(
    @core.upsert_ui_nav_panel_toml(dotted, LeftNav),
    "ui.nav_panel = \"left-nav\"\n[logging]\nlevel = \"info\"\n",
  )
}

///|
test "resolve_ui_config merges [ui.panels] across layers with nav_panel fallback and invalid value recovery" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let base_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/alice")],
  }
  let sys_path = "/etc/mission-control/mission-control.toml"
  let user_path = "/home/alice/.config/mission-control/mission-control.toml"
  let proj_path = "/work/demo/mission-control.toml"
  let local_path = "/work/demo/mission-control.local.toml"

  let files : Map[String, String] = Map([
    (sys_path, "[ui.panels]\nproject = \"navigation\"\n"),
    (user_path, "[ui]\nnav_panel = \"right-secondary\"\n"),
    (
      proj_path, "[ui.panels]\ninspector = \"secondary\"\nnavigation = \"unknown\"\n",
    ),
  ])
  let r1 = run_ui_inquiry(@core.resolve_ui_config(Some(ws), base_env), files)
  // navigation falls back to User's legacy nav_panel = "right-secondary" -> Secondary;
  // inspector comes from Project -> Secondary;
  // project comes from Global -> Navigation;
  // invalid project navigation value produces 1 diagnostic problem.
  assert_eq(r1.wire.panels, {
    navigation: Secondary,
    inspector: Secondary,
    project: Navigation,
  })
  assert_eq(r1.wire.nav_panel, RightSecondary)
  assert_eq(r1.wire.problems.length(), 1)

  // Local override + env override take precedence over individual keys
  files[local_path] = "[ui.panels]\nnavigation = \"navigation\"\n"
  let env_override : @core.HostEnv = {
    ..base_env,
    env_vars: [
      ("HOME", "/home/alice"),
      ("MISSION_CONTROL__UI__PANELS__INSPECTOR", "navigation"),
    ],
  }
  let r2 = run_ui_inquiry(
    @core.resolve_ui_config(Some(ws), env_override),
    files,
  )
  assert_eq(r2.wire.panels, {
    navigation: Navigation,
    inspector: Navigation,
    project: Navigation,
  })
  assert_eq(r2.wire.source_kind, Environment)
  assert_eq(
    r2.wire.source_origin.map(o => o.to_string()),
    Some("MISSION_CONTROL__UI__PANELS__INSPECTOR"),
  )
}

///|
test "upsert_ui_panels_toml preserves unrelated sections and comments" {
  let panels : @app.PanelDockConfig = {
    navigation: Secondary,
    inspector: Secondary,
    project: Navigation,
  }
  assert_eq(
    @core.upsert_ui_panels_toml("", panels),
    "[ui.panels]\nnavigation = \"secondary\"\ninspector = \"secondary\"\nproject = \"navigation\"\n",
  )

  let existing = "# Team config\n[kb]\nuse = [\"./docs\"]\n\n[ui.panels]\nnavigation = \"navigation\"\n# Keep comment\n\n[logging]\nlevel = \"info\"\n"
  let updated = @core.upsert_ui_panels_toml(existing, panels)
  assert_eq(
    updated, "# Team config\n[kb]\nuse = [\"./docs\"]\n\n[ui.panels]\nnavigation = \"secondary\"\n# Keep comment\ninspector = \"secondary\"\nproject = \"navigation\"\n\n[logging]\nlevel = \"info\"\n",
  )
}

///|
test "Task 3.3: resolve_ui_config resolves [ui.dictionary] show_intrinsic with dedicated provenance and env override" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let base_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [
      ("HOME", "/home/alice"),
      ("MISSION_CONTROL__UI__DICTIONARY__SHOW_INTRINSIC", "true"),
    ],
  }
  let user_path = "/home/alice/.config/mission-control/mission-control.toml"
  let proj_path = "/work/demo/mission-control.toml"
  let local_path = "/work/demo/mission-control.local.toml"
  let resolved = run_ui_inquiry(
    @core.resolve_ui_config(Some(ws), base_env),
    Map([
      (user_path, "[ui.dictionary]\nshow_intrinsic = false\n"),
      (proj_path, "[kb]\nuse = [\"product\"]\n"),
      (local_path, "[ui.panels]\nnavigation = \"secondary\"\n"),
    ]),
  )
  // Layout provenance comes from LocalProjectFile while dictionary provenance
  // comes independently from Environment.
  assert_eq(resolved.wire.source_kind, LocalProjectFile)
  assert_eq(resolved.wire.dictionary.show_intrinsic, true)
  assert_eq(resolved.wire.dictionary_source_kind, Environment)
  assert_eq(
    resolved.wire.dictionary_source_origin.map(o => o.to_string()),
    Some("MISSION_CONTROL__UI__DICTIONARY__SHOW_INTRINSIC"),
  )
  // Without env override, User file wins over default while LocalProject sets only panels.
  let no_env : @core.HostEnv = {
    ..base_env,
    env_vars: [("HOME", "/home/alice")],
  }
  let resolved_file = run_ui_inquiry(
    @core.resolve_ui_config(Some(ws), no_env),
    Map([
      (user_path, "[ui.dictionary]\nshow_intrinsic = true\n"),
      (proj_path, "[kb]\nuse = [\"product\"]\n"),
      (local_path, "[ui.panels]\nnavigation = \"secondary\"\n"),
    ]),
  )
  assert_eq(resolved_file.wire.source_kind, LocalProjectFile)
  assert_eq(resolved_file.wire.dictionary.show_intrinsic, true)
  assert_eq(resolved_file.wire.dictionary_source_kind, UserFile)
}

///|
test "Task 3.3: upsert_ui_dictionary_toml writes only [ui.dictionary] without nav_panel or panels" {
  let fresh = @core.upsert_ui_dictionary_toml("", {
    show_intrinsic: Some(true),
  })
  assert_eq(fresh, "[ui.dictionary]\nshow_intrinsic = true\n")
  assert_false(fresh.contains("nav_panel"))
  assert_false(fresh.contains("panels"))
  let toggled = @core.upsert_ui_dictionary_toml(fresh, {
    show_intrinsic: Some(false),
  })
  assert_eq(toggled, "[ui.dictionary]\nshow_intrinsic = false\n")
  let existing = "# Keep comment\n[kb]\nuse = [\"product\"]\n"
  let appended = @core.upsert_ui_dictionary_toml(existing, {
    show_intrinsic: Some(true),
  })
  assert_eq(
    appended, "# Keep comment\n[kb]\nuse = [\"product\"]\n\n[ui.dictionary]\nshow_intrinsic = true\n",
  )
}
