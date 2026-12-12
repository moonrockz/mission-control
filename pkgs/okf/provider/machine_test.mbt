///|
fn split_text(
  layout : @provider.MachineLayout,
  text : String,
) -> (@provider.MachineVolume, Array[String])? {
  let segments = text
    .split("/")
    .map(s => s.to_owned())
    .filter(s => s != "")
    .collect()
  match layout.split(segments[:]) {
    Some((volume, rest)) => Some((volume, rest.iter().collect()))
    None => None
  }
}

///|
test "the volume of a store path with Windows drives" {
  assert_eq(split_text(WindowsDrives, "C:/a/b"), Some((Drive('C'), ["a", "b"])))
  assert_eq(split_text(WindowsDrives, "c:/a"), Some((Drive('C'), ["a"])))
  assert_eq(split_text(WindowsDrives, "D:"), Some((Drive('D'), [])))
  // A first name that is not a drive.
  assert_eq(split_text(WindowsDrives, "a/b"), None)
  assert_eq(split_text(WindowsDrives, "ab:/x"), None)
  assert_eq(split_text(WindowsDrives, "1:/x"), None)
  assert_eq(split_text(WindowsDrives, ""), None)
}

///|
test "the volume of a store path with the root slash" {
  assert_eq(split_text(RootSlash, "a/b"), Some((Root, ["a", "b"])))
  assert_eq(split_text(RootSlash, "C:/a"), Some((Root, ["C:", "a"])))
  assert_eq(split_text(RootSlash, ""), Some((Root, [])))
}

///|
test "the store segment of a volume" {
  assert_eq(@provider.MachineVolume::Drive('C').segment(), Some("C:"))
  assert_eq(@provider.MachineVolume::Root.segment(), None)
}

///|
/// A store with one folder `kb` that has `a.md` and an entry that it cannot read.
struct LockedStore {}

///|
impl @provider.DocumentStore for LockedStore with fn list(_, dir) {
  guard dir.to_string() == "kb" else { raise NotFound(DirectoryAt(dir)) }
  [
    { name: entry_name("a.md"), kind: File, },
    { name: entry_name("locked"), kind: Unreadable("Access is denied."), },
  ]
}

///|
impl @provider.DocumentStore for LockedStore with fn read_text(_, path) {
  guard path.to_string() == "kb/a.md" else { raise NotFound(FileAt(path)) }
  "# A"
}

///|
impl @provider.DocumentStore for LockedStore with fn read_bytes(_, path) {
  raise NotFound(FileAt(path))
}

///|
impl @provider.DocumentStore for LockedStore with fn write_text(_, path, _) {
  raise PermissionDenied(FileAt(path))
}

///|
impl @provider.DocumentStore for LockedStore with fn write_bytes(_, path, _) {
  raise PermissionDenied(FileAt(path))
}

///|
impl @provider.DocumentStore for LockedStore with fn delete(_, path) {
  raise PermissionDenied(FileAt(path))
}

///|
impl @provider.DocumentStore for LockedStore with fn modified(_, _) {
  None
}

///|
fn entry_name(text : String) -> @okf.EntryName {
  @okf.EntryName(text) catch {
    _ => abort("not an entry name: \{text}")
  }
}

///|
async test "a load that comes to an unreadable entry names it" {
  let kb = @okf.StoreDir("kb")
  let error : @provider.StoreError? = try {
    @provider.load_set(LockedStore::{ }, under=kb) |> ignore
    None
  } catch {
    e => Some(e)
  }
  assert_eq(
    error,
    Some(
      @provider.StoreError::Failed(
        FileAt(@okf.StorePath("kb/locked")),
        "Access is denied.",
      ),
    ),
  )
}
