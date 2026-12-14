///|
/// Test support: a new, empty temporary directory whose name starts with `prefix`.
async fn temporary_directory(
  prefix : String,
) -> String raise @provider.StoreError {
  call("mkdtemp", prefix).text()
}

///|
/// Removes a directory and everything in it.
async fn remove_directory(path : String) -> Unit raise @provider.StoreError {
  call("rmdir", path) |> ignore
}

///|
async test "the Node.js store meets the store contract" {
  let dir = temporary_directory("okf-node-")
  @conformance.check_store(NodeStore(@provider.StoreRoot(dir)))
  remove_directory(dir)
}

///|
async test "the Node.js store reports missing directories" {
  let store = NodeStore(@provider.StoreRoot("/definitely/not/here/okf"))
  let missing = try store.list(@okf.StoreDir::root()) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(
    missing,
    Some(@provider.NotFound(DirectoryAt(@okf.StoreDir::root()))),
  )
}

///|
async test "Node.js store failures name no host path" {
  let dir = temporary_directory("okf-node-message-")
  let store = NodeStore(@provider.StoreRoot(dir))
  store.write_text(@okf.StorePath("a.md"), "# A")
  // A file is in the place of the directory.
  let message = try store.write_text(@okf.StorePath("a.md/b.md"), "# B") catch {
    @provider.Failed(_, message) => message
    e => fail("not a Failed error: \{e}")
  } noraise {
    _ => fail("no error")
  }
  remove_directory(dir)
  assert_false(message.contains("okf-node-message-"), msg=message)
  assert_true(message.contains("'a.md'"), msg=message)
}

///|
extern "js" fn fs_sync(op : String, a : String, b : String) -> String =
  #| (op, a, b) => {
  #|   const fs = globalThis.process.getBuiltinModule("node:fs");
  #|   if (op === "mkdir") { fs.mkdirSync(a, { recursive: true }); return ""; }
  #|   if (op === "write") { fs.writeFileSync(a, b); return ""; }
  #|   if (op === "read") return fs.readFileSync(a, "utf8");
  #|   if (op === "exists") return fs.existsSync(a) ? "yes" : "no";
  #|   if (op === "symlink") { fs.symlinkSync(a, b); return ""; }
  #|   return "";
  #| }

///|
async test "the Node.js store refuses symlinks that leave its root" {
  let base = temporary_directory("okf-node-link-")
  let root = base + "/root"
  let outside = base + "/outside"
  fs_sync("mkdir", root, "") |> ignore
  fs_sync("mkdir", outside, "") |> ignore
  fs_sync("write", outside + "/secret.md", "secret") |> ignore
  fs_sync("write", root + "/inside.md", "# In") |> ignore
  fs_sync("symlink", outside + "/secret.md", root + "/link.md") |> ignore
  fs_sync("symlink", outside, root + "/out") |> ignore
  fs_sync("symlink", root + "/inside.md", root + "/alias.md") |> ignore
  let store = NodeStore(@provider.StoreRoot(root))
  assert_eq(store.list(@okf.StoreDir::root()).map(e => e.name.to_string()), [
    "alias.md", "inside.md",
  ])
  let read_denied = try store.read_text(@okf.StorePath("link.md")) catch {
    @provider.PermissionDenied(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(read_denied)
  let write_denied = try
    store.write_text(@okf.StorePath("link.md"), "x")
  catch {
    @provider.PermissionDenied(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(write_denied)
  let dir_denied = try
    store.write_text(@okf.StorePath("out/new.md"), "x")
  catch {
    @provider.PermissionDenied(_) => true
    _ => false
  } noraise {
    _ => false
  }
  assert_true(dir_denied)
  assert_eq(fs_sync("read", outside + "/secret.md", ""), "secret")
  assert_eq(fs_sync("exists", outside + "/new.md", ""), "no")
  assert_eq(store.read_text(@okf.StorePath("alias.md")), "# In")
  store.delete(@okf.StorePath("link.md"))
  assert_eq(fs_sync("read", outside + "/secret.md", ""), "secret")
  remove_directory(base)
}
