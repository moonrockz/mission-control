///|
/// The releases on GitHub or on a mirror.
pub struct SiteSource {
  priv site : @desktop.ReleaseSite
  priv downloads : Downloads
}

///|
pub fn SiteSource::SiteSource(
  site : @desktop.ReleaseSite,
  downloads : Downloads,
) -> SiteSource {
  { site, downloads, }
}

///|
/// The most bytes of `desktop.json`. A list has about 2 kB.
let list_limit : Int32 = 1_000_000

///|
fn SiteSource::address(
  self : SiteSource,
  folder : @desktop.ReleaseFolder,
  name : @desktop.FileName,
) -> @desktop.FileAddress raise @desktop.SourceError {
  self.site.file(folder, name) catch {
    error => raise NotReceived(error.message())
  }
}

///|
/// Raised when a list has more bytes than a list can have.
priv suberror LongList {
  LongList
}

///|
pub impl @desktop.ReleaseSource for SiteSource with fn release(self, choice) {
  let source = self.site.to_string()
  let name = @desktop.FileName(@desktop.release_list_file) catch {
    _ => panic()
  }
  let folder : @desktop.ReleaseFolder = match choice {
    Newest => LatestFolder
    Exact(version) => VersionFolder(version)
    Channel(channel) => ChannelFolder(channel)
  }
  let address = self.address(folder, name)
  let text = @buffer.Buffer()
  self.downloads.get(address, write=bytes => {
    guard text.length() + bytes.length() <= list_limit else { raise LongList }
    text.write_bytesview(bytes)
  }) catch {
    DownloadError(NotThere(_)) => raise NoRelease(choice, source~)
    DownloadError(problem) => raise NotReceived(problem.message())
    LongList => raise BadRelease(WrongList("It is too long."), source~)
    error => raise NotReceived("\{error}")
  }
  let list = @desktop.ReleaseList::parse(@utf8.decode_lossy(text.contents())) catch {
    error => raise BadRelease(error, source~)
  }
  match choice {
    Newest =>
      if list.channel() is Some(ch) {
        raise BadRelease(
          WrongList(
            "The list is for fast-track channel \{ch.name()}, not a stable release.",
          ),
          source~,
        )
      }
    Exact(version) => {
      if list.channel() is Some(ch) {
        raise BadRelease(
          WrongList(
            "The list is for fast-track channel \{ch.name()}, not a stable release.",
          ),
          source~,
        )
      }
      if list.version() != version {
        raise NoRelease(choice, source~)
      }
    }
    Channel(channel) =>
      if list.channel() != Some(channel) {
        raise NoRelease(choice, source~)
      }
  }
  list
}

///|
pub impl @desktop.ReleaseSource for SiteSource with fn fetch(
  self,
  folder,
  archive,
  write~,
) {
  // The folder of the version or build comes first, because a newer release can come at any time.
  // A small mirror can have only the folder `latest` or `<channel>`.
  let folders : Array[@desktop.ReleaseFolder] = match (self.site, folder) {
    (GitHub, _) => [folder]
    (Mirror(_), VersionFolder(_)) => [folder, LatestFolder]
    (Mirror(_), BuildFolder(build)) => [folder, ChannelFolder(build.channel())]
    (Mirror(_), _) => [folder]
  }
  let last = folders.length() - 1
  for i, folder in folders {
    let address = self.address(folder, archive.name())
    self.downloads.get(address, write~) catch {
      // The server sent no byte of the archive.
      DownloadError(NotThere(_)) if i < last => continue
      DownloadError(problem) =>
        raise @desktop.SourceError::NotReceived(problem.message())
      error => raise error
    }
    return
  }
}

///|
pub extend SiteSource with @desktop.ReleaseSource::{release, fetch}
