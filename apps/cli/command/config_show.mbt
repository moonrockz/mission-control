///|
/// Where the host looks for its configuration. A working directory that is no absolute path
/// has no project.
fn Host::search_place(self : Host) -> @settings.SearchPlace {
  let place = @settings.SearchPlace(
    env_vars=self.env_vars,
    platform=self.platform,
  )
  place.in_folder(self.working_dir) catch {
    _ => place
  }
}

///|
/// The merged configuration for the host.
async fn load_config(host : Host) -> @config.Config raise @config.ConfigError {
  @settings.load_config(host.config_files, host.search_place().all_files())
}

///|
/// The end of a command that cannot read the configuration.
fn Writer::config_failure(
  self : Writer,
  error : @config.ConfigError,
) -> Outcome {
  self.fail("cannot read the configuration: \{error.message()}")
}

///|
/// Tells a person about the settings that the command ignores.
fn Writer::warn(
  self : Writer,
  problems : ReadOnlyArray[@settings.SettingProblem],
  place : @settings.SearchPlace,
) -> Unit {
  for problem in problems {
    self.message("Warning: \{place.format_problem(problem)}")
  }
}

///|
fn Writer::setting(
  self : Writer,
  key : String,
  value : Json,
  origin : String,
) -> Unit {
  self.record(
    Setting({ key, value, origin, }),
    "\{key} = \{value.stringify()}  (\{origin})",
  )
}

///|
/// `config show`: each setting that the commands use, with its value and the file or variable
/// that set it.
async fn config_show(host : Host, format : @request.OutputFormat) -> Outcome {
  let out = Writer::new(format)
  let place = host.search_place()
  let (config, app) = try
    (load_config(host), @settings.AppConfig::load(host.config_files, place))
  catch {
    error => return out.config_failure(error)
  } noraise {
    result => result
  }
  let mounts = @settings.WorkspaceMountsConfig::load(host.config_files, place)
  for setting in @settings.shown_settings(config) {
    let (key, value, origin) = setting
    // A file of a project cannot set the app, so `app` has these sections.
    if @settings.AppSection::of_key(key) is None {
      out.setting(key, value, place.shown(origin))
    }
  }
  for setting in app.settings() {
    let (key, value, origin) = setting
    out.setting(key, value, place.shown(origin))
  }
  for setting in mounts.settings() {
    let (key, value, origin) = setting
    out.setting(key, value, place.shown(origin))
  }
  let (app_errors, app_warnings) = app.problems()
  let (mount_errors, mount_warnings) = mounts.problems()
  out.warn(app_warnings, place)
  out.warn(mount_warnings, place)
  let errors : Array[@settings.SettingProblem] = []
  errors.append(app_errors.iter().collect())
  errors.append(mount_errors.iter().collect())
  if errors.is_empty() {
    out.done(ExitCode::success())
  } else {
    out.fail(errors.iter().map(error => place.format_problem(error)).join("\n"))
  }
}
