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
  match (app.version, app.build) {
    (Some(version), Some(fast)) =>
      "Mission Control \{version.to_string()} (\{fast.tag()})"
    (Some(version), None) => "Mission Control \{version.to_string()}"
    (None, _) => "Mission Control without a version"
  }
}

///|
/// Selects the instance for `desktop install` or `desktop update`.
/// When `--channel` is given with no `--instance`, defaults to that channel's instance
/// so the stable app stays untouched and explicit `--channel stable` always targets `stable`.
fn desktop_selection(
  instance : @app.InstanceName?,
  channel : @request.DesktopChannel?,
  env_vars : Map[String, String],
) -> Selection raise @request.UsageError {
  match (instance, channel) {
    (Some(_), _) => Selection::of(instance, env_vars)
    (None, Some(ch)) =>
      Selection::of(
        Some(@app.InstanceName::of_channel(ch.to_channel())),
        env_vars,
      )
    (None, None) => Selection::of(None, env_vars)
  }
}

///|
/// Rejects installing or updating a channel onto an instance holding a conflicting channel.
fn check_channel_instance(
  writer : Writer,
  selection : Selection,
  channel : @request.DesktopChannel?,
  old : @desktop.InstalledApp?,
) -> Outcome? {
  match channel {
    None => None
    Some(Stable) =>
      match old {
        Some({ build: Some(existing), .. }) =>
          Some(
            writer.fail(
              "The instance \{selection.name.to_string()} has channel \{existing.channel().name()}, not stable.",
            ),
          )
        _ => None
      }
    Some(FastTrack(ch)) => {
      if selection.name == @app.InstanceName::of_channel(Stable) {
        return Some(
          writer.fail(
            "The channel \{ch.name()} cannot use the stable instance. Omit --instance or choose another instance name.",
          ),
        )
      }
      match old {
        Some({ build: None, .. }) =>
          Some(
            writer.fail(
              "The instance \{selection.name.to_string()} has a stable app. Use another instance for channel \{ch.name()}.",
            ),
          )
        Some({ build: Some(existing), .. }) if existing.channel() != ch =>
          Some(
            writer.fail(
              "The instance \{selection.name.to_string()} has channel \{existing.channel().name()}, not \{ch.name()}.",
            ),
          )
        _ => None
      }
    }
  }
}

///|
/// Prints the fast-track build identity, shared-files warning, and unchecked checks
/// before starting any download.
async fn announce_fast_track(
  host : Host,
  release : @desktop.DesktopRelease,
) -> Unit noraise {
  guard release.track is FastTrack(meta) else { return }
  let fast = meta.build
  if meta.newer_not_ready is Some(newer) {
    (host.write)(
      Stderr(
        "\{newer.tag()} is not ready for this platform; installing \{fast.tag()} instead.",
      ),
    )
  }
  (host.write)(
    Stderr(
      "Build: \{fast.tag()} (\{release.version.to_string()}, commit \{fast.commit()[:8].to_owned()})",
    ),
  )
  (host.write)(
    Stderr(
      "Warning: this fast-track build can change shared workspace files and the branch __mission-control__.",
    ),
  )
  if meta.not_checked.is_empty() {
    (host.write)(Stderr("Not checked: none (all checks passed)."))
  } else {
    let gaps = meta.not_checked.iter().collect().join(", ")
    (host.write)(Stderr("Not checked: \{gaps}"))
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
  announce_fast_track(host, release)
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
  let text = match (release.build(), old.bind(o => o.build)) {
    (Some(fast), Some(old_fast)) if old_fast.number() > fast.number() =>
      "Rolled back Mission Control from \{old_fast.tag()} to \{fast.tag()} (\{release.version.to_string()}) for the instance \{name}."
    (Some(fast), Some(old_fast)) if old_fast.number() != fast.number() =>
      "Updated Mission Control from \{old_fast.tag()} to \{fast.tag()} (\{release.version.to_string()}) for the instance \{name}."
    (Some(fast), _) =>
      "Installed Mission Control \{fast.tag()} (\{release.version.to_string()}) for the instance \{name}."
    (None, _) =>
      match replaced {
        Some(version) if version != release.version =>
          "Updated Mission Control from \{version.to_string()} to \{release.version.to_string()} for the instance \{name}."
        _ =>
          "Installed Mission Control \{release.version.to_string()} for the instance \{name}."
      }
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
  let selection = desktop_selection(
    request.instance,
    request.channel,
    host.env_vars,
  )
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
  if check_channel_instance(writer, selection, request.channel, old)
    is Some(outcome) {
    return outcome
  }
  let choice : @desktop.VersionChoice = match
    (request.channel, request.version) {
    (Some(FastTrack(ch)), _) => Channel(ch)
    (Some(Stable) | None, Some(version)) => Exact(version)
    (Some(Stable) | None, None) => newest.choice()
  }
  match (old, request) {
    (Some(app), { version: None, from: None, channel: None | Some(Stable), .. }) =>
      return already_installed(writer, provider, selection, app, newest)
    (Some(app), { version: None, from: None, channel: Some(FastTrack(ch)), .. }) =>
      return already_installed_channel(writer, provider, selection, app, ch)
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
/// Reports an already-installed fast-track app and hints when a different good build is available.
async fn already_installed_channel(
  writer : Writer,
  provider : &@desktop.DesktopProvider,
  selection : Selection,
  app : @desktop.InstalledApp,
  channel : @contracts.FastTrackChannel,
) -> Outcome noraise {
  let available = Some(provider.available(Channel(channel))) catch {
    error => {
      writer.logger.warn("The newest build is not known. {Problem}", [
        error.message(),
      ])
      None
    }
  }
  let hint = match (app.build, available.bind(r => r.build())) {
    (Some(installed), Some(newest)) if installed.number() != newest.number() =>
      [
        "The newest good build on \{channel.name()} is \{newest.tag()}. To install it: mission-control desktop update\{selection.option}",
      ]
    _ => []
  }
  unchanged(
    writer,
    app,
    "\{installed_text(app)} is already installed for the instance \{selection.name.to_string()}.",
    hint,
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
  let selection = desktop_selection(
    request.instance,
    request.channel,
    host.env_vars,
  )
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
    let channel_opt = match request.channel {
      Some(ch) => " --channel \{ch.name()}"
      None => ""
    }
    writer.message(
      "To install it: mission-control desktop install\{channel_opt}\{selection.option}",
    )
    return writer.done(ExitCode::failure())
  }
  if check_channel_instance(writer, selection, request.channel, old)
    is Some(outcome) {
    return outcome
  }
  let fast_channel : @contracts.FastTrackChannel? = match
    (request.channel, app.build) {
    (Some(FastTrack(ch)), _) => Some(ch)
    (Some(Stable), _) => None
    (None, Some(installed_fast)) => Some(installed_fast.channel())
    (None, None) => None
  }
  if fast_channel is Some(ch) {
    let release = provider.available(Channel(ch)) catch {
      error => return writer.provider_failure(error)
    }
    if (app.build, release.track) is (Some(installed_fast), FastTrack(meta)) {
      let avail_fast = meta.build
      if installed_fast.number() == avail_fast.number() {
        return unchanged(
          writer,
          app,
          "Mission Control \{installed_fast.tag()} is the newest good build on \{ch.name()}.",
          [],
        )
      }
      if installed_fast.number() > avail_fast.number() {
        match meta.latest_failed {
          Some((failed_build, failed_checks)) if !failed_checks.is_empty() => {
            let checks = failed_checks.iter().collect().join(", ")
            (host.write)(
              Stderr(
                "\{failed_build.tag()} failed checks (\{checks}); rolling back to \{avail_fast.tag()}.",
              ),
            )
          }
          _ =>
            (host.write)(
              Stderr(
                "Installed build \{installed_fast.tag()} is no longer offered; rolling back to \{avail_fast.tag()}.",
              ),
            )
        }
      }
    }
    return install_release(
      host,
      writer,
      provider,
      selection,
      release,
      old,
      request.steps,
    )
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
