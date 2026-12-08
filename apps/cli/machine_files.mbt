///|
/// The configuration files of this machine.
priv struct MachineFiles {
  platform : @config.Platform
}

///|
impl @settings.ConfigFiles for MachineFiles with fn probe(self, path) {
  let native = path.to_native(self.platform)
  let fs_kind = @fs.kind(native, follow_symlink=true) catch { _ => return None }
  let kind : @packs.PolicyFileKind = match fs_kind {
    Regular => Regular
    Directory => Directory
    SymLink => SymLink
    _ => Other
  }
  let size : Int64 = if kind is Regular {
    try {
      let f = @fs.open(native, mode=ReadOnly)
      defer f.close()
      f.size()
    } catch {
      _ => return None
    }
  } else {
    0L
  }
  Some((kind, size))
}

///|
impl @settings.ConfigFiles for MachineFiles with fn read(self, path) {
  let native = path.to_native(self.platform)
  if @settings.ConfigFiles::probe(self, path) is Some((kind, size)) {
    match
      @packs.check_policy_file(
        display_path=native,
        real_path=native,
        required_root=None,
        kind~,
        size~,
      ) {
      Err(_) => return None
      Ok(_) => ()
    }
  } else {
    return None
  }
  Some(@fs.read_file(native).text()) catch {
    _ => None
  }
}

///|
impl @settings.ConfigFiles for MachineFiles with fn list(self, dir) {
  let folder = dir.to_native(self.platform)
  let names = @fs.readdir(folder) catch { _ => return None }
  let entries = []
  for name in names {
    let kind : @config.EntryKind = try
      @fs.kind(dir.child(name).to_native(self.platform))
    catch {
      _ => continue
    } noraise {
      Directory => Directory
      Regular => File
      _ => continue
    }
    entries.push(@config.DirEntry::{ name, kind, })
  }
  Some(entries)
}
