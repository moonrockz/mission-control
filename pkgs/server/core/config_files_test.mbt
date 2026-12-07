///|
test "validate_config_file_content accepts valid TOML/YAML and empty text, rejects syntax errors" {
  let toml_path = @core.FolderPath("/w/mission-control.toml", Linux)
  let yaml_path = @core.FolderPath("/w/mission-control.yaml", Linux)
  @core.validate_config_file_content(toml_path, "")
  @core.validate_config_file_content(
    toml_path, "[ui]\nnav_panel = \"left-nav\"\n",
  )
  @core.validate_config_file_content(yaml_path, "ui:\n  nav_panel: right-nav\n")
  let bad : Result[Unit, @core.ConfigFileSyntaxError] = Ok(
    @core.validate_config_file_content(toml_path, "[ui\nnav_panel = \"broken"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad is Err(@core.ConfigFileSyntaxError::InvalidSyntax(..)))
}

///|
test "resolve_config_files surfaces syntax-broken YAML files instead of hiding them" {
  let ws = @core.FolderPath("/work/demo", Linux)
  let host_env : @core.HostEnv = {
    platform: Linux,
    system_config_dir: None,
    user_config_dir: None,
    env_vars: [("HOME", "/home/alice")],
  }
  let broken_yaml = "ui:\n  panels:\n    - [broken\n"
  let files : Map[String, String] = Map([
    ("/work/demo/mission-control.yaml", broken_yaml),
  ])
  let res = run_ui_inquiry(
    @core.resolve_config_files(Some(ws), host_env),
    files,
  )
  let proj = res.wire.entries
    .iter()
    .find_first(e => e.scope == Project)
    .unwrap()
  assert_true(proj.exists)
  assert_eq(proj.format, Yaml)
  assert_eq(proj.path, Some("/work/demo/mission-control.yaml"))
  assert_eq(proj.content, broken_yaml)
  assert_false(proj.active_in_loader)
  assert_true(proj.parse_error is Some(_))
}

///|
test "upsert_ui_panels_toml handles spaced headers and dotted keys without duplicating tables" {
  let spaced = "[ui . panels]\nnavigation = \"inspector\"\n"
  let updated_spaced = @core.upsert_ui_panels_toml(spaced, {
    navigation: Secondary,
    inspector: Inspector,
    project: Secondary,
  })
  @core.validate_config_file_content(
    @core.FolderPath("/w/mission-control.toml", Linux),
    updated_spaced,
  )
  assert_true(updated_spaced.contains("navigation = \"secondary\""))

  let dotted_in_ui = "[ui]\npanels.navigation = \"inspector\"\n"
  let updated_dotted = @core.upsert_ui_panels_toml(dotted_in_ui, {
    navigation: Navigation,
    inspector: Secondary,
    project: Secondary,
  })
  @core.validate_config_file_content(
    @core.FolderPath("/w/mission-control.toml", Linux),
    updated_dotted,
  )
  assert_true(updated_dotted.contains("panels.navigation = \"navigation\""))
  assert_true(updated_dotted.contains("panels.inspector = \"secondary\""))
  assert_false(updated_dotted.contains("[ui.panels]"))
}

///|
test "resolve_config_files returns all 4 scopes with raw contents and targets" {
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
    ("/work/demo/mission-control.toml", "[logging]\nlevel = \"debug\"\n"),
    (
      "/work/demo/mission-control.local.toml", "[ui]\nnav_panel = \"right-secondary\"\n",
    ),
  ])
  let res = run_ui_inquiry(
    @core.resolve_config_files(Some(ws), host_env),
    files,
  )
  assert_eq(res.wire.entries.length(), 4)
  assert_eq(res.wire.effective_ui.nav_panel, RightSecondary)
  let by_scope = (scope : @app.ConfigFileScope) => {
    res.wire.entries.iter().find_first(e => e.scope == scope).unwrap()
  }
  let local_e = by_scope(LocalOverride)
  assert_true(local_e.exists)
  assert_true(local_e.active_in_loader)
  assert_eq(local_e.path, Some("/work/demo/mission-control.local.toml"))
  assert_true(local_e.content.contains("right-secondary"))

  let proj_e = by_scope(Project)
  assert_true(proj_e.exists)
  assert_true(proj_e.active_in_loader)
  assert_eq(proj_e.path, Some("/work/demo/mission-control.toml"))

  let user_e = by_scope(User)
  assert_true(user_e.exists)
  assert_eq(
    user_e.path,
    Some("/home/alice/.config/mission-control/mission-control.toml"),
  )

  let global_e = by_scope(Global)
  assert_false(global_e.exists)
  assert_eq(global_e.path, Some("/etc/mission-control/mission-control.toml"))
  assert_true(global_e.writable)
}
