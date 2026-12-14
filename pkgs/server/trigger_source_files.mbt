///|
/// A scan is all or nothing. Never synthesize removals from a failed read.
#derive(Eq, Debug)
pub(all) suberror ScanError {
  Refused
  Incomplete
  Unavailable
}

///|
priv struct TriggerScan {
  binding : TriggerBinding
  ports : TriggerSourcePorts
  root : @core.FolderPath
  filter : @trigger_sources.Filter
  files : Map[String, String]
  mut remaining : Int32
  mut bytes : Int64
}

///|
async fn TriggerScan::check(
  self : TriggerScan,
  path : @core.FolderPath,
) -> Unit {
  guard (self.ports.permit)(self.binding, self.filter.root) is Some(approved) &&
    approved.same_folder(self.root) &&
    self.root.contains(path) else {
    raise ScanError::Refused
  }
  let physical = @core.FolderPath(
    @fs.realpath(path.to_string()),
    path.platform(),
  )
  guard physical.same_folder(path) else { raise ScanError::Refused }
}

///|
// Enumerate from open directory handles and open one segment at a time.
// Check both before and after opening, before any file contents are read.
async fn TriggerScan::walk(
  self : TriggerScan,
  folder : @core.FolderPath,
  dir : @fs.Directory,
  prefix : String,
  depth : Int32,
) -> Unit {
  guard depth <= 64 else { raise Incomplete }
  let changed = @fs.mtime(folder.to_string(), follow_symlink=false)
  while dir.next(include_hidden=true) is Some(entry) {
    self.remaining -= 1
    guard self.remaining >= 0 else { raise Incomplete }
    let name = entry.name
    if @trigger_sources.reserved(name) {
      continue
    }
    guard !name.contains("\\") &&
      !name.contains(":") &&
      !name.contains("/") &&
      name != ".." &&
      name != "." else {
      raise ScanError::Refused
    }
    let path = folder.child(name)
    let relative = prefix + name
    self.check(folder)
    match @fs.kind(path.to_string(), follow_symlink=false) {
      SymLink => raise ScanError::Refused
      Directory => {
        self.check(path)
        let child = dir.open(name, mode=ReadOnly).as_dir()
        defer child.close()
        self.check(path)
        self.walk(path, child, relative + "/", depth + 1)
      }
      Regular if self.filter.includes(relative) => {
        self.check(path)
        let file = dir.open(name, mode=ReadOnly)
        defer file.close()
        guard file.kind() is Regular else { raise ScanError::Refused }
        let size = file.size()
        guard size >= 0 && size <= self.bytes else { raise Incomplete }
        self.bytes -= size
        let stamp = file.mtime()
        self.check(path)
        let bytes = file.read_exactly(size.to_int())
        guard file.size() == size && file.mtime() == stamp else {
          raise Incomplete
        }
        self.check(path)
        self.files[relative] = @runs.sha256_hex(bytes)
      }
      _ => ()
    }
  }
  self.check(folder)
  guard @fs.mtime(folder.to_string(), follow_symlink=false) == changed else {
    raise Incomplete
  }
}

///|
async fn permitted_trigger_root(
  binding : TriggerBinding,
  ports : TriggerSourcePorts,
  state : @core.FolderPath,
) -> @core.FolderPath {
  guard binding.subscription.source is Files(filter) &&
    (ports.permit)(binding, filter.root) is Some(root) &&
    (filter.root is External(_) || root.same_folder(binding.worktree)) &&
    !root.contains(state) &&
    !state.contains(root) &&
    !root.names().iter().any(@trigger_sources.reserved) &&
    @fs.kind(root.to_string(), follow_symlink=false) is Directory &&
    real_path(root).same_folder(root) &&
    (ports.permit)(binding, filter.root) is Some(current) &&
    current.same_folder(root) else {
    raise ScanError::Refused
  }
  root
}

///|
fn trigger_root_digest(root : @core.FolderPath) -> String {
  @runs.sha256_hex(@utf8.encode(root.to_string()))
}

///|
/// Resolve the current grant on every pass. The approved root must be its
/// own physical path. A root containing the live state is never observable.
pub async fn scan_trigger_files(
  binding : TriggerBinding,
  ports : TriggerSourcePorts,
  state : @core.FolderPath,
  max_entries~ : Int32 = 4096,
) -> @trigger_sources.Snapshot raise ScanError {
  @async.with_timeout(5000, error=ScanError::Incomplete, () => {
    guard binding.subscription.source is Files(filter) else {
      raise ScanError::Refused
    }
    let root = permitted_trigger_root(binding, ports, state)
    let scan : TriggerScan = {
      binding,
      ports,
      root,
      filter,
      files: Map([]),
      remaining: max_entries,
      bytes: 16777216L,
    }
    scan.check(root)
    let dir = @fs.opendir(root.to_string())
    defer dir.close()
    scan.check(root)
    scan.walk(root, dir, "", 0)
    @trigger_sources.Snapshot(
      filter,
      scan.files,
      location=trigger_root_digest(root),
    )
  }) catch {
    ScanError::_ as err => raise err
    _ => raise Unavailable
  }
}
