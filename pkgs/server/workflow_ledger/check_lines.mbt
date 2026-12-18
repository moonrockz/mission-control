// The lines of one ledger file, each one read alone.

///|
/// Why this version cannot use a line.
priv enum LineFault {
  Wrong(String)
  Newer(String)
}

///|
/// The typed content of a good line.
priv enum StreamRecord {
  DiscoveryRecord(StoredLedgerEvent)
  RetentionRecord(StoredRetentionEvent)
  /// A good record that needs no rule about its neighbors.
  OtherRecord
}

///|
/// What the check knows about one line.
priv enum LineContent {
  /// The storage can read the line. Its content can still have a fault.
  Stored(@jsonl.DecodedEventLine, Result[StreamRecord, LineFault])
  /// The storage cannot read the line.
  Unreadable(LineFault)
}

///|
priv struct LedgerLine {
  number : Int32
  /// The bytes of the line without its line ending.
  bytes : BytesView
  /// Whether this line originally ended with CRLF (`\r\n`) rather than LF (`\n`).
  has_cr : Bool
  content : LineContent
}

///|
/// The last bytes of a file, after the last line ending.
priv enum FileEnd {
  NoRest
  /// A good record that only has no line ending.
  Unended(LedgerLine)
  /// A write that stopped in the middle of a line (1-based line number + raw bytes).
  Unfinished(Int32, BytesView)
}

///|
priv struct ReadStreamFile {
  name : String
  lines : ReadOnlyArray[LedgerLine]
  end : FileEnd
}

///|
/// Whether the line has no visible text. Such a line has no record.
fn is_blank(bytes : BytesView) -> Bool {
  bytes.iter().all(b => b is (b' ' | b'\r' | b'\t'))
}

///|
/// Whether the last visible character closes an object. Each record is an
/// object, so a different last character is the result of a stopped write.
fn ends_with_object(bytes : BytesView) -> Bool {
  for at = bytes.length() - 1; at >= 0; at = at - 1 {
    if !is_blank(bytes[at:at + 1]) {
      return bytes[at] == b'}'
    }
  }
  false
}

///|
/// Reads one line with the decoder of the storage and then with the decoder of
/// its stream.
fn read_line(
  number : Int32,
  bytes : BytesView,
  has_cr~ : Bool = false,
) -> LedgerLine {
  if is_blank(bytes) {
    return {
      number,
      bytes,
      has_cr,
      content: Unreadable(Wrong("the line is empty")),
    }
  }
  let decoded = @jsonl.decode_event_line(@utf8.decode(bytes)) catch {
    @jsonl.UnsupportedRecordVersion(found~, max_supported~) if found >
      max_supported =>
      return {
        number,
        bytes,
        has_cr,
        content: Unreadable(
          Newer(
            "it has the format number \{found}, and this version knows \{max_supported}",
          ),
        ),
      }
    @jsonl.InvalidJson(_) if !ends_with_object(bytes) =>
      return {
        number,
        bytes,
        has_cr,
        content: Unreadable(Wrong("the line stops in the middle of the record")),
      }
    err =>
      return {
        number,
        bytes,
        has_cr,
        content: Unreadable(Wrong(line_reason(err))),
      }
  }
  let stored = decoded.event()
  let record : Result[StreamRecord, LineFault] = try {
    match LedgerStream::of_name(stored.stream_id().as_string()) {
      Links => {
        ignore(read_stored_link_event(stored))
        Ok(OtherRecord)
      }
      ArchivedRuns => Ok(RetentionRecord(read_stored_retention_event(stored)))
      Discovery(_) => Ok(DiscoveryRecord(read_stored_ledger_event(stored)))
      Unknown => Ok(OtherRecord)
    }
  } catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      Err(
        Newer(
          "it has the version \{found}, and this version knows \{supported}",
        ),
      )
    UnknownName(what~, name~) =>
      Err(
        Newer("it has the \{what} '\{name}', which this version does not know"),
      )
    MalformedEnvelope(reason~) => Err(Wrong(reason))
  }
  { number, bytes, has_cr, content: Stored(decoded, record), }
}

///|
/// Incremental scanner for one stream file so cooperative servers can yield
/// between line chunks without altering the exact pure behavior of
/// `read_stream_file` (`AUTO-1`).
priv struct StreamFileScanner {
  name : String
  bytes : Bytes
  mut offset : Int32
  lines : Array[LedgerLine]
}

///|
fn StreamFileScanner::StreamFileScanner(file : StreamFile) -> StreamFileScanner {
  { name: file.name, bytes: file.bytes, offset: 0, lines: [], }
}

///|
/// Scans up to `max_lines` newline-terminated lines from the stream file.
/// Returns `Some(ReadStreamFile)` once the entire file (including any trailing
/// bytes without a line ending) has been scanned, or `None` when more bytes
/// remain.
fn StreamFileScanner::step(
  self : StreamFileScanner,
  max_lines : Int32,
) -> ReadStreamFile? {
  let limit = if max_lines <= 0 { 1 } else { max_lines }
  let bytes = self.bytes
  let len = bytes.length()
  let mut processed = 0
  let mut scan = self.offset
  while scan < len && processed < limit {
    if bytes[scan] == b'\n' {
      // The storage accepts the line ending of Windows.
      let has_cr = scan > self.offset && bytes[scan - 1] == b'\r'
      let content_end = if has_cr { scan - 1 } else { scan }
      self.lines.push(
        read_line(
          self.lines.length() + 1,
          bytes[self.offset:content_end],
          has_cr~,
        ),
      )
      self.offset = scan + 1
      processed += 1
    }
    scan += 1
  }
  if scan < len {
    return None
  }
  let rest = bytes[self.offset:]
  let end = if rest.is_empty() {
    NoRest
  } else {
    let line = read_line(self.lines.length() + 1, rest)
    match line.content {
      Stored(_) | Unreadable(Newer(_)) => Unended(line)
      Unreadable(Wrong(_)) => Unfinished(line.number, rest)
    }
  }
  self.offset = len
  Some({ name: self.name, lines: ReadOnlyArray::from_array(self.lines), end, })
}

///|
/// Splits a file into its lines and reads each one.
fn read_stream_file(file : StreamFile) -> ReadStreamFile {
  let scanner = StreamFileScanner(file)
  while true {
    if scanner.step(1_000_000) is Some(done) {
      return done
    }
  }
  abort("unreachable")
}

///|
/// The longest text of a damaged record in a finding.
let readable_text_limit = 4000

///|
/// The readable part of a line. Bytes that are not text become a replacement
/// character.
fn readable_text(bytes : BytesView) -> String {
  let text = @utf8.decode_lossy(bytes)
  if text.length() <= readable_text_limit {
    text
  } else {
    let kept = StringBuilder()
    for index, char in text {
      if index >= readable_text_limit {
        break
      }
      kept.write_char(char)
    }
    "\{kept.to_string()}…"
  }
}

///|
/// The number in the first field `key` of a text that is possibly not complete.
fn readable_number(text : String, key : String) -> Int64? {
  guard text.find("\"\{key}\":") is Some(at) else { return None }
  let mut digits = ""
  for char in text[at + key.length() + 3:] {
    match char {
      '0'..<='9' => digits = "\{digits}\{char}"
      '"' | ' ' if digits.is_empty() => ()
      _ => break
    }
  } nobreak {
    return None
  }
  // The text stops in the number, so a digit is possibly missing.
  Some(@string.parse_int64(digits)) catch {
    _ => None
  }
}
