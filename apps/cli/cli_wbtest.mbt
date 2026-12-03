///|
test "version prints the contract version" {
  inspect(@contracts.version(), content="0.4.0")
}

///|
fn stable() -> @app.InstanceName {
  @app.InstanceName::InstanceName("stable") catch {
    _ => panic()
  }
}

///|
test "the arguments of the server have the instance and the port" {
  let name = stable()
  let port = @core.Port(4000)
  assert_eq(serve_args(name, Fixed(port)), [
    "serve", "--instance", "stable", "--port", "4000",
  ])
  assert_eq(serve_args(name, Free), [
    "serve", "--instance", "stable", "--port", "0",
  ])
}

///|
test "a native build runs itself, and a wasm build needs a runtime" {
  let args = ["serve"]
  let start = (build, moonrun, moonx) => {
    starter_of(build, { moonrun, moonx, }, args).map(starter => {
      [starter.program, ..starter.args].join(" ")
    })
  }
  let package_name = "moonrockz/mission-control-cli@\{@contracts.version().to_string()}"
  assert_eq(start(Native("/bin/mc"), None, None), Some("/bin/mc serve"))
  assert_eq(
    start(Wasm(Some("/a/mc.wasm")), Some("/m/moonrun"), Some("/m/moonx")),
    Some("/m/moonrun /a/mc.wasm -- serve"),
  )
  assert_eq(
    start(Wasm(Some("/a/mc.wasm")), None, Some("/m/moonx")),
    Some("/m/moonx \{package_name} serve"),
  )
  assert_eq(
    start(Wasm(None), Some("/m/moonrun"), Some("/m/moonx")),
    Some("/m/moonx \{package_name} serve"),
  )
  assert_eq(start(Wasm(None), Some("/m/moonrun"), None), None)
  assert_eq(start(Wasm(Some("/a/mc.wasm")), None, None), None)
}

///|
test "the folders of the PATH" {
  assert_eq(path_folders(Map([("PATH", "/a:/b/::.:c")]), Linux), ["/a", "/b"])
  assert_eq(
    path_folders(Map([("Path", "C:\\a;\"D:\\b c\\\";;.;x")]), Windows),
    ["C:\\a", "D:\\b c"],
  )
  assert_eq(path_folders(Map([]), Linux), [])
}

///|
/// The program of the tests is a program that this build can run again.
async test "this build has a full path that exists" {
  let path = match this_build() {
    Native(path) | Wasm(Some(path)) => path
    Wasm(None) => fail("no path")
  }
  assert_true(@fs.exists(path))
  let platform : @core.Platform = match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
  @core.FolderPath::FolderPath(path, platform) |> ignore
}

///|
test "the browser commands of each system" {
  let link = "http://127.0.0.1:3090/?access_token=x"
  let commands = (platform, variables) => {
    browser_commands(platform, link, Map(variables))
  }
  let display = ("DISPLAY", ":0")
  assert_eq(
    commands(Windows, []),
    Ok([["rundll32", "url.dll,FileProtocolHandler", link]]),
  )
  assert_eq(commands(MacOS, []), Ok([["open", link]]))
  assert_eq(commands(Linux, [display]), Ok([["xdg-open", link]]))
  assert_eq(commands(Linux, []), Err(Skipped("a machine without a display")))
  assert_eq(
    commands(Linux, [("BROWSER", "a %s:b")]),
    Ok([["a", link], ["b", link]]),
  )
  for variable in ["SSH_CONNECTION", "SSH_TTY"] {
    for platform in ([Windows, MacOS, Linux] : Array[@types.Platform]) {
      assert_eq(
        commands(platform, [display, ("BROWSER", "a"), (variable, "x")]),
        Err(Skipped("an SSH session")),
      )
      assert_true(commands(platform, [display, (variable, "")]) is Ok(_))
    }
  }
}

///|
async test "the next browser command runs when one does not start" {
  let started = []
  let launch : async (Array[String]) -> Result[Unit, String] noraise = command => {
    started.push(command[0])
    if command[0] == "good" {
      Ok(())
    } else {
      Err("\{command[0]} is not installed")
    }
  }
  assert_eq(open_with([["bad"], ["good"], ["other"]], launch), Opened)
  assert_eq(started, ["bad", "good"])
  assert_eq(
    open_with([["bad"], ["worse"]], launch),
    NotOpened("bad is not installed, worse is not installed"),
  )
}

///|
async test "a browser command that is not there gives a reason" {
  guard launch_browser(["mission-control-no-browser"], None) is Err(reason) else {
    fail("started")
  }
  assert_true(reason.has_prefix("mission-control-no-browser "))
}

///|
test "each error of the server has its failure" {
  assert_eq(call_failure(Refused("a")), Refused("a"))
  assert_eq(call_failure(NotReachable("b")), NotReachable("b"))
  assert_eq(call_failure(BadReply("c")), NotReachable("c"))
  let port = @core.Port(3090)
  assert_eq(start_failure(PortInUse(port)), PortInUse(port))
  assert_eq(
    start_failure(BadProjectFile(path="/p", message="It is damaged.")),
    NotStarted(reason="/p cannot be used. It is damaged.", log=None),
  )
  assert_eq(start_failure(Other("No.")), NotStarted(reason="No.", log=None))
}
