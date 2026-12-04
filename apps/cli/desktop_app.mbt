///|
/// The releases of Mission Control, which this version cannot download.
priv struct NoDownloads {}

///|
let no_downloads : @desktop.SourceError = NotReceived(
  "This version cannot download the desktop app. Give it the folder with a release: mission-control desktop install --from FOLDER",
)

///|
impl @desktop.ReleaseSource for NoDownloads with fn release(_, _) {
  raise no_downloads
}

///|
impl @desktop.ReleaseSource for NoDownloads with fn fetch(_, _, _, write~) {
  ignore(write)
  raise no_downloads
}

///|
/// What installs the desktop app on this machine.
async fn desktop_provider(
  source : @command.AppSource,
  platform : @core.Platform,
  env_vars : Map[String, String],
) -> &@desktop.DesktopProvider raise @desktop.ProviderError {
  let base = @core.BaseFolder::of_env(platform, env_vars) catch {
    error => raise Failed(error.message())
  }
  let source = match source {
    Releases(_) => NoDownloads::{ } as &@desktop.ReleaseSource
    InFolder(folder) =>
      @archives.FolderSource(folder) as &@desktop.ReleaseSource
  }
  @archives.ArchiveProvider(
    source~,
    base~,
    platform~,
    machine=@archives.this_machine(platform, env_vars),
    env_vars~,
  )
}
