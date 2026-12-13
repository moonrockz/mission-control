///|
/// Read one snapshot without buffering an unbounded stream. A read failure
/// must never turn a prefix of the stream into an approved input.
async fn read_snapshot() -> String noraise {
  try {
    let buf = Buffer()
    while @stdio.stdin.read() is Some(chunk) && chunk.length() > 0 {
      guard buf.length() + chunk.length() <= @analysis.MAX_INPUT else {
        return ""
      }
      buf.write_bytesview(chunk)
    }
    @utf8.decode(buf.to_bytes())
  } catch {
    _ => ""
  }
}

///|
fn unavailable_provider(reason : String) -> &@analysis.Provider {
  @analysis.Adapter(_ => raise @analysis.Invalid(reason))
}

///|
/// When the deadline cancels the process, a pipe can fail during cleanup.
/// Return errors as values until all readers have joined. A late error
/// then cannot replace the timeout that started cancellation.
async fn provider_reply_within(
  timeout_ms : Int32,
  read_reply : async () -> Bytes,
) -> Bytes? {
  let result : Result[Bytes, Error]? = @async.with_timeout_opt(timeout_ms, () => {
    Ok(read_reply()) catch {
      err => Err(err)
    }
  })
  match result {
    None => None
    Some(Ok(reply)) => Some(reply)
    Some(Err(err)) => raise err
  }
}

///|
/// The native program is trusted code. The deadline and byte limits protect
/// the request. They do not isolate the program from the user's machine.
async fn native_reply(
  program : @core.FolderPath,
  directory : @core.FolderPath,
  request : Bytes,
) -> &@analysis.Provider {
  // Keep the read handles registered until the task group has joined all
  // readers. On Windows, cancellation of a pending read still needs the
  // handle to receive its completion notification.
  let (reader, output) = @process.read_from_process()
  defer reader.close()
  defer output.close()
  let (errors, stderr) = @process.read_from_process()
  defer errors.close()
  defer stderr.close()
  let answer = provider_reply_within(3000, () => {
    @async.with_task_group(group => {
      let (input, writer) = @process.write_to_process()
      let child = group.spawn(() => {
        @process.run(
          program.to_string(),
          [],
          stdin=input,
          stdout=output,
          stderr~,
          cwd=directory.to_string(),
          inherit_env=false,
          // With no entries, async 0.22.11 leaves the Windows environment
          // block unterminated. One host-owned entry writes both terminators.
          extra_env={ "MISSION_CONTROL_SOURCE_FORMAT": "1" },
          no_console_window=true,
          cancel_handler=@process.hard_cancel(),
        )
      })
      group.spawn_bg(() => {
        defer writer.close()
        writer.write(request)
      })
      group.spawn_bg(() => {
        let mut size = 0
        while errors.read_some(max_len=8192) is Some(part) {
          size += part.length()
          if size > 65536 {
            fail("diagnostic limit")
          }
        }
      })
      let buf = Buffer()
      while reader.read_some(max_len=8192) is Some(part) {
        guard buf.length() + part.length() <= @analysis.MAX_REPLY else {
          fail("provider output limit")
        }
        buf.write_bytesview(part)
      }
      guard child.wait() == 0 else { fail("provider exit") }
      buf.to_bytes()
    })
  })
  guard answer is Some(reply) else {
    return unavailable_provider("native provider timed out")
  }
  @analysis.Adapter(_ => reply)
}

///|
/// Check each enclosing worktree, including a linked worktree whose .git
/// entry is a file. The caller must keep the installation stable.
async fn inside_checkout(
  cwd : @core.FolderPath,
  program : @core.FolderPath,
) -> Bool {
  if cwd.contains(program) {
    return true
  }
  let mut ancestor = cwd.parent()
  while ancestor is Some(folder) {
    if folder.contains(program) && @fs.exists(folder.child(".git").to_string()) {
      return true
    }
    ancestor = folder.parent()
  }
  false
}

///|
/// Only a native CLI with an extension host accepts operator permits. Paths
/// and digests come exclusively from the command line.
async fn source_provider(
  host : @command.Host,
  platform : @core.Platform,
  permit : @request.ProviderPermit,
  collection : @analysis.Collection,
  input : Bytes,
) -> &@analysis.Provider noraise {
  guard host.extension_host is Some(engine) else {
    return unavailable_provider("provider host unavailable")
  }
  let (name, pin, scope) = match permit {
    Native(path~, digest~, input~) | Wasm(path~, digest~, input~) =>
      (path, digest, input)
  }
  guard @managed.Digest::of(input).text() == scope.as_str() else {
    return unavailable_provider("input digest mismatch")
  }
  try {
    let expected = pin
    let file = @core.FolderPath(name, platform)
    guard file.to_string() == name &&
      @fs.kind(name, follow_symlink=false) is Regular &&
      (host.real_folder_strict)(file) is Some(actual) &&
      file.same_folder(actual) &&
      file.parent() is Some(parent) else {
      return unavailable_provider("expected an absolute regular provider path")
    }
    let handle = @fs.open(name, mode=ReadOnly)
    defer handle.close()
    let size = handle.size()
    guard size > 0L && size <= 67108864L else {
      return unavailable_provider("provider size limit")
    }
    let bytes = handle.read_exactly(size.to_int())
    guard @managed.Digest::of(bytes).text() == pin.as_str() else {
      return unavailable_provider("provider digest mismatch")
    }
    match permit {
      Wasm(..) =>
        (@analysis.wasm_provider(engine, bytes, expected) : &@analysis.Provider)
      Native(..) => {
        let root = @core.FolderPath(host.working_dir, platform)
        guard (host.real_folder_strict)(root) is Some(cwd) &&
          !inside_checkout(cwd, file) else {
          return unavailable_provider(
            "install native providers outside the checkout",
          )
        }
        native_reply(file, parent, collection.request())
      }
    }
  } catch {
    _ =>
      unavailable_provider("provider unavailable, failed or exceeded a limit")
  }
}
