///|
/// Each text of the events, also the ones that a line does not show.
fn texts(memory : @logging.MemoryLogger) -> String {
  memory
  .events()
  .map(event => {
    let properties = event
      .all_properties()
      .map(property => "\{property.0}=\{property.1.stringify()}")
    "\{event.to_line()}\n\{event.template}\n\{properties.join("\n")}"
  })
  .join("\n")
}

///|
async test "the log has each address without its query" {
  let memory = @logging.MemoryLogger::new()
  with_server(
    (request, connection) => {
      if request.path.has_prefix("/a") {
        send(connection, 302, "", headers={ "Location": "/b?token=secret" })
      } else {
        send(connection, 200, "hello")
      }
    },
    (port, _) => {
      let start = "http://127.0.0.1:\{port}"
      let result = get(direct(logger=memory), "\{start}/a?key=secret")
      @expect.expect(result).to_equal(Ok("hello"))
      @expect.expect(memory.events().map(event => event.to_line())).to_equal([
        "[INF] downloads: Getting \{start}/a without a proxy",
        "[DBG] downloads: \{start}/a has the status 302",
        "[INF] downloads: Getting \{start}/b without a proxy",
        "[DBG] downloads: \{start}/b has the status 200",
        "[DBG] downloads: \{start}/b gave 5 bytes",
      ])
    },
  )
  @expect.expect(texts(memory).contains("secret")).to_equal(false)
}

///|
async test "the log has the proxy without its login" {
  for status in [200, 407] {
    let memory = @logging.MemoryLogger::new()
    with_server((_, connection) => send(connection, status, ""), (port, _) => {
      let proxy = @desktop.ProxyAddress::parse("http://127.0.0.1:\{port}")
      let downloads = through(proxy, login="ana:secret", logger=memory)
      get(downloads, "https://files.example.com/a?token=secret") |> ignore
      @expect.expect(memory.events()[0].to_line()).to_equal(
        "[INF] downloads: Getting https://files.example.com/a through the proxy \{proxy.to_string()} with a login",
      )
    })
    let text = texts(memory)
    @expect.expect_all(s => {
      // The second one is ana:secret in the header.
      for word in ["secret", "YW5hOnNlY3JldA", "ana"] {
        s.expect(text.contains(word)).to_equal(false)
      }
    })
  }
}
