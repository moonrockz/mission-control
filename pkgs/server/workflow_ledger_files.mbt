// The files of the private workflow ledger. The library cuts the end of a file
// that it cannot read. A complete line is a record that somebody saved, so the
// ledger decides itself what it can remove (`KEEP-1` of the change
// `repair-ledger-records`).

///|
/// What the end of a ledger file is, after its last readable record.
priv enum LedgerFileEnd {
  /// A stopped write did not finish it, so no caller got a success.
  Unfinished
  /// A complete record that only has no line ending.
  MissingLineEnding
  /// A complete line that is not a record.
  DamagedLine(line~ : Int32, reason~ : String)
  /// A line in a format that this version does not know.
  NewerLine(line~ : Int32, found~ : Int32, supported~ : Int32)
}

///|
/// Says what the bytes after `valid_length` are. `bytes` is the full file.
fn ledger_file_end(bytes : Bytes, valid_length~ : Int32) -> LedgerFileEnd {
  let mut line = 1
  for i in 0..<valid_length {
    if bytes[i] == b'\n' {
      line += 1
    }
  }
  // The number of the complete lines of a group that is not complete.
  let mut in_group = 0
  let mut start = valid_length
  while start < bytes.length() {
    let mut end = start
    while end < bytes.length() && bytes[end] != b'\n' {
      end += 1
    }
    let has_line_ending = end < bytes.length()
    let decoded : Result[@jsonl_core.DecodedEventLine, Error] = Ok(
      @jsonl_core.decode_event_line(@utf8.decode(bytes[start:end])),
    ) catch {
      err => Err(err)
    }
    match decoded {
      // An empty line has no record.
      Err(_) if bytes[start:end].iter().all(b => b is (b' ' | b'\r' | b'\t')) =>
        ()
      Err(@jsonl_core.UnsupportedRecordVersion(found~, max_supported~)) if found >
        max_supported =>
        return NewerLine(line~, found~, supported=max_supported)
      Err(err) =>
        return if has_line_ending {
          DamagedLine(line~, reason=@debug.to_string(err))
        } else {
          Unfinished
        }
      Ok(record) if !has_line_ending =>
        return match record.batch() {
          None if in_group == 0 => MissingLineEnding
          Some(position) if position.index() == in_group &&
            position.index() == position.size() - 1 => MissingLineEnding
          _ => Unfinished
        }
      Ok(_) => in_group += 1
    }
    line += 1
    start = end + 1
  }
  Unfinished
}

///|
/// Private files that lose no complete line. Each other operation is the one of
/// `PrivateOsFileSystem`.
priv struct LedgerFileSystem {
  files : PrivateOsFileSystem
  /// The folder for a copy of each part that the ledger removes.
  copies : @core.FolderPath
  now : () -> @app.UnixMillis
  /// Why the ledger did not remove the end of a file.
  mut refused : WorkflowLedgerStoreError?
  /// The ledger added a missing line ending, so the file is good again.
  mut completed : Bool
}

///|
fn LedgerFileSystem::LedgerFileSystem(
  copies~ : @core.FolderPath,
  now~ : () -> @app.UnixMillis,
) -> LedgerFileSystem {
  {
    files: PrivateOsFileSystem(),
    copies,
    now,
    refused: None,
    completed: false,
  }
}

///|
/// The cause of the last refusal. The next call gives `None`.
fn LedgerFileSystem::take_refusal(
  self : LedgerFileSystem,
) -> WorkflowLedgerStoreError? {
  let refused = self.refused
  self.refused = None
  refused
}

///|
/// If the ledger corrected the file since the last call.
fn LedgerFileSystem::take_completed(self : LedgerFileSystem) -> Bool {
  let completed = self.completed
  self.completed = false
  completed
}

///|
/// Saves the part that the ledger is going to remove.
async fn LedgerFileSystem::save_copy(
  self : LedgerFileSystem,
  path : @jsonl_core.FsPath,
  part : Bytes,
) -> Unit raise @jsonl_core.JsonlFsError {
  self.files.mkdir_all(@jsonl_core.FsPath(self.copies.to_string()))
  let name = last_segment(path.as_string())
  let saved_at = (self.now)()
  for number = 1; ; number = number + 1 {
    let copy_name = @workflow_ledger.unfinished_copy_name(
      name,
      saved_at~,
      number~,
    )
    let copy = @jsonl_core.FsPath(self.copies.child(copy_name).to_string())
    if self.files.file_size(copy) is None {
      self.files.write_atomic(copy, part, sync=Full)
      return
    }
  }
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn repair_prefix(
  self,
  path,
  valid_length~,
  sync~,
) {
  let bytes = self.files.read_range(
    path,
    offset=@jsonl_core.ByteOffset::zero(),
    length=None,
  )
  let valid = valid_length.as_int64().to_int()
  let file = last_segment(path.as_string())
  let reason = match ledger_file_end(bytes, valid_length=valid) {
    Unfinished => {
      self.save_copy(path, bytes[valid:].to_owned())
      self.files.repair_prefix(path, valid_length~, sync~)
      return
    }
    MissingLineEnding => {
      // The library read the file without this record, so it must read again.
      self.files.append_bytes(path, b"\n", sync~)
      self.completed = true
      "the last record had no line ending"
    }
    DamagedLine(line~, reason~) => {
      self.refused = Some(
        LedgerCorruptFile(file~, reason="line \{line} is damaged: \{reason}"),
      )
      "line \{line} is damaged"
    }
    NewerLine(line~, found~, supported~) => {
      self.refused = Some(
        LedgerUnsupportedEventSchemaVersion(
          stream=file,
          sequence=line.to_int64(),
          found~,
          supported~,
        ),
      )
      "a newer version wrote line \{line}"
    }
  }
  raise IoFailure(operation="repair_prefix", path~, reason~)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn mkdir_all(
  self,
  dir,
) {
  self.files.mkdir_all(dir)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn file_size(
  self,
  path,
) {
  self.files.file_size(path)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn read_range(
  self,
  path,
  offset~,
  length~,
) {
  self.files.read_range(path, offset~, length~)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn append_bytes(
  self,
  path,
  data,
  sync~,
) {
  self.files.append_bytes(path, data, sync~)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn write_atomic(
  self,
  path,
  data,
  sync~,
) {
  self.files.write_atomic(path, data, sync~)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn list_files(
  self,
  dir,
) {
  self.files.list_files(dir)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn with_lock(
  self,
  lock_path,
  mode~,
  timeout~,
  stale_ttl~,
  body~,
) {
  self.files.with_lock(lock_path, mode~, timeout~, stale_ttl~, body~)
}

///|
impl @jsonl_core.JsonlFileSystem for LedgerFileSystem with fn with_in_process_gate(
  self,
  body~,
) {
  self.files.with_in_process_gate(body~)
}

///|
extend PrivateOsFileSystem with @jsonl_core.JsonlFileSystem::{
  mkdir_all,
  file_size,
  read_range,
  append_bytes,
  repair_prefix,
  write_atomic,
  list_files,
  with_lock,
  with_in_process_gate,
}

///|
/// The bytes of the private ledger files of a project, and the names in the
/// folder of the copies.
pub(all) struct LedgerFiles {
  folder : @workflow_ledger.LedgerFolder
  copies : ReadOnlyArray[String]
}

///|
/// The files of a project that has no ledger.
pub fn LedgerFiles::empty(project : @app.ProjectId) -> LedgerFiles {
  {
    folder: { project, description: None, receipts: None, streams: [], },
    copies: [],
  }
}

///|
/// Reads a file. `None` when it does not exist.
async fn read_ledger_file(
  path : @core.FolderPath,
) -> Bytes? raise WorkflowLedgerStoreError {
  let name = last_segment(path.to_string())
  Some(@fs.read_file(path.to_string()).binary()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() || err.is_ENOTDIR() => None
    err => raise LedgerIoError(operation="read(\{name})", reason=reason_of(err))
  }
}

///|
/// The names in a folder, in their order. A folder that does not exist has no
/// names.
async fn ledger_folder_names(
  dir : @core.FolderPath,
) -> Array[String] raise WorkflowLedgerStoreError {
  let name = last_segment(dir.to_string())
  let names = @fs.readdir(dir.to_string()) catch {
    @os_error.OSError(_) as err if err.is_ENOENT() => return []
    err =>
      raise LedgerIoError(operation="readdir(\{name})", reason=reason_of(err))
  }
  names.sort()
  names
}

///|
/// Reads all private ledger files of the project folder `dir`. It changes no
/// file.
async fn read_ledger_files(
  project : @app.ProjectId,
  dir : @core.FolderPath,
) -> LedgerFiles raise WorkflowLedgerStoreError {
  let streams_dir = dir.child("streams")
  let streams : Array[@workflow_ledger.StreamFile] = []
  for name in ledger_folder_names(streams_dir) {
    // The library reads only these files.
    if name.has_suffix(".jsonl") &&
      read_ledger_file(streams_dir.child(name)) is Some(bytes) {
      streams.push({ name, bytes, })
    }
  }
  {
    folder: {
      project,
      description: read_ledger_file(
        dir.child(@workflow_ledger.description_file),
      ),
      receipts: read_ledger_file(dir.child(@workflow_ledger.receipts_file)),
      streams: ReadOnlyArray::from_array(streams),
    },
    copies: ReadOnlyArray::from_array(ledger_folder_names(dir.child("repairs"))),
  }
}
