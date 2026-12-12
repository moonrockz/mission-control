///|
/// The files of a machine of a scenario. When the machine ignores the case of letters, each
/// path is in lower case in the inner store, and each path that the command gives is read in
/// lower case. When the machine has a locked entry, the listing of its folder also has that
/// entry, as an entry that the store cannot read.
priv struct MachineDouble {
  inner : @memory.MemoryStore
  folding : Bool
  /// The store text of the folder of the locked entry, and its name.
  locked : (String, String)?
}

///|
fn MachineDouble::new(
  inner : @memory.MemoryStore,
  machine : Machine,
) -> MachineDouble {
  let locked = machine.locked.map(path => {
    let text = machine.store_text(path)
    match text.rev_find("/") {
      Some(at) => (text[:at].to_owned(), text[at + 1:].to_owned())
      None => ("", text)
    }
  })
  { inner, folding: machine.folding, locked, }
}

///|
/// The text of a path in the inner store.
fn MachineDouble::stored(self : MachineDouble, text : String) -> String {
  if self.folding {
    text.to_lower()
  } else {
    text
  }
}

///|
fn MachineDouble::path(
  self : MachineDouble,
  path : @okf.StorePath,
) -> @okf.StorePath raise @provider.StoreError {
  @okf.StorePath(self.stored(path.to_string())) catch {
    _ => raise NotFound(FileAt(path))
  }
}

///|
impl @provider.DocumentStore for MachineDouble with fn list(self, dir) {
  let entries = if dir.is_root() {
    self.inner.list(dir)
  } else {
    let stored = @okf.StoreDir(self.stored(dir.to_string())) catch {
      _ => raise @provider.StoreError::NotFound(DirectoryAt(dir))
    }
    self.inner.list(stored)
  }
  if self.locked is Some((folder, name)) &&
    self.stored(dir.to_string()) == self.stored(folder) {
    entries.push({
      name: @okf.EntryName(name) catch {
        _ => panic()
      },
      kind: Unreadable("Access is denied."),
    })
  }
  entries
}

///|
impl @provider.DocumentStore for MachineDouble with fn read_text(self, path) {
  self.inner.read_text(self.path(path))
}

///|
impl @provider.DocumentStore for MachineDouble with fn read_bytes(self, path) {
  self.inner.read_bytes(self.path(path))
}

///|
impl @provider.DocumentStore for MachineDouble with fn write_text(
  self,
  path,
  text,
) {
  self.inner.write_text(self.path(path), text)
}

///|
impl @provider.DocumentStore for MachineDouble with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.inner.write_bytes(self.path(path), bytes)
}

///|
impl @provider.DocumentStore for MachineDouble with fn delete(self, path) {
  self.inner.delete(self.path(path))
}

///|
impl @provider.DocumentStore for MachineDouble with fn modified(self, path) {
  self.inner.modified(self.path(path))
}
