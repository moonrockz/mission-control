///|
/// The files of one release in a folder.
pub struct FolderSource {
  priv folder : @core.FolderPath
}

///|
pub fn FolderSource::FolderSource(folder : @core.FolderPath) -> FolderSource {
  { folder, }
}

///|
pub impl @desktop.ReleaseSource for FolderSource with fn release(self, choice) {
  let source = self.folder.to_string()
  let path = join(source, @desktop.release_list_file)
  let text = @fs.read_file(path).text() catch {
    @os_error.OSError(_) as error if error.is_ENOENT() =>
      raise NoRelease(Newest, source~)
    error => raise NotReceived("\{path} cannot be read: \{error}")
  }
  let list = @desktop.ReleaseList::parse(text) catch {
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
pub impl @desktop.ReleaseSource for FolderSource with fn fetch(
  self,
  _folder,
  archive,
  write~,
) {
  let path = join(self.folder.to_string(), archive.name().to_string())
  let file = @fs.open(path, mode=ReadOnly) catch {
    error =>
      raise @desktop.SourceError::NotReceived(
        "\{path} cannot be read: \{error}",
      )
  }
  defer file.close()
  for ;; {
    let bytes = file.read_some(max_len=0x100000) catch {
      error =>
        raise @desktop.SourceError::NotReceived(
          "\{path} cannot be read: \{error}",
        )
    }
    guard bytes is Some(bytes) else { break }
    write(bytes)
  }
}

///|
pub extend FolderSource with @desktop.ReleaseSource::{release, fetch}
