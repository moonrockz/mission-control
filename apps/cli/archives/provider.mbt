///|
/// Installs the desktop app from the archives of a release.
pub struct ArchiveProvider {
  priv source : &@desktop.ReleaseSource
  priv base : @core.BaseFolder
  priv platform : @core.Platform
  priv machine : @desktop.Machine
  priv env_vars : Map[String, String]
  /// Only a test has an app without a signature.
  priv signs : Bool
  priv logger : &@logging.Logger
}

///|
/// The source gives the archives. The base folder has the apps of all instances. The
/// variables of the environment say if the app gets an entry in a menu. The logger gets the
/// steps of an installation.
pub fn ArchiveProvider::ArchiveProvider(
  source~ : &@desktop.ReleaseSource,
  base~ : @core.BaseFolder,
  platform~ : @core.Platform,
  machine~ : @desktop.Machine,
  env_vars~ : Map[String, String],
  logger~ : &@logging.Logger = @logging.null_logger(),
) -> ArchiveProvider {
  {
    source,
    base,
    platform,
    machine,
    env_vars: env_vars.copy(),
    signs: true,
    logger: @logging.with_category(logger, "desktop"),
  }
}

///|
/// Writes a step of an installation to the log. The many parts of an archive are no steps.
fn ArchiveProvider::log(
  self : ArchiveProvider,
  event : @desktop.InstallEvent,
) -> Unit {
  let logger = self.logger
  match event {
    ArchiveStarted(archive) =>
      logger.info("Getting the archive {Archive} with {Bytes} bytes", [
        archive.name().to_string(),
        Json::number(archive.size().to_double()),
      ])
    ArchiveProgress(_) => ()
    EngineKept(id) =>
      logger.info("The machine has the engine {Engine}", [id.to_string()])
    Replacing => logger.info("The new app is complete and gets its place", [])
    Incomplete(text) => logger.warn("{Problem}", [text])
    Installed(version) =>
      logger.info("The app {Version} is in its place", [version.to_string()])
  }
}

///|
fn ArchiveProvider::site(
  self : ArchiveProvider,
  instance : @app.InstanceName,
  app_channel~ : @contracts.Channel = @contracts.Channel::current(),
) -> Site raise StepError {
  let place = @desktop.InstallPlace(
    instance,
    self.base,
    self.platform,
    app_channel~,
  )
  let entry = @desktop.AppEntry::of_env(place, self.platform, self.env_vars) catch {
    error => raise StepError(error.message())
  }
  Site(place, entry, self.platform)
}

///|
/// The archives of a release for this machine.
fn ArchiveProvider::files_of(
  self : ArchiveProvider,
  list : @desktop.ReleaseList,
) -> @desktop.ReleaseFiles raise @desktop.ProviderError {
  guard self.machine.app() is Some(platform) &&
    list.files(platform) is Some(files) else {
    raise NoAppForMachine(self.machine.name())
  }
  files
}

///|
/// The record of the installed app. A record that is wrong counts as no record.
async fn Site::record(self : Site) -> @desktop.AppRecord? noraise {
  Some(
    @desktop.AppRecord::parse(
      @fs.read_file(self.place.record_file().to_string()).text(),
    ),
  ) catch {
    _ => None
  }
}

///|
/// The failure in an error of an installation.
fn failure(error : Error) -> @desktop.ProviderError {
  match error {
    @desktop.ProviderError::NoAppForMachine(machine) => NoAppForMachine(machine)
    @desktop.ProviderError::FromSource(error) => FromSource(error)
    @desktop.ProviderError::WrongArchive(name) => WrongArchive(name)
    @desktop.ProviderError::AppRuns(folder~) => AppRuns(folder~)
    @desktop.ProviderError::OtherRun(instance) => OtherRun(instance)
    @desktop.ProviderError::Failed(text) => Failed(text)
    @desktop.SourceError::NoRelease(choice, source~) =>
      FromSource(NoRelease(choice, source~))
    @desktop.SourceError::NoGoodBuild(
      channel,
      failed_build~,
      failed_checks~,
      source~,
    ) =>
      FromSource(NoGoodBuild(channel, failed_build~, failed_checks~, source~))
    @desktop.SourceError::BadRelease(error, source~) =>
      FromSource(BadRelease(error, source~))
    @desktop.SourceError::NotReceived(text) => FromSource(NotReceived(text))
    StepError(text) => Failed(text)
    error => Failed("The installation did not work: \{error}")
  }
}

///|
pub impl @desktop.DesktopProvider for ArchiveProvider with fn installed(
  self,
  instance,
) {
  let site = self.site(instance) catch { error => raise failure(error) }
  site.put_back() catch {
    error => raise failure(error)
  }
  guard site.has_program() else { return None }
  let program = site.place.program()
  let record = site.record()
  let version = record.map(r => r.version)
  let build = record.bind(r => r.build)
  Some({ instance, version, build, program, })
}

///|
pub impl @desktop.DesktopProvider for ArchiveProvider with fn available(
  self,
  choice,
) {
  // No network for a machine that no release supports.
  guard self.machine.app() is Some(platform) else {
    raise NoAppForMachine(self.machine.name())
  }
  let list = self.source.release(choice) catch {
    error => raise FromSource(error)
  }
  match choice {
    Channel(ch) => {
      guard list.files(platform) is Some(files) &&
        list.platform_build(platform) is Some(pbuild) else {
        match list.latest() {
          Some(latest) if latest.failed || !latest.failed_checks.is_empty() =>
            raise FromSource(
              NoGoodBuild(
                ch,
                failed_build=latest.build,
                failed_checks=latest.failed_checks,
                source="the channel list for \{platform.name()}",
              ),
            )
          _ =>
            raise FromSource(
              NoRelease(
                choice,
                source="the channel list for \{platform.name()}",
              ),
            )
        }
      }
      let newer_not_ready = match list.latest() {
        Some(latest) if !latest.failed &&
          latest.failed_checks.is_empty() &&
          latest.build.number() > pbuild.build.number() => Some(latest.build)
        _ => None
      }
      let latest_failed = match list.latest() {
        Some(latest) if latest.failed || !latest.failed_checks.is_empty() =>
          Some((latest.build, latest.failed_checks))
        _ => None
      }
      @desktop.DesktopRelease::fast_track(
        pbuild.version,
        {
          build: pbuild.build,
          not_checked: pbuild.not_checked,
          newer_not_ready,
          latest_failed,
        },
        files=Some(files),
      )
    }
    Newest | Exact(_) => {
      if list.channel() is Some(ch) {
        raise FromSource(
          BadRelease(
            WrongList(
              "The list is for fast-track channel \{ch.name()}, not a stable release.",
            ),
            source="the release list",
          ),
        )
      }
      @desktop.DesktopRelease::stable(
        list.version(),
        files=Some(self.files_of(list)),
      )
    }
  }
}

///|
pub impl @desktop.DesktopProvider for ArchiveProvider with fn install(
  self,
  instance,
  release,
  report~,
) {
  let place = self.install_place(instance, release, event => {
    self.log(event)
    report(event)
  }) catch {
    error => raise failure(error)
  }
  {
    instance,
    version: Some(release.version),
    build: release.build(),
    program: place.program(),
  }
}

///|
async fn ArchiveProvider::install_place(
  self : ArchiveProvider,
  instance : @app.InstanceName,
  release : @desktop.DesktopRelease,
  report : Report,
) -> @desktop.InstallPlace {
  let build = release.build()
  let files = match release.files {
    Some(files) => files
    None =>
      match build {
        Some(fast) => {
          guard self.machine.app() is Some(platform) else {
            raise @desktop.ProviderError::NoAppForMachine(self.machine.name())
          }
          let list = self.source.release(Channel(fast.channel()))
          match list.platform_build(platform) {
            Some(pb) if pb.build == fast => self.files_of(list)
            Some(pb) =>
              raise @desktop.ProviderError::FromSource(
                NoRelease(
                  Channel(fast.channel()),
                  source="the channel list (expected \{fast.tag()}, found \{pb.build.tag()})",
                ),
              )
            None =>
              raise @desktop.ProviderError::FromSource(
                NoRelease(
                  Channel(fast.channel()),
                  source="the channel list for \{platform.name()}",
                ),
              )
          }
        }
        None => self.files_of(self.source.release(Exact(release.version)))
      }
  }
  let site = self.site(instance, app_channel=release.channel())
  let lock = site.lock()
  defer lock.close()
  let stage = site.prepare(report)
  // The next run removes what stays here.
  errdefer (@async.protect_from_cancel(() => remove_tree(stage)) catch {
    _ => ()
  })
  self.install_in(site, stage, release.version, build, files, report)
  site.place
}

///|
/// Makes the new app in the folder `stage`, and puts it in the place of the old one.
async fn ArchiveProvider::install_in(
  self : ArchiveProvider,
  site : Site,
  stage : String,
  version : @contracts.Version,
  build : @contracts.FastBuildIdentity?,
  files : @desktop.ReleaseFiles,
  report : Report,
) -> Unit {
  // These come before the download.
  site.check_stopped()
  site.check_bundle()
  let tar = tar_program(self.platform, self.env_vars)
  let app = join(stage, app_name)
  let here = self.engine_here(site, files.engine_id, app)
  let app_archive = join(stage, "app.tar.gz")
  let engine_folder = join(stage, "engine")
  let folder : @desktop.ReleaseFolder = match build {
    Some(fast) => BuildFolder(fast)
    None => VersionFolder(version)
  }
  let is_new_engine = match
    @desktop.InstallPlan(files, here.map(engine => engine.id())) {
    AppOnly(app=archive, id) => {
      report(EngineKept(id))
      get_archive(self.source, folder, archive, app_archive, report)
      false
    }
    AppAndEngine(app=archive, engine~, _) => {
      let engine_archive = join(stage, "engine.tar.gz")
      get_archive(self.source, folder, archive, app_archive, report)
      get_archive(self.source, folder, engine, engine_archive, report)
      self.logger.debug("Unpacking the engine with {Program}", [tar])
      unpack(tar, engine_archive, engine_folder)
      @fs.remove(engine_archive)
      true
    }
  }
  self.logger.debug("Unpacking the app with {Program}", [tar])
  unpack(tar, app_archive, app)
  @fs.remove(app_archive)
  let paths = match (self.platform, here) {
    (Linux, _) => {
      if is_new_engine {
        ignore(site.link_engine(files.engine_id, app, unpacked=engine_folder))
      }
      []
    }
    (_, Some(engine)) if !is_new_engine => {
      let paths = engine.paths().iter().collect()
      self.logger.debug("Copying the engine from {Folder}", [site.folder])
      for path in paths {
        let name = path.to_string()
        copy_tree(join(site.folder, name), join(app, name), self.platform)
      }
      paths
    }
    _ => {
      let paths = engine_roots(engine_folder, app)
      for path in paths {
        let name = path.to_string()
        move_path(join(engine_folder, name), join(app, name))
      }
      paths
    }
  }
  let bundle = self.complete(site, stage, app, {
    version,
    engine: @desktop.InstalledEngine(
      files.engine_id,
      paths,
      size=engine_size(app, paths.iter()),
    ),
    build,
  })
  report(Replacing)
  site.move_app(() => {
    // The download needs some time, so the user can have started the app.
    site.check_stopped()
    site.check_bundle()
    self.logger.debug("Moving the new app to {Folder}", [site.folder])
    site.swap(app, bundle)
  })
  // The new app is in its place.
  remove_or_report(site.old_folder(), report)
  remove_or_report(stage, report)
  site.remove_unused_engines(report) catch {
    error =>
      report(
        Incomplete("An engine that no app uses can stay. \{error_text(error)}"),
      )
  }
  site.write_entry(self.env_vars, report)
  report(Installed(version))
}

///|
/// The engine with this ID, when the machine has all its files. On Linux the new app in the
/// folder `app` gets its link to the engine, so that another run does not remove it.
async fn ArchiveProvider::engine_here(
  self : ArchiveProvider,
  site : Site,
  id : @desktop.EngineId,
  app : String,
) -> @desktop.InstalledEngine? {
  if self.platform is Linux {
    return if site.link_engine(id, app) {
      Some(@desktop.InstalledEngine(id, [], size=0UL))
    } else {
      if kind_of(site.engine_folder(id)) is Some(_) {
        self.warn_damaged_engine(id)
      }
      None
    }
  }
  guard site.record() is Some({ engine, .. }) &&
    engine.id() == id &&
    !engine.paths().is_empty() else {
    return None
  }
  // An engine with a file that is missing or not complete would make the new app wrong too.
  guard engine_size(site.folder, engine.paths().iter()) == engine.size() else {
    self.warn_damaged_engine(id)
    return None
  }
  Some(engine)
}

///|
/// The log says why the command gets an engine that the machine has.
fn ArchiveProvider::warn_damaged_engine(
  self : ArchiveProvider,
  id : @desktop.EngineId,
) -> Unit {
  self.logger.warn(
    "The engine {Engine} is not complete, so a new one replaces it",
    [id.to_string()],
  )
}

///|
/// Checks the new app, and writes its instance and its record. It gives the bundle that goes
/// into the folder `Applications`, if there is one.
async fn ArchiveProvider::complete(
  self : ArchiveProvider,
  site : Site,
  stage : String,
  app : String,
  record : @desktop.AppRecord,
) -> String? {
  let place = site.place
  for path in [place.program(), place.binary()] {
    let program = site.in_folder(app, path)
    guard kind_of(program) is Some(Regular) else {
      raise StepError("The new app has no program at \{program}.")
    }
  }
  let new_bundle = site.in_folder(app, place.app())
  if place.instance_file() is Some(path) {
    let file = site.in_folder(app, path)
    @fs.write_file(
      file,
      "\{place.instance().to_string()}\n",
      create_mode=CreateNew,
    ) catch {
      error => raise StepError("\{file} cannot be made: \{error}")
    }
    if self.platform is MacOs && self.signs {
      // The new file made the signature of the release wrong.
      run_tool("/usr/bin/codesign", [
        "--force", "--sign", "-", "--preserve-metadata=entitlements,flags,identifier",
        new_bundle,
      ])
    }
  }
  if self.platform is MacOs && self.signs {
    run_tool("/usr/bin/codesign", ["--verify", "--deep", "--strict", new_bundle])
  }
  @fs.write_file(
    site.in_folder(app, place.record_file()),
    "\{record.to_json().stringify(indent=2)}\n",
    create_mode=CreateNew,
  )
  guard site.bundle() is Some(target) else { return None }
  make_folder(parent(target))
  let bundle = join(stage, "bundle.app")
  move_path(new_bundle, bundle)
  // The bundle comes to its place after the link.
  @fs.symlink(target~, new_bundle)
  Some(bundle)
}

///|
pub extend ArchiveProvider with @desktop.DesktopProvider::{
  installed,
  available,
  install,
}
