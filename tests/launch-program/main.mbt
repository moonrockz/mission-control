// The program of the process tests in `pkgs/server/start_wbtest.mbt`. The tests build
// it and run it as a server, as a program that starts a server, and as a server that
// does not start. `tests/launch-acceptance` runs it as a browser and as a desktop app.

///|
/// How long the program runs. A test stops its processes, and this limit ends a process
/// that a broken test left.
let longest_run : Int32 = 60_000

///|
/// The base folder in the folder `home`.
fn base_of(home : String) -> @core.BaseFolder raise {
  let platform : @core.Platform = match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
  @core.BaseFolder::of_env(platform, { "MISSION_CONTROL_HOME": home })
}

///|
/// Runs the server of an instance until its stop. Port 0 is a free port.
async fn serve(folder : @core.InstanceFolder, port : Int32) -> Unit {
  let port : @core.PortChoice = if port == 0 {
    Free
  } else {
    Fixed(@core.Port::Port(port))
  }
  let version = @contracts.version()
  let background = @env.get_env_var("MISSION_CONTROL_BACKGROUND").unwrap_or("")
  let folder_text = @env.current_dir().unwrap_or("")
  @stdio.stderr.write("background=\{background}\nfolder=\{folder_text}\n")
  @async.with_task_group(reads => {
    @server.serve({ folder, port, version, }, reads~, running => {
      @stdio.stdout.write("\{running.address()}\n") catch {
        _ => ()
      }
    }) catch {
      error => {
        @stdio.stderr.write("\{@debug.to_string(error)}\n")
        @env.exit(1)
      }
    }
    @env.exit(0)
  })
}

///|
/// Adds a line to the file that a variable names.
async fn write_line(variable : String, line : String) -> Unit {
  guard @env.get_env_var(variable) is Some(path) else { @env.exit(2) }
  @fs.write_file(path, "\{line}\n", append=true, create_mode=OpenOrCreate)
}

///|
/// The desktop app of a command. It writes its path and its arguments, opens no window,
/// and runs the server itself when none runs.
async fn desktop(instance : String, args : Array[String]) -> Unit {
  let home = @env.get_env_var("MISSION_CONTROL_HOME").unwrap_or("")
  let folder = base_of(home).instance(@app.InstanceName::InstanceName(instance))
  // The look comes before the line. A scenario waits for the line, and it can stop the
  // server after it.
  let runs = @server.find(folder) is Some(_)
  write_line("MISSION_CONTROL_TEST_APPS", args.join(" "))
  if @env.get_env_var("MISSION_CONTROL_TEST_APP_FAILS") is Some("1") {
    @fs.mkdir(folder.path(), recursive=true, allow_exist=true)
    @fs.write_file(folder.log(), "no window\n", create_mode=CreateOrTruncate)
  } else if !runs {
    serve(folder, 0)
  }
}

///|
/// Extracts the lower-cased filename from an executable path (POSIX or Windows).
fn program_basename_lower(path : String) -> String {
  let mut start = 0
  let chars = path.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' || chars[i] == '\\' {
      start = i + 1
    }
  }
  path[start:].to_owned().to_lower()
}

///|
/// Acts as a real compiled native planted `claude` CLI binary when invoked via
/// a copy named `claude` or `claude.exe` (used by Windows launch acceptance
/// tests where `.cmd` wrappers cannot be spawned directly).
async fn run_planted_claude(args : ArrayView[String]) -> Unit {
  match args {
    ["--version", ..] => {
      @stdio.stdout.write("claude 2.1.339-win\n")
      @env.exit(0)
    }
    ["--help", ..] => {
      @stdio.stdout.write(
        "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --mcp-config --allowedTools\n",
      )
      @env.exit(0)
    }
    _ => {
      @stdio.stdout.write(
        "{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-win-1\"}\n",
      )
      @stdio.stdout.write(
        "{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Hello from Windows\"}}}\n",
      )
      @stdio.stdout.write(
        "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Hello from Windows\",\"session_id\":\"ext-win-1\",\"usage\":{\"input_tokens\":6,\"output_tokens\":4},\"total_cost_usd\":0.001}\n",
      )
      @env.exit(0)
    }
  }
}

///|
async fn main {
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      @async.sleep(longest_run)
      @env.exit(9)
    })
    let raw_args = @env.args()
    if raw_args.length() > 0 {
      let base = program_basename_lower(raw_args[0])
      if base == "claude" || base == "claude.exe" {
        run_planted_claude(raw_args[1:])
      }
    }
    match raw_args[1:] {
      [] => dry_fixture()
      ["serve", home, instance, port] => {
        let name = @app.InstanceName::InstanceName(instance)
        serve(base_of(home).instance(name), @string.parse_int(port))
      }
      // Finds or starts a server with the program and the arguments that follow.
      ["start", home, instance, program, .. args] => {
        let name = @app.InstanceName::InstanceName(instance)
        let starter : @server.Starter = {
          program,
          args: ReadOnlyArray::from_array(args),
        }
        let running = @server.find_or_start(
          base_of(home).instance(name),
          starter,
        )
        @stdio.stdout.write("\{running.address()}\n")
      }
      ["crash"] => {
        for i in 1..<=25 {
          @stdio.stderr.write("line \{i}\n")
        }
        @env.exit(3)
      }
      // Writes its failure to the record, and the reason to the log some time later.
      ["late-reason", home, instance] => {
        let name = @app.InstanceName::InstanceName(instance)
        let record : @core.ServerRecord = Failed(
          at=@app.UnixMillis::UnixMillis(@env.now().reinterpret_as_int64()),
          failure=Other("No."),
        )
        @fs.write_file(
          base_of(home).instance(name).record(),
          record.to_text(),
          create_mode=CreateOrTruncate,
        )
        @async.sleep(500)
        @stdio.stderr.write("the reason\n")
        @env.exit(1)
      }
      ["silent"] => {
        @stdio.stdout.write("out\n")
        @stdio.stderr.write("err\n")
        @async.sleep(longest_run)
      }
      // The browser of a command. It writes the address that it gets, and shows nothing.
      ["browser", address] => write_line("MISSION_CONTROL_TEST_OPENED", address)
      ["--instance", instance, ..] => desktop(instance, @env.args())
      args => {
        @stdio.stderr.write("wrong arguments: \{@debug.to_string(args)}\n")
        @env.exit(2)
      }
    }
  })
}

///|
/// A native provider fixture. A file in the checkout or an inherited
/// environment variable makes the good reply impossible.
async fn dry_fixture() -> Unit {
  guard !@fs.exists("checkout.cfg") &&
    @env.get_env_var("MC_DRY_CHECKOUT") is None else {
    fail("checkout settings reached the provider")
  }
  guard @env.get_env_var("MISSION_CONTROL_SOURCE_FORMAT") is Some("1") else {
    fail("expected the host's fixed collection format")
  }
  let request = @json.parse(@stdio.stdin.read_all().text())
  guard request is { "provider": String(provider), "scope": String(scope), .. } else {
    fail("missing collection")
  }
  // The size limits and a failed launch share a diagnostic. Let the test
  // distinguish them without relying on timing or the child's stderr.
  @fs.write_file("provider.started", provider, create_mode=CreateNew)
  match provider {
    "wait@1" => @async.sleep(15000)
    "oversize@1" | "diagnostics@1" => {
      if provider == "oversize@1" {
        @stdio.stdout.write("x".repeat(530000))
      } else {
        @stdio.stderr.write("x".repeat(65537))
      }
      // Hold both pipes open. The host must stop the child as soon as
      // either limit is exceeded, before the deadline or a natural EOF.
      @async.sleep(15000)
    }
    "probe@1" => {
      let reply : Json = {
        "format": 1,
        "provider": provider,
        "scope": scope,
        "definitions": [
          {
            "file": 0,
            "name": "a",
            "start": 3,
            "body": 7,
            "end": 9,
            "complete": true,
            "visible": false,
            "uses": [],
          },
        ],
      }
      @stdio.stdout.write(reply.stringify())
    }
    _ => fail("unknown fixture")
  }
}
