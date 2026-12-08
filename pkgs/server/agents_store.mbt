// Private-permission OS filesystem adapter for `moonrockz/eventing-jsonl/core`.
//
// Enforces `0o700` on created directories and `0o600` on all created files
// (manifests, stream logs, checkpoints, snapshots, lock files, and atomic
// repair/write temporary files) at creation time on POSIX, while delegating
// framing, safe stream-ID mapping, torn-tail recovery, and optimistic
// concurrency to `moonrockz/eventing-jsonl/core`.

///|
let agent_store_io_chunk_size : Int32 = 65_536

///|
/// OS-backed `JsonlFileSystem` enforcing private permissions (`0700`/`0600`)
/// and Tier-1 `@async.Mutex` + Tier-2 OS advisory `File::lock` serialization.
priv struct PrivateOsFileSystem {
  gate : @async.Mutex
  mut tmp_counter : Int64
}

///|
fn PrivateOsFileSystem::PrivateOsFileSystem() -> PrivateOsFileSystem {
  { gate: @async.Mutex(), tmp_counter: 0L, }
}

///|
fn PrivateOsFileSystem::next_tmp_suffix(self : PrivateOsFileSystem) -> Int64 {
  let n = self.tmp_counter
  self.tmp_counter = n + 1L
  n
}

///|
fn map_agent_fs_err(
  operation : String,
  path : @jsonl_core.FsPath,
  err : Error,
) -> @jsonl_core.JsonlFsError {
  match err {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() =>
      @jsonl_core.JsonlFsError::NotFound(path~)
    other =>
      @jsonl_core.JsonlFsError::IoFailure(
        operation~,
        path~,
        reason=other.to_string(),
      )
  }
}

///|
async fn sync_agent_store_file(
  file : @fs.File,
  path : @jsonl_core.FsPath,
  sync : @jsonl_core.SyncPolicy,
) -> Unit raise @jsonl_core.JsonlFsError {
  match sync {
    @jsonl_core.SyncPolicy::NoSync => ()
    @jsonl_core.SyncPolicy::Data =>
      file.sync(only_data=true) catch {
        err => raise map_agent_fs_err("sync(data)", path, err)
      }
    @jsonl_core.SyncPolicy::Full =>
      file.sync(only_data=false) catch {
        err => raise map_agent_fs_err("sync(full)", path, err)
      }
  }
}

///|
fn to_agent_fs_lock(mode : @jsonl_core.LockMode) -> @fs.Lock {
  match mode {
    @jsonl_core.LockMode::Shared => @fs.Lock::Shared
    @jsonl_core.LockMode::Exclusive => @fs.Lock::Exclusive
  }
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn mkdir_all(
  _self,
  dir,
) {
  @fs.mkdir(
    dir.as_string(),
    recursive=true,
    allow_exist=true,
    permission=private_folder_mode,
  ) catch {
    err => raise map_agent_fs_err("mkdir_all", dir, err)
  }
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn file_size(
  _self,
  path,
) {
  let raw_path = path.as_string()
  let exists = @fs.exists(raw_path) catch {
    err => raise map_agent_fs_err("exists", path, err)
  }
  if !exists {
    return None
  }
  let size = @fs.file_size(raw_path) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => return None
    err => raise map_agent_fs_err("file_size", path, err)
  }
  Some(@jsonl_core.ByteOffset(size))
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn read_range(
  _self,
  path,
  offset~,
  length~,
) {
  let file = @fs.open(path.as_string(), mode=ReadOnly, create_mode=OpenExisting) catch {
    err => raise map_agent_fs_err("open(read_range)", path, err)
  }
  defer file.close()
  let total = file.size() catch {
    err => raise map_agent_fs_err("size(read_range)", path, err)
  }
  let raw_offset = offset.as_int64()
  if raw_offset > total {
    raise @jsonl_core.JsonlFsError::IoFailure(
      operation="read_range",
      path~,
      reason="offset \{raw_offset} out of bounds for file size \{total}",
    )
  }
  let remaining_total = total - raw_offset
  let mut to_read : Int64 = match length {
    Some(len) => {
      let len_64 = len.as_int32().to_int64()
      if len_64 < remaining_total {
        len_64
      } else {
        remaining_total
      }
    }
    None => remaining_total
  }
  if to_read == 0L {
    return b""
  }
  let out = Buffer()
  let chunk_buf = FixedArray::make(agent_store_io_chunk_size, b'\x00')
  let mut pos = raw_offset
  while to_read > 0L {
    let want = if to_read < agent_store_io_chunk_size.to_int64() {
      to_read.to_int()
    } else {
      agent_store_io_chunk_size
    }
    let n = file.read_at(chunk_buf, position=pos, offset=0, len=want) catch {
      err => raise map_agent_fs_err("read_at", path, err)
    }
    if n <= 0 {
      break
    }
    let slice = Bytes::from_iter(chunk_buf[:n].iter())
    out.write_bytesview(slice)
    pos += n.to_int64()
    to_read -= n.to_int64()
  }
  out.to_bytes()
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn append_bytes(
  _self,
  path,
  data,
  sync~,
) {
  let file = @fs.open(
    path.as_string(),
    mode=WriteOnly,
    append=true,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
    sync=NoSync,
  ) catch {
    err => raise map_agent_fs_err("open(append)", path, err)
  }
  defer file.close()
  file.write(data) catch {
    err => raise map_agent_fs_err("write(append)", path, err)
  }
  sync_agent_store_file(file, path, sync)
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn repair_prefix(
  self,
  path,
  valid_length~,
  sync~,
) {
  let seq = self.next_tmp_suffix()
  let raw_path = path.as_string()
  let tmp_path = @jsonl_core.FsPath("\{raw_path}.recover.\{seq}.tmp")
  let tmp_raw = tmp_path.as_string()
  let mut succeeded = false
  errdefer (if !succeeded {
    @async.protect_from_cancel(() => {
      @fs.remove(tmp_raw, allow_missing=true) catch {
        _ => ()
      }
    }) catch {
      _ => ()
    }
  })
  {
    let src = @fs.open(raw_path, mode=ReadOnly, create_mode=OpenExisting) catch {
      err => raise map_agent_fs_err("open(repair_src)", path, err)
    }
    defer src.close()
    let total = src.size() catch {
      err => raise map_agent_fs_err("size(repair_src)", path, err)
    }
    let raw_valid = valid_length.as_int64()
    if raw_valid > total {
      raise @jsonl_core.JsonlFsError::IoFailure(
        operation="repair_prefix",
        path~,
        reason="valid_length \{raw_valid} out of bounds for file size \{total}",
      )
    }
    let dst = @fs.open(
      tmp_raw,
      mode=WriteOnly,
      create_mode=CreateOrTruncate,
      permission=private_file_mode,
      sync=NoSync,
    ) catch {
      err => raise map_agent_fs_err("open(repair_tmp)", tmp_path, err)
    }
    defer dst.close()
    let chunk_buf = FixedArray::make(agent_store_io_chunk_size, b'\x00')
    let mut pos = 0L
    let mut remaining = raw_valid
    while remaining > 0L {
      let want = if remaining < agent_store_io_chunk_size.to_int64() {
        remaining.to_int()
      } else {
        agent_store_io_chunk_size
      }
      let n = src.read_at(chunk_buf, position=pos, offset=0, len=want) catch {
        err => raise map_agent_fs_err("read_at(repair)", path, err)
      }
      if n <= 0 {
        raise @jsonl_core.JsonlFsError::IoFailure(
          operation="repair_prefix",
          path~,
          reason="unexpected EOF while copying valid prefix at byte \{pos}",
        )
      }
      let slice = Bytes::from_iter(chunk_buf[:n].iter())
      dst.write(slice) catch {
        err => raise map_agent_fs_err("write(repair_tmp)", tmp_path, err)
      }
      pos += n.to_int64()
      remaining -= n.to_int64()
    }
    sync_agent_store_file(dst, tmp_path, sync)
  }
  replace_file(tmp_raw, raw_path) catch {
    err => raise map_agent_fs_err("rename(repair)", path, err)
  }
  succeeded = true
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn write_atomic(
  self,
  path,
  data,
  sync~,
) {
  let seq = self.next_tmp_suffix()
  let raw_path = path.as_string()
  let tmp_path = @jsonl_core.FsPath("\{raw_path}.tmp.\{seq}")
  let tmp_raw = tmp_path.as_string()
  let mut succeeded = false
  errdefer (if !succeeded {
    @async.protect_from_cancel(() => {
      @fs.remove(tmp_raw, allow_missing=true) catch {
        _ => ()
      }
    }) catch {
      _ => ()
    }
  })
  {
    let file = @fs.open(
      tmp_raw,
      mode=WriteOnly,
      create_mode=CreateOrTruncate,
      permission=private_file_mode,
      sync=NoSync,
    ) catch {
      err => raise map_agent_fs_err("open(write_atomic)", tmp_path, err)
    }
    defer file.close()
    file.write(data) catch {
      err => raise map_agent_fs_err("write(write_atomic)", tmp_path, err)
    }
    sync_agent_store_file(file, tmp_path, sync)
  }
  replace_file(tmp_raw, raw_path) catch {
    err => raise map_agent_fs_err("rename(write_atomic)", path, err)
  }
  succeeded = true
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn list_files(
  _self,
  dir,
) {
  let raw_dir = dir.as_string()
  let exists = @fs.exists(raw_dir) catch {
    err => raise map_agent_fs_err("exists(list_files)", dir, err)
  }
  if !exists {
    return []
  }
  let names = @fs.readdir(
    raw_dir,
    include_hidden=false,
    include_special=false,
    sort=true,
  ) catch {
    @os_error.OSError(_) as os_err if os_err.is_ENOENT() => return []
    err => raise map_agent_fs_err("readdir", dir, err)
  }
  ReadOnlyArray::from_array(names)
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn with_lock(
  self,
  lock_path,
  mode~,
  timeout~,
  stale_ttl~,
  body~,
) {
  ignore(stale_ttl)
  let timeout_ms = timeout.millis()
  let start_ms = @async.now()
  if timeout_ms == 0 {
    if !self.gate.try_acquire() {
      raise @jsonl_core.JsonlFsError::LockTimeoutExceeded(lock_path~, timeout~)
    }
  } else {
    let acquired_gate = @async.with_timeout_opt(timeout_ms, () => {
      self.gate.acquire()
    }) catch {
      err => raise map_agent_fs_err("acquire_gate", lock_path, err)
    }
    guard acquired_gate is Some(_) else {
      raise @jsonl_core.JsonlFsError::LockTimeoutExceeded(lock_path~, timeout~)
    }
  }
  defer self.gate.release()

  let lock_file = @fs.open(
    lock_path.as_string(),
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=private_file_mode,
  ) catch {
    err => raise map_agent_fs_err("open(lock)", lock_path, err)
  }
  defer lock_file.close()

  let fs_lock_kind = to_agent_fs_lock(mode)
  if timeout_ms == 0 {
    let ok = lock_file.try_lock(fs_lock_kind) catch {
      err => raise map_agent_fs_err("try_lock", lock_path, err)
    }
    if !ok {
      raise @jsonl_core.JsonlFsError::LockTimeoutExceeded(lock_path~, timeout~)
    }
  } else {
    let elapsed = (@async.now() - start_ms).to_int()
    let remaining = if timeout_ms - elapsed > 0 {
      timeout_ms - elapsed
    } else {
      1
    }
    let locked = @async.with_timeout_opt(remaining, () => {
      lock_file.lock(fs_lock_kind)
    }) catch {
      err => raise map_agent_fs_err("lock", lock_path, err)
    }
    guard locked is Some(_) else {
      raise @jsonl_core.JsonlFsError::LockTimeoutExceeded(lock_path~, timeout~)
    }
  }
  defer lock_file.unlock()

  body()
}

///|
impl @jsonl_core.JsonlFileSystem for PrivateOsFileSystem with fn with_in_process_gate(
  self,
  body~,
) {
  self.gate.acquire()
  defer self.gate.release()
  body()
}

///|
/// Opens a `PerStream` JSONL event store at `root_dir` using private
/// `0700`/`0600` permissions and `RepairTornTail` crash recovery.
async fn open_private_agent_store(
  root_dir : String,
  clock : @eventing.Clock,
) -> @jsonl_core.JsonlStore[PrivateOsFileSystem] raise Refusal {
  let root = @jsonl_core.JsonlRootDir(root_dir) catch {
    err =>
      raise Refusal(
        "Invalid agent session storage directory '\{root_dir}': \{@debug.to_string(err)}",
      )
  }
  let config = @jsonl_core.JsonlConfig::directory(
      root,
      clock~,
      layout=@jsonl_core.JsonlLayout::PerStream,
    )
    .with_recovery_policy(@jsonl_core.RecoveryPolicy::RepairTornTail)
    .with_sync_policy(@jsonl_core.SyncPolicy::Data)
  @jsonl_core.JsonlStore::open(PrivateOsFileSystem(), config) catch {
    err =>
      raise Refusal(
        "Could not open agent session store at '\{root_dir}': \{@debug.to_string(err)}",
      )
  }
}
