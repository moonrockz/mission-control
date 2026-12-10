///|
/// The layout of this machine.
fn machine_layout() -> @provider.MachineLayout {
  if @async.platform is Windows {
    WindowsDrives
  } else {
    RootSlash
  }
}

///|
/// The store directory of a host directory in the store of the machine. A store
/// path splits on `/` and `\`, so `C:\Temp\x` is `C:/Temp/x` and `/tmp/x` is
/// `tmp/x`.
fn store_dir_of(host : String) -> @okf.StoreDir raise {
  @okf.StoreDir(host)
}

///|
fn names_of(entries : Array[@provider.StoreEntry]) -> Array[String] {
  entries.map(e => e.name.to_string())
}

///|
async test "the machine store meets the store contract below a temporary folder" {
  let dir = @afs.tmpdir(prefix="okf-machine-")
  @conformance.check_store(
    @fs.MachineStore(machine_layout()),
    prefix=store_dir_of(dir),
  )
  @afs.rmdir(dir, recursive=true)
}

///|
async test "a listing hides each name that starts with a dot on each system" {
  let dir = @afs.tmpdir(prefix="okf-machine-hidden-")
  @afs.mkdir(dir + "/docs")
  @afs.mkdir(dir + "/.claude")
  @afs.write_file(dir + "/notes.md", "# Notes", create_mode=CreateOrTruncate)
  @afs.write_file(dir + "/.env", "A=1", create_mode=CreateOrTruncate)
  // `mkdir` sets no attribute "hidden", so only the name rule hides `.claude`
  // and `.env` on Windows. The expected listing is the same on each system.
  let expected = ["docs", "notes.md"]
  let machine = @fs.MachineStore(machine_layout())
  assert_eq(names_of(machine.list(store_dir_of(dir))), expected)
  let inside = @fs.FsStore(@provider.StoreRoot(dir))
  assert_eq(names_of(inside.list(@okf.StoreDir::root())), expected)
  @afs.rmdir(dir, recursive=true)
}

///|
async test "a listing gives an entry whose kind cannot be read as unreadable" {
  // On Linux and macOS a folder without the right `x` lets a process list the
  // names in it, but not read the kind of each name. Windows has no modes: the
  // next test makes such an entry with an access list.
  guard !(@async.platform is Windows) else { return }
  let dir = @afs.tmpdir(prefix="okf-machine-locked-")
  @afs.mkdir(dir + "/kb")
  @afs.write_file(dir + "/kb/a.md", "# A", create_mode=CreateOrTruncate)
  @afs.mkdir(dir + "/kb/locked")
  @afs.chmod(dir + "/kb", 0o444)
  let machine = @fs.MachineStore(machine_layout())
  let entries = machine.list(store_dir_of(dir + "/kb")) catch {
    e => {
      @afs.chmod(dir + "/kb", 0o755)
      @afs.rmdir(dir, recursive=true)
      fail("the listing failed: \{e}")
    }
  }
  @afs.chmod(dir + "/kb", 0o755)
  @afs.rmdir(dir, recursive=true)
  // A process with each right, such as root, reads the kinds.
  if entries.iter().all(e => !(e.kind is Unreadable(_))) {
    println("skipped: this process reads each entry, also without the right x")
    return
  }
  assert_eq(names_of(entries), ["a.md", "locked"])
  assert_true(entries.iter().all(e => e.kind is Unreadable(_)))
}

///|
async test "an error of the machine store names the full store path" {
  let dir = @afs.tmpdir(prefix="okf-machine-error-")
  @afs.mkdir(dir + "/a.md")
  let path = @okf.StorePath(dir + "/a.md")
  let machine = @fs.MachineStore(machine_layout())
  let error : @provider.StoreError? = try {
    machine.read_text(path) |> ignore
    None
  } catch {
    e => Some(e)
  }
  // The error of the system, with its context. The store gives only the text of the
  // system, such as `Is a directory` or `Incorrect function.`, and the caller names
  // the path.
  let system = try {
    @afs.read_file(dir + "/a.md") |> ignore
    ""
  } catch {
    e => e.to_string()
  }
  @afs.rmdir(dir, recursive=true)
  match error {
    Some(Failed(FileAt(at), message)) => {
      assert_eq(at, path)
      assert_true(message != "", msg=system)
      assert_false(message.contains("OSError"), msg=message)
      assert_false(message.contains("@fs."), msg=message)
      assert_true(system.contains(": \{message}"), msg=system)
    }
    _ => fail("not a failure at the file")
  }
}

///|
async test "a store path without a drive is not found with Windows drives" {
  let machine = @fs.MachineStore(WindowsDrives)
  let index = @okf.StorePath("index.md")
  let error : @provider.StoreError? = try {
    machine.read_text(index) |> ignore
    None
  } catch {
    e => Some(e)
  }
  assert_eq(error, Some(NotFound(FileAt(index))))
  assert_eq(machine.list(@okf.StoreDir::root()), [])
}

///|
async test "the machine store follows a link to a folder outside the folder" {
  // On Windows a link to a directory is a junction, which needs no privilege.
  let base = @afs.tmpdir(prefix="okf-machine-link-")
  @afs.mkdir(base + "/inside")
  @afs.mkdir(base + "/outside")
  @afs.write_file(base + "/outside/a.md", "# A", create_mode=CreateOrTruncate)
  @afs.symlink(target=base + "/outside", base + "/inside/link")
  let machine = @fs.MachineStore(machine_layout())
  let entries = machine.list(store_dir_of(base + "/inside"))
  let text = machine.read_text(@okf.StorePath(base + "/inside/link/a.md"))
  @afs.rmdir(base, recursive=true)
  assert_eq(entries, [{ name: @okf.EntryName("link"), kind: Directory, }])
  assert_eq(text, "# A")
}

///|
async test "the machine store follows a junction to another drive" {
  // Only Windows has drives; Linux and macOS have one root.
  guard @async.platform is Windows else { return }
  // The first other drive with a folder that this process can write.
  let mut other : String? = None
  for letter in "DEFGHIJ" {
    let root = "\{letter}:/"
    if (@afs.exists(root) catch { _ => false }) {
      other = Some(root)
      break
    }
  }
  guard other is Some(root) else {
    println("skipped: this machine has no second drive")
    return
  }
  let target = root + "okf-machine-drive-test"
  let made = Some(@afs.mkdir(target, recursive=true, allow_exist=true)) catch {
    _ => None
  }
  guard made is Some(_) else {
    println("skipped: this process cannot write to \{root}")
    return
  }
  @afs.write_file(target + "/a.md", "# A", create_mode=CreateOrTruncate)
  let base = @afs.tmpdir(prefix="okf-machine-junction-")
  @afs.symlink(target~, base + "/link")
  let machine = @fs.MachineStore(WindowsDrives)
  let text = machine.read_text(@okf.StorePath(base + "/link/a.md"))
  @afs.rmdir(base, recursive=true)
  @afs.rmdir(target, recursive=true)
  assert_eq(text, "# A")
}

///|
/// Runs a program of Windows with no console window, and fails with its output when it
/// does not end with 0.
async fn windows_tool(program : String, args : Array[String]) -> Unit {
  let (code, out, err) = @process.collect_output(
    program,
    args,
    no_console_window=true,
  )
  guard code == 0 else {
    fail(
      "\{program} \{args.join(" ")} ended with \{code}: \{out.text()}\{err.text()}",
    )
  }
}

///|
async test "on Windows a listing gives an entry that an access list locks as unreadable" {
  // Linux and macOS: the test before this one uses the mode of a folder.
  guard @async.platform is Windows else { return }
  let dir = @afs.tmpdir(prefix="okf-machine-acl-")
  @afs.write_file(dir + "\\a.md", "# A", create_mode=CreateOrTruncate)
  @afs.write_file(dir + "\\locked.md", "# B", create_mode=CreateOrTruncate)
  // `S-1-1-0` is Everyone. The owner keeps the right to change the list back.
  let locked = dir + "\\locked.md"
  windows_tool("icacls", [locked, "/deny", "*S-1-1-0:(R)"])
  let machine = @fs.MachineStore(machine_layout())
  let entries : Result[Array[@provider.StoreEntry], Error] = Ok(
    machine.list(store_dir_of(dir)),
  ) catch {
    e => Err(e)
  }
  windows_tool("icacls", [locked, "/remove:d", "*S-1-1-0"])
  @afs.rmdir(dir, recursive=true)
  let entries = match entries {
    Ok(entries) => entries
    Err(e) => fail("the listing failed: \{e}")
  }
  assert_eq(names_of(entries), ["a.md", "locked.md"])
  assert_eq(entries[0].kind, File)
  guard entries[1].kind is Unreadable(reason) else {
    fail("the locked entry is not unreadable")
  }
  assert_true(reason != "", msg=reason)
  assert_false(reason.contains("OSError"), msg=reason)
}

///|
async test "on Windows a listing hides an entry with the attribute hidden" {
  // Linux and macOS have no attribute "hidden": the name rule is the only rule there.
  guard @async.platform is Windows else { return }
  let dir = @afs.tmpdir(prefix="okf-machine-attrib-")
  @afs.mkdir(dir + "\\docs")
  @afs.write_file(
    dir + "\\desktop.ini",
    "[.ShellClassInfo]",
    create_mode=CreateOrTruncate,
  )
  windows_tool("attrib", ["+h", dir + "\\desktop.ini"])
  let machine = @fs.MachineStore(machine_layout())
  let names = names_of(machine.list(store_dir_of(dir)))
  @afs.rmdir(dir, recursive=true)
  assert_eq(names, ["docs"])
}
