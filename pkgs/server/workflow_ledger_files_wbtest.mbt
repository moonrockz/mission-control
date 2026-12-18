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

///|
async test "a record with an unknown name is possibly newer, and a wrong value is damage" {
  with_kept_ledger([["E1"], ["E2"], ["E3"]], (ledger, _, good) => {
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    for number in [1, 2, 3] {
      let with_line = (change : (String) -> String) => {
        let changed = lines.copy()
        changed[number - 1] = change(changed[number - 1])
        changed.join("\n")
      }
      let newer = with_line(line => {
        line.replace(old="EffortRegistered", new="EffortRenamed")
      })
      @fs.write_file(ledger.file(), newer, create_mode=CreateOrTruncate)
      let fault = kept_fault(() => ignore(ledger.names()))
      guard fault is LedgerUnknownName(sequence~, what~, name~, ..) else {
        fail(fault.message())
      }
      assert_eq(
        (sequence, what, name),
        (number.to_int64(), "link event", "EffortRenamed"),
      )
      assert_eq(
        fault.for_person(),
        (
          NewerVersion,
          "A newer version of Mission Control possibly wrote record \{number} of the private records of this project. It has the link event EffortRenamed, which this version does not know. Update Mission Control to read it.",
        ),
      )
      assert_true(
        fault
        .message()
        .contains("A newer version of Mission Control possibly wrote it"),
        msg=fault.message(),
      )
      assert_eq(@fs.read_file(ledger.file()).text(), newer)

      let damaged = with_line(line => {
        line.replace(old="\"title\":\"Title ", new="\"title\":7,\"t\":\"")
      })
      assert_not_eq(damaged, good)
      @fs.write_file(ledger.file(), damaged, create_mode=CreateOrTruncate)
      let fault = kept_fault(() => ignore(ledger.names()))
      assert_true(fault is LedgerCorruptEvent(..), msg=fault.message())
      assert_true(fault.for_person().0 is Damaged)
    }
  })
}

///|
/// The check of the files of a ledger as the server gives it.
async fn KeptLedger::check(
  self : KeptLedger,
  store : &WorkflowLedgerStore,
) -> @app.WireLedgerCheck {
  let files = store.read_files(self.project)
  @workflow_ledger.check_ledger(files.folder).to_wire(
    self.project,
    files.copies[:],
  )
}

///|
/// Each finding as one short text.
fn finding_texts(check : @app.WireLedgerCheck) -> Array[String] {
  check.findings
  .iter()
  .map(finding => {
    let line = match finding.line {
      Some(line) => " line \{line}"
      None => ""
    }
    let choices = finding.choices.iter().map(choice => choice.label()).collect()
    "\{finding.problem.label()} \{finding.file}\{line} \{choices.join("+")}"
  })
  .collect()
}

///|
async test "a check gives each problem and changes no file" {
  with_kept_ledger([["E1"], ["E2"], ["E3"], ["E4"]], (ledger, store, good) => {
    let check = ledger.check(store)
    assert_eq((check.records, check.fault), (4, None))
    assert_eq(finding_texts(check), [])
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    lines[1] = half_of(lines[1])
    lines[3] = half_of(lines[3])
    let damaged = lines.join("\n")
    let file = ledger.file()
    @fs.write_file(file, damaged, create_mode=CreateOrTruncate)
    let check = ledger.check(store)
    assert_eq((check.records, check.fault), (2, Some(Damaged)))
    let name = last_segment(file)
    assert_eq(finding_texts(check), [
      "DamagedRecord \{name} line 2 Restore+SetAside",
      "DamagedRecord \{name} line 4 Restore+SetAside",
    ])
    assert_eq(check.findings[0].text, Some(lines[1]))
    assert_eq(@fs.read_file(file).text(), damaged)

    // An unfinished write is not damage. The check leaves it for the next read.
    let stopped = good + "{\"v\":1,\"glob"
    @fs.write_file(file, stopped, create_mode=CreateOrTruncate)
    let check = ledger.check(store)
    assert_eq((check.records, check.fault), (4, None))
    assert_eq(finding_texts(check), ["UnfinishedWrite \{name} line 5 "])
    assert_eq(check.copies.length(), 0)
    assert_eq(@fs.read_file(file).text(), stopped)

    // The next read removes it, and the check then names the copy.
    assert_eq(ledger.names().length(), 4)
    let check = ledger.check(store)
    assert_eq(finding_texts(check), [])
    guard check.copies is [UnfinishedWrite(file=copied, saved_at~, ..)] else {
      fail("not one copy")
    }
    assert_eq(copied, name)
    assert_eq(saved_at.to_int64(), 1_765_700_000_000L)
  })
}

///|
async test "a check finds a missing description, and an absent ledger is good" {
  with_kept_ledger([["E1"], ["E2"]], (ledger, store, _) => {
    let description = ledger.project_dir().child("manifest.json").to_string()
    @fs.remove(description)
    let check = ledger.check(store)
    assert_eq((check.records, check.fault), (2, Some(Damaged)))
    assert_eq(finding_texts(check), ["MissingDescription manifest.json Rebuild"])
    assert_false(@fs.exists(description))
    let other = @app.ProjectId("urn:mc:proj:other-11223344")
    let files = store.read_files(other)
    assert_eq(files.folder.streams.length(), 0)
    let folder = ledger.dir
      .child("projects")
      .child(@workflow_ledger.project_store_dir_name(other))
    assert_false(@fs.exists(folder.to_string()))
  })
}

///|
async test "a newer line in the middle of a file is not damage" {
  with_kept_ledger([["E1"], ["E2"], ["E3"]], (ledger, store, good) => {
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    lines[1] = lines[1].replace(old="\"v\":1", new="\"v\":2")
    let newer = lines.join("\n")
    @fs.write_file(ledger.file(), newer, create_mode=CreateOrTruncate)
    let fault = kept_fault(() => ignore(ledger.names()))
    guard fault is LedgerNewerLine(line~, ..) else { fail(fault.message()) }
    assert_eq(line, 2)
    assert_true(fault.for_person().0 is NewerVersion)
    assert_eq(finding_texts(ledger.check(store)), [
      "PossiblyNewer \{last_segment(ledger.file())} line 2 Update",
    ])

    // With damage in a different line, an update is not sufficient.
    lines[2] = half_of(lines[2])
    @fs.write_file(
      ledger.file(),
      lines.join("\n"),
      create_mode=CreateOrTruncate,
    )
    let fault = kept_fault(() => ignore(ledger.names()))
    assert_true(fault.for_person().0 is Damaged)
    assert_true(
      fault.message().contains("mission-control ledger check"),
      msg=fault.message(),
    )
  })
}

///|
async test "damaged receipts do not mask a newer stream line on open" {
  with_kept_ledger([["E1"], ["E2"], ["E3"]], (ledger, _store, good) => {
    let lines = good.split("\n").map(line => line.to_owned()).collect()
    lines[1] = lines[1].replace(old="\"v\":1", new="\"v\":2")
    @fs.write_file(
      ledger.file(),
      lines.join("\n"),
      create_mode=CreateOrTruncate,
    )
    @fs.write_file(
      ledger.project_dir().child("publication_receipts.json").to_string(),
      "{broken",
      create_mode=CreateOrTruncate,
    )
    let fault = kept_fault(() => ignore(ledger.names()))
    guard fault is LedgerNewerLine(line~, ..) else { fail(fault.message()) }
    assert_eq(line, 2)
    assert_true(fault.for_person().0 is NewerVersion)
  })
}

///|
async test "new record appends cleanly after a set-aside marker at the end of all three streams (finding 6)" {
  with_kept_ledger([["E1"]], (ledger, store, _) => {
    let ts1 = @app.UnixMillis(1_765_700_001_000L)
    let ts2 = @app.UnixMillis(1_765_700_002_000L)
    let ts3 = @app.UnixMillis(1_765_700_003_000L)
    let marker = @workflow_ledger.SetAsideMarker(
      repair_id=@workflow_ledger.RepairId("rep-end-1"),
      producer=@workflow_ledger.ProducerRef("user:alex"),
      reason=@workflow_ledger.Rationale("Damaged last record"),
      recorded_at=ts2,
    )

    // 1. Links stream (`g_links`): E1 at seq 1, marker at seq 2, new effort at seq 3.
    let v_links_m = store.append_links(
      ledger.project,
      Exact(@eventing.StreamVersion(1L)),
      [RecordSetAside(marker~)],
    )
    assert_eq(v_links_m, 2L)
    let link_evs = store.read_links_stream(ledger.project)
    let link_state = @workflow_ledger.LedgerLinkState::fold_checked(
      ledger.project,
      link_evs[:],
    )
    assert_eq(link_state.last_sequence(), 2L)
    assert_eq(link_state.set_aside_markers().length(), 1)
    let v_links_next = store.append_links(
      ledger.project,
      Exact(@eventing.StreamVersion(link_state.last_sequence())),
      [
        EffortRegistered(
          fact_id=@workflow_ledger.FactId("f-after-marker"),
          project=ledger.project,
          effort_id=@workflow_ledger.EffortId("eff-after"),
          kind=Campaign,
          title=@workflow_ledger.DiscoveryTitle("After Marker"),
          provenance=@workflow_ledger.ObservationProvenance(
            producer=@workflow_ledger.ProducerRef("user:alex"),
            source=@workflow_ledger.SourceAuthorityId("mission-control"),
            source_revision=@workflow_ledger.SourceRevision("local"),
            observed_at=ts3,
            rationale=@workflow_ledger.Rationale("New record after marker"),
          ),
        ),
      ],
    )
    assert_eq(v_links_next, 3L)
    assert_eq(store.read_links_stream(ledger.project).length(), 3)

    // 2. Discovery stream (`d_*`): DiscoveryRecorded at seq 1, marker at seq 2, RevisionRecorded at seq 3.
    let disc_id = @workflow_ledger.DiscoveryId("search-end")
    let v_d1 = store.append(ledger.project, disc_id, NoStream, [
      DiscoveryRecorded(
        fact_id=@workflow_ledger.FactId("f-d-1"),
        project=ledger.project,
        discovery_id=disc_id,
        title=@workflow_ledger.DiscoveryTitle("Search End"),
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        source_ref=@workflow_ledger.SourceRef("kb/search.md"),
        rationale=@workflow_ledger.Rationale("Initial"),
        recorded_at=ts1,
      ),
    ])
    assert_eq(v_d1, 1L)
    let v_dm = store.append(
      ledger.project,
      disc_id,
      Exact(@eventing.StreamVersion(1L)),
      [RecordSetAside(marker~)],
    )
    assert_eq(v_dm, 2L)
    let disc_state = @workflow_ledger.WorkflowLedgerState::fold_checked(
      store.read_stream(ledger.project, disc_id)[:],
    )
    assert_eq(disc_state.last_sequence(), 2L)
    assert_eq(disc_state.set_aside_markers().length(), 1)
    let v_d3 = store.append(
      ledger.project,
      disc_id,
      Exact(@eventing.StreamVersion(disc_state.last_sequence())),
      [
        RevisionRecorded(
          fact_id=@workflow_ledger.FactId("f-d-3"),
          revision=@workflow_ledger.RevisionNumber(2),
          supersedes=None,
          intent_uri=None,
          source_ref=@workflow_ledger.SourceRef("kb/search.md"),
          source_digest=@workflow_ledger.SourceDigest(
            "fnv1a64:0123456789abcdef:10",
          ),
          status=Draft,
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          rationale=@workflow_ledger.Rationale("Revision after marker"),
          recorded_at=ts3,
        ),
      ],
    )
    assert_eq(v_d3, 3L)
    assert_eq(store.read_stream(ledger.project, disc_id).length(), 3)

    // 3. Retention stream (`g_retention`): CompletionRecorded at seq 1, marker at seq 2, RetentionHoldPlaced at seq 3.
    let subject : @app.WireRetentionSubject = Discovery(
      discovery_id=@app.WireDiscoveryId("search-end"),
    )
    let v_r1 = store.append_retention(ledger.project, NoStream, [
      CompletionRecorded(
        fact_id=@workflow_ledger.FactId("f-r-1"),
        subject~,
        disposition=Delivered,
        producer=@workflow_ledger.ProducerRef("pm:alex"),
        rationale=@workflow_ledger.Rationale("Done"),
        recorded_at=ts1,
      ),
    ])
    assert_eq(v_r1, 1L)
    let v_rm = store.append_retention(
      ledger.project,
      Exact(@eventing.StreamVersion(1L)),
      [RecordSetAside(marker~)],
    )
    assert_eq(v_rm, 2L)
    let ret_state = @workflow_ledger.LedgerRetentionState::fold(
      ledger.project,
      store.read_retention_stream(ledger.project)[:],
    )
    assert_eq(ret_state.last_sequence(), 2L)
    assert_eq(ret_state.set_aside_markers().length(), 1)
    let v_r3 = store.append_retention(
      ledger.project,
      Exact(@eventing.StreamVersion(ret_state.last_sequence())),
      [
        RetentionHoldPlaced(
          fact_id=@workflow_ledger.FactId("f-r-3"),
          hold_id=@app.WireRetentionHoldId("hold-after-marker"),
          subject~,
          producer=@workflow_ledger.ProducerRef("pm:alex"),
          rationale=@workflow_ledger.Rationale("Hold after marker"),
          recorded_at=ts3,
        ),
      ],
    )
    assert_eq(v_r3, 3L)
    assert_eq(store.read_retention_stream(ledger.project).length(), 3)

    // Check finds zero problems across all three streams.
    assert_eq(finding_texts(ledger.check(store)), [])
  })
}

///|
async test "marker at each index of a four-record group reads cleanly through the store and allows new records (finding 1)" {
  for idx in [0, 1, 2, 3] {
    with_kept_ledger([["E1", "E2", "E3", "E4"]], (ledger, store, good) => {
      let lines = good
        .split("\n")
        .map(line => line.to_owned())
        .filter(line => !line.is_empty())
        .collect()
      assert_eq(lines.length(), 4)
      let pos = (idx + 1).to_int64()
      let marker_line = @workflow_ledger.encode_set_aside_line(
        stream_id=@eventing.StreamId("g_links"),
        sequence=pos,
        global_position=pos,
        event_id=@eventing.EventId("ev-m-\{idx}"),
        marker=@workflow_ledger.SetAsideMarker(
          repair_id=@workflow_ledger.RepairId("rep-grp-\{idx}"),
          producer=@workflow_ledger.ProducerRef("user:alex"),
          reason=@workflow_ledger.Rationale("Damaged group record"),
          recorded_at=@app.UnixMillis(1_765_700_005_000L),
        ),
        batch=@jsonl_core.BatchPosition(index=idx, size=4),
      )
      let replaced = lines.copy()
      replaced[idx] = marker_line
      for other in [0, 1, 2, 3] {
        if other != idx {
          assert_eq(replaced[other], lines[other])
        }
      }
      store.close()
      @fs.write_file(
        ledger.file(),
        replaced.join("\n") + "\n",
        create_mode=CreateOrTruncate,
      )
      let fresh = ledger.open()
      defer @async.protect_from_cancel(() => fresh.close() catch { _ => () })

      // Both check_ledger and real JsonlWorkflowLedgerStore read all 4 records cleanly.
      assert_eq(finding_texts(ledger.check(fresh)), [])
      let read = fresh.read_links_stream(ledger.project)
      assert_eq(read.length(), 4)
      let state = @workflow_ledger.LedgerLinkState::fold_checked(
        ledger.project,
        read[:],
      )
      assert_eq(state.last_sequence(), 4L)
      assert_eq(state.efforts().length(), 3)
      assert_eq(state.set_aside_markers().length(), 1)
      assert_eq(state.set_aside_markers()[0].sequence(), pos)

      // Appending a 5th record succeeds cleanly.
      let v5 = fresh.append_links(
        ledger.project,
        Exact(@eventing.StreamVersion(4L)),
        [
          EffortRegistered(
            fact_id=@workflow_ledger.FactId("f-after-grp-\{idx}"),
            project=ledger.project,
            effort_id=@workflow_ledger.EffortId("eff-5"),
            kind=Campaign,
            title=@workflow_ledger.DiscoveryTitle("Effort 5"),
            provenance=@workflow_ledger.ObservationProvenance(
              producer=@workflow_ledger.ProducerRef("user:alex"),
              source=@workflow_ledger.SourceAuthorityId("mission-control"),
              source_revision=@workflow_ledger.SourceRevision("local"),
              observed_at=@app.UnixMillis(1_765_700_006_000L),
              rationale=@workflow_ledger.Rationale("After group repair"),
            ),
          ),
        ],
      )
      assert_eq(v5, 5L)
    })
  }
}
