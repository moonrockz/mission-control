///|
test "version prints the contract version" {
  inspect(@contracts.version(), content="0.13.0")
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
  assert_eq(
    starter_of(
      Native("/bin/mc"),
      { moonrun: None, moonx: None, },
      analysis_worker_args(),
    ).map(s => [s.program, ..s.args].join(" ")),
    Some("/bin/mc __analysis-worker"),
  )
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
fn this_platform() -> @core.Platform {
  match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
}

///|
async test "a browser command that is not there gives a reason" {
  for name in ["mission-control-no-browser", "./no-browser"] {
    assert_eq(
      launch_browser([name], None, @env.get_env_vars(), this_platform()),
      Err("\{name} is not installed"),
    )
  }
}

///|
async test "the default browser command of Windows is the one of the system" {
  let program = async fn(name, variables) {
    browser_program(name, Map(variables), Windows)
  }
  // The `PATH` does not matter.
  let path = ("PATH", "C:\\other")
  for variable in ["SystemRoot", "SYSTEMROOT"] {
    assert_eq(
      program("rundll32", [path, (variable, "C:\\Windows")]),
      Ok("C:\\Windows\\System32\\rundll32.exe"),
    )
  }
  for variables in [[path], [path, ("SystemRoot", "Windows")]] {
    assert_eq(
      program("rundll32", variables),
      Err("the environment variable SystemRoot has no absolute path"),
    )
  }
  // A path of the user in `BROWSER`.
  assert_eq(program("C:/b/firefox.exe", []), Ok("C:\\b\\firefox.exe"))
  for name in ["b\\firefox.exe", ".\\firefox", "\\firefox", "C:firefox"] {
    assert_eq(program(name, [path]), Err("\{name} is not installed"))
  }
}

///|
async test "a browser command is a program on the PATH" {
  let folder = @fs.realpath(@fs.tmpdir(prefix="mc-path-"))
  defer @async.protect_from_cancel(() => @fs.rmdir(folder, recursive=true))
  let platform = this_platform()
  @fs.write_file(
    "\{folder}/mc-browser.exe",
    "",
    create_mode=CreateNew,
    permission=0o700,
  )
  let names = match platform {
    Windows => ["mc-browser", "mc-browser.exe"]
    MacOs | Linux => ["mc-browser.exe"]
  }
  for name in names {
    guard browser_program(name, Map([("PATH", folder)]), platform) is Ok(path) else {
      fail("not found: \{name}")
    }
    assert_eq(@fs.realpath(path), @fs.realpath("\{folder}/mc-browser.exe"))
  }
}

///|
test "each error of the server has its failure" {
  assert_eq(call_failure(Refused("a")), Refused("a"))
  assert_eq(
    call_failure(OwnedByOtherInstance(instance_id="stable", message="busy")),
    OwnedByOtherInstance(instance_id="stable", message="busy"),
  )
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

///|
test "clipboard commands match platform and skip SSH or headless Linux" {
  assert_eq(clipboard_commands(MacOs, Map([])), Ok([["pbcopy"]]))
  assert_eq(clipboard_commands(Windows, Map([])), Ok([["clip.exe"], ["clip"]]))
  assert_eq(
    clipboard_commands(Linux, Map([("WAYLAND_DISPLAY", "wayland-0")])),
    Ok([["wl-copy"]]),
  )
  assert_eq(
    clipboard_commands(Linux, Map([("DISPLAY", ":0")])),
    Ok([
      ["xclip", "-selection", "clipboard"],
      ["xsel", "--clipboard", "--input"],
    ]),
  )
  assert_eq(
    clipboard_commands(Linux, Map([])),
    Err(Skipped("a machine without a display")),
  )
  assert_eq(
    clipboard_commands(MacOs, Map([("SSH_CONNECTION", "1 2 3 4")])),
    Err(Skipped("an SSH session")),
  )
}

///|
test "is_mise_shim_folder detects Windows and POSIX mise shim folders" {
  assert_eq(
    is_mise_shim_folder("C:\\Users\\dev\\AppData\\Local\\mise\\shims", Windows),
    true,
  )
  assert_eq(
    is_mise_shim_folder(
      "C:\\Users\\dev\\AppData\\Local\\MISE\\SHIMS\\",
      Windows,
    ),
    true,
  )
  assert_eq(
    is_mise_shim_folder(
      "C:\\Users\\dev\\AppData\\Local\\mise\\installs\\http-moonbit\\1.0\\bin",
      Windows,
    ),
    false,
  )
  assert_eq(
    is_mise_shim_folder("/home/dev/.local/share/mise/shims", Linux),
    true,
  )
  assert_eq(
    is_mise_shim_folder("/home/dev/.local/share/mise/installs/moon/bin", Linux),
    false,
  )
}

///|
async test "find_program prefers direct binary over mise shim and falls back to shim" {
  let root = @fs.realpath(@fs.tmpdir(prefix="mc-shim-"))
  defer @async.protect_from_cancel(() => @fs.rmdir(root, recursive=true))
  let platform = this_platform()
  let sep = match platform {
    Windows => "\\"
    MacOs | Linux => "/"
  }
  let shim_dir = "\{root}\{sep}mise\{sep}shims"
  let real_dir = "\{root}\{sep}installs\{sep}bin"
  @fs.mkdir(shim_dir, recursive=true, allow_exist=true)
  @fs.mkdir(real_dir, recursive=true, allow_exist=true)
  let exe = match platform {
    Windows => "moonrun.exe"
    MacOs | Linux => "moonrun"
  }
  @fs.write_file(
    "\{shim_dir}\{sep}\{exe}",
    "",
    create_mode=CreateNew,
    permission=0o700,
  )
  @fs.write_file(
    "\{real_dir}\{sep}\{exe}",
    "",
    create_mode=CreateNew,
    permission=0o700,
  )
  // When both shim and direct binary exist, direct binary wins.
  let found_direct = find_program("moonrun", [shim_dir, real_dir], platform)
  assert_eq(found_direct, Some("\{real_dir}\{sep}\{exe}"))
  // When only the shim exists, it is still returned as fallback.
  let found_shim = find_program("moonrun", [shim_dir], platform)
  assert_eq(found_shim, Some("\{shim_dir}\{sep}\{exe}"))
}
