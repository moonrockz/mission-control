///|
/// A managed host can supply a nonblocking store. The native CLI uses an
/// isolated, single-operation process for the synchronous platform adapter.
pub(all) struct GitHubStore {
  contains : async (@device.StoreKey) -> Result[Bool, @device.StoreError] noraise
  read : async (@device.StoreKey) -> Result[
    @device.Credential?,
    @device.StoreError,
  ] noraise
  save : async (@device.StoreKey, @device.Credential) -> Result[
    Unit,
    @device.StoreError,
  ] noraise
  remove : async (@device.StoreKey) -> Result[Unit, @device.StoreError] noraise
}

///|
priv enum StoreOperation {
  Probe
  Read
  Save(@device.Credential)
  Delete
}

///|
/// One bounded frame on a private pipe, with no command arguments, log or
/// diagnostic containing the entry name or value. The worker exits after it.
async fn read_store_frame(reader : &@io.Reader) -> String {
  let buffer = FixedArray::make(2801, b'\x00')
  let mut offset = 0
  while offset < buffer.length() {
    let n = reader.read(buffer, offset~, max_len=buffer.length() - offset)
    if n == 0 {
      return @utf8.decode(Bytes::makei(offset, i => buffer[i]))
    }
    offset += n
  }
  raise Refusal("Invalid storage response.")
}

///|
async fn github_store_exchange(
  program : String,
  folder : @core.InstanceFolder,
  key : @device.StoreKey,
  op : StoreOperation,
) -> String noraise {
  let request = match op {
    Probe => "probe"
    Read => "read"
    Delete => "remove"
    Save(value) => {
      guard value.expose().length() <= 2560 else { return "failed" }
      "save " + value.expose()
    }
  }
  @async.with_timeout(5000, () => {
    @async.with_task_group(group => {
      let (input, writer) = @process.write_to_process()
      defer writer.close()
      let (reader, output) = @process.read_from_process()
      defer reader.close()
      let child = @process.spawn(
        group,
        program,
        ["__github-store"],
        stdin=input,
        stdout=output,
        extra_env={ "MISSION_CONTROL_PRIVATE_STORE_PIPE": folder.path() },
        no_console_window=true,
        cancel_handler=@process.hard_cancel(),
      )
      // Never deliver a request to a child that hasn't acquired the
      // instance's store lock. A parent lost before this point leaves EOF.
      guard reader.read_exactly(1) == b"+" else { return "failed" }
      writer.write(@utf8.encode(key.name() + " " + request))
      writer.close()
      let reply = read_store_frame(reader)
      guard child.wait() == 0 else { return "failed" }
      reply
    })
  }) catch {
    _ => "failed"
  }
}

///|
/// The program must be the running native Mission Control executable.
pub fn GitHubStore::worker(
  program : String,
  folder : @core.InstanceFolder,
) -> GitHubStore {
  {
    contains: key => {
      match github_store_exchange(program, folder, key, Probe) {
        "present" => Ok(true)
        "absent" => Ok(false)
        _ => Err(Unavailable)
      }
    },
    read: key => {
      let reply = github_store_exchange(program, folder, key, Read)
      if reply == "absent" {
        return Ok(None)
      }
      guard reply.split_once(" ") is Some(("value", text)) else {
        return Err(Unavailable)
      }
      let token = @device.Credential::parse(text.to_owned()) catch {
        _ => return Err(Failed)
      }
      Ok(Some(token))
    },
    save: (key, value) => {
      if github_store_exchange(program, folder, key, Save(value)) == "done" {
        Ok(())
      } else {
        Err(Failed)
      }
    },
    remove: key => {
      if github_store_exchange(program, folder, key, Delete) == "done" {
        Ok(())
      } else {
        Err(Failed)
      }
    },
  }
}

///|
/// A worker can only address the application's opaque generation identifiers.
/// The presence probe has no corresponding read, write or removal operation.
fn platform_store_reply(
  frame : String,
  store : &@device.CredentialStore,
) -> String raise {
  guard frame.split_once(" ") is Some((name, request)) &&
    name.strip_prefix("moon-lander.device.mission-control.") is Some(entry) &&
    (
      (entry == "probe" && request == "probe") ||
      (
        entry.length() == 64 &&
        entry.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
      )
    ) else {
    return "failed"
  }
  let key = @device.StoreKey::parse(
    application="mission-control",
    entry=entry.to_owned(),
  )
  match request {
    "probe" =>
      match store.contains(key) {
        Ok(true) => "present"
        Ok(false) => "absent"
        Err(_) => "failed"
      }
    "read" =>
      match store.read(key) {
        Ok(Some(value)) => "value " + value.expose()
        Ok(None) => "absent"
        Err(_) => "failed"
      }
    "remove" => if store.remove(key) is Ok(_) { "done" } else { "failed" }
    _ => {
      guard request.strip_prefix("save ") is Some(text) && text.length() <= 2560 else {
        return "failed"
      }
      let token = @device.Credential::parse(text.to_owned())
      if store.save(key, token) is Ok(_) {
        "done"
      } else {
        "failed"
      }
    }
  }
}

///|
/// Private child entry point. The parent supplies both pipes. Never pass a
/// failed frame through the general CLI error reporter.
pub async fn run_github_store_worker() -> Unit noraise {
  guard @env.get_env_var("MISSION_CONTROL_PRIVATE_STORE_PIPE") is Some(root) else {
    return
  }
  try {
    // A surviving child holds this lock across the actual platform call.
    // A restarted server therefore cannot acknowledge deletion too early.
    let folder = @core.FolderPath(root, machine_platform())
    let lock = @fs.open(
      folder.child("github-store.lock").to_string(),
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=private_file_mode,
    )
    defer lock.close()
    let until = @async.now() + 4500L
    while !lock.try_lock(Exclusive) {
      guard @async.now() < until else { return }
      @async.sleep(25)
    }
    defer lock.unlock()
    @stdio.stdout.write(b"+")
    let request = read_store_frame(@stdio.stdin)
    let reply = platform_store_reply(request, @credentials.PlatformStore::{ })
    @stdio.stdout.write(@utf8.encode(reply))
  } catch {
    _ => ()
  }
}
