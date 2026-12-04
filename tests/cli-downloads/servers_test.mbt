// A server and a proxy on this machine.

///|
/// A request that a server got.
priv struct Seen {
  path : String
  headers : @http.Headers
}

///|
/// Runs a server during `run`. `run` gets the port and the requests in their order.
async fn with_server(
  answer : async (@http.Request, @http.ServerConnection) -> Unit,
  run : async (Int32, Array[Seen]) -> Unit,
) -> Unit {
  let seen = []
  @async.with_task_group(group => {
    let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
    group.spawn_bg(no_wait=true, () => {
      server.run_forever(allow_failure=true, (request, _, connection) => {
        seen.push(Seen::{ path: request.path, headers: request.headers, })
        answer(request, connection)
      })
    })
    run(server.addr.port(), seen)
  })
}

///|
async fn send(
  connection : @http.ServerConnection,
  code : Int32,
  text : String,
  headers~ : @http.Headers = Map([]),
) -> Unit {
  connection.send_response(code, "Answer", extra_headers=headers)
  connection.write(text)
  connection.end_response()
}

///|
/// A server with encrypted connections. Windows needs the certificate in another form.
#cfg(all(not(target="wasm"), not(platform="windows")))
async fn encrypted(connection : &@io.Reader, out : &@io.Writer) -> @tls.Tls {
  @tls.Tls::server_from_pair(
    connection,
    out,
    private_key_file="cli-downloads/certificates/key.pem",
    private_key_type=PEM,
    certificate_file="cli-downloads/certificates/cert.pem",
    certificate_type=PEM,
  )
}

///|
#cfg(all(not(target="wasm"), platform="windows"))
#warnings("-alert_internal")
async fn encrypted(connection : &@io.Reader, out : &@io.Writer) -> @tls.Tls {
  @tls.Tls::server_from_pair(
    connection,
    out,
    pfx_file="cli-downloads/certificates/cert.pfx",
  )
}

///|
#cfg(target="wasm")
#warnings("-alert_internal")
async fn encrypted(connection : &@io.Reader, out : &@io.Writer) -> @tls.Tls {
  @tls.Tls::server_from_pair(
    connection,
    out,
    private_key_file="cli-downloads/certificates/key.pem",
    private_key_type=PEM,
    certificate_file="cli-downloads/certificates/cert.pem",
    certificate_type=PEM,
    pfx_file="cli-downloads/certificates/cert.pfx",
  )
}

///|
/// A proxy with the server `files.example.com` behind it. The server answers each request with
/// `hello`, and `requests` gets the text of each one.
async fn with_proxy(
  run : async (@desktop.ProxyAddress, Array[Seen], Array[String]) -> Unit,
) -> Unit {
  let requests = []
  with_server(
    async fn(request, connection) {
      guard request.meth is Connect else {
        send(connection, 400, "")
        return
      }
      connection.send_response(200, "OK")
      connection.end_response()
      connection.enter_passthrough_mode()
      let server = encrypted(connection, connection)
      defer server.close()
      let head = StringBuilder()
      while server.read_until("\r\n") is Some(line) && line != "" {
        head.write_string("\{line}\n")
      }
      requests.push(head.to_string())
      server.write(
        "HTTP/1.1 200 OK\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello",
      )
      server.shutdown()
    },
    (port, seen) => {
      let address = @desktop.ProxyAddress::parse("http://127.0.0.1:\{port}")
      run(address, seen, requests)
    },
  )
}

///|
/// The text of a file, or the problem.
async fn get(
  downloads : @downloads.Downloads,
  address : String,
) -> Result[String, @downloads.DownloadProblem] {
  let parts = []
  downloads.get(@desktop.FileAddress::parse(address), write=bytes => {
    parts.push(@utf8.decode(bytes))
  }) catch {
    @downloads.DownloadError(problem) => return Err(problem)
    error => raise error
  }
  Ok(parts.join(""))
}

///|
let one_second : @downloads.SilenceLimit = @downloads.SilenceLimit(1) catch {
  _ => panic()
}

///|
/// Downloads without a proxy.
fn direct(
  logger~ : &@logging.Logger = @logging.null_logger(),
) -> @downloads.Downloads raise {
  @downloads.Downloads(
    proxy=@desktop.ProxyRules(NoProxy, Map([])),
    silence=one_second,
    logger~,
  )
}

///|
fn through(
  proxy : @desktop.ProxyAddress,
  login? : String,
  ca_file? : @core.FolderPath,
  logger~ : &@logging.Logger = @logging.null_logger(),
) -> @downloads.Downloads raise {
  let login = match login {
    Some(text) => Some(@desktop.ProxyLogin::parse(text))
    None => None
  }
  @downloads.Downloads(
    proxy=@desktop.ProxyRules(Use(proxy), Map([]), login?),
    ca_file?,
    logger~,
  )
}

///|
/// The absolute path of a file of the tests.
async fn path_of(name : String) -> @core.FolderPath {
  let platform : @core.Platform = match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
  @core.FolderPath(@fs.realpath("cli-downloads/certificates/\{name}"), platform)
}
