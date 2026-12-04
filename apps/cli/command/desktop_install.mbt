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
/// A size for people. 1 MB is 1,000,000 bytes, as the pages of a release show it.
fn size_text(bytes : Int64) -> String {
  if bytes < 1_000_000L {
    "\{(bytes + 999L) / 1000L} kB"
  } else {
    "\{(bytes + 500_000L) / 1_000_000L} MB"
  }
}

///|
/// Tells a person which step an installation does.
async fn Host::show_step(
  self : Host,
  event : @desktop.InstallEvent,
) -> Unit noraise {
  let line = match event {
    ArchiveStarted(archive) =>
      "Getting \{archive.name().to_string()} (\{size_text(archive.size())})..."
    Incomplete(text) => text
    ArchiveProgress(_, ..) | EngineKept(_) | Replacing | Installed(_) => return
  }
  (self.write)(Stderr(line))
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
) -> Outcome noraise {
  let app = provider.install(selection.name, release, report=event => {
    host.show_step(event)
  }) catch {
    error => return writer.provider_failure(error)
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
/// The version that `desktop install` asks for when the user gives none.
fn version_choice(version : @contracts.Version?) -> @desktop.VersionChoice {
  match version {
    Some(version) => Exact(version)
    None => Newest
  }
}

///|
/// `desktop install`: installs the app. Without `--version` and `--from`, it does not change
/// an app that is there, so a script can run it each time.
async fn desktop_install(
  host : Host,
  request : @request.DesktopInstallRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let source : AppSource = match request.from {
    Some(target) => InFolder(host.folder(target))
    None => Releases
  }
  let writer = Writer::new(request.format)
  let (provider, old) = try {
    let provider = (host.desktop_app)(source)
    (provider, provider.installed(selection.name))
  } catch {
    error => return writer.provider_failure(error)
  } noraise {
    result => result
  }
  let choice = version_choice(request.version)
  match (old, request) {
    (Some(app), { version: None, from: None, .. }) =>
      return already_installed(writer, provider, selection, app)
    (Some({ version: Some(version), .. } as app), { from: None, .. }) if choice ==
      Exact(version) =>
      return unchanged(writer, app, "\{installed_text(app)} is installed.", [])
    _ => ()
  }
  let release = provider.available(choice) catch {
    error => return writer.provider_failure(error)
  }
  install_release(host, writer, provider, selection, release, old)
}

///|
/// Says which app is there. A source that does not answer changes nothing, because the
/// user has an app.
async fn already_installed(
  writer : Writer,
  provider : &@desktop.DesktopProvider,
  selection : Selection,
  app : @desktop.InstalledApp,
) -> Outcome noraise {
  let newest = Some(provider.available(Newest).version) catch { _ => None }
  let is_older = match (app.version, newest) {
    (Some(version), Some(newest)) => version < newest
    // `desktop update` replaces an app that does not say its version.
    (None, Some(_)) => true
    (_, None) => false
  }
  let hint = if newest is Some(version) && is_older {
    [
      "The newest version is \{version.to_string()}. To install it: mission-control desktop update\{selection.option}",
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
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let selection = Selection::of(request.instance, host.env_vars)
  let name = selection.name.to_string()
  let writer = Writer::new(request.format)
  let (provider, old) = try {
    let provider = (host.desktop_app)(Releases)
    (provider, provider.installed(selection.name))
  } catch {
    error => return writer.provider_failure(error)
  } noraise {
    result => result
  }
  guard old is Some(app) else {
    writer.fail("No desktop app is installed for the instance \{name}.")
    |> ignore
    writer.message(
      "To install it: mission-control desktop install\{selection.option}",
    )
    return writer.done(ExitCode::failure())
  }
  let release = provider.available(Newest) catch {
    error => return writer.provider_failure(error)
  }
  if app.version is Some(version) && version >= release.version {
    return unchanged(
      writer,
      app,
      "Mission Control \{version.to_string()} is the newest version.",
      [],
    )
  }
  install_release(host, writer, provider, selection, release, old)
}
