///|
async test "a file comes from its address and through redirects" {
  with_server(
    (request, connection) => {
      match request.path {
        "/a?token=secret" =>
          send(connection, 302, "", headers={ "Location": "/b?token=other" })
        "/b?token=other" =>
          send(connection, 307, "gone", headers={
            "Location": "http://\{request.headers["Host"]}/c",
          })
        "/c" => send(connection, 302, "", headers={ "Location": "files/d?x" })
        "/files/d?x" => send(connection, 200, "hello")
        _ => send(connection, 404, "")
      }
    },
    (port, seen) => {
      let text = get(direct(), "http://127.0.0.1:\{port}/a?token=secret")
      @expect.expect(text).to_equal(Ok("hello"))
      @expect.expect(seen.map(s => s.path)).to_equal([
        "/a?token=secret", "/b?token=other", "/c", "/files/d?x",
      ])
      // Another compression would change the SHA-256 of an archive.
      @expect.expect(seen.map(s => s.headers["Accept-Encoding"])).to_equal([
        "identity", "identity", "identity", "identity",
      ])
    },
  )
}

///|
async test "a server that gives no file has its problem" {
  with_server(
    (request, connection) => {
      match request.path {
        "/missing?token=secret" => send(connection, 404, "")
        "/private" => send(connection, 403, "")
        "/loop" => send(connection, 302, "", headers={ "Location": "/loop" })
        "/plain" =>
          send(connection, 302, "", headers={
            "Location": "http://files.example.com/app.tar.gz?token=secret",
          })
        _ => send(connection, 302, "")
      }
    },
    (port, seen) => {
      let start = "http://127.0.0.1:\{port}"
      for
        item in [
          ("/missing?token=secret", @downloads.NotThere("\{start}/missing")),
          ("/private", Refused("\{start}/private", status=403)),
          ("/nowhere", Refused("\{start}/nowhere", status=302)),
          (
            "/plain",
            WrongRedirect(
              "\{start}/plain",
              NotEncrypted("http://files.example.com/app.tar.gz"),
            ),
          ),
        ] {
        let result = get(direct(), "\{start}\{item.0}")
        @expect.expect(result).to_equal(Err(item.1))
        @expect.expect(item.1.message().contains("secret")).to_equal(false)
      }
      seen.clear()
      @expect.expect(get(direct(), "\{start}/loop")).to_equal(
        Err(TooManyRedirects("\{start}/loop")),
      )
      @expect.expect(seen.length()).to_equal(6)
    },
  )
}

///|
async test "a server that stops does not stop the command" {
  with_server(
    (request, connection) => {
      if request.path == "/middle" {
        connection.send_response(200, "OK", extra_headers={
          "Content-Length": "10",
        })
        connection.write("hello")
        connection.flush()
      }
      @async.sleep(60_000)
    },
    (port, _) => {
      for path in ["/start", "/middle"] {
        let address = "http://127.0.0.1:\{port}\{path}"
        @expect.expect(get(direct(), address)).to_equal(
          Err(Silent(address, seconds=1)),
        )
      }
    },
  )
}

///|
async test "a connection that ends early is a failure" {
  @async.with_task_group(group => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    let port = server.addr.port()
    group.spawn_bg(() => {
      defer server.close()
      let (connection, _) = server.accept()
      defer connection.close()
      connection.read_some() |> ignore
      connection.write("HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nhello")
    })
    let address = "http://127.0.0.1:\{port}/a"
    let result = get(direct(), address)
    @expect.expect(result is Err(Ended(_, ..))).to_equal(true)
  })
}

///|
async test "a port without a server is no connection" {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  let address = "http://127.0.0.1:\{server.addr.port()}/a"
  server.close()
  // Windows needs about two seconds to refuse a connection.
  let downloads = @downloads.Downloads(
    proxy=@desktop.ProxyRules(NoProxy, Map([])),
  )
  let result = get(downloads, address)
  @expect.expect(result is Err(NoConnection(_, ..))).to_equal(true)
}

///|
priv suberror Stop {
  Stop
}

///|
async test "an error of the writer ends the download" {
  with_server((_, connection) => send(connection, 200, "hello"), (port, _) => {
    let address = @desktop.FileAddress::parse("http://127.0.0.1:\{port}/")
    let is_stop = try direct().get(address, write=_ => raise Stop) catch {
      Stop => true
      _ => false
    } noraise {
      _ => false
    }
    @expect.expect(is_stop).to_equal(true)
  })
}

///|
async test "a download goes through the proxy with its login" {
  with_proxy((proxy, seen, requests) => {
    let downloads = through(
      proxy,
      login="ana:secret",
      ca_file=path_of("company.pem"),
    )
    let text = get(downloads, "https://files.example.com/app.tar.gz?token=x")
    @expect.expect(text).to_equal(Ok("hello"))
    @expect.expect(seen.map(s => s.path)).to_equal(["files.example.com:443"])
    // ana:secret
    @expect.expect(seen[0].headers.get("Proxy-Authorization")).to_equal(
      Some("Basic YW5hOnNlY3JldA=="),
    )
    // The server gets the request, and no login.
    @expect.expect(requests.length()).to_equal(1)
    @expect.expect(requests[0].has_prefix("GET /app.tar.gz?token=x HTTP/1.1\n")).to_equal(
      true,
    )
    @expect.expect(requests[0].contains("Proxy-Authorization")).to_equal(false)
  })
}

///|
async test "the command trusts only a certificate that it knows" {
  with_proxy((proxy, seen, requests) => {
    let address = "https://files.example.com/app.tar.gz"
    // Without the setting, the system knows no such certificate. The certificate of the
    // server itself is also no root.
    let others = [
      through(proxy),
      through(proxy, ca_file=path_of("company.pem")),
    ]
    let result = get(others[0], address)
    @expect.expect(result is Err(NoConnection(_, ..))).to_equal(true)
    // The certificate is for another host.
    let result = get(others[1], "https://other.example.com/app.tar.gz")
    @expect.expect(result is Err(NoConnection(_, ..))).to_equal(true)
    @expect.expect(requests.length()).to_equal(0)
    @expect.expect(seen.map(s => s.headers.get("Proxy-Authorization"))).to_equal([
        None,
        None,
      ],
    )
  })
}

///|
async test "a file without a certificate stops before the connection" {
  with_proxy((proxy, seen, _) => {
    for name in ["missing.pem", "key.pem"] {
      let folder = path_of("company.pem").to_string()
      let path = folder.replace(old="company.pem", new=name)
      let file = @core.FolderPath(
        path,
        if @async.platform is Windows {
          Windows
        } else {
          Linux
        },
      )
      let result = get(
        through(proxy, ca_file=file),
        "https://files.example.com/a",
      )
      guard result is Err(WrongCertificates(found, ..) as problem) else {
        fail("no problem with the certificates")
      }
      @expect.expect(found).to_equal(file)
      @expect.expect(problem.message().contains(path)).to_equal(true)
    }
    @expect.expect(seen.length()).to_equal(0)
  })
}

///|
async test "a proxy that refuses has its problem" {
  for status in [407, 403] {
    with_server((_, connection) => send(connection, status, ""), (port, _) => {
      let proxy = @desktop.ProxyAddress::parse("http://127.0.0.1:\{port}")
      let result = get(
        through(proxy, login="ana:secret"),
        "https://files.example.com/a?token=secret",
      )
      let problem : @downloads.DownloadProblem = if status == 407 {
        ProxyNeedsLogin(proxy)
      } else {
        ProxyRefused(proxy, host="files.example.com", status=403)
      }
      @expect.expect(result).to_equal(Err(problem))
      @expect.expect(problem.message().contains("secret")).to_equal(false)
      @expect.expect(problem.message().contains("`download.proxy_login`")).to_equal(
        status == 407,
      )
    })
  }
}

///|
async test "a proxy that is not there has its own problem" {
  let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.addr.port()
  server.close()
  let proxy = @desktop.ProxyAddress::parse("http://127.0.0.1:\{port}")
  let result = get(through(proxy), "https://files.example.com/a")
  guard result is Err(NoProxyConnection(found, ..)) else {
    fail("no problem with the proxy")
  }
  @expect.expect(found).to_equal(proxy)
}

///|
async test "this machine needs no proxy" {
  with_proxy((proxy, seen, _) => {
    with_server((_, connection) => send(connection, 200, "hello"), (port, _) => {
      let text = get(through(proxy), "http://127.0.0.1:\{port}/a")
      @expect.expect(text).to_equal(Ok("hello"))
    })
    @expect.expect(seen.length()).to_equal(0)
  })
}

///|
test "a limit has its range" {
  for item in [(0, false), (1, true), (3600, true), (3601, false)] {
    let limit = Some(@downloads.SilenceLimit(item.0)) catch { _ => None }
    @expect.expect(limit is Some(_)).to_equal(item.1)
  }
}
