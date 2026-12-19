// The place of each line of a ledger file. The positions of the records have no
// gap, so the neighbors of a damaged line say which position it has.

///|
/// Where the check puts one line.
priv enum LinePlace {
  /// The line is between its neighbors.
  Kept(Int64)
  /// The line is at this position and is not a good record of it.
  Wrong(Int64?, LineFault)
  Repeated(Int64, first_line~ : Int32)
  Second(Int64, other~ : LedgerLine)
  Misplaced(Int64)
}

///|
/// The result for one file before the rules across all files.
priv struct PlacedStreamFile {
  name : String
  stream : LedgerStream
  /// Each line with its place, in the order of the file.
  lines : ReadOnlyArray[(LedgerLine, LinePlace)]
  /// The first and the last position of each gap, with the line after it.
  gaps : ReadOnlyArray[(Int64, Int64, Int32)]
  end : FileEnd
  /// Empty lines at the end. They have no record.
  empty_end : LedgerLine?
}

///|
/// The stream of a file and the type of that stream.
fn ReadStreamFile::own_stream(
  self : ReadStreamFile,
  lines : ArrayView[LedgerLine],
) -> (@eventing.StreamId, @eventing.StreamType?)? {
  let counts : Map[(@eventing.StreamId, @eventing.StreamType?), Int32] = Map([])
  for line in lines {
    if line.content is Stored(decoded, _) {
      let event = decoded.event()
      let key = (event.stream_id(), event.stream_type())
      counts[key] = counts.get(key).unwrap_or(0) + 1
    }
  }
  let mut best : ((@eventing.StreamId, @eventing.StreamType?), Bool, Int32)? = None
  for key, count in counts {
    let stem = @jsonl.SafeFileStem::for_stream(key.0).as_string()
    let named = self.name == "\{stem}.jsonl"
    // One line that does not agree with the name of its file proves nothing.
    if !named && count < 2 {
      continue
    }
    let better = match best {
      None => true
      Some((_, best_named, best_count)) =>
        (named && !best_named) || (named == best_named && count > best_count)
    }
    if better {
      best = Some((key, named, count))
    }
  }
  best.map(found => found.0)
}

///|
/// The stream of a file from its name. It is for a file with no good line.
fn stream_of_file_name(name : String) -> LedgerStream {
  for stream in [project_links_stream_name, project_retention_stream_name] {
    let id = @eventing.StreamId(stream) catch { _ => continue }
    if name == "\{@jsonl.SafeFileStem::for_stream(id).as_string()}.jsonl" {
      return LedgerStream::of_name(stream)
    }
  }
  Unknown
}

///|
/// The longest part of the items that has rising positions. A line that is not
/// in it has a wrong position. Of two equal positions it has the first one.
fn rising_items(items : ArrayView[(Int32, Int64)]) -> Map[Int32, Int64] {
  // `ends[n]` is the item with the lowest position that ends a part of n + 1.
  let ends : Array[Int32] = []
  let before : Array[Int32?] = Array::make(items.length(), None)
  for at, item in items {
    let mut low = 0
    let mut high = ends.length()
    while low < high {
      let middle = (low + high) / 2
      if items[ends[middle]].1 < item.1 {
        low = middle + 1
      } else {
        high = middle
      }
    }
    before[at] = if low == 0 { None } else { Some(ends[low - 1]) }
    if low == ends.length() {
      ends.push(at)
    } else if items[ends[low]].1 > item.1 {
      ends[low] = at
    }
  }
  let kept : Map[Int32, Int64] = Map([])
  for at = ends.last(); at is Some(index); at = before[index] {
    kept[items[index].0] = items[index].1
  }
  kept
}

///|
/// Gives each line of the file its place.
fn ReadStreamFile::place_lines(self : ReadStreamFile) -> PlacedStreamFile {
  let all = self.lines.iter().collect()
  if self.end is Unended(line) {
    all.push(line)
  }
  let mut empty_end : LedgerLine? = None
  while all.last() is Some(line) && is_blank(line.bytes) {
    empty_end = Some(line)
    ignore(all.pop())
  }
  let own = self.own_stream(all[:])
  let stream = match own {
    Some((id, _)) => LedgerStream::of_name(id.as_string())
    None => stream_of_file_name(self.name)
  }

  // A line of a different stream has no position in this file.
  let positions : Array[(Int32, Int64)] = []
  let loose : Map[Int32, LineFault] = Map([])
  for index, line in all {
    match line.content {
      Unreadable(fault) => loose[index] = fault
      Stored(decoded, _) => {
        let event = decoded.event()
        if own == Some((event.stream_id(), event.stream_type())) {
          positions.push((index, event.stream_version().to_int64()))
        } else {
          loose[index] = Wrong(
            "it names the stream '\{event.stream_id()}', which is not the one of its file",
          )
        }
      }
    }
  }
  let claimed : Map[Int32, Int64] = Map::from_iter(positions.iter())
  let kept = rising_items(positions[:])

  // One last line that jumps over two or more positions has a wrong position.
  // Many lost lines before only one good line are less probable.
  let mut last_kept = -1
  let mut before_last = -1
  for index in 0..<all.length() {
    if kept.contains(index) {
      before_last = last_kept
      last_kept = index
    }
  }
  if last_kept >= 0 {
    let from = if before_last >= 0 { kept[before_last] } else { 0L }
    let between = (last_kept - before_last - 1).to_int64()
    let target = kept[last_kept]
    // Lines earlier in the file that claim positions in `from..target` are
    // misplaced records, not lost lines.
    let claimed_in_gap : Map[Int64, Unit] = Map([])
    for pair in positions {
      if pair.1 > from && pair.1 < target && !kept.contains(pair.0) {
        claimed_in_gap[pair.1] = ()
      }
    }
    let missing_between = target -
      from -
      1L -
      between -
      claimed_in_gap.length().to_int64()
    if missing_between >= 2L {
      kept.remove(last_kept)
    }
  }
  let line_at : Map[Int64, LedgerLine] = Map([])
  for index, position in kept {
    line_at[position] = all[index]
  }

  let places : Array[LinePlace] = []
  let gaps : Array[(Int64, Int64, Int32)] = []
  let mut waiting : Array[Int32] = []
  let mut next = 1L
  for index, line in all {
    match kept.get(index) {
      Some(position) => {
        place_between(
          all,
          waiting,
          claimed,
          loose,
          line_at,
          places,
          gaps,
          next,
          Some(position - 1L),
          line.number,
        )
        waiting = []
        places.push(Kept(position))
        next = position + 1L
      }
      None => waiting.push(index)
    }
  }
  place_between(
    all,
    waiting,
    claimed,
    loose,
    line_at,
    places,
    gaps,
    next,
    None,
    all.length() + 1,
  )

  // A record can fill a gap that is at a different line, in any file order.
  let open_gaps : Array[(Int64, Int64, Int32)] = []
  for gap in gaps {
    let (first, last, line) = gap
    let candidates : Array[(Int64, Int32)] = []
    for index, place in places {
      if place is Wrong(None, _) &&
        claimed.get(index) is Some(position) &&
        position >= first &&
        position <= last {
        candidates.push((position, index))
      }
    }
    candidates.sort_by((a, b) => {
      let pos_cmp = a.0.compare(b.0)
      if pos_cmp != 0 {
        pos_cmp
      } else {
        a.1.compare(b.1)
      }
    })
    let mut from = first
    for pair in candidates {
      let (position, index) = pair
      // Only the first candidate for each distinct position fills the gap;
      // a second line claiming the same position stays flagged.
      if position < from {
        continue
      }
      if position > from {
        open_gaps.push((from, position - 1L, line))
      }
      places[index] = Misplaced(position)
      from = position + 1L
    }
    if from <= last {
      open_gaps.push((from, last, line))
    }
  }

  // A valid record placed earlier in the file can also belong right after the
  // last kept position (for example `[1, 3, 2]`). Promote consecutive trailing
  // candidates starting at `next` so they are relocated instead of dropped.
  let trailing : Array[(Int64, Int32)] = []
  for index, place in places {
    if place is Wrong(None, _) &&
      claimed.get(index) is Some(position) &&
      position >= next {
      trailing.push((position, index))
    }
  }
  trailing.sort_by((a, b) => {
    let pos_cmp = a.0.compare(b.0)
    if pos_cmp != 0 {
      pos_cmp
    } else {
      a.1.compare(b.1)
    }
  })
  let mut tail_next = next
  for pair in trailing {
    let (position, index) = pair
    if position == tail_next {
      places[index] = Misplaced(position)
      tail_next += 1L
    } else if position > tail_next {
      break
    }
  }
  {
    name: self.name,
    stream,
    lines: ReadOnlyArray::from_array(
      all.iter().mapi((index, line) => (line, places[index])).collect(),
    ),
    gaps: ReadOnlyArray::from_array(open_gaps),
    end: self.end,
    empty_end,
  }
}

///|
/// Gives the lines between two good neighbors the free positions `next..=last`.
/// After the last good line each next position is free, so `last` is `None`.
fn place_between(
  all : Array[LedgerLine],
  waiting : Array[Int32],
  claimed : Map[Int32, Int64],
  loose : Map[Int32, LineFault],
  line_at : Map[Int64, LedgerLine],
  places : Array[LinePlace],
  gaps : Array[(Int64, Int64, Int32)],
  next : Int64,
  last : Int64?,
  line_after : Int32,
) -> Unit {
  // A line that repeats a good record needs no position.
  let found : Map[Int32, LinePlace] = Map([])
  for index in waiting {
    if claimed.get(index) is Some(position) &&
      line_at.get(position) is Some(other) {
      if other.bytes == all[index].bytes {
        found[index] = Repeated(position, first_line=other.number)
      } else if last is None && position == next - 1L {
        found[index] = Second(position, other~)
      }
    }
  }
  let rest = waiting.filter(index => !found.contains(index))
  let mut free = next
  for at, index in rest {
    let lines_left = (rest.length() - at).to_int64()
    let fault = match (loose.get(index), claimed.get(index)) {
      (Some(fault), _) => fault
      (None, Some(position)) =>
        LineFault::Wrong("it has the position \{position}")
      (None, None) => Wrong("it has no position")
    }
    let says = match claimed.get(index) {
      Some(position) => Some(position)
      None => readable_number(readable_text(all[index].bytes), "stream_version")
    }
    let has_place = match last {
      None => true
      Some(last) => {
        let places_left = last - free + 1L
        // With more lines than positions, the line that names the next free
        // position gets it.
        places_left > 0L && (lines_left <= places_left || says == Some(free))
      }
    }
    if has_place {
      if says is Some(position) &&
        position > free &&
        last is Some(last) &&
        position <= last - lines_left + 1L {
        gaps.push((free, position - 1L, all[index].number))
        free = position
      }
      found[index] = Wrong(Some(free), fault)
      free += 1L
    } else {
      found[index] = match claimed.get(index) {
        Some(position) if line_at.get(position) is Some(other) =>
          Second(position, other~)
        _ => Wrong(None, fault)
      }
    }
  }
  if last is Some(last) && free <= last {
    gaps.push((free, last, line_after))
  }
  for index in waiting {
    places.push(found[index])
  }
}
