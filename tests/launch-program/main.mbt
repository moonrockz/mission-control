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
async fn main {
  @async.with_task_group(group => {
    group.spawn_bg(no_wait=true, () => {
      @async.sleep(longest_run)
      @env.exit(9)
    })
    match @env.args()[1:] {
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
