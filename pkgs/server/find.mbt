///|
/// How long a server has to say its status. A server answers at once, and a program
/// that does not know the request possibly never.
let status_limit : Duration = Duration(1000)

///|
/// How long `find` waits for a server that stops.
let find_limit : Duration = Duration(10_000)

///|
/// Finds the server of an instance.
///
/// The server runs when a process has the lock of the instance, and the program on the
/// port of `server.json` says that it is this instance. So the file of a server that
/// died, or another program on its port, is no server. A server that stops now is no
/// server either: `find` then waits for its end, 10 seconds at most. This function
/// changes no file.
pub async fn find(folder : @core.InstanceFolder) -> RunningServer? noraise {
  find_in(folder, find_limit)
}

///|
/// Finds the servers of all instances, in the order of their names.
pub async fn find_all(base : @core.BaseFolder) -> Array[RunningServer] noraise {
  // Without the folder there is no instance.
  let names = @fs.readdir(base.instances()) catch { _ => [] }
  // The order of `String` puts a short name before a long one.
  names.sort_by((a, b) => a.lexical_compare(b))
  let found = @async.all(
    names.filter_map(name => {
      let name = Some(@app.InstanceName::InstanceName(name)) catch { _ => None }
      name.map(name => () => find(base.instance(name)))
    }),
  ) catch {
    _ => []
  }
  found.filter_map(server => server)
}

///|
/// Finds the server of an instance, and waits for a server that stops in a limited
/// time.
async fn find_in(
  folder : @core.InstanceFolder,
  limit : Duration,
) -> RunningServer? noraise {
  let end = limit.after(@async.now())
  for ;; {
    guard recorded_server(folder) is Some(server) else { return None }
    match server.look() {
      Answers => return Some(server)
      Silent => return None
      // Then another program can start a new server.
      Stops => if !wait_for_lock(folder, end) { return None }
    }
  }
}

///|
/// The server that the record names, if a process has the lock of the instance. It
/// possibly does not answer.
async fn recorded_server(
  folder : @core.InstanceFolder,
) -> RunningServer? noraise {
  guard read_record(folder) is Some(Running(port~, version~, secret~)) else {
    return None
  }
  let is_free = lock_is_free(folder) catch {
    // Then only the answer says if the server runs.
    _ => false
  }
  if is_free {
    None
  } else {
    Some({ folder, version, port, secret, })
  }
}

///|
/// What a recorded server does.
priv enum Look {
  Answers
  /// It answers, but it accepts no new work.
  Stops
  /// It does not answer, or another program answers.
  Silent
}

///|
/// Asks a recorded server what it does.
async fn RunningServer::look(self : RunningServer) -> Look noraise {
  let answer = self.send(Get, "/control/status", status_limit) catch {
    _ => return Silent
  }
  if answer.status == 503 {
    return Stops
  }
  try self.views_of(answer) catch {
    _ => Silent
  } noraise {
    _ => Answers
  }
}

///|
/// Reads the record of an instance. There is none when the file is absent, or when
/// this version cannot read it.
async fn read_record(
  folder : @core.InstanceFolder,
) -> @core.ServerRecord? noraise {
  try {
    let text = retry_in_use(() => @fs.read_file(folder.record()).text())
    @core.ServerRecord::of_text(text)
  } catch {
    _ => None
  } noraise {
    record => Some(record)
  }
}

///|
/// True when no server of the instance runs. It takes the lock for a moment. A start
/// tries the lock for a second, so this does not disturb it.
async fn lock_is_free(folder : @core.InstanceFolder) -> Bool {
  let file = retry_in_use(() => @fs.open(folder.lock(), mode=ReadOnly)) catch {
    error if is_missing(error) => return true
    error => raise error
  }
  defer file.close()
  let is_free = file.try_lock(Shared)
  if is_free {
    file.unlock()
  }
  is_free
}

///|
/// Waits until no server of the instance runs. Gives false when one still runs at the
/// end, a time of `@async.now`.
async fn wait_for_lock(
  folder : @core.InstanceFolder,
  end : Int64,
) -> Bool noraise {
  for ;; {
    let is_free = lock_is_free(folder) catch { _ => false }
    guard !is_free else { return true }
    guard @async.now() < end else { return false }
    @async.sleep(look_delay.millis())
  }
}
