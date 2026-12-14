///|
/// What an install writes: the bundle, the selection of the lock, and the other files that the
/// install writes after the files of the bundle, such as the OpenSpec config.
pub struct Choice {
  priv bundle : @bundle.Bundle
  priv selection : @bundle.Selection
  priv writes : Array[@bundle.ManagedFile]
}

///|
/// The bundle and the selection of an install, and its other files.
pub fn Choice::Choice(
  bundle : @bundle.Bundle,
  selection~ : @bundle.Selection,
  writes~ : Array[@bundle.ManagedFile] = [],
) -> Choice {
  { bundle, selection, writes: writes.copy(), }
}

///|
/// Hooks called directly before each I/O operation in `install_bundle_with`, used by white-box
/// tests to inject races or mid-write failures between preflight and each operation.
priv struct InstallHooks {
  before_read : async (@bundle.ManagedPath) -> Unit
  before_mkdir : async (@bundle.ManagedPath) -> Unit
  before_write : async (@bundle.ManagedPath) -> Unit
  before_delete : async (@bundle.ManagedPath) -> Unit
  before_lock_commit : async (@bundle.ManagedPath) -> Unit
  before_rename : async (@bundle.ManagedPath, String) -> Unit
}

///|
fn InstallHooks::none() -> InstallHooks {
  {
    before_read: _ => (),
    before_mkdir: _ => (),
    before_write: _ => (),
    before_delete: _ => (),
    before_lock_commit: _ => (),
    before_rename: (_, _) => (),
  }
}

///|
/// Install a managed bundle into the repository with the safety rules of the install engine.
///
/// The host guards the lock, `<lock>.next`, `reads` (preflight paths checked up front) and `dirs`
/// against symbolic links, reads and parses the lock first, refuses an unsupported lock before
/// calling `choose`, and passes a lazy guarded reader to `choose` (every path read through it is
/// guarded before access). It then reads each path of `@bundle.install_reads`
/// through the guard, plans the install, and stops on a refusal before any write with
/// `InstallError::Refused`. It re-runs the guard directly before every directory creation, read,
/// atomic file write and rename, delete, and lock commit. It writes in this order: directories
/// (one segment at a time, requiring existing segments to be directories), the files of the bundle
/// whose bytes differ (via sibling temp files created with `CreateNew` and atomic rename), the
/// other files of the choice (updating existing regular files in place to preserve POSIX
/// permissions, or creating missing files atomically), the deletes of retired files, and last the
/// lock through `<lock>.next` and an atomic rename. A failed write leaves the previous lock. It
/// gives the name of the installed bundle.
pub async fn install_bundle(
  repository : @extension.RepositoryPath,
  layout : @bundle.LockLayout,
  tool : @bundle.Tool,
  reads~ : Array[@bundle.ManagedPath] = [],
  dirs~ : Array[@bundle.ManagedPath] = [],
  policy~ : @bundle.InstallPolicy = Strict,
  choose~ : async (@bundle.PreviousLock, async (@bundle.ManagedPath) -> Bytes?) -> Choice,
) -> @bundle.BundleName {
  install_bundle_with(
    @async.platform,
    repository,
    layout,
    tool,
    reads~,
    dirs~,
    policy~,
    choose~,
    inspect_path,
  )
}

///|
async fn install_bundle_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  layout : @bundle.LockLayout,
  tool : @bundle.Tool,
  reads~ : Array[@bundle.ManagedPath],
  dirs~ : Array[@bundle.ManagedPath],
  policy~ : @bundle.InstallPolicy = Strict,
  choose~ : async (@bundle.PreviousLock, async (@bundle.ManagedPath) -> Bytes?) -> Choice,
  inspect : async (String) -> PathKind,
  hooks~ : InstallHooks = InstallHooks::none(),
) -> @bundle.BundleName {
  let root = @fs.realpath(repository.text())
  let lock_path = layout.path()
  for path in [lock_path, lock_path.next(), ..reads, ..dirs] {
    let _ = guard_path(platform, root, path, inspect)
  }
  (hooks.before_read)(lock_path)
  let lock_bytes = read_guarded(platform, root, lock_path, inspect)
  let lock_text = lock_bytes.map(bytes => @utf8.decode_lossy(bytes))
  let previous = @bundle.read_lock(layout, lock_text)
  if previous is Unsupported(reason) {
    raise Refused(UnsupportedLock(reason), tool)
  }
  let extra : Map[@bundle.ManagedPath, Bytes?] = Map([])
  let read_extra = async fn(path : @bundle.ManagedPath) -> Bytes? {
    match extra.get(path) {
      Some(cached) => cached
      None => {
        (hooks.before_read)(path)
        let bytes = read_guarded(platform, root, path, inspect)
        extra.set(path, bytes)
        bytes
      }
    }
  }
  let choice = choose(previous, read_extra)
  if @bundle.lock_refusal(choice.bundle, previous) is Some(refusal) {
    raise Refused(refusal, tool)
  }
  let target = @bundle.LockTarget(layout, choice.bundle, choice.selection)
  let current : Map[@bundle.ManagedPath, Bytes?] = Map([])
  for path in @bundle.install_reads(choice.bundle, previous) {
    (hooks.before_read)(path)
    current.set(path, read_guarded(platform, root, path, inspect))
  }
  let plan = @bundle.plan_install(
    target~,
    tool~,
    previous~,
    current=path => current.get(path).unwrap_or(None),
    policy~,
  ) catch {
    refusal => raise Refused(refusal, tool)
  }
  for path in choice.writes.map(file => file.path()) {
    let _ = guard_path(platform, root, path, inspect)
  }
  let parents : Array[@bundle.ManagedPath] = []
  // The lock can be in a folder that no file of the bundle uses, such as `.config/`.
  for
    path in [
      ..choice.bundle.files().map(file => file.path()),
      ..choice.writes.map(file => file.path()),
      lock_path,
    ] {
    if parent_managed(path) is Some(parent) && !parents.contains(parent) {
      parents.push(parent)
    }
  }
  for dir in [..parents, ..dirs] {
    (hooks.before_mkdir)(dir)
    mkdir_guarded(platform, root, dir, inspect)
  }
  for file in plan.writes() {
    (hooks.before_write)(file.path())
    write_atomic_guarded(
      platform,
      root,
      file.path(),
      file.content(),
      inspect,
      SiblingTemp,
      hooks.before_rename,
    )
  }
  for file in choice.writes {
    (hooks.before_read)(file.path())
    if read_guarded(platform, root, file.path(), inspect) !=
      Some(file.content()) {
      (hooks.before_write)(file.path())
      write_choice_guarded(
        platform,
        root,
        file.path(),
        file.content(),
        inspect,
        hooks.before_rename,
      )
    }
  }
  // Retired files go after the managed writes and before the lock: a rerun after an
  // interruption still finds the previous lock and repeats the same decisions.
  for path in plan.deletes() {
    (hooks.before_delete)(path)
    remove_guarded(platform, root, path, inspect)
  }
  // Commit the ownership record last, so a failed write cannot certify a partial install.
  if lock_text != Some(plan.lock()) {
    (hooks.before_lock_commit)(lock_path)
    write_atomic_guarded(
      platform,
      root,
      lock_path,
      @utf8.encode(plan.lock()),
      inspect,
      LockNext,
      hooks.before_rename,
    )
  }
  choice.bundle.name()
}

///|
/// The result of a check of a managed bundle: the resolved repository root, the problems of the
/// install engine in report order, the lock text and the bytes of the other paths that the check
/// read. The fields are private, so a report cannot change after the check.
pub struct BundleReport {
  priv root : String
  priv problems : Array[@bundle.Problem]
  priv lock : String?
  priv extra : Map[@bundle.ManagedPath, Bytes?]
}

///|
/// The absolute repository root that the check resolved.
pub fn BundleReport::root(self : BundleReport) -> String {
  self.root
}

///|
/// A copy of the problems, in report order.
pub fn BundleReport::problems(self : BundleReport) -> Array[@bundle.Problem] {
  self.problems.copy()
}

///|
/// The bytes of one of the other paths that the check read, or `None` for no file.
fn BundleReport::extra(
  self : BundleReport,
  path : @bundle.ManagedPath,
) -> Bytes? {
  self.extra.get(path).unwrap_or(None)
}

///|
/// Read the lock, the other paths of `reads` and the managed files of `@bundle.check_reads`
/// through the guard, and check them with the install engine. `bundle` gives the bundle for the
/// selection of the lock, and `expected` is the bundle name that the lock must record. This never
/// writes, deletes or renames a file.
pub async fn check_bundle(
  repository : @extension.RepositoryPath,
  layout : @bundle.LockLayout,
  bundle~ : (@bundle.Selection) -> @bundle.Bundle,
  expected~ : @bundle.BundleName,
  level~ : @bundle.CheckLevel,
  reads~ : Array[@bundle.ManagedPath] = [],
) -> BundleReport {
  check_bundle_with(
    @async.platform,
    repository,
    layout,
    bundle~,
    expected~,
    level~,
    reads~,
    inspect_path,
  )
}

///|
async fn check_bundle_with(
  platform : @types.Platform,
  repository : @extension.RepositoryPath,
  layout : @bundle.LockLayout,
  bundle~ : (@bundle.Selection) -> @bundle.Bundle,
  expected~ : @bundle.BundleName,
  level~ : @bundle.CheckLevel,
  reads~ : Array[@bundle.ManagedPath],
  inspect : async (String) -> PathKind,
) -> BundleReport {
  let root = @fs.realpath(repository.text())
  let lock = read_guarded(platform, root, layout.path(), inspect).map(bytes => {
    @utf8.decode_lossy(bytes)
  })
  let extra : Map[@bundle.ManagedPath, Bytes?] = Map([])
  for path in reads {
    extra.set(path, read_guarded(platform, root, path, inspect))
  }
  let files : Map[@bundle.ManagedPath, Bytes?] = Map([])
  for path in @bundle.check_reads(layout~, bundle~, expected~, lock~, level~) {
    files.set(path, read_guarded(platform, root, path, inspect))
  }
  let problems = @bundle.check(
    layout~,
    bundle~,
    expected~,
    lock~,
    file=path => files.get(path).unwrap_or(None),
    level~,
  )
  { root, problems, lock, extra, }
}
