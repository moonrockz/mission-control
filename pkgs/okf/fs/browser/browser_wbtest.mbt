///|
async test "the browser store meets the store contract with each write method" {
  for
    writes in [
      WriteMethod::Writable,
      WriteMethod::SyncAccessWorker,
      WriteMethod::Auto,
    ] {
    @conformance.check_store(BrowserStore(memory_directory_handle(), writes~))
  }
  // Without createWritable, as in Safari 18.
  @conformance.check_store(
    BrowserStore(memory_directory_handle(kind=NoWritable)),
  )
}

///|
async test "the browser store reports a permission error and writes nothing" {
  let store = BrowserStore(memory_directory_handle(access=ReadOnly))
  let path = @okf.StorePath("a.md")
  let denied = try store.write_text(path, "x") catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(denied, Some(@provider.PermissionDenied(FileAt(path))))
  assert_eq(store.list(@okf.StoreDir::root()).length(), 0)
}

///|
async test "automatic selection uses createWritable when it exists, and the worker otherwise" {
  let with_handle = memory_directory_handle()
  let store = BrowserStore(with_handle)
  assert_eq(store.writes(), Auto)
  store.write_text(@okf.StorePath("a.md"), "# A")
  store.write_text(@okf.StorePath("b/c.md"), "# C")
  assert_eq(stand_in_writes(with_handle), [WritableWrite, WritableWrite])
  let without = memory_directory_handle(kind=NoWritable)
  let store = BrowserStore(without)
  store.write_text(@okf.StorePath("a.md"), "# A")
  store.write_bytes(@okf.StorePath("b/c.bin"), b"\x01")
  assert_eq(stand_in_writes(without), [SyncWrite, SyncWrite])
  assert_eq(store.read_text(@okf.StorePath("a.md")), "# A")
  assert_eq(store.read_bytes(@okf.StorePath("b/c.bin")), b"\x01")
}

///|
async test "the worker method writes through the worker when createWritable exists" {
  let handle = memory_directory_handle()
  let store = BrowserStore(handle, writes=SyncAccessWorker)
  store.write_text(@okf.StorePath("a.md"), "# A")
  assert_eq(stand_in_writes(handle), [SyncWrite])
}

///|
async test "the worker method is refused for a picked directory" {
  let handle = memory_directory_handle(kind=Picked)
  let store = BrowserStore(handle, writes=SyncAccessWorker)
  let path = @okf.StorePath("a.md")
  let refused = try store.write_text(path, "x") catch {
    InvalidPath(message) => Some(message)
    _ => None
  } noraise {
    _ => None
  }
  guard refused is Some(message) else { fail("not refused") }
  assert_true(message.contains("origin private file system"))
  assert_true(message.contains("BrowserStore::origin_private"))
  assert_eq(store.list(@okf.StoreDir::root()).length(), 0)
}

///|
async test "a worker write replaces the whole content" {
  let handle = memory_directory_handle(kind=NoWritable)
  let store = BrowserStore(handle)
  let path = @okf.StorePath("kb/a.md")
  store.write_text(path, "# A much longer text than the new one\n")
  store.write_text(path, "# New")
  assert_eq(store.read_text(path), "# New")
}

///|
async test "a failed worker write reports a store error and leaves no partial file" {
  let handle = memory_directory_handle(kind=NoWritable)
  let store = BrowserStore(handle)
  store.write_text(@okf.StorePath("kept.md"), "# Kept")
  fail_sync_writes(handle, "new.md")
  fail_sync_writes(handle, "kept.md")
  for name in ["new.md", "kept.md"] {
    let path = @okf.StorePath(name)
    let failed = try store.write_text(path, "# Partial") catch {
      Failed(at, message) => at == FileAt(path) && message.contains(name)
      _ => false
    } noraise {
      _ => false
    }
    assert_true(failed, msg=name)
  }
  let names = store.list(@okf.StoreDir::root()).map(e => e.name.to_string())
  assert_eq(names, ["kept.md"])
  assert_eq(store.read_text(@okf.StorePath("kept.md")), "# Kept")
}

///|
async test "worker writes report a permission error for a read-only handle" {
  let handle = memory_directory_handle(access=ReadOnly, kind=NoWritable)
  let store = BrowserStore(handle)
  let path = @okf.StorePath("a.md")
  let denied = try store.write_text(path, "x") catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(denied, Some(@provider.PermissionDenied(FileAt(path))))
  assert_eq(store.list(@okf.StoreDir::root()).length(), 0)
}

///|
/// The error of a write of `text` to `path`, or `None` for a write that
/// succeeds.
async fn write_error(
  store : BrowserStore,
  path : @okf.StorePath,
  text : String,
) -> @provider.StoreError? {
  try store.write_text(path, text) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
async test "a createWritable write that the file does not keep is a store error" {
  // The caller selected the method, or automatic selection chose it because
  // the browser has it.
  for writes in [WriteMethod::Writable, WriteMethod::Auto] {
    let handle = memory_directory_handle(stream=LosesContent)
    let store = BrowserStore(handle, writes~)
    let path = @okf.StorePath("kb/a.md")
    guard write_error(store, path, "# A") is Some(Failed(at, message)) else {
      fail("the store did not report the lost content")
    }
    assert_eq(at, FileAt(path))
    assert_true(message.contains("createWritable()"))
    assert_true(message.contains("0 of 3 bytes"))
    // The store does not change its write method.
    assert_eq(stand_in_writes(handle), [WritableWrite])
  }
}

///|
async test "a lost write of bytes is a store error" {
  let store = BrowserStore(memory_directory_handle(stream=LosesContent))
  let path = @okf.StorePath("a.bin")
  let failed = try store.write_bytes(path, b"\x01\x02") catch {
    Failed(at, message) =>
      at == FileAt(path) && message.contains("0 of 2 bytes")
    _ => false
  } noraise {
    _ => false
  }
  assert_true(failed)
}

///|
async test "a lost write to a picked directory is a store error" {
  let handle = memory_directory_handle(kind=Picked, stream=LosesContent)
  let store = BrowserStore(handle)
  let path = @okf.StorePath("a.md")
  guard write_error(store, path, "# A") is Some(Failed(at, message)) else {
    fail("the store did not report the lost content")
  }
  assert_eq(at, FileAt(path))
  assert_true(message.contains("0 of 3 bytes"))
}

///|
async test "an empty write succeeds, because the file has the size of the content" {
  let handle = memory_directory_handle(stream=LosesContent)
  let store = BrowserStore(handle)
  let path = @okf.StorePath("a.md")
  store.write_text(path, "")
  assert_eq(store.read_text(path), "")
  assert_eq(stand_in_writes(handle), [WritableWrite])
}

///|
async test "createWritable writes to one file at the same time all succeed, and the last one stays" {
  let handle = memory_directory_handle()
  let store = BrowserStore(handle, writes=Writable)
  let path = @okf.StorePath("kb/a.md")
  let texts = ["# A", "# Bbbbbb", "# Cc"]
  let failures = []
  @async.with_task_group(group => {
    for text in texts {
      group.spawn_bg(() => {
        store.write_text(path, text) catch {
          e => failures.push(e)
        }
      })
    }
  })
  assert_eq(failures, [])
  assert_eq(store.read_text(path), "# Cc")
  assert_eq(stand_in_writes(handle), [
    WritableWrite,
    WritableWrite,
    WritableWrite,
  ])
}

///|
async test "a delete after a createWritable write that runs at the same time leaves no file" {
  let store = BrowserStore(memory_directory_handle(), writes=Writable)
  let path = @okf.StorePath("a.md")
  let failures = []
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      store.write_text(path, "# A") catch {
        e => failures.push(e)
      }
    })
    group.spawn_bg(() => store.delete(path) catch { e => failures.push(e) })
  })
  assert_eq(failures, [])
  assert_eq(store.list(@okf.StoreDir::root()).length(), 0)
}

///|
async test "createWritable writes to two files run at the same time" {
  let store = BrowserStore(memory_directory_handle(), writes=Writable)
  @async.with_task_group(group => {
    for name in ["a.md", "b.md"] {
      group.spawn_bg(() => store.write_text(@okf.StorePath(name), name))
    }
  })
  assert_eq(store.read_text(@okf.StorePath("a.md")), "a.md")
  assert_eq(store.read_text(@okf.StorePath("b.md")), "b.md")
}

///|
async test "createWritable keeps a text whose UTF-8 size is not its length" {
  let handle = memory_directory_handle()
  let store = BrowserStore(handle)
  let path = @okf.StorePath("a.md")
  let text = "é — 😀 \u{10FFFF}"
  store.write_text(path, text)
  assert_eq(store.read_text(path), text)
  assert_eq(stand_in_writes(handle), [WritableWrite])
}
