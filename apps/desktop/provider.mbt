///|
/// The version or fast-track channel of the app that a user asks for.
#derive(Eq, Debug)
pub(all) enum VersionChoice {
  Newest
  Exact(@contracts.Version)
  Channel(@contracts.FastTrackChannel)
}

///|
/// Fast-track metadata for a release resolved from a fast-track channel.
#derive(Eq, Debug)
pub(all) struct FastTrackRelease {
  build : @contracts.FastBuildIdentity
  /// Checks that did not pass for this build.
  not_checked : ReadOnlyArray[String]
  /// Present when a newer good build exists on the channel but is not ready for this machine.
  newer_not_ready : @contracts.FastBuildIdentity?
  /// Present when the newest build on the channel failed checks (tag and failed check names).
  latest_failed : (@contracts.FastBuildIdentity, ReadOnlyArray[String])?
}

///|
/// Whether a desktop release comes from the stable track or a fast-track channel.
#derive(Eq, Debug)
pub(all) enum ReleaseTrack {
  Stable
  FastTrack(FastTrackRelease)
}

///|
/// A release of the app that a provider can install.
#derive(Eq, Debug)
pub(all) struct DesktopRelease {
  version : @contracts.Version
  /// The archives for this machine. A provider that installs without archives has none.
  files : ReleaseFiles?
  /// Stable or fast-track release metadata.
  track : ReleaseTrack
}

///|
/// Constructs a stable `DesktopRelease` with no fast-track metadata.
pub fn DesktopRelease::stable(
  version : @contracts.Version,
  files~ : ReleaseFiles? = None,
) -> DesktopRelease {
  { version, files, track: Stable, }
}

///|
/// Constructs a fast-track `DesktopRelease`.
pub fn DesktopRelease::fast_track(
  version : @contracts.Version,
  fast : FastTrackRelease,
  files~ : ReleaseFiles? = None,
) -> DesktopRelease {
  { version, files, track: FastTrack(fast), }
}

///|
/// The embedded fast-track build identity of this release, if any.
pub fn DesktopRelease::build(
  self : DesktopRelease,
) -> @contracts.FastBuildIdentity? {
  match self.track {
    Stable => None
    FastTrack(meta) => Some(meta.build)
  }
}

///|
/// The runtime channel of the app in this release.
pub fn DesktopRelease::channel(self : DesktopRelease) -> @contracts.Channel {
  match self.track {
    Stable => Stable
    FastTrack(meta) => meta.build.channel().to_channel()
  }
}

///|
/// An app that is installed for an instance.
#derive(Eq, Debug)
pub(all) struct InstalledApp {
  instance : @app.InstanceName
  /// An app that an older `mise run desktop:install` made does not say its version.
  version : @contracts.Version?
  /// Fast-track build identity when installed from a fast-track channel.
  build : @contracts.FastBuildIdentity?
  /// The program that `mission-control desktop` starts.
  program : @core.FolderPath
}

///|
/// A step of an installation, in the order in which the steps occur.
#derive(Eq, Debug)
pub(all) enum InstallEvent {
  /// The installation gets an archive now.
  ArchiveStarted(ArchiveFile)
  /// More of the archive is there. The parts grow.
  ArchiveProgress(ReceivedPart)
  /// The installed app has the engine of the release, so the new app gets a copy.
  EngineKept(EngineId)
  /// The new app is complete and replaces the old one now.
  Replacing
  /// A step that the app does not need did not work. The text is a sentence for people.
  Incomplete(String)
  /// The new app is in its place.
  Installed(@contracts.Version)
}

///|
/// Raised when a source cannot give a release. Each text is a sentence for people.
#derive(Eq, Debug)
pub(all) suberror SourceError {
  /// The source has no release of the app with this version or channel.
  NoRelease(VersionChoice, source~ : String)
  /// A fast-track channel has no good build because its latest build failed checks.
  NoGoodBuild(
    @contracts.FastTrackChannel,
    failed_build~ : @contracts.FastBuildIdentity,
    failed_checks~ : ReadOnlyArray[String],
    source~ : String,
  )
  /// The list of the release is wrong, or a newer command is necessary.
  BadRelease(ReleaseError, source~ : String)
  /// The source did not give a file.
  NotReceived(String)
}

///|
/// Raised when a provider did not do its work. The installed app then did not change.
/// Each text is a sentence for people.
#derive(Eq, Debug)
pub(all) suberror ProviderError {
  /// The releases have no app for the operating system and the processor, such as
  /// `linux-arm64`.
  NoAppForMachine(String)
  FromSource(SourceError)
  /// The archive does not have the size or the SHA-256 of the list.
  WrongArchive(FileName)
  /// The app in the folder runs.
  AppRuns(folder~ : @core.FolderPath)
  /// Another run changes the app of the instance.
  OtherRun(@app.InstanceName)
  Failed(String)
}

///|
/// Installs the desktop app and says which one is installed. `mission-control desktop
/// install` and `mission-control desktop update` use only this trait, so another program
/// can give another installation, for example one with a signed installer.
pub(open) trait DesktopProvider {
  /// The app of this instance only. The app of another instance is not an answer.
  async fn installed(Self, @app.InstanceName) -> InstalledApp? raise ProviderError
  /// The release that `install` can install. It changes nothing.
  async fn available(Self, VersionChoice) -> DesktopRelease raise ProviderError
  /// Installs the release in the place of the app of this instance. After an error, the
  /// old app is complete and opens.
  async fn install(
    Self,
    @app.InstanceName,
    DesktopRelease,
    report~ : async (InstallEvent) -> Unit noraise,
  ) -> InstalledApp raise ProviderError
}

///|
/// Gives the files of the releases. The installation checks the size and the SHA-256 of
/// each archive, so a source has no check.
pub(open) trait ReleaseSource {
  /// The list of the newest release, of one version, or of a fast-track channel.
  async fn release(Self, VersionChoice) -> ReleaseList raise SourceError
  /// Gives the bytes of an archive from this release folder, in their order.
  /// `write` raises an error to stop the source, and the source passes it on.
  async fn fetch(
    Self,
    ReleaseFolder,
    ArchiveFile,
    write~ : async (BytesView) -> Unit,
  ) -> Unit
}

///|
/// What an installation gets from its source.
#derive(Eq, Debug)
pub(all) enum InstallPlan {
  /// The machine has the engine, so only the app comes from the source.
  AppOnly(app~ : ArchiveFile, EngineId)
  AppAndEngine(app~ : ArchiveFile, engine~ : ArchiveFile, EngineId)
}

///|
/// Selects the archives. `here` is the engine that the machine has and that is complete.
pub fn InstallPlan::InstallPlan(
  files : ReleaseFiles,
  here : EngineId?,
) -> InstallPlan {
  if here == Some(files.engine_id) {
    AppOnly(app=files.app, files.engine_id)
  } else {
    AppAndEngine(app=files.app, engine=files.engine, files.engine_id)
  }
}

///|
/// The problem, as text for people.
pub fn SourceError::message(self : SourceError) -> String {
  match self {
    NoRelease(Newest, source~) => "\{source} has no release of the desktop app."
    NoRelease(Exact(version), source~) =>
      "\{source} has no desktop app of the version \{version.to_string()}."
    NoRelease(Channel(channel), source~) =>
      "The channel \{channel.name()} has no build in \{source}."
    NoGoodBuild(channel, failed_build~, failed_checks~, ..) =>
      if failed_checks.is_empty() {
        "The channel \{channel.name()} has no good build: \{failed_build.tag()} failed checks."
      } else {
        let checks = failed_checks.iter().collect().join(", ")
        "The channel \{channel.name()} has no good build: \{failed_build.tag()} failed \{checks}."
      }
    BadRelease(NewerFormat(_) as error, source~) =>
      "A newer mission-control is necessary for the release in \{source}. \{error.message()} This command has the version \{@contracts.version().to_string()}."
    BadRelease(error, source~) =>
      "The release in \{source} cannot be used. \{error.message()}"
    NotReceived(text) => text
  }
}

///|
/// The problem, as text for people.
pub fn ProviderError::message(self : ProviderError) -> String {
  match self {
    NoAppForMachine(machine) =>
      "There is no desktop app for \{machine}. Use the same UI in your browser: mission-control web"
    FromSource(error) => error.message()
    WrongArchive(name) =>
      "The archive \{name.to_string()} is damaged: its size or its SHA-256 is not the one of the release. Run the command again."
    AppRuns(folder~) =>
      "The desktop app in \{folder.to_string()} runs. Close its windows and stop its servers. 'mission-control status' shows the instances that run, because the app can also serve an instance with another name. 'mission-control stop --instance NAME' stops one. Then run the command again."
    OtherRun(instance) =>
      "Another run changes the app of the instance \{instance.to_string()} now. Wait for its end, and then run the command again."
    Failed(text) => text
  }
}

///|
pub extend VersionChoice with Eq::{not_equal, equal}

///|
pub extend VersionChoice with @debug.Debug::{to_repr}

///|
pub extend FastTrackRelease with Eq::{not_equal, equal}

///|
pub extend FastTrackRelease with @debug.Debug::{to_repr}

///|
pub extend ReleaseTrack with Eq::{not_equal, equal}

///|
pub extend ReleaseTrack with @debug.Debug::{to_repr}

///|
pub extend DesktopRelease with Eq::{not_equal, equal}

///|
pub extend DesktopRelease with @debug.Debug::{to_repr}

///|
pub extend InstalledApp with Eq::{not_equal, equal}

///|
pub extend InstalledApp with @debug.Debug::{to_repr}

///|
pub extend InstallEvent with Eq::{not_equal, equal}

///|
pub extend InstallEvent with @debug.Debug::{to_repr}

///|
pub extend SourceError with Eq::{not_equal, equal}

///|
pub extend SourceError with @debug.Debug::{to_repr}

///|
pub extend ProviderError with Eq::{not_equal, equal}

///|
pub extend ProviderError with @debug.Debug::{to_repr}

///|
pub extend InstallPlan with Eq::{not_equal, equal}

///|
pub extend InstallPlan with @debug.Debug::{to_repr}
