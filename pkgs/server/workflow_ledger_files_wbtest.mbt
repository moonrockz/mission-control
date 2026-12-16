// The private ledger loses no complete record (`KEEP-1` of the change
// `repair-ledger-records`).

///|
let kept_project : String = "urn:mc:proj:kept-11223344"

///|
fn kept_event(name : String) -> @workflow_ledger.LedgerLinkEvent raise {
  EffortRegistered(
    fact_id=@workflow_ledger.FactId("f-\{name}"),
    project=@app.ProjectId(kept_project),
    effort_id=@workflow_ledger.EffortId(name),
    kind=@workflow_ledger.EffortKind::of_wire(Epic),
    title=@workflow_ledger.DiscoveryTitle("Title \{name}"),
    provenance=@workflow_ledger.ObservationProvenance(
      producer=@workflow_ledger.ProducerRef("pm:alex"),
      source=@workflow_ledger.SourceAuthorityId("mission-control"),
      source_revision=@workflow_ledger.SourceRevision("rev-1"),
      observed_at=@app.UnixMillis(1_765_700_000_000L),
      effective_at=None,
      rationale=@workflow_ledger.Rationale("A record of the test"),
    ),
  )
}

///|
priv struct KeptLedger {
  dir : @core.FolderPath
  project : @app.ProjectId
}

///|
fn KeptLedger::open(self : KeptLedger) -> &WorkflowLedgerStore {
  JsonlWorkflowLedgerStore(ledger_dir=self.dir, workspace_roots=() => [], now=() => {
    @app.UnixMillis(1_765_700_000_000L) catch {
      _ => abort("the time of the test is valid")
    }
  })
}

///|
fn KeptLedger::project_dir(self : KeptLedger) -> @core.FolderPath raise {
  self.dir
  .child("projects")
  .child(@workflow_ledger.project_store_dir_name(@app.ProjectId(kept_project)))
}

///|
/// The one file that has the records of the test.
async fn KeptLedger::file(self : KeptLedger) -> String {
  let streams = self.project_dir().child("streams")
  guard @fs.readdir(streams.to_string()) is [name] else { fail("not one file") }
  streams.child(name).to_string()
}

///|
/// The copies of the parts that the ledger removed.
async fn KeptLedger::copies(self : KeptLedger) -> Array[String] {
  let dir = self.project_dir().child("repairs").to_string()
  if !@fs.exists(dir) {
    return []
  }
  let out : Array[String] = []
  for name in @fs.readdir(dir, sort=true) {
    out.push(@fs.read_file("\{dir}/\{name}").text())
  }
  out
}

///|
/// The names of the efforts that a new process reads.
async fn KeptLedger::names(
  self : KeptLedger,
) -> Array[String] raise WorkflowLedgerStoreError {
  let store = self.open()
  let names : Array[String] = []
  for item in store.read_links_stream(self.project) {
    if item.event() is EffortRegistered(effort_id~, ..) {
      names.push(effort_id.as_str())
    }
  }
  store.close() catch {
    _ => ()
  }
  names
}

///|
/// The fault that stops `run`.
async fn kept_fault(
  run : async () -> Unit raise WorkflowLedgerStoreError,
) -> WorkflowLedgerStoreError {
  try run() catch {
    err => err
  } noraise {
    _ => fail("the ledger gave no fault")
  }
}

///|
/// Runs a test with a ledger that has one change for each item of `changes`.
async fn with_kept_ledger(
  changes : ReadOnlyArray[ReadOnlyArray[String]],
  run : async (KeptLedger, &WorkflowLedgerStore, String) -> Unit,
) -> Unit {
  with_folder("mc-ledger-kept-", folder => {
    let ledger : KeptLedger = {
      dir: @core.FolderPath("\{folder}/private-ledger", test_platform()),
      project: @app.ProjectId(kept_project),
    }
    let store = ledger.open()
    let mut last = 0L
    for change in changes {
      last = store.append_links(
        ledger.project,
        expected_version_of(last),
        change.map(kept_event),
      )
    }
    run(ledger, store, @fs.read_file(ledger.file()).text())
    store.close()
  })
}

///|
/// The text with a different last line. The text keeps its line ending.
fn with_last_line(text : String, change : (String) -> String) -> String {
  let lines = text.split("\n").map(line => line.to_owned()).collect()
  let last = lines.length() - 2
  lines[last] = change(lines[last])
  lines.join("\n")
}

///|
fn half_of(line : String) -> String {
  line.split(",").take(3).collect().join(",")
}

///|
async test "a damaged last record is an error, and its file does not change" {
  let one_by_one : ReadOnlyArray[ReadOnlyArray[String]] = [
    ["E1"],
    ["E2"],
    ["E3"],
  ]
  let one_group : ReadOnlyArray[ReadOnlyArray[String]] = [
    ["E1", "E2", "E3", "E4"],
  ]
  for changes in [one_by_one, one_group] {
    with_kept_ledger(changes, (ledger, store, good) => {
      let damaged = with_last_line(good, half_of)
      let file = ledger.file()
      @fs.write_file(file, damaged, create_mode=CreateOrTruncate)
      let line = good.split("\n").count() - 1

      // A new process, and then the store that was open before the damage.
      let fault = kept_fault(() => ignore(ledger.names()))
      guard fault is LedgerCorruptFile(reason~, ..) else {
        fail(fault.message())
      }
      assert_true(reason.contains("line \{line} is damaged"), msg=reason)
      assert_true(fault.for_person().0 is Damaged)
      let fault = kept_fault(() => {
        ignore(store.read_links_stream(ledger.project))
      })
      assert_true(fault is LedgerCorruptFile(..), msg=fault.message())

      // A new record must not go after the damaged one.
      let next : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] = [
        kept_event("E9"),
      ]
      let fault = kept_fault(() => {
        ignore(
          store.append_links(
            ledger.project,
            expected_version_of(line.to_int64() - 1L),
            next,
          ),
        )
      })
      assert_true(fault is LedgerCorruptFile(..), msg=fault.message())
      assert_eq(@fs.read_file(file).text(), damaged)
      assert_eq(ledger.copies(), [])
    })
  }
}

///|
async test "a last record of a newer format is not damage, and its file does not change" {
  with_kept_ledger([["E1"], ["E2"]], (ledger, _, good) => {
    let newer = with_last_line(good, line => {
      line.replace(old="\"v\":1", new="\"v\":2")
    })
    assert_true(newer != good)
    for text in [newer, newer.trim_end(chars="\n").to_owned()] {
      @fs.write_file(ledger.file(), text, create_mode=CreateOrTruncate)
      let fault = kept_fault(() => ignore(ledger.names()))
      guard fault is LedgerUnsupportedEventSchemaVersion(found~, ..) else {
        fail(fault.message())
      }
      assert_eq(found, 2)
      assert_true(fault.for_person().0 is NewerVersion)
      assert_eq(@fs.read_file(ledger.file()).text(), text)
    }
  })
}

///|
async test "a complete last record with no line ending stays" {
  with_kept_ledger([["E1"], ["E2", "E3"]], (ledger, store, good) => {
    let file = ledger.file()
    let cut = good.trim_end(chars="\n").to_owned()
    @fs.write_file(file, cut, create_mode=CreateOrTruncate)
    assert_eq(ledger.names(), ["E1", "E2", "E3"])
    assert_eq(@fs.read_file(file).text(), good)

    // The open store adds the next record after it.
    @fs.write_file(file, cut, create_mode=CreateOrTruncate)
    let last = store.append_links(ledger.project, expected_version_of(3L), [
      kept_event("E4"),
    ])
    assert_eq(last, 4L)
    assert_eq(ledger.names(), ["E1", "E2", "E3", "E4"])
    assert_eq(ledger.copies(), [])
  })
}

///|
async test "one read completes the last line of each file of a project" {
  with_kept_ledger([["E1"]], (ledger, store, _) => {
    for name in ["d-one", "d-two"] {
      ignore(
        store.append(
          ledger.project,
          @workflow_ledger.DiscoveryId(name),
          expected_version_of(0L),
          [
            DiscoveryRecorded(
              fact_id=@workflow_ledger.FactId("f-\{name}"),
              project=ledger.project,
              discovery_id=@workflow_ledger.DiscoveryId(name),
              title=@workflow_ledger.DiscoveryTitle("Title \{name}"),
              producer=@workflow_ledger.ProducerRef("pm:alex"),
              source_ref=@workflow_ledger.SourceRef("notes/\{name}.md"),
              rationale=@workflow_ledger.Rationale("A record of the test"),
              recorded_at=@app.UnixMillis(1_765_700_000_000L),
            ),
          ],
        ),
      )
    }
    let streams = ledger.project_dir().child("streams").to_string()
    let files = @fs.readdir(streams, sort=true)
    assert_eq(files.length(), 3)
    let good : Array[String] = []
    for name in files {
      good.push(@fs.read_file("\{streams}/\{name}").text())
    }
    for number, name in files {
      @fs.write_file(
        "\{streams}/\{name}",
        good[number].trim_end(chars="\n").to_owned(),
        create_mode=CreateOrTruncate,
      )
    }
    assert_eq(ledger.names(), ["E1"])
    for number, name in files {
      assert_eq(@fs.read_file("\{streams}/\{name}").text(), good[number])
    }
    assert_eq(ledger.copies(), [])
  })
}

///|
async test "an unfinished write goes to a copy, and the earlier records stay" {
  with_kept_ledger([["E1"], ["E2"], ["E3", "E4", "E5"]], (ledger, _, good) => {
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    let before = "\{lines[0]}\n\{lines[1]}\n"
    // A part of one record, two complete lines of a group of three, and a
    // group that stops in the middle of its second line.
    let parts = [
      half_of(lines[1]),
      "\{lines[2]}\n\{lines[3]}\n",
      "\{lines[2]}\n\{half_of(lines[3])}",
    ]
    for number, part in parts {
      @fs.write_file(
        ledger.file(),
        "\{before}\{part}",
        create_mode=CreateOrTruncate,
      )
      assert_eq(ledger.names(), ["E1", "E2"])
      assert_eq(@fs.read_file(ledger.file()).text(), before)
      let copies = ledger.copies()
      assert_eq(copies.length(), number + 1)
      assert_true(copies.contains(part))
    }
  })
}

///|
async test "an unfinished write stays in its file when there is no copy of it" {
  with_kept_ledger([["E1"], ["E2"]], (ledger, _, good) => {
    let text = "\{good}{\"v\":1,"
    @fs.write_file(ledger.file(), text, create_mode=CreateOrTruncate)
    // A file with the name of the folder stops the copy.
    @fs.write_file(
      ledger.project_dir().child("repairs").to_string(),
      "not a folder",
      create_mode=CreateOrTruncate,
    )
    ignore(kept_fault(() => ignore(ledger.names())))
    assert_eq(@fs.read_file(ledger.file()).text(), text)
  })
}

///|
async test "two processes that write and read at the same time lose no record" {
  with_kept_ledger([["E0"]], (ledger, first, _) => {
    let second = ledger.open()
    @async.with_task_group(group => {
      for writer, store in [first, second] {
        group.spawn_bg(() => {
          for number in 0..<10 {
            let events : ReadOnlyArray[@workflow_ledger.LedgerLinkEvent] = [
              kept_event("W\{writer}-\{number}a"),
              kept_event("W\{writer}-\{number}b"),
            ]
            store.with_project_lock(ledger.project, () => {
              let last = store.read_links_stream(ledger.project).length()
              ignore(
                store.append_links(
                  ledger.project,
                  expected_version_of(last.to_int64()),
                  events,
                ),
              )
            })
          }
        })
      }
      group.spawn_bg(() => {
        let mut last = 0
        for _ in 0..<20 {
          let names = ledger.names()
          assert_true(names.length() >= last)
          last = names.length()
        }
      })
    })
    second.close()
    assert_eq(ledger.names().length(), 41)
    assert_eq(ledger.copies(), [])
  })
}
