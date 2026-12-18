// The rules of the storage for the records of a file and across all files.

///|
/// The technical identifiers of all records, each with its first place.
priv struct IdentifierIndex {
  events : Map[@eventing.EventId, RecordPlace]
  positions : Map[@eventing.GlobalPosition, RecordPlace]
}

///|
fn IdentifierIndex::IdentifierIndex() -> IdentifierIndex {
  { events: Map([]), positions: Map([]), }
}

///|
fn PlacedStreamFile::place(
  self : PlacedStreamFile,
  line : Int32,
  position : Int64?,
) -> RecordPlace {
  { file: self.name, stream: self.stream, line, position, }
}

///|
/// A line that the storage can read at its position, with its place in the group
/// of records that one change wrote.
priv struct KeptLine {
  line : LedgerLine
  position : Int64
  event : @eventing.StoredEvent[@eventing.Payload]
  record : Result[StreamRecord, LineFault]
  batch : @jsonl.BatchPosition?
}

///|
fn PlacedStreamFile::kept(self : PlacedStreamFile) -> Array[KeptLine] {
  self.lines
  .iter()
  .filter_map(entry => {
    guard entry.1 is Kept(position) &&
      entry.0.content is Stored(decoded, record) else {
      return None
    }
    Some(KeptLine::{
      line: entry.0,
      position,
      event: decoded.event(),
      record,
      batch: decoded.batch(),
    })
  })
  .collect()
}

///|
/// The records of one change, with the first position and the size that its
/// lines name.
priv struct RecordGroup {
  first : Int64
  size : Int32
  lines : Array[KeptLine]
}

///|
/// What is wrong with the groups of a file.
priv struct GroupFaults {
  /// Lines that are in a group and do not say so.
  outside : Map[Int64, String]
  incomplete : Array[RecordGroup]
  /// The last group, when a stopped write did not finish it.
  unfinished : RecordGroup?
}

///|
/// The groups of a file, in the order of their first records.
fn record_groups(kept : ArrayView[KeptLine]) -> Array[RecordGroup] {
  let groups : Map[(Int64, Int32), RecordGroup] = Map([])
  for line in kept {
    if line.batch is Some(batch) {
      let first = line.position - batch.index().to_int64()
      let key = (first, batch.size())
      match groups.get(key) {
        Some(group) => group.lines.push(line)
        None => groups[key] = { first, size: batch.size(), lines: [line], }
      }
    }
  }
  groups.values().collect()
}

///|
fn RecordGroup::has(self : RecordGroup, line : KeptLine) -> Bool {
  line.batch is Some(batch) &&
  batch.size() == self.size &&
  line.position - batch.index().to_int64() == self.first
}

///|
/// Finds the groups that are not complete. A damaged line can fill a place of
/// its group, because its neighbors say which place it has.
fn group_faults(
  kept : ArrayView[KeptLine],
  lines : ArrayView[(LedgerLine, LinePlace)],
  last : Int64,
) -> GroupFaults {
  let outside : Map[Int64, String] = Map([])
  let groups = record_groups(kept)
  // Scan `kept` (bounded by line count, never by numeric stream_version range)
  // to find kept lines in the group's position span that do not name this group.
  let others_in = (group : RecordGroup) => {
    let others : Array[KeptLine] = []
    let end = group.first + group.size.to_int64() - 1L
    let low = group.first.max(1L)
    let high = end.min(last)
    for line in kept {
      if line.position >= low && line.position <= high && !group.has(line) {
        others.push(line)
      }
    }
    others
  }
  // When most records of a group agree, a different line in it is wrong.
  for group in groups {
    if group.lines.length() * 2 > group.size && group.first >= 1L {
      for line in others_in(group) {
        outside[line.position] = "its neighbors are one group of \{group.size} records, and it is not in that group"
      }
    }
  }
  let incomplete : Array[RecordGroup] = []
  let mut unfinished : RecordGroup? = None
  for group in groups {
    let group_lines = group.lines.filter(line => {
      !outside.contains(line.position)
    })
    if group_lines.is_empty() {
      continue
    }
    let others = others_in(group).filter(line => {
      !outside.contains(line.position)
    })
    let first_line_no = group_lines[0].line.number
    // Match `ledger_file_end`: a trailing group is only an unfinished write
    // when no complete non-group line (damaged, newer, duplicate, misplaced)
    // appears from the start of the group through the end of the file.
    let has_complete_non_group_after = lines
      .iter()
      .any(entry => {
        let (line, place) = entry
        line.number >= first_line_no && !(place is Kept(_))
      })
    let is_trailing_partial = group.first + group.size.to_int64() - 1L > last
    if group.first < 1L ||
      !others.is_empty() ||
      (is_trailing_partial && has_complete_non_group_after) {
      incomplete.push({ ..group, lines: group_lines, })
    } else if is_trailing_partial {
      unfinished = Some({ ..group, lines: group_lines, })
    }
  }
  { outside, incomplete, unfinished, }
}

///|
/// The last position that a line of the file has.
fn PlacedStreamFile::last_position(self : PlacedStreamFile) -> Int64 {
  let mut last = 0L
  for entry in self.lines {
    if entry.1 is (Kept(position) | Wrong(Some(position), _)) && position > last {
      last = position
    }
  }
  last
}

///|
/// The faults and readable record count of a file in one pass. `identifiers`
/// has the records of the files before it.
fn PlacedStreamFile::check(
  self : PlacedStreamFile,
  project : @app.ProjectId,
  identifiers : IdentifierIndex,
) -> (Array[LedgerFinding], Int32) {
  // Each finding has the number of its line, and a gap comes before its line.
  let found : Array[(Int32, LedgerFinding)] = []
  let add_fault = (line : LedgerLine, position : Int64?, fault : LineFault) => {
    let place = self.place(line.number, position)
    let text = readable_text(line.bytes)
    found.push(
      (
        line.number,
        match fault {
          Wrong(reason) => DamagedRecord(place~, reason~, text~)
          Newer(reason) => PossiblyNewer(place~, reason~, text~)
        },
      ),
    )
  }
  for gap in self.gaps {
    let (first, last, line) = gap
    found.push(
      (line, MissingRecords(file=self.name, stream=self.stream, first~, last~)),
    )
  }
  let kept = self.kept()
  let groups = group_faults(kept[:], self.lines[:], self.last_position())
  let unfinished_from : Int64? = groups.unfinished.map(group => group.first)
  let records = kept
    .iter()
    .filter(line => {
      line.record is Ok(_) &&
      !groups.outside.contains(line.position) &&
      !(unfinished_from is Some(from) && line.position >= from)
    })
    .count()
  for entry in self.lines {
    let (line, place) = entry
    match place {
      Kept(_) => ()
      Wrong(position, fault) => add_fault(line, position, fault)
      Repeated(position, first_line~) =>
        found.push(
          (
            line.number,
            RepeatedLine(
              place=self.place(line.number, Some(position)),
              first_line~,
            ),
          ),
        )
      Second(position, other~) =>
        found.push(
          (
            line.number,
            TwoRecords(
              place=self.place(line.number, Some(position)),
              other=self.place(other.number, Some(position)),
            ),
          ),
        )
      Misplaced(position) =>
        found.push(
          (
            line.number,
            MisplacedRecord(place=self.place(line.number, Some(position))),
          ),
        )
    }
  }
  for line in kept {
    if unfinished_from is Some(from) && line.position >= from {
      continue
    }
    let place = self.place(line.line.number, Some(line.position))
    if groups.outside.get(line.position) is Some(reason) {
      add_fault(line.line, Some(line.position), Wrong(reason))
      continue
    }
    if line.record is Err(fault) {
      add_fault(line.line, Some(line.position), fault)
    }
    let same_event = identifiers.events.get(line.event.event_id())
    let same_position = identifiers.positions.get(line.event.global_position())
    match same_event {
      Some(other) =>
        found.push(
          (
            line.line.number,
            RepeatedIdentifier(place~, other~, identifier=EventIdentifier),
          ),
        )
      None => identifiers.events[line.event.event_id()] = place
    }
    match same_position {
      Some(other) =>
        if same_event is None {
          found.push(
            (
              line.line.number,
              RepeatedIdentifier(place~, other~, identifier=GlobalPosition),
            ),
          )
        }
      None => identifiers.positions[line.event.global_position()] = place
    }
  }
  for group in groups.incomplete {
    let first = group.lines[0]
    found.push(
      (
        first.line.number,
        IncompleteGroup(
          place=self.place(first.line.number, Some(first.position)),
          found=group.lines.length(),
          size=group.size,
        ),
      ),
    )
  }
  if found.is_empty() &&
    broken_rule(project, kept[:], unfinished_from) is Some(broken) {
    let (line, reason) = broken
    add_fault(line.line, Some(line.position), Wrong(reason))
  }
  match groups.unfinished {
    Some(group) => {
      let first = group.lines[0]
      let place = self.place(first.line.number, Some(first.position))
      found.push((first.line.number, UnfinishedWrite(place~)))
    }
    None =>
      match (self.end, self.empty_end) {
        (Unfinished(line, _), _) =>
          found.push((line, UnfinishedWrite(place=self.place(line, None))))
        (_, Some(line)) =>
          found.push(
            (line.number, UnfinishedWrite(place=self.place(line.number, None))),
          )
        (Unended(line), None) =>
          // Only a valid kept record without a line ending gets MissingLineEnding.
          for entry in kept {
            if entry.line.number == line.number &&
              entry.record is Ok(_) &&
              !groups.outside.contains(entry.position) {
              let place = self.place(line.number, Some(entry.position))
              found.push((line.number, MissingLineEnding(place~)))
              break
            }
          }
        (NoRest, None) => ()
      }
  }
  found.sort_by((a, b) => a.0.compare(b.0))
  (found.map(entry => entry.1), records)
}

///|
/// The first record that the reports of the ledger refuse, although each record
/// alone is good. An example is a discovery with two first records.
fn broken_rule(
  project : @app.ProjectId,
  kept : ArrayView[KeptLine],
  unfinished_from : Int64?,
) -> (KeptLine, String)? {
  let mut discovery = WorkflowLedgerState::initial()
  let mut retention = LedgerRetentionState::initial(project)
  for line in kept {
    if unfinished_from is Some(from) && line.position >= from {
      break
    }
    match line.record {
      Ok(DiscoveryRecord(stored)) =>
        discovery = discovery.apply_checked(stored) catch {
          InvalidEventOrder(reason~, ..) => return Some((line, reason))
          err => return Some((line, err.message()))
        }
      Ok(RetentionRecord(stored)) =>
        retention = retention.apply_event(stored.sequence(), stored.event()) catch {
          err => return Some((line, err.message()))
        }
      _ => ()
    }
  }
  None
}
