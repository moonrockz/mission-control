///|
async test "the filesystem store meets the store contract" {
  let dir = @afs.tmpdir(prefix="okf-fs-")
  @conformance.check_store(@fs.FsStore(@provider.StoreRoot(dir)))
  @afs.rmdir(dir, recursive=true)
}

///|
/// Makes a link at `path` to the file `target`. False when Windows does not let
/// this process make one: `@afs.symlink` needs the privilege
/// `SeCreateSymbolicLinkPrivilege`, also in Developer Mode. Any other failure
/// raises.
async fn made_file_link(target~ : String, path : String) -> Bool {
  @afs.symlink(target~, path) catch {
    // 1314 is ERROR_PRIVILEGE_NOT_HELD.
    @os_error.OSError(1314, ..) if @async.platform is Windows => return false
    e => raise e
  }
  true
}

///|
/// The message of the `Failed` error that `op` raises.
async fn failure_of(op : async () -> Unit) -> String {
  op() catch {
    @provider.Failed(_, message) => return message
    e => fail("not a Failed error: \{e}")
  }
  fail("no error")
}

///|
async test "filesystem store failures name no host path" {
  let dir = @afs.tmpdir(prefix="okf-fs-message-")
  @afs.write_file(dir + "/a.md", "# A", create_mode=CreateOrTruncate)
  let store = @fs.FsStore(@provider.StoreRoot(dir))
  let below = failure_of(async fn() {
    store.list(@okf.StoreDir("a.md")) |> ignore
  })
  let file_root = @fs.FsStore(@provider.StoreRoot(dir + "/a.md"))
  let root = failure_of(async fn() {
    file_root.list(@okf.StoreDir::root()) |> ignore
  })
  @afs.rmdir(dir, recursive=true)
  for message in [below, root] {
    assert_false(message.contains("okf-fs-message-"), msg=message)
  }
  assert_true(below.contains("a.md"), msg=below)
}

///|
async test "the filesystem store takes each form of a Windows root" {
  // On other platforms `\` is part of a file name, so there is nothing to test.
  guard @async.platform is Windows else { return }
  let dir = @afs.tmpdir(prefix="okf-fs-root-")
  let slashes = dir.replace_all(old="\\", new="/")
  let backslashes = dir.replace_all(old="/", new="\\")
  for root in [slashes, slashes + "/", backslashes, backslashes + "\\"] {
    @conformance.check_store(@fs.FsStore(@provider.StoreRoot(root)))
    @afs.rmdir(dir, recursive=true)
    @afs.mkdir(dir)
  }
  @afs.rmdir(dir)
}

///|
async test "the filesystem store refuses a linked directory that leaves its root" {
  // On Windows a link to a directory is a junction, which needs no privilege.
  let base = @afs.tmpdir(prefix="okf-fs-dir-link-")
  let root = base + "/root"
  let outside = base + "/root2"
  @afs.mkdir(root + "/sub", recursive=true)
  @afs.mkdir(outside, recursive=true)
  @afs.write_file(
    outside + "/secret.md",
    "secret",
    create_mode=CreateOrTruncate,
  )
  @afs.write_file(root + "/sub/in.md", "# In", create_mode=CreateOrTruncate)
  @afs.symlink(target=outside, root + "/out")
  @afs.symlink(target=root + "/sub", root + "/alias")
  let store = @fs.FsStore(@provider.StoreRoot(root))
  let names = store.list(@okf.StoreDir::root()).map(e => e.name.to_string())
  assert_eq(names, ["alias", "sub"])
  assert_eq(store.read_text(@okf.StorePath("alias/in.md")), "# In")
  let secret = @okf.StorePath("out/secret.md")
  let denied = (op : async () -> Unit) => {
    op() catch {
      @provider.PermissionDenied(_) => return true
      _ => return false
    }
    false
  }
  assert_true(denied(async fn() { store.read_text(secret) |> ignore }))
  assert_true(denied(async fn() { store.write_text(secret, "x") }))
  assert_true(
    denied(async fn() { store.write_text(@okf.StorePath("out/a/new.md"), "x") }),
  )
  assert_true(denied(async fn() { store.delete(secret) }))
  assert_true(denied(async fn() { store.list(@okf.StoreDir("out")) |> ignore }))
  assert_eq(@afs.read_file(outside + "/secret.md").text(), "secret")
  assert_false(@afs.exists(outside + "/a"))
  @afs.rmdir(base, recursive=true)
}

///|
async test "the filesystem store refuses symlinks that leave its root" {
  let base = @afs.tmpdir(prefix="okf-fs-link-")
  let root = base + "/root"
  let outside = base + "/outside"
  @afs.mkdir(root, recursive=true)
  @afs.mkdir(outside, recursive=true)
  @afs.write_file(
    outside + "/secret.md",
    "secret",
    create_mode=CreateOrTruncate,
  )
  @afs.write_file(root + "/inside.md", "# In", create_mode=CreateOrTruncate)
  if !made_file_link(target=outside + "/secret.md", root + "/link.md") {
    @afs.rmdir(base, recursive=true)
    println(
      "skipped: Windows does not let this process make a symbolic link to a file",
    )
    return
  }
  @afs.symlink(target=outside, root + "/out")
  @afs.symlink(target=root + "/inside.md", root + "/alias.md")
  let store = @fs.FsStore(@provider.StoreRoot(root))
  let names = store.list(@okf.StoreDir::root()).map(e => e.name.to_string())
  assert_eq(names, ["alias.md", "inside.md"])
  let denied = (op : async () -> Unit) => {
    op() catch {
      @provider.PermissionDenied(_) => return true
      _ => return false
    }
    false
  }
  assert_true(
    denied(async fn() { store.read_text(@okf.StorePath("link.md")) |> ignore }),
  )
  assert_true(
    denied(async fn() { store.write_text(@okf.StorePath("link.md"), "x") }),
  )
  assert_true(
    denied(async fn() { store.write_text(@okf.StorePath("out/new.md"), "x") }),
  )
  assert_eq(@afs.read_file(outside + "/secret.md").text(), "secret")
  assert_false(@afs.exists(outside + "/new.md"))
  assert_eq(store.read_text(@okf.StorePath("alias.md")), "# In")
  store.delete(@okf.StorePath("link.md"))
  assert_eq(@afs.read_file(outside + "/secret.md").text(), "secret")
  @afs.rmdir(base, recursive=true)
}
