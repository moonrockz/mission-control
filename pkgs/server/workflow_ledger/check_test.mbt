// The check of all private ledger files (`repair-ledger-records` FND-1). Each
// test changes the bytes of good files and compares the findings.

///|
let check_project : String = "urn:mc:proj:search-11223344"

///|
fn link_content(position : Int32) -> Json raise {
  let item = "work-\{position}"
  @json.parse(
    "{\"schema_version\":1,\"event\":{\"LinkAdded\":{\"fact_id\":\"f-\{position}\",\"link_id\":\"l-\{position}\",\"from_ref\":{\"WorkItem\":{\"project\":\"\{check_project}\",\"work_item_id\":\"\{item}\"}},\"to_ref\":{\"Milestone\":{\"project\":\"\{check_project}\",\"milestone_id\":\"traceable-intake\"}},\"relation\":\"ContributesTo\",\"provenance\":{\"producer\":\"pm:alex\",\"source\":\"mission-control\",\"source_revision\":\"rev-1\",\"observed_at\":\"1700000000000\",\"rationale\":\"The work is a part of it\"}}}}",
  )
}

///|
fn discovery_content(position : Int32) -> Json raise {
  let body = "\"fact_id\":\"d-\{position}\",\"producer\":\"pm:alex\",\"rationale\":\"A record of the test\",\"recorded_at\":\"1700000000000\""
  let event = if position == 1 {
    "{\"DiscoveryRecorded\":{\{body},\"project\":\"\{check_project}\",\"discovery_id\":\"offline-search\",\"title\":\"Offline search\",\"source_ref\":\"notes/a.md\"}}"
  } else {
    "{\"DiscoveryDeferred\":{\{body}}}"
  }
  @json.parse("{\"schema_version\":1,\"event\":\{event}}")
}

///|
/// One line as the storage writes it.
fn stored_line(
  stream : String,
  position : Int32,
  content : Json,
  global~ : Int32 = position,
  batch? : (Int32, Int32),
) -> String raise {
  let event = @eventing.StoredEvent(
    event_id=@eventing.EventId("e-\{stream}-\{position}"),
    stream_id=@eventing.StreamId(stream),
    stream_version=@eventing.StreamVersion(position.to_int64()),
    global_position=@eventing.GlobalPosition(global.to_int64()),
    event_type=@eventing.EventType("workflow_ledger.test.v1"),
    schema_version=@eventing.SchemaVersion(1),
    recorded_at=@eventing.Timestamp(1_700_000_000_000L),
    metadata=@eventing.EventMetadata::empty(),
    data=@eventing.Payload::Json(content),
  )
  match batch {
    Some((index, size)) =>
      @jsonl.encode_event_line(event, batch=@jsonl.BatchPosition(index~, size~))
    None => @jsonl.encode_event_line(event)
  }
}

///|
fn stream_file_name(stream : String) -> String raise {
  let stem = @jsonl.SafeFileStem::for_stream(@eventing.StreamId(stream))
  "\{stem.as_string()}.jsonl"
}

///|
fn link_lines(count : Int32) -> Array[String] raise {
  let lines = []
  for position in 1..<=count {
    lines.push(stored_line("g_links", position, link_content(position)))
  }
  lines
}

///|
/// Four records that one change wrote, between two records that are alone.
fn lines_with_group() -> Array[String] raise {
  let lines = []
  for position in 1..<=6 {
    let content = link_content(position)
    lines.push(
      if position is (2..<=5) {
        stored_line("g_links", position, content, batch=(position - 2, 4))
      } else {
        stored_line("g_links", position, content)
      },
    )
  }
  lines
}

///|
fn text_of(lines : ArrayView[String]) -> String {
  lines.iter().map(line => "\{line}\n").collect().join("")
}

///|
fn stream_file(
  stream : String,
  text : String,
) -> @workflow_ledger.StreamFile raise {
  { name: stream_file_name(stream), bytes: @utf8.encode(text), }
}

///|
let good_description : String = "{\"format_version\":1,\"layout\":\"per_stream\"}"

///|
fn check_files(
  streams : ReadOnlyArray[@workflow_ledger.StreamFile],
  description~ : String? = Some(good_description),
  receipts? : String,
) -> @workflow_ledger.LedgerCheck raise {
  @workflow_ledger.check_ledger({
    project: @app.ProjectId(check_project),
    description: description.map(text => @utf8.encode(text)),
    receipts: receipts.map(text => @utf8.encode(text)),
    streams,
  })
}

///|
fn check_links(text : String) -> @workflow_ledger.LedgerCheck raise {
  check_files([stream_file("g_links", text)])
}

///|
fn place_text(place : @workflow_ledger.RecordPlace) -> String {
  let stream = match place.stream() {
    Links => "links"
    ArchivedRuns => "runs"
    Discovery(id) => id.as_str()
    Unknown => "unknown"
  }
  let position = match place.position() {
    Some(position) => position.to_string()
    None => "-"
  }
  "\{stream}:\{position} line \{place.line()}"
}

///|
/// The findings as short texts. The reason is in a text only when a test needs
/// it.
fn findings_of(
  check : @workflow_ledger.LedgerCheck,
  reasons~ : Bool = false,
) -> Array[String] {
  let why = (reason : String) => if reasons { ": \{reason}" } else { "" }
  check
  .findings()
  .iter()
  .map(finding => {
    match finding {
      DamagedRecord(place~, reason~, ..) =>
        "damaged \{place_text(place)}\{why(reason)}"
      MissingRecords(first~, last~, ..) => "missing \{first}-\{last}"
      RepeatedLine(place~, first_line~) =>
        "repeated \{place_text(place)} of \{first_line}"
      TwoRecords(place~, other~) =>
        "two \{place_text(place)} and \{place_text(other)}"
      MisplacedRecord(place~) => "misplaced \{place_text(place)}"
      IncompleteGroup(place~, found~, size~) =>
        "group \{place_text(place)} has \{found} of \{size}"
      RepeatedIdentifier(place~, other~, identifier~) =>
        "same \{@debug.to_string(identifier)} \{place_text(place)} and \{place_text(other)}"
      PossiblyNewer(place~, reason~, ..) =>
        "newer \{place_text(place)}\{why(reason)}"
      UnfinishedWrite(place~) => "unfinished \{place_text(place)}"
      MissingLineEnding(place~) => "no line ending \{place_text(place)}"
      DamagedReceipts(reason~) => "damaged receipts\{why(reason)}"
      NewerReceipts(found~, ..) => "newer receipts \{found}"
      DamagedDescription(reason~) => "damaged description\{why(reason)}"
      NewerDescription(found~, ..) => "newer description \{found}"
      MissingDescription => "missing description"
    }
  })
  .collect()
}

///|
/// The part of a line that stays when half of it is gone.
fn first_half(line : String) -> String {
  line.split(",").take(6).collect().join(",")
}

///|
test "good files have no finding" {
  let discovery = [1, 2, 3].map(position => {
    stored_line(
      "d_offline-search",
      position,
      discovery_content(position),
      global=100 + position,
    )
  })
  let links = text_of(lines_with_group()[:])
  // The storage also reads the line endings of Windows.
  for text in [links, links.replace_all(old="\n", new="\r\n")] {
    let check = check_files([
      stream_file("g_links", text),
      stream_file("d_offline-search", text_of(discovery[:])),
    ])
    assert_eq(findings_of(check, reasons=true), [])
    assert_eq(check.records(), 9)
    assert_true(check.fault() is None)
  }
  // A project with no record has no description.
  let empty = check_files([], description=None)
  assert_eq(findings_of(empty), [])
  assert_eq(empty.records(), 0)
}

///|
test "one check finds two damaged records and gives their readable text" {
  let lines = link_lines(40)
  lines[11] = first_half(lines[11])
  lines[29] = "{\"v\":1}"
  let check = check_links(text_of(lines[:]))
  assert_eq(findings_of(check, reasons=true), [
    "damaged links:12 line 12: the line stops in the middle of the record", "damaged links:30 line 30: the field 'global_position' is missing",
  ])
  assert_eq(check.records(), 38)
  assert_true(check.fault() is Some(Damaged))
  guard check.findings()[0] is DamagedRecord(text~, place~, ..) else {
    fail("the first finding is not a damaged record")
  }
  assert_eq(text, lines[11])
  assert_eq(place.file(), stream_file_name("g_links"))
}

///|
test "invalid UTF-8 is damage at its position" {
  let lines = link_lines(3)
  let bytes = @utf8.encode(text_of(lines[:])).to_array()
  bytes[lines[0].length() + 60] = b'\xff'
  let check = check_files([
    { name: stream_file_name("g_links"), bytes: Bytes::from_array(bytes), },
  ])
  assert_eq(findings_of(check, reasons=true), [
    "damaged links:2 line 2: it is not valid UTF-8 text",
  ])
  guard check.findings()[0] is DamagedRecord(text~, ..) else {
    fail("the finding is not a damaged record")
  }
  assert_true(text.contains("\u{fffd}"))
}

///|
test "the rules for the positions of the records" {
  let good = link_lines(14)
  let changed = (change : (Array[String]) -> Unit) => {
    let lines = good.copy()
    change(lines)
    findings_of(check_links(text_of(lines[:])))
  }
  // 11, 13.
  assert_eq(changed(lines => ignore(lines.remove(11))), ["missing 12-12"])
  assert_eq(
    changed(lines => {
      ignore(lines.remove(1))
      ignore(lines.remove(1))
      ignore(lines.remove(0))
    }),
    ["missing 1-3"],
  )
  // 11, 12, 12, 13 with the same bytes.
  assert_eq(changed(lines => lines.insert(12, lines[11])), [
    "repeated links:12 line 13 of 12",
  ])
  // The same at the end of the file.
  assert_eq(changed(lines => lines.push(lines[13])), [
    "repeated links:14 line 15 of 14",
  ])
  // Two different records with the position 12.
  let other = good[11].replace(old="work-12", new="work-99")
  assert_eq(changed(lines => lines.insert(12, other)), [
    "two links:12 line 13 and links:12 line 12",
  ])
  assert_eq(
    changed(lines => lines.push(good[13].replace(old="work-14", new="work-99"))),
    ["two links:14 line 15 and links:14 line 14"],
  )
  // 11, 13, 12, 14. No record is lost.
  assert_eq(
    changed(lines => {
      let line = lines.remove(11)
      lines.insert(12, line)
    }),
    ["misplaced links:13 line 12"],
  )
  // An empty line takes no position, and an empty record has one.
  assert_eq(changed(lines => lines.insert(5, "")), ["damaged links:- line 6"])
  assert_eq(changed(lines => lines[5] = "  "), ["damaged links:6 line 6"])
  // Three records are gone, and the text of one is still there.
  assert_eq(
    changed(lines => {
      lines[6] = first_half(lines[6])
      ignore(lines.remove(7))
      ignore(lines.remove(5))
    }),
    ["missing 6-6", "damaged links:7 line 6", "missing 8-8"],
  )
}

///|
test "a wrong position is one damaged record and not many lost ones" {
  let good = link_lines(14)
  for
    row in [
      (11, "120"),
      (11, "2"),
      (11, "14"),
      (13, "4"),
      (13, "900"),
      (0, "9"),
    ] {
    let (index, wrong) = row
    let lines = good.copy()
    let position = index + 1
    for
      old in [
        "\"stream_version\":\{position},",
        "\"stream_version\":\"\{position}\",",
      ] {
      lines[index] = lines[index].replace(
        old~,
        new="\"stream_version\":\{wrong},",
      )
    }
    assert_not_eq(lines[index], good[index])
    let check = check_links(text_of(lines[:]))
    assert_eq(findings_of(check, reasons=true), [
      "damaged links:\{position} line \{position}: it has the position \{wrong}",
    ])
    assert_eq(check.records(), 13)
  }
}

///|
test "a damaged record in a group is one finding at its place" {
  let good = lines_with_group()
  for index in 0..<good.length() {
    let lines = good.copy()
    lines[index] = first_half(lines[index])
    assert_eq(findings_of(check_links(text_of(lines[:]))), [
      "damaged links:\{index + 1} line \{index + 1}",
    ])
  }
}

///|
test "a group that is not complete in the middle of a file" {
  let lines = [
    stored_line("g_links", 1, link_content(1)),
    stored_line("g_links", 2, link_content(2), batch=(0, 4)),
    stored_line("g_links", 3, link_content(3), batch=(1, 4)),
    stored_line("g_links", 4, link_content(4)),
  ]
  assert_eq(findings_of(check_links(text_of(lines[:]))), [
    "group links:2 line 2 has 2 of 4",
  ])
  // One record of the group has a wrong size, so only this one is damaged.
  let lines = lines_with_group()
  lines[3] = stored_line("g_links", 4, link_content(4), batch=(2, 3))
  let check = check_links(text_of(lines[:]))
  assert_eq(findings_of(check), ["damaged links:4 line 4"])
  assert_eq(check.records(), 5)
  // One record of the group says that it is alone.
  lines[3] = stored_line("g_links", 4, link_content(4))
  assert_eq(findings_of(check_links(text_of(lines[:]))), [
    "damaged links:4 line 4",
  ])
}

///|
test "the end of a write that never succeeded is not damage" {
  let good = link_lines(3)
  let text = text_of(good[:])
  let stopped = check_links("\{text}\{first_half(good[2])}")
  assert_eq(findings_of(stopped), ["unfinished links:- line 4"])
  assert_true(stopped.fault() is None)
  assert_eq(stopped.records(), 3)

  // A good last record that only has no line ending.
  let unended = check_links(text.trim_end(chars="\n").to_owned())
  assert_eq(findings_of(unended), ["no line ending links:3 line 3"])
  assert_true(unended.fault() is None)
  assert_eq(unended.records(), 3)

  // A group without its last record, with and without its last line ending.
  let group = lines_with_group()
  ignore(group.pop())
  ignore(group.pop())
  let text = text_of(group[:])
  for text in [text, text.trim_end(chars="\n").to_owned()] {
    let check = check_links(text)
    assert_eq(findings_of(check), ["unfinished links:2 line 2"])
    assert_eq(check.records(), 1)
  }
  assert_eq(findings_of(check_links("\{text_of(good[:])}\n \n")), [
    "unfinished links:- line 4",
  ])
}

///|
test "a newer record and a damaged record have their own findings" {
  let lines = link_lines(13)
  lines[4] = lines[4].replace(old="ContributesTo", new="Blocks")
  lines[6] = lines[6].replace(old="\"v\":1", new="\"v\":2")
  lines[8] = lines[8].replace(old="\"LinkAdded\"", new="\"LinkRenamed\"")
  let newer = check_links(text_of(lines[:]))
  assert_eq(findings_of(newer, reasons=true), [
    "newer links:5 line 5: it has the link relation 'Blocks', which this version does not know",
    "newer links:7 line 7: it has the format number 2, and this version knows 1",
    "newer links:9 line 9: it has the link event 'LinkRenamed', which this version does not know",
  ])
  assert_true(newer.fault() is Some(NewerVersion))

  lines[11] = first_half(lines[11])
  let both = check_links(text_of(lines[:]))
  assert_eq(findings_of(both), [
    "newer links:5 line 5", "newer links:7 line 7", "newer links:9 line 9", "damaged links:12 line 12",
  ])
  assert_true(both.fault() is Some(Damaged))

  // A newer last record with no line ending is also not removed.
  let lines = link_lines(2)
  lines[1] = lines[1].replace(old="\"v\":1", new="\"v\":2")
  let text = text_of(lines[:]).trim_end(chars="\n").to_owned()
  assert_eq(findings_of(check_links(text)), ["newer links:2 line 2"])
}

///|
test "two files with the same technical identifier" {
  let links = link_lines(2)
  let first = stored_line("d_offline-search", 1, discovery_content(1), global=7)
  let same_event = first.replace(old="e-d_offline-search-1", new="e-g_links-2")
  let same_position = stored_line(
    "d_offline-search",
    1,
    discovery_content(1),
    global=2,
  )
  for
    row in [(same_event, "EventIdentifier"), (same_position, "GlobalPosition")] {
    let (line, identifier) = row
    let check = check_files([
      stream_file("g_links", text_of(links[:])),
      stream_file("d_offline-search", "\{line}\n"),
    ])
    assert_eq(findings_of(check), [
      "same \{identifier} offline-search:1 line 1 and links:2 line 2",
    ])
  }
}

///|
test "a record that names another stream is damaged" {
  let lines = link_lines(4)
  lines[2] = lines[2].replace(old="\"g_links\"", new="\"g_linkz\"")
  assert_eq(findings_of(check_links(text_of(lines[:])), reasons=true), [
    "damaged links:3 line 3: it names the stream 'g_linkz', which is not the one of its file",
  ])
  // Also when it is the only record of the file.
  let only = stored_line("d_offline-search", 1, discovery_content(1))
  let check = check_files([
    stream_file(
      "d_offline-search",
      "\{only.replace(old="d_offline-search", new="d_offline-searc")}\n",
    ),
  ])
  assert_eq(findings_of(check), ["damaged unknown:1 line 1"])
}

///|
test "a discovery with two first records is damaged" {
  let lines = [
    stored_line("d_offline-search", 1, discovery_content(1)),
    stored_line("d_offline-search", 2, discovery_content(1)),
  ]
  let check = check_files([stream_file("d_offline-search", text_of(lines[:]))])
  assert_eq(findings_of(check), ["damaged offline-search:2 line 2"])
}

///|
test "the receipts and the description of the store" {
  let links : ReadOnlyArray[@workflow_ledger.StreamFile] = [
    stream_file("g_links", text_of(link_lines(2)[:])),
  ]
  assert_eq(findings_of(check_files(links, description=None)), [
    "missing description",
  ])
  let rows : ReadOnlyArray[(String, String)] = [
    (good_description, ""),
    ("{\"format_version\":2,\"layout\":\"per_stream\"}", "newer description 2"),
    ("{\"format_version\":1,\"layout\":\"single_log\"}", "damaged description"),
    ("{\"format_version\":1", "damaged description"),
    ("", "damaged description"),
  ]
  for row in rows {
    let found = findings_of(check_files(links, description=Some(row.0)))
    assert_eq(found, if row.1 == "" { [] } else { [row.1] })
  }
  let rows : ReadOnlyArray[(String, String)] = [
    ("{\"schema_version\":1,\"receipts\":[]}", ""),
    ("{\"schema_version\":2,\"receipts\":[]}", "newer receipts 2"),
    ("{\"schema_version\":1,\"receipts\":[{}]}", "damaged receipts"),
    ("{\"schema_version\":1", "damaged receipts"),
  ]
  for row in rows {
    let found = findings_of(check_files(links, receipts=row.0))
    assert_eq(found, if row.1 == "" { [] } else { [row.1] })
  }
}

///|
test "group check stays bounded with huge batch size and high positions" {
  let line1 = stored_line(
    "g_links",
    1,
    link_content(1),
    batch=(0, 2_000_000_000),
  )
  let line2 = stored_line("g_links", 1_000_000_000, link_content(2), global=2)
  let line3 = stored_line("g_links", 1_000_000_001, link_content(3), global=3)
  let check = check_links(text_of([line1, line2, line3][:]))
  assert_true(check.fault() is Some(Damaged))
}

///|
test "out-of-order misplaced records inside one gap stay misplaced" {
  let good = link_lines(5)
  let swapped = [good[0], good[3], good[2], good[1], good[4]]
  let check = check_links(text_of(swapped[:]))
  assert_eq(findings_of(check), [
    "misplaced links:4 line 2", "misplaced links:3 line 3",
  ])
}

///|
test "unended damaged, newer, and foreign lines do not report missing line ending" {
  let good = link_lines(2)
  // Damaged payload without trailing newline
  let bad_payload = good[1].replace(old="\"link_id\":\"l-2\",", new="")
  let check_bad = check_links("\{good[0]}\n\{bad_payload}")
  assert_eq(findings_of(check_bad), ["damaged links:2 line 2"])
  // Newer payload without trailing newline
  let newer_payload = good[1].replace(old="\"ContributesTo\"", new="\"Blocks\"")
  let check_newer = check_links("\{good[0]}\n\{newer_payload}")
  assert_eq(findings_of(check_newer), ["newer links:2 line 2"])
  // Foreign stream without trailing newline
  let foreign = good[1].replace(old="\"g_links\"", new="\"g_other\"")
  let check_foreign = check_links("\{good[0]}\n\{foreign}")
  assert_eq(findings_of(check_foreign), ["damaged links:2 line 2"])
}

///|
test "trailing partial group with a complete damaged line is incomplete, not unfinished" {
  let line1 = stored_line("g_links", 1, link_content(1), batch=(0, 4))
  let line2 = "{\"v\":1,\"stream_version\":2,\"broken"
  let line3 = stored_line("g_links", 3, link_content(3), batch=(2, 4))
  let check = check_links(text_of([line1, line2, line3][:]))
  assert_eq(findings_of(check), [
    "group links:1 line 1 has 2 of 4", "damaged links:2 line 2",
  ])
}

///|
test "missing description is reported for a single unended record" {
  let only = link_lines(1)[0]
  let files : ReadOnlyArray[@workflow_ledger.StreamFile] = [
    stream_file("g_links", only),
  ]
  let check = check_files(files, description=None)
  assert_eq(findings_of(check), [
    "no line ending links:1 line 1", "missing description",
  ])
}

///|
test "repeated identifier registers both identifiers independently and names the kind" {
  let line1 = stored_line("g_links", 1, link_content(1), global=1)
  let line2 = stored_line("g_links", 2, link_content(2), global=10).replace(
    old="\"e-g_links-2\"",
    new="\"e-g_links-1\"",
  )
  let line3 = stored_line("g_links", 3, link_content(3), global=10)
  let check = check_links(text_of([line1, line2, line3][:]))
  let wire = check.to_wire(@app.ProjectId(check_project), [])
  assert_eq(wire.findings.length(), 2)
  assert_true(wire.findings[0].reason.contains("event identifier"))
  assert_true(wire.findings[1].reason.contains("global position"))
}
