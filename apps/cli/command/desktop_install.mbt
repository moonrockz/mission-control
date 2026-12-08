///|
/// The first steps in the log of a run.
fn Writer::start(
  self : Writer,
  command : String,
  selection : Selection,
  source : AppSource,
) -> Unit {
  self.logger.info(
    "mission-control {Version} runs '{Command}' for the instance {Instance}",
    [@contracts.version().to_string(), command, selection.name.to_string()],
  )
  let source = match source {
    Releases({ site, .. }) => site.to_string()
    InFolder(folder) => folder.to_string()
  }
  self.logger.info("The source of the app is {Source}", [source])
}

///|
/// The app of the instance, and what installs another one.
async fn Writer::find_app(
  self : Writer,
  host : Host,
  selection : Selection,
  source : AppSource,
) -> (&@desktop.DesktopProvider, @desktop.InstalledApp?) raise @desktop.ProviderError {
  let provider = (host.desktop_app)(source, self.logger)
  let app = provider.installed(selection.name)
  match app {
    Some(app) =>
      self.logger.info("{App} is there, with the program {Program}", [
        installed_text(app),
        app.program.to_string(),
      ])
    None => self.logger.info("The instance has no app", [])
  }
  (provider, app)
}

///|
/// The end of a command that a provider could not do.
fn Writer::provider_failure(
  self : Writer,
  error : @desktop.ProviderError,
) -> Outcome {
  // Each message is a sentence, and the line starts with the name of the program.
  self.fail(error.message())
}

///|
/// The version of an installed app for people.
fn installed_text(app : @desktop.InstalledApp) -> String {
  match app.version {
    Some(version) => "Mission Control \{version.to_string()}"
    None => "Mission Control without a version"
  }
}

///|
/// Installs a release, and writes what a person or a script needs.
async fn install_release(
  host : Host,
  writer : Writer,
  provider : &@desktop.DesktopProvider,
  selection : Selection,
  release : @desktop.DesktopRelease,
  old : @desktop.InstalledApp?,
  steps : @request.StepOutput,
) -> Outcome noraise {
  let mut progress = match steps {
    Verbose => InSteps
    LogFileOnly if host.stderr_is_terminal => InTerminal(None)
    LogFileOnly => InFile
  }
  let app = provider.install(selection.name, release, report=event => {
    let (next, out) = progress.next(event)
    progress = next
    for text in out {
      (host.write)(text)
    }
  }) catch {
    error => {
      for text in progress.end().1 {
        (host.write)(text)
      }
      return writer.provider_failure(error)
    }
  }
  let replaced = old.bind(old => old.version)
  let name = selection.name.to_string()
  let text = match replaced {
    Some(version) if version != release.version =>
      "Updated Mission Control from \{version.to_string()} to \{release.version.to_string()} for the instance \{name}."
    _ =>
      "Installed Mission Control \{release.version.to_string()} for the instance \{name}."
  }
  writer.record(
    DesktopInstalled({
      instance: app.instance,
      version: app.version,
      program: app.program.to_string(),
      changed: true,
      replaced,
    }),
    text,
  )
  let own = @contracts.version()
  if release.version > own {
    writer.message(
      "The app has the version \{release.version.to_string()}, and this command has the version \{own.to_string()}. They work together.",
    )
  }
  writer.message("To open it: mission-control desktop\{selection.option}")
  writer.done(ExitCode::success())
}

///|
/// The end of a command that did not change the installed app.
fn unchanged(
  writer : Writer,
  app : @desktop.InstalledApp,
  text : String,
  hints : ArrayView[String],
) -> Outcome {
  writer.record(
    DesktopInstalled({
      instance: app.instance,
      version: app.version,
      program: app.program.to_string(),
      changed: false,
      replaced: None,
    }),
    text,
  )
  for hint in hints {
    writer.message(hint)
  }
  writer.done(ExitCode::success())
}

///|
/// The release that the command uses as the newest one.
priv enum NewestApp {
  NewestRelease
  /// The version of the setting `desktop.version`.
  FromSetting(@contracts.Version)
}

///|
fn NewestApp::choice(self : NewestApp) -> @desktop.VersionChoice {
  match self {
    NewestRelease => Newest
    FromSetting(version) => Exact(version)
  }
}

///|
/// What an installation uses from the settings.
priv struct InstallSettings {
  source : AppSource
  newest : NewestApp
  /// The lowest level in the log file.
  level : @logging.Level
}

///|
/// The end of a command with wrong settings.
fn Writer::wrong_settings(
  self : Writer,
  problems : ArrayView[ReadOnlyArray[@settings.SettingProblem]],
  place : @settings.SearchPlace,
) -> Outcome {
  let texts = []
  for part in problems {
    for problem in part {
      texts.push(place.format_problem(problem))
    }
  }
  self.fail(texts.join("\n"))
}

///|
/// The problems of a section, or none.
fn[T] problems_of(
  settings : Result[T, ReadOnlyArray[@settings.SettingProblem]],
) -> ReadOnlyArray[@settings.SettingProblem] {
  match settings {
    Ok(_) => []
    Err(problems) => problems
  }
}

///|
/// Reads the settings. An installation from the folder `from` uses only the ones of the log.
/// The error is the end of the command.
async fn Writer::install_settings(
  self : Writer,
  host : Host,
  from : @core.FolderPath?,
) -> Result[InstallSettings, Outcome] noraise {
  let place = host.search_place()
  let config = @settings.AppConfig::load(host.config_files, place) catch {
    error => return Err(self.config_failure(error))
  }
  let logging = config.logging()
  self.warn(logging.warnings, place)
  if from is Some(folder) {
    return match logging.settings {
      Ok({ level, }) =>
        Ok({ source: InFolder(folder), newest: NewestRelease, level, })
      Err(problems) => Err(self.wrong_settings([problems], place))
    }
  }
  let download = config.download()
  let desktop = config.desktop()
  self.warn(download.warnings, place)
  self.warn(desktop.warnings, place)
  let (download, desktop, level) = match
    (download.settings, desktop.settings, logging.settings) {
    (Ok(download), Ok(desktop), Ok({ level, })) => (download, desktop, level)
    (download, desktop, logging) =>
      return Err(
        self.wrong_settings(
          [problems_of(download), problems_of(desktop), problems_of(logging)],
          place,
        ),
      )
  }
  let proxy = download.proxy_rules(place) catch {
    error => return Err(self.fail(error.message()))
  }
  let site : @desktop.ReleaseSite = match desktop.source {
    Some(address) => Mirror(address)
    None => GitHub
  }
  let source = Releases({ proxy, ca_file: download.ca_file, site, })
  let newest = match desktop.version {
    Some(version) => FromSetting(version)
    None => NewestRelease
  }
  Ok({ source, newest, level, })
}

///|
/// `desktop install`: installs the app. Without `--version` and `--from`, it does not change
/// an app that is there, so a script can run it each time.
async fn desktop_install(
  host : Host,
  request : @request.DesktopInstallRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let writer = Writer::new(request.format)
  let from = match request.from {
    Some(target) => Some(host.folder(target))
    None => None
  }
  let settings = match writer.install_settings(host, from) {
    Ok(settings) => settings
    Err(outcome) => return outcome
  }
  host.with_log(writer, request.steps, settings.level, writer => {
    install_app(host, writer, request, selection, settings)
  })
}

///|
async fn install_app(
  host : Host,
  writer : Writer,
  request : @request.DesktopInstallRequest,
  selection : Selection,
  settings : InstallSettings,
) -> Outcome noraise {
  let { source, newest, .. } = settings
  writer.start("desktop install", selection, source)
  let (provider, old) = writer.find_app(host, selection, source) catch {
    error => return writer.provider_failure(error)
  }
  let choice : @desktop.VersionChoice = match request.version {
    Some(version) => Exact(version)
    None => newest.choice()
  }
  match (old, request) {
    (Some(app), { version: None, from: None, .. }) =>
      return already_installed(writer, provider, selection, app, newest)
    (Some({ version: Some(version), .. } as app), { from: None, .. }) if choice ==
      Exact(version) =>
      return unchanged(writer, app, "\{installed_text(app)} is installed.", [])
    _ => ()
  }
  let release = provider.available(choice) catch {
    error => return writer.provider_failure(error)
  }
  install_release(
    host,
    writer,
    provider,
    selection,
    release,
    old,
    request.steps,
  )
}

///|
/// Says which app is there. A source that does not answer changes nothing, because the
/// user has an app.
async fn already_installed(
  writer : Writer,
  provider : &@desktop.DesktopProvider,
  selection : Selection,
  app : @desktop.InstalledApp,
  newest : NewestApp,
) -> Outcome noraise {
  let available = Some(provider.available(newest.choice()).version) catch {
    error => {
      writer.logger.warn("The newest version is not known. {Problem}", [
        error.message(),
      ])
      None
    }
  }
  let is_older = match (app.version, available) {
    (Some(version), Some(newest)) => version < newest
    // `desktop update` replaces an app that does not say its version.
    (None, Some(_)) => true
    (_, None) => false
  }
  let hint = if available is Some(version) && is_older {
    let start = match newest {
      NewestRelease => "The newest version is"
      FromSetting(_) => "The version in `desktop.version` is"
    }
    [
      "\{start} \{version.to_string()}. To install it: mission-control desktop update\{selection.option}",
    ]
  } else {
    []
  }
  unchanged(
    writer,
    app,
    "\{installed_text(app)} is already installed for the instance \{selection.name.to_string()}.",
    hint,
  )
}

///|
/// `desktop update`: replaces the app with the newest release.
async fn desktop_update(
  host : Host,
  request : @request.DesktopUpdateRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let writer = Writer::new(request.format)
  let settings = match writer.install_settings(host, None) {
    Ok(settings) => settings
    Err(outcome) => return outcome
  }
  host.with_log(writer, request.steps, settings.level, writer => {
    update_app(host, writer, request, selection, settings)
  })
}

///|
async fn update_app(
  host : Host,
  writer : Writer,
  request : @request.DesktopUpdateRequest,
  selection : Selection,
  settings : InstallSettings,
) -> Outcome noraise {
  let name = selection.name.to_string()
  let { source, newest, .. } = settings
  writer.start("desktop update", selection, source)
  let (provider, old) = writer.find_app(host, selection, source) catch {
    error => return writer.provider_failure(error)
  }
  guard old is Some(app) else {
    writer.fail("No desktop app is installed for the instance \{name}.")
    |> ignore
    writer.message(
      "To install it: mission-control desktop install\{selection.option}",
    )
    return writer.done(ExitCode::failure())
  }
  let release = provider.available(newest.choice()) catch {
    error => return writer.provider_failure(error)
  }
  if app.version is Some(version) && version >= release.version {
    let text = match newest {
      FromSetting(setting) if version > setting =>
        "Mission Control \{version.to_string()} is newer than \{setting.to_string()}, the version in `desktop.version`."
      FromSetting(_) =>
        "Mission Control \{version.to_string()} is the version in `desktop.version`."
      NewestRelease =>
        "Mission Control \{version.to_string()} is the newest version."
    }
    return unchanged(writer, app, text, [])
  }
  install_release(
    host,
    writer,
    provider,
    selection,
    release,
    old,
    request.steps,
  )
}
