///|
/// What installs the desktop app on this machine. Its steps go to the logger.
async fn desktop_provider(
  source : @command.AppSource,
  logger : &@logging.Logger,
  platform : @core.Platform,
  env_vars : Map[String, String],
) -> &@desktop.DesktopProvider raise @desktop.ProviderError {
  let base = @core.BaseFolder::of_env(platform, env_vars) catch {
    error => raise Failed(error.message())
  }
  let source = match source {
    Releases({ proxy, ca_file, site, }) =>
      @downloads.SiteSource(
        site,
        @downloads.Downloads(proxy~, ca_file?, logger~),
      )
      as &@desktop.ReleaseSource
    InFolder(folder) =>
      @archives.FolderSource(folder) as &@desktop.ReleaseSource
  }
  @archives.ArchiveProvider(
    source~,
    base~,
    platform~,
    machine=@archives.this_machine(platform, env_vars),
    env_vars~,
    logger~,
  )
}
