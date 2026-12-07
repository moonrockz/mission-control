///|
/// Pure result of resolving all editable configuration files across scopes,
/// carrying typed `FolderPath` write targets for each scope.
#derive(Eq, Debug)
pub(all) struct ConfigFilesResolution {
  wire : @app.WorkspaceConfigFiles
  project_target : FolderPath?
  local_override_target : FolderPath?
  user_target : FolderPath?
  global_target : FolderPath?
}

///|
/// Returns the typed `FolderPath` target for one `ConfigFileScope`.
pub fn ConfigFilesResolution::target_for(
  self : ConfigFilesResolution,
  scope : @app.ConfigFileScope,
) -> FolderPath? {
  match scope {
    Project => self.project_target
    LocalOverride => self.local_override_target
    User => self.user_target
    Global => self.global_target
  }
}

///|

///|
/// Raised when raw TOML or YAML configuration text fails `moon-lander-config`
/// syntax parsing.
#derive(Eq, Debug)
pub suberror ConfigFileSyntaxError {
  InvalidSyntax(path~ : String, message~ : String)
}

///|
pub extend ConfigFileSyntaxError with Eq::{not_equal, equal}

///|
pub extend ConfigFileSyntaxError with @debug.Debug::{to_repr}

///|
fn config_format_of_path(path : FolderPath) -> @app.ConfigFileFormat {
  let lower = path.name().to_lower()
  if lower.has_suffix(".yaml") || lower.has_suffix(".yml") {
    Yaml
  } else {
    Toml
  }
}

///|
fn is_local_override_filename(name : String) -> Bool {
  let lower = name.to_lower()
  lower.contains(".local.") || lower.contains(".user.")
}

///|
/// Validates raw TOML or YAML configuration text using `moon-lander-config`'s
/// own format parsers. Empty or whitespace-only text is valid.
pub fn validate_config_file_content(
  path : FolderPath,
  content : String,
) -> Unit raise ConfigFileSyntaxError {
  if content.trim().is_empty() {
    return
  }
  let raw_path = path.to_string()
  let _ = @config.parse_file(mount_formats(), raw_path, content) catch {
    err => raise InvalidSyntax(path=raw_path, message=err.message())
  }
}

///|
fn syntax_error_message(path : FolderPath, content : String) -> String? {
  try {
    validate_config_file_content(path, content)
    None
  } catch {
    InvalidSyntax(message~, ..) => Some(message)
  }
}

///|
fn pick_loaded_file_from_reports(
  reports : Array[@config.SourceReport],
  raw_files : Map[String, String],
  platform : Platform,
  skip_paths : Map[String, Bool]?,
  accept_role : (@config.FileRole) -> Bool,
  within_root : FolderPath?,
) -> (FolderPath, String, Bool, String?)? {
  let mut best : (FolderPath, String, Bool, String?)? = None
  for report in reports {
    guard report.status == Loaded &&
      report.kind is File(role) &&
      accept_role(role) &&
      report.path is Some(raw_path) else {
      continue
    }
    if skip_paths is Some(skipped) && skipped.contains(raw_path) {
      continue
    }
    let ftp : @config.FileTreePath? = Some(
      @config.FileTreePath::parse(raw_path),
    ) catch {
      _ => None
    }
    guard ftp is Some(parsed) &&
      folder_path_of_tree_path(parsed, platform) is Some(fp) else {
      continue
    }
    if within_root is Some(root) && !root.contains(fp) {
      continue
    }
    let content = raw_files.get(raw_path).unwrap_or("")
    let parse_err = syntax_error_message(fp, content)
    best = Some((fp, content, true, parse_err))
  }
  best
}

///|
/// Fallback lookup for existing config files (such as a `.yaml`, `.yml`, or
/// `.toml` file with a syntax error) that `drive_config_pass` read into
/// `raw_files` before `moon-lander-config` failed to parse them.
fn pick_broken_file_from_raw(
  raw_files : Map[String, String],
  platform : Platform,
  skip_paths : Map[String, Bool]?,
  accept_path : (FolderPath) -> Bool,
  within_root : FolderPath?,
) -> (FolderPath, String, Bool, String?)? {
  let keys = raw_files.keys().collect()
  keys.sort()
  for raw_path in keys {
    if skip_paths is Some(skipped) && skipped.contains(raw_path) {
      continue
    }
    let ftp : @config.FileTreePath? = Some(
      @config.FileTreePath::parse(raw_path),
    ) catch {
      _ => None
    }
    guard ftp is Some(parsed) &&
      folder_path_of_tree_path(parsed, platform) is Some(fp) else {
      continue
    }
    if within_root is Some(root) && !root.contains(fp) {
      continue
    }
    if !accept_path(fp) {
      continue
    }
    let content = raw_files.get(raw_path).unwrap_or("")
    match syntax_error_message(fp, content) {
      Some(err) => return Some((fp, content, false, Some(err)))
      None => ()
    }
  }
  None
}

///|
fn probe_fallback_file(
  scope : @app.ConfigFileScope,
  target : FolderPath?,
  active_in_loader : Bool,
) -> Inquiry[@app.ConfigFileEntry] {
  match target {
    None =>
      Done({
        scope,
        path: None,
        format: Toml,
        exists: false,
        content: "",
        writable: false,
        active_in_loader: false,
        parse_error: None,
      })
    Some(fp) =>
      ReadFile(fp, answer => {
        let path_str = fp.to_string()
        let format = config_format_of_path(fp)
        match answer {
          Found(text) => {
            let clean = strip_bom(text)
            let parse_error = syntax_error_message(fp, clean)
            Done({
              scope,
              path: Some(path_str),
              format,
              exists: true,
              content: clean,
              writable: true,
              active_in_loader,
              parse_error,
            })
          }
          Missing =>
            Done({
              scope,
              path: Some(path_str),
              format,
              exists: false,
              content: "",
              writable: true,
              active_in_loader: false,
              parse_error: None,
            })
          TooLarge =>
            Done({
              scope,
              path: Some(path_str),
              format,
              exists: true,
              content: "",
              writable: false,
              active_in_loader: false,
              parse_error: Some(
                "Configuration file exceeds the 1 MiB read limit.",
              ),
            })
          TimedOut =>
            Done({
              scope,
              path: Some(path_str),
              format,
              exists: false,
              content: "",
              writable: false,
              active_in_loader: false,
              parse_error: Some("Timed out reading configuration file."),
            })
          Failed(reason) =>
            Done({
              scope,
              path: Some(path_str),
              format,
              exists: false,
              content: "",
              writable: false,
              active_in_loader: false,
              parse_error: Some(reason),
            })
        }
      })
  }
}

///|
fn entry_from_loaded(
  scope : @app.ConfigFileScope,
  fp : FolderPath,
  content : String,
  active_in_loader : Bool,
  parse_error : String?,
) -> @app.ConfigFileEntry {
  let path_str = fp.to_string()
  {
    scope,
    path: Some(path_str),
    format: config_format_of_path(fp),
    exists: true,
    content,
    writable: true,
    active_in_loader,
    parse_error,
  }
}

///|
/// Pure 4-target inquiry that resolves all editable configuration files across
/// `LocalOverride`, `Project`, `User`, and `Global` scopes via `moon-lander-config`,
/// along with the effective `WorkspaceUiConfig`.
pub fn resolve_config_files(
  workspace_root : FolderPath?,
  host_env : HostEnv,
) -> Inquiry[ConfigFilesResolution] {
  let problems : Array[@app.SourceProblem] = []
  let trusted_paths : Map[String, Bool] = Map([])
  let reported_io : Map[String, Bool] = Map([])
  // Pass 1: Global (System)
  drive_config_pass(
    system_mount_builder(host_env),
    "system-config",
    host_env.platform,
    @config.FileTree::new(),
    Map([]),
    problems,
    reported_io,
    8,
  ).then(sys_out => {
    for r in sys_out.reports {
      if r.status == Loaded && r.path is Some(p) {
        trusted_paths[p] = true
      }
    }
    let sys_loaded = match
      pick_loaded_file_from_reports(
        sys_out.reports,
        sys_out.raw_files,
        host_env.platform,
        None,
        role => role is System,
        None,
      ) {
      Some(found) => Some(found)
      None =>
        pick_broken_file_from_raw(
          sys_out.raw_files,
          host_env.platform,
          None,
          _ => true,
          None,
        )
    }
    let sys_default = match host_env.system_config_dir {
      Some(dir) => Some(dir.join(["\{mount_app_name}.toml"]))
      None =>
        resolve_toml_target_from_reports(sys_out.reports, host_env.platform)
    }
    let (global_target, global_step) : (
      FolderPath?,
      Inquiry[@app.ConfigFileEntry],
    ) = match sys_loaded {
      Some((fp, content, active, err)) =>
        (Some(fp), Done(entry_from_loaded(Global, fp, content, active, err)))
      None => (sys_default, probe_fallback_file(Global, sys_default, false))
    }
    // Pass 2: User
    drive_config_pass(
      user_mount_builder(host_env),
      "user-config",
      host_env.platform,
      @config.FileTree::new(),
      Map([]),
      problems,
      reported_io,
      8,
    ).then(user_out => {
      for r in user_out.reports {
        if r.status == Loaded && r.path is Some(p) {
          trusted_paths[p] = true
        }
      }
      let user_loaded = match
        pick_loaded_file_from_reports(
          user_out.reports,
          user_out.raw_files,
          host_env.platform,
          None,
          role => role is Global || role is Explicit,
          None,
        ) {
        Some(found) => Some(found)
        None =>
          pick_broken_file_from_raw(
            user_out.raw_files,
            host_env.platform,
            None,
            _ => true,
            None,
          )
      }
      let user_default = match host_env.user_config_dir {
        Some(dir) => Some(dir.join(["\{mount_app_name}.toml"]))
        None =>
          resolve_toml_target_from_reports(user_out.reports, host_env.platform)
      }
      let (user_target, user_step) : (
        FolderPath?,
        Inquiry[@app.ConfigFileEntry],
      ) = match user_loaded {
        Some((fp, content, active, err)) =>
          (Some(fp), Done(entry_from_loaded(User, fp, content, active, err)))
        None => (user_default, probe_fallback_file(User, user_default, false))
      }
      // Pass 3: Workspace (Project + LocalOverride)
      let ws_step : Inquiry[
        (FolderPath?, @app.ConfigFileEntry, FolderPath?, @app.ConfigFileEntry),
      ] = match workspace_root {
        None =>
          probe_fallback_file(Project, None, false).then(proj_entry => {
            probe_fallback_file(LocalOverride, None, false).map(local_entry => {
              (None, proj_entry, None, local_entry)
            })
          })
        Some(root) =>
          drive_config_pass(
            workspace_mount_builder(host_env, root),
            root.to_string(),
            host_env.platform,
            @config.FileTree::new(),
            Map([]),
            problems,
            reported_io,
            8,
          ).then(ws_out => {
            let proj_loaded = match
              pick_loaded_file_from_reports(
                ws_out.reports,
                ws_out.raw_files,
                host_env.platform,
                Some(trusted_paths),
                role => {
                  match role {
                    Workspace
                    | Member
                    | Legacy
                    | EnvironmentFile
                    | ProfileFile(_) => true
                    _ => false
                  }
                },
                Some(root),
              ) {
              Some(found) => Some(found)
              None =>
                pick_broken_file_from_raw(
                  ws_out.raw_files,
                  host_env.platform,
                  Some(trusted_paths),
                  fp => !is_local_override_filename(fp.name()),
                  Some(root),
                )
            }
            let local_loaded = match
              pick_loaded_file_from_reports(
                ws_out.reports,
                ws_out.raw_files,
                host_env.platform,
                Some(trusted_paths),
                role => role is LocalOverride || role is UserOverride,
                Some(root),
              ) {
              Some(found) => Some(found)
              None =>
                pick_broken_file_from_raw(
                  ws_out.raw_files,
                  host_env.platform,
                  Some(trusted_paths),
                  fp => is_local_override_filename(fp.name()),
                  Some(root),
                )
            }
            let default_proj = root.join(["\{mount_app_name}.toml"])
            let default_local = root.join(["\{mount_app_name}.local.toml"])
            let (proj_target, proj_inq) : (
              FolderPath,
              Inquiry[@app.ConfigFileEntry],
            ) = match proj_loaded {
              Some((fp, content, active, err)) =>
                (fp, Done(entry_from_loaded(Project, fp, content, active, err)))
              None =>
                (
                  default_proj,
                  probe_fallback_file(Project, Some(default_proj), false),
                )
            }
            let (local_target, local_inq) : (
              FolderPath,
              Inquiry[@app.ConfigFileEntry],
            ) = match local_loaded {
              Some((fp, content, active, err)) =>
                (
                  fp,
                  Done(
                    entry_from_loaded(LocalOverride, fp, content, active, err),
                  ),
                )
              None =>
                (
                  default_local,
                  probe_fallback_file(LocalOverride, Some(default_local), false),
                )
            }
            proj_inq.then(proj_entry => {
              local_inq.map(local_entry => {
                (Some(proj_target), proj_entry, Some(local_target), local_entry)
              })
            })
          })
      }
      global_step.then(global_entry => {
        user_step.then(user_entry => {
          ws_step.then(ws_res => {
            let (proj_target, proj_entry, local_target, local_entry) = ws_res
            resolve_ui_config(workspace_root, host_env).map(ui_res => {
              wire: {
                entries: [local_entry, proj_entry, user_entry, global_entry],
                effective_ui: ui_res.wire,
              },
              project_target: proj_target,
              local_override_target: local_target,
              user_target,
              global_target,
            })
          })
        })
      })
    })
  })
}

///|
pub extend ConfigFilesResolution with Eq::{not_equal, equal}

///|
pub extend ConfigFilesResolution with @debug.Debug::{to_repr}
