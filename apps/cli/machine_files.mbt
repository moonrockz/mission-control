///|
/// The configuration files of this machine.
priv struct MachineFiles {
  platform : @config.Platform
}

///|
impl @settings.ConfigFiles for MachineFiles with fn read(self, path) {
  let text = Some(@fs.read_file(path.to_native(self.platform)).text()) catch {
    _ => None
  }
  text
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
