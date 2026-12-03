///|
/// A program that has the port of a server and is not a server. It gives the same
/// bytes for each request, and keeps the text of each request.
priv struct Fake {
  port : @core.Port
  requests : Array[String]
}

///|
/// An HTTP reply as bytes of text.
fn reply_text(status : Int32, body : String) -> String {
  let length = @utf8.encode(body).length()
  "HTTP/1.1 \{status} X\r\nContent-Length: \{length}\r\n\r\n\{body}"
}

///|
/// Runs a test while a program answers with `reply`. With an empty reply, the program
/// closes the connection, and with `None` it never answers.
async fn with_fake(reply : String?, run : async (Fake) -> Unit) -> Unit {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  defer server.close()
  let fake = { port: @core.Port::Port(server.addr.port()), requests: [], }
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      for ;; {
        let (tcp, _) = server.accept()
        group.spawn_bg(no_wait=true, allow_failure=true, () => {
          defer tcp.close()
          fake.requests.push(tcp.read_until("\r\n\r\n").unwrap_or(""))
          match reply {
            Some(text) => tcp.write(text)
            None => @async.sleep(60_000)
          }
        })
      }
    })
    run(fake)
  })
}

///|
/// Writes the record of a server that has the port.
async fn write_record(
  options : ServeOptions,
  port : @core.Port,
) -> RunningServer {
  let folder = options.folder
  let { version, .. } = options
  make_private_folder(folder.path())
  let secret = new_secret()
  let record : @core.ServerRecord = Running(port~, version~, secret~)
  write_private(folder.record(), record.to_text())
  { folder, version, port, secret, }
}

///|
/// Runs a test while the lock of the instance is taken, as for a server that runs.
async fn with_lock(options : ServeOptions, run : async () -> Unit) -> Unit {
  make_private_folder(options.folder.path())
  let lock = take_lock(options.folder, Duration(0))
  defer lock.close()
  run()
}

///|
/// Runs a test that can give the lock of the instance to the next server. `run` gets
/// the function for this. No program can see a free lock between the two servers, so
/// it is the same as a fast start between two looks.
async fn with_next_server(
  options : ServeOptions,
  run : async (() -> Unit raise) -> Unit,
) -> Unit {
  make_private_folder(options.folder.path())
  let old = take_lock(options.folder, Duration(0))
  let is_open = Ref(true)
  defer (if is_open.val { old.close() })
  let next = @fs.open(options.folder.lock(), mode=ReadWrite)
  defer next.close()
  run(() => {
    is_open.val = false
    old.close()
    assert_true(next.try_lock(Exclusive))
  })
}

///|
/// Waits until a program gets a request.
async fn Fake::wait_for_request(self : Fake) -> Unit {
  while self.requests.is_empty() {
    @async.sleep(1)
  }
}
