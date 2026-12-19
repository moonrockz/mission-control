// Laws of the check of the private ledger files (`repair-ledger-records`
// FND-1).
//
// The check continues after a fault, so it does not use the reader of the
// storage. A second and strict reader here uses that reader and stops at the
// first fault. The two must agree about which files are good.

///|
/// One ledger file of a law: the stream and the lines as the storage writes
/// them, without line endings.
priv struct LawFile {
  stream : String
  lines : Array[String]
}

///|
/// Writes the records of one stream. Some neighbors are one group, as when one
/// change writes more than one record.
fn write_law_file(
  dice : Dice,
  stream : String,
  contents : ArrayView[Json],
  next_global : Ref[Int64],
) -> LawFile raise {
  let lines : Array[String] = []
  let mut at = 0
  while at < contents.length() {
    let size = (dice.roll(3) + 1).min(contents.length() - at)
    for index in 0..<size {
      next_global.val += 1L
      let event = @eventing.StoredEvent(
        event_id=@eventing.EventId("e-\{next_global.val}"),
        stream_id=@eventing.StreamId(stream),
        stream_version=@eventing.StreamVersion((at + index + 1).to_int64()),
        global_position=@eventing.GlobalPosition(next_global.val),
        event_type=@eventing.EventType("workflow_ledger.law.v1"),
        schema_version=@eventing.SchemaVersion(1),
        recorded_at=@eventing.Timestamp(1_700_000_000_000L),
        metadata=@eventing.EventMetadata::empty(),
        data=@eventing.Payload::Json(contents[at + index]),
      )
      lines.push(
        if size == 1 {
          @jsonl.encode_event_line(event)
        } else {
          @jsonl.encode_event_line(
            event,
            batch=@jsonl.BatchPosition(index~, size~),
          )
        },
      )
    }
    at += size
  }
  { stream, lines, }
}

///|
/// Good files with links, one discovery and records about archived runs.
fn gen_law_files(dice : Dice, project : @app.ProjectId) -> Array[LawFile] raise {
  let next_global = Ref(0L)
  let links = []
  for _ in 0..<(dice.roll(5) + 1) {
    links.push(
      @workflow_ledger.encode_link_event_json(gen_link_event(dice, project)),
    )
  }
  let history = gen_valid_stream(dice)
  let facts = history
    .iter()
    .map(stored => @workflow_ledger.encode_event_json(stored.event()))
    .collect()
  guard history[0].event() is DiscoveryRecorded(discovery_id~, ..) else {
    fail("a discovery starts with its first record")
  }
  let holds = []
  for step in 0..<(dice.roll(3) + 1) {
    holds.push(
      @workflow_ledger.encode_retention_event(
        RetentionHoldPlaced(
          fact_id=gen_fact_id(dice, "hold-\{step}"),
          hold_id=gen_hold_id(dice),
          subject=gen_retention_subject(dice),
          producer=gen_producer(dice),
          rationale=gen_rationale(dice),
          recorded_at=gen_millis(dice, step),
        ),
      ),
    )
  }
  [
    write_law_file(
      dice,
      @workflow_ledger.project_links_stream_name,
      links[:],
      next_global,
    ),
    write_law_file(
      dice,
      @workflow_ledger.discovery_stream_name(discovery_id),
      facts[:],
      next_global,
    ),
    write_law_file(
      dice,
      @workflow_ledger.project_retention_stream_name,
      holds[:],
      next_global,
    ),
  ]
}

///|
fn LawFile::bytes(self : LawFile) -> Bytes {
  @utf8.encode(self.lines.iter().map(line => "\{line}\n").collect().join(""))
}

///|
fn check_law_files(
  project : @app.ProjectId,
  files : ArrayView[(String, Bytes)],
) -> @workflow_ledger.LedgerCheck raise {
  let streams = []
  for file in files {
    let (stream, bytes) = file
    let stem = @jsonl.SafeFileStem::for_stream(@eventing.StreamId(stream))
    streams.push(@workflow_ledger.StreamFile::{
      name: "\{stem.as_string()}.jsonl",
      bytes,
    })
  }
  @workflow_ledger.check_ledger({
    project,
    description: Some(
      @utf8.encode(
        @jsonl.encode_manifest(@jsonl.StoreManifest(layout=PerStream)),
      ),
    ),
    receipts: None,
    streams: ReadOnlyArray::from_array(streams),
  })
}

///|
/// Whether the ledger can read all files, with the reader and the rules of the
/// storage and with the rules of the reports.
fn ledger_reads(
  project : @app.ProjectId,
  files : ArrayView[(String, Bytes)],
) -> Bool {
  let event_ids : Map[@eventing.EventId, Unit] = Map([])
  let positions : Map[@eventing.GlobalPosition, Unit] = Map([])
  for file in files {
    let (stream, bytes) = file
    guard @jsonl.scan_log_bytes(bytes[:]) is Complete(records~, ..) else {
      return false
    }
    let mut discovery = @workflow_ledger.WorkflowLedgerState::initial()
    let mut retention = @workflow_ledger.LedgerRetentionState::initial(project)
    let stream_type = records.get(0).map(first => first.event().stream_type())
    for index, record in records {
      let event = record.event()
      if event.stream_id().as_string() != stream ||
        Some(event.stream_type()) != stream_type ||
        event.stream_version().to_int64() != (index + 1).to_int64() ||
        event_ids.contains(event.event_id()) ||
        positions.contains(event.global_position()) {
        return false
      }
      event_ids[event.event_id()] = ()
      positions[event.global_position()] = ()
      try {
        if stream == @workflow_ledger.project_links_stream_name {
          ignore(@workflow_ledger.read_stored_link_event(event))
        } else if stream == @workflow_ledger.project_retention_stream_name {
          let stored = @workflow_ledger.read_stored_retention_event(event)
          retention = retention.apply_event(stored.sequence(), stored.event())
        } else {
          discovery = discovery.apply_checked(
            @workflow_ledger.read_stored_ledger_event(event),
          )
        }
      } catch {
        _ => return false
      }
    }
  }
  true
}

///|
/// One change of the bytes of a file.
fn change_bytes(dice : Dice, bytes : Bytes) -> Bytes {
  let at = dice.roll(bytes.length())
  // Characters that have a function in the format are more probable.
  let special : Bytes = b"\n\r\"{}[]:,0129\\ \xFF\x00"
  let byte = if dice.roll(2) == 0 {
    special[dice.roll(special.length())]
  } else {
    dice.roll(256).to_byte()
  }
  let result = @buffer.Buffer()
  result.write_bytesview(bytes[:at])
  match dice.roll(3) {
    0 => {
      result.write_byte(byte)
      result.write_bytesview(bytes[at + 1:])
    }
    1 => result.write_bytesview(bytes[at + 1:])
    _ => {
      result.write_byte(byte)
      result.write_bytesview(bytes[at:])
    }
  }
  result.to_bytes()
}

///|
/// One change of the lines of a file.
fn change_lines(dice : Dice, lines : ArrayView[String]) -> Array[String] {
  let at = dice.roll(lines.length())
  let changed = lines.to_owned()
  match dice.roll(3) {
    0 => ignore(changed.remove(at))
    1 => changed.insert(dice.roll(changed.length() + 1), lines[at])
    _ => {
      let line = changed.remove(at)
      changed.insert(dice.roll(changed.length() + 1), line)
    }
  }
  changed
}

///|
test "law: a check of good records finds nothing" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c ^ 0x6a11)
      let project = gen_project_id(dice)
      let files = gen_law_files(dice, project)
      let bytes = files.map(file => (file.stream, file.bytes()))
      let check = check_law_files(project, bytes[:])
      let written = files
        .iter()
        .fold(init=0, (n, file) => n + file.lines.length())
      @expect.expect_all(s => {
        s.expect(ledger_reads(project, bytes[:]), label="reader").to_be_true()
        s.expect(check.findings(), label="findings").to_equal([])
        s.expect(check.records(), label="records").to_equal(written)
      })
    },
    count=150,
    max_size=24,
    max_shrinks=50,
    seed=7601,
  )
}

///|
test "law: each changed byte or line that the ledger cannot read is found" {
  let unreadable = Ref(0)
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c ^ 0x6a12)
      let project = gen_project_id(dice)
      let files = gen_law_files(dice, project)
      // Each set of files gives more than one changed copy.
      for _ in 0..<20 {
        let target = dice.roll(files.length())
        let changed = files.mapi((index, file) => {
          let bytes = if index != target {
            file.bytes()
          } else if dice.roll(4) == 0 {
            LawFile::{ ..file, lines: change_lines(dice, file.lines[:]), }.bytes()
          } else {
            change_bytes(dice, file.bytes())
          }
          (file.stream, bytes)
        })
        let check = check_law_files(project, changed[:])
        let reads = ledger_reads(project, changed[:])
        if !reads {
          unreadable.val += 1
        }
        if reads != check.findings().is_empty() {
          let text = @utf8.decode_lossy(changed[target].1)
          fail("reader \{reads}, check \{@debug.to_string(check)}\n\{text}")
        }
      }
    },
    count=100,
    max_size=24,
    max_shrinks=50,
    seed=7602,
  )
  // The law has no value when the changes damage nothing.
  @expect.expect(unreadable.val > 500).to_be_true()
}
