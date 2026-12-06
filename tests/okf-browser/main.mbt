///|
/// Publishes the results of the browser checks for the Playwright test.
extern "js" fn publish(result : String) -> Unit =
  #| (result) => { globalThis.okfBrowserResult = result; }

///|
/// Runs the store conformance checks in the page, each in its own directory
/// of the origin private file system or its own IndexedDB database: the
/// browser store with each write method and on the root handle, worker writes
/// in a row and at the same time, the IndexedDB store, two IndexedDB databases
/// that share no file, an IndexedDB store whose database another store
/// upgrades, and two IndexedDB writes at the same time that conflict.
///
/// Before the checks, the page finds what each write method of the browser
/// does, with a write of its own. The check of a method that the browser
/// cannot do is a skip with its reason, and only after the store reported a
/// write as a store error.
///
/// Publishes one `name=result` line for each check, where the result is `ok`,
/// `skipped: <reason>` or `failed: <error>`.
async fn main {
  let writable_probe = MethodProbe::of(raw_writable_probe())
  let with_writable = writable_probe.expectation(
    missing=no_writable_skip,
    loses=lost_writable_skip,
  )
  let with_worker = MethodProbe::of(raw_sync_access_probe()).expectation(
    missing=no_sync_access_skip,
    loses=lost_sync_access_skip,
  )
  let with_auto = auto_expectation(writable_probe, with_writable, with_worker)
  let worker_store : async () -> @browser.BrowserStore = () => {
    @browser.BrowserStore::origin_private(
      path=@okf.StoreDir("okf-worker"),
      writes=SyncAccessWorker,
    )
  }
  let auto_store : async () -> @browser.BrowserStore = () => {
    @browser.BrowserStore::origin_private(path=@okf.StoreDir("okf-auto"))
  }
  let writable_store : async () -> @browser.BrowserStore = () => {
    @browser.BrowserStore::origin_private(
      path=@okf.StoreDir("okf-writable"),
      writes=Writable,
    )
  }
  let root_worker_store : async () -> @browser.BrowserStore = () => {
    @browser.BrowserStore(
      @browser.origin_private_root(),
      writes=SyncAccessWorker,
    )
  }
  let sequence_store : async () -> @browser.BrowserStore = () => {
    @browser.BrowserStore::origin_private(
      path=@okf.StoreDir("okf-sequence"),
      writes=SyncAccessWorker,
    )
  }
  let worker = with_worker.check(worker_store, () => check(worker_store))
  let auto = with_auto.check(auto_store, () => check(auto_store))
  let writable = with_writable.check(writable_store, () => check(writable_store))
  let idb = idb_check()
  let idb_separate = idb_separate_check()
  let root_worker = with_worker.check(root_worker_store, () => {
    check(root_worker_store, prefix=@okf.StoreDir("okf-root-worker"))
  })
  let worker_sequence = with_worker.check(sequence_store, () => {
    worker_sequence_check(sequence_store)
  })
  let idb_reopen = idb_reopen_check()
  let idb_conflict = idb_conflict_check()
  let lines = [
    "writable=" + writable,
    "worker=" + worker,
    "auto=" + auto,
    "idb=" + idb,
    "idb-separate=" + idb_separate,
    "root-worker=" + root_worker,
    "worker-sequence=" + worker_sequence,
    "idb-reopen=" + idb_reopen,
    "idb-conflict=" + idb_conflict,
  ]
  publish(lines.join("\n"))
}

///|
/// What one write method of this browser does with the content of a file.
/// The page finds this with a write of its own, without the store, so a fault
/// of the store cannot hide a fault of the browser. The presence of a method
/// does not show that it works.
priv enum MethodProbe {
  /// The browser does not have the method, or the method raises
  /// `NotSupportedError`.
  Missing
  /// The method raises no error, and the file does not have the content.
  LosesContent
  /// The file has the content.
  Works
  /// The probe got no answer.
  Unknown(String)
}

///|
/// Writes `probe` to a file of the origin private file system with
/// `createWritable()` on the page, and reads the file.
extern "js" fn raw_writable_probe() -> @js_async.Promise[String] =
  #| () => (async () => {
  #|   try {
  #|     const proto = globalThis.FileSystemFileHandle && globalThis.FileSystemFileHandle.prototype;
  #|     if (!proto || typeof proto.createWritable !== "function") return "missing";
  #|     const root = await globalThis.navigator.storage.getDirectory();
  #|     const dir = await root.getDirectoryHandle("okf-probe", { create: true });
  #|     const file = await dir.getFileHandle("writable.txt", { create: true });
  #|     const stream = await file.createWritable();
  #|     await stream.write("probe");
  #|     await stream.close();
  #|     return (await (await file.getFile()).text()) === "probe" ? "works" : "loses-content";
  #|   } catch (e) {
  #|     if (e && e.name === "NotSupportedError") return "missing";
  #|     return "no answer: " + String((e && e.message) || e);
  #|   }
  #| })()

///|
/// Writes `probe` to a file of the origin private file system with
/// `createSyncAccessHandle()`, and reads the file. The method exists only in
/// a dedicated worker, so the probe starts one worker and stops it.
extern "js" fn raw_sync_access_probe() -> @js_async.Promise[String] =
  #| () => new Promise((resolve) => {
  #|   const code = `self.onmessage = async () => {
  #|     try {
  #|       const root = await navigator.storage.getDirectory();
  #|       const dir = await root.getDirectoryHandle("okf-probe", { create: true });
  #|       const file = await dir.getFileHandle("sync.txt", { create: true });
  #|       if (typeof file.createSyncAccessHandle !== "function") { self.postMessage("missing"); return; }
  #|       const handle = await file.createSyncAccessHandle();
  #|       await handle.truncate(0);
  #|       await handle.write(new TextEncoder().encode("probe"), { at: 0 });
  #|       await handle.flush();
  #|       await handle.close();
  #|       const text = await (await file.getFile()).text();
  #|       self.postMessage(text === "probe" ? "works" : "loses-content");
  #|     } catch (e) {
  #|       self.postMessage(e && e.name === "NotSupportedError" ? "missing" : "no answer: " + String((e && e.message) || e));
  #|     }
  #|   };`;
  #|   let url = null;
  #|   try {
  #|     url = URL.createObjectURL(new Blob([code], { type: "text/javascript" }));
  #|     const worker = new Worker(url);
  #|     const done = (answer) => { worker.terminate(); URL.revokeObjectURL(url); resolve(answer); };
  #|     worker.onmessage = (event) => done(String(event.data));
  #|     worker.onerror = (event) => done("no answer: " + String((event && event.message) || "the probe worker did not start"));
  #|     worker.postMessage(0);
  #|   } catch (e) {
  #|     if (url) URL.revokeObjectURL(url);
  #|     resolve("no answer: " + String((e && e.message) || e));
  #|   }
  #| })

///|
/// The answer of a probe as a `MethodProbe`.
async fn MethodProbe::of(probe : @js_async.Promise[String]) -> MethodProbe {
  let answer = probe.wait() catch { e => return Unknown(e.to_string()) }
  match answer {
    "missing" => Missing
    "loses-content" => LosesContent
    "works" => Works
    other => Unknown(other)
  }
}

///|
/// What the check of a write method must give in this browser.
priv enum Expectation {
  /// The browser can do the write, so the check must pass.
  MustPass
  /// The browser cannot do the write. The store must report a write with
  /// content as a store error, and the check is then this skip.
  MustReport(String)
  /// The probe of the browser got no answer, so the check fails.
  NoAnswer(String)
}

///|
/// The expectation for a method with this probe. `missing` and `loses` are
/// the skips for a method that the browser does not have and for a method
/// that loses the content.
fn MethodProbe::expectation(
  self : MethodProbe,
  missing~ : String,
  loses~ : String,
) -> Expectation {
  match self {
    Works => MustPass
    Missing => MustReport(missing)
    LosesContent => MustReport(loses)
    Unknown(message) => NoAnswer(message)
  }
}

///|
/// The expectation for a store with automatic selection. The store writes
/// with createWritable() when the browser has the method, and through the
/// worker when it does not. `writable` is the probe of createWritable(), and
/// `with_writable` and `with_worker` are the expectations of the two methods.
fn auto_expectation(
  writable : MethodProbe,
  with_writable : Expectation,
  with_worker : Expectation,
) -> Expectation {
  match writable {
    Missing => with_worker
    LosesContent | Works | Unknown(_) => with_writable
  }
}

///|
/// The skips of the checks. `opfs.spec.cjs` has the same texts, and says which
/// engine on which system can give each of them.
let no_writable_skip : String = "skipped: this browser has no createWritable()"

///|
let lost_writable_skip : String = "skipped: createWritable() of this browser does not keep the content of a file"

///|
let no_sync_access_skip : String = "skipped: createSyncAccessHandle() of this browser is not supported"

///|
let lost_sync_access_skip : String = "skipped: createSyncAccessHandle() of this browser does not keep the content of a file"

///|
/// The result of a check with this expectation. `make` makes the store of
/// the check, and `run` is the check for a browser that can do the write.
async fn Expectation::check(
  self : Expectation,
  make : async () -> @browser.BrowserStore,
  run : async () -> String,
) -> String {
  match self {
    MustPass => run()
    MustReport(skip) => reported_write(make, skip)
    NoAnswer(message) =>
      "failed: the probe of the browser got no answer: \{message}"
  }
}

///|
/// In a browser that cannot do the write, the store must report a write with
/// content as a store error. The check is the skip only then: a write that
/// succeeds there is a lost write.
async fn reported_write(
  make : async () -> @browser.BrowserStore,
  skip : String,
) -> String {
  // A store that the page cannot make is a failure, and not a skip.
  let store = make() catch { e => return "failed: " + describe(e) }
  let path = @okf.StorePath("okf-reported/a.md")
  try {
    store.write_text(path, "# A")
    "failed: the store did not report a write that the browser cannot do"
  } catch {
    // Only the error of the write of this file is the report.
    @provider.Failed(FileAt(at), _) if at == path => skip
    e => "failed: " + describe(e)
  }
}

///|
async fn check(
  make : async () -> @browser.BrowserStore,
  prefix~ : @okf.StoreDir = @okf.StoreDir::root(),
) -> String {
  @conformance.check_store(make(), prefix~) catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
async fn idb_check() -> String {
  try {
    let store = @idb.IdbStore::open(
      database=@idb.DatabaseName("okf-conformance"),
    )
    @conformance.check_store(store)
  } catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
/// Two IndexedDB stores with different database names share no file.
async fn idb_separate_check() -> String {
  try {
    let one = @idb.IdbStore::open(database=@idb.DatabaseName("okf-one"))
    let two = @idb.IdbStore::open(database=@idb.DatabaseName("okf-two"))
    one.write_text(@okf.StorePath("kb/a.md"), "# A")
    if two.list(@okf.StoreDir::root()).length() != 0 {
      return "failed: a write to okf-one appears in okf-two"
    }
  } catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
/// Worker writes: a delete right after a write, and three writes to one file
/// at the same time, which must all succeed and keep the last content.
async fn worker_sequence_check(
  make : async () -> @browser.BrowserStore,
) -> String {
  try {
    let store = make()
    let path = @okf.StorePath("a.md")
    store.write_text(path, "# A")
    store.delete(path)
    if store.list(@okf.StoreDir::root()).length() != 0 {
      return "failed: the delete after a write left the file"
    }
    @async.with_task_group(group => {
      for i in 0..<3 {
        group.spawn_bg(() => store.write_text(path, "v\{i}"))
      }
    })
    let last = store.read_text(path)
    if last != "v2" {
      return "failed: parallel writes left \{last}"
    }
  } catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
/// A store whose database another store upgrades, to add its object store,
/// opens its connection again and keeps working.
async fn idb_reopen_check() -> String {
  try {
    let database = @idb.DatabaseName("okf-shared")
    let first = @idb.IdbStore::open(
      database~,
      object_store=@idb.ObjectStoreName("files"),
    )
    first.write_text(@okf.StorePath("a.md"), "# A")
    let second = @idb.IdbStore::open(
      database~,
      object_store=@idb.ObjectStoreName("other"),
    )
    second.write_text(@okf.StorePath("b.md"), "# B")
    first.write_text(@okf.StorePath("c.md"), "# C")
    let names = first.list(@okf.StoreDir::root()).map(e => e.name.to_string())
    if names != ["a.md", "c.md"] {
      return "failed: the first store lists \{names.join(", ")}"
    }
  } catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
/// Two writes at the same time, of a file and of a file under it, leave one
/// of them: the path check and the write share one transaction.
async fn idb_conflict_check() -> String {
  try {
    let store = @idb.IdbStore::open(database=@idb.DatabaseName("okf-conflict"))
    let failures = []
    @async.with_task_group(group => {
      for text in ["kb/a", "kb/a/b.md"] {
        let path = @okf.StorePath(text)
        group.spawn_bg(() => {
          store.write_text(path, "x") catch {
            e => failures.push(e)
          }
        })
      }
    })
    if failures.length() != 1 {
      return "failed: \{failures.length()} of the two writes failed"
    }
  } catch {
    e => return "failed: " + describe(e)
  }
  "ok"
}

///|
/// The case and the details of a check failure.
fn describe(error : Error) -> String {
  match error {
    @provider.Failed(at, message) => "Failed at \{at}: \{message}"
    @provider.NotFound(at) => "NotFound at \{at}"
    @provider.PermissionDenied(at) => "PermissionDenied at \{at}"
    @provider.InvalidPath(message) => "InvalidPath: \{message}"
    _ => error.to_string()
  }
}
