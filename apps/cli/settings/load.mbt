///|
/// Reads the configuration files of a machine. A file or a folder that cannot be read counts
/// as missing.
pub(open) trait ConfigFiles {
  async fn read(Self, @config.FileTreePath) -> String? noraise
  async fn list(Self, @config.FileTreePath) -> Array[@config.DirEntry]? noraise
  /// Probes file kind and byte size before reading file content. Returns `None`
  /// when the path does not exist or the backend cannot probe without reading.
  async fn probe(Self, @config.FileTreePath) -> (@packs.PolicyFileKind, Int64)? noraise = _
}

///|
impl ConfigFiles with fn probe(_self, _path) {
  None
}

///|
/// The configuration files in a store of the whole machine: the store path
/// `w/a.toml` is `/w/a.toml`, and on Windows `C:/w/a.toml` is `C:\w\a.toml`.
pub(all) struct StoreFiles(&@provider.DocumentStore)

///|
/// The store path of a file tree path, for a store of the whole machine: the
/// drive of a Windows path is the first name. `None` for a network share, which
/// has no store path.
fn store_names(path : @config.FileTreePath) -> String? {
  let volume = match path.root().to_string() {
    "/" => []
    [letter, ':', ..] =>
      [
        @provider.MachineVolume::Drive(letter.to_ascii_uppercase())
        .segment()
        .unwrap_or(""),
      ]
    _ => return None
  }
  Some((volume + path.names()).join("/"))
}

///|
pub impl ConfigFiles for StoreFiles with fn probe(self, path) {
  guard store_names(path) is Some(names) else { return None }
  if names == "" {
    return Some((Directory, 0L))
  }
  if (Some(@okf.StoreDir::StoreDir(names)) catch { _ => None }) is Some(dir) {
    if (Some(self.0.list(dir)) catch { _ => None }) is Some(_) {
      return Some((Directory, 0L))
    }
  }
  match
    (Some(self.0.read_bytes(@okf.StorePath::StorePath(names))) catch {
      _ => None
    }) {
    Some(bytes) => Some((Regular, bytes.length().to_int64()))
    None => None
  }
}

///|
pub impl ConfigFiles for StoreFiles with fn read(self, path) {
  guard store_names(path) is Some(names) else { return None }
  match self.probe(path) {
    Some((kind, size)) =>
      match
        @packs.check_policy_file(
          display_path=names,
          real_path=names,
          required_root=None,
          kind~,
          size~,
        ) {
        Ok(_) => ()
        Err(_) => return None
      }
    None => ()
  }
  Some(self.0.read_text(@okf.StorePath::StorePath(names))) catch {
    _ => None
  }
}

///|
pub impl ConfigFiles for StoreFiles with fn list(self, path) {
  guard store_names(path) is Some(names) else { return None }
  try {
    let dir = if names == "" {
      @okf.StoreDir::root()
    } else {
      @okf.StoreDir::StoreDir(names)
    }
    self.0
    .list(dir)
    .filter_map(entry => {
      match entry.kind {
        File =>
          Some(@config.DirEntry::{ name: entry.name.to_string(), kind: File, })
        Directory =>
          Some(@config.DirEntry::{
            name: entry.name.to_string(),
            kind: Directory,
          })
        // The search cannot read it, so it counts as missing.
        Unreadable(_) => None
      }
    })
  } catch {
    _ => None
  } noraise {
    entries => Some(entries)
  }
}

///|
/// Runs the configuration search, and answers each file request from `files`.
/// Probes file kind and size before reading so oversized (> 2 MiB) or
/// non-regular configuration files are refused without reading their content.
pub async fn load_config(
  files : &ConfigFiles,
  builder : @config.ConfigBuilder,
  on_file? : (String, String) -> Unit,
) -> @config.Config raise @config.ConfigError {
  let mut tree = @config.FileTree::new()
  while true {
    match @config.load(builder, tree) {
      Done(config) => return config
      Need(requests) =>
        for request in requests {
          tree = match request {
            ReadFile(path) => {
              if files.probe(path) is Some((kind, size)) {
                match
                  @packs.check_policy_file(
                    display_path=path.to_string(),
                    real_path=path.to_string(),
                    required_root=None,
                    kind~,
                    size~,
                  ) {
                  Err(err) =>
                    raise @config.ConfigError::Parse(
                      format="config",
                      origin=path.to_string(),
                      message=err.message(),
                      line=None,
                      column=None,
                    )
                  Ok(_) => ()
                }
              }
              match files.read(path) {
                // An editor on Windows can put a byte order mark before the text.
                Some(raw) => {
                  let text = match raw {
                    ['\u{feff}', .. rest] => rest.to_owned()
                    _ => raw
                  }
                  if on_file is Some(record) {
                    record(path.to_string(), text)
                  }
                  tree.with_file(path, text)
                }
                None => tree.with_missing(path)
              }
            }
            ListDir(dir) =>
              match files.list(dir) {
                Some(entries) => tree.with_listing(dir, entries)
                None => tree.with_missing(dir)
              }
          }
        }
    }
  }
  panic()
}

///|
pub extend StoreFiles with ConfigFiles::{read, list, probe}
