///|
/// The commands that open a link in the browser, in the order to try them. Gives
/// `Skipped` when no browser can open on the machine of the user.
///
/// In an SSH session the browser would open on the other machine. The `BROWSER` variable
/// does not change this.
fn browser_commands(
  platform : @types.Platform,
  link : String,
  env_vars : Map[String, String],
) -> Result[Array[Array[String]], @command.BrowserOutcome] {
  let is_set = name => env_vars.get(name) is Some(value) && !value.is_blank()
  if is_set("SSH_CONNECTION") || is_set("SSH_TTY") {
    return Err(Skipped("an SSH session"))
  }
  match @open_in_browser.commands(platform, link, env=env_vars) {
    Ok([]) => Err(NotOpened("there is no command for the browser"))
    Ok(commands) => Ok(commands)
    // The only other reason of the package.
    Err(_) => Err(Skipped("a machine without a display"))
  }
}

///|
/// Tries the commands until `launch` starts one. `launch` gives the reason when a
/// command does not start.
async fn open_with(
  commands : Array[Array[String]],
  launch : async (Array[String]) -> Result[Unit, String] noraise,
) -> @command.BrowserOutcome noraise {
  let reasons = []
  for command in commands {
    match launch(command) {
      Ok(_) => return Opened
      Err(reason) => reasons.push(reason)
    }
  }
  NotOpened(reasons.join(", "))
}

///|
/// How long a browser command has to fail, in milliseconds. `xdg-open` ends at once when
/// there is no browser, and it can run until the browser ends.
let browser_limit : Int32 = 1000

///|
/// Starts a browser command. No window of a terminal opens, the browser writes nothing
/// to the terminal, and it does not have the working directory of the user, because on
/// Windows nobody could delete that folder then. The browser continues after this
/// program.
async fn launch_browser(
  command : Array[String],
  folder : String?,
) -> Result[Unit, String] noraise {
  let name = command[0]
  try {
    let null_device = match @async.platform {
      Windows => "NUL"
      Linux | MacOS => "/dev/null"
    }
    let input = @process.redirect_from_file(null_device)
    let output = @process.redirect_to_file(null_device)
    let pid = @process.spawn_orphan(
      name,
      command[1:],
      stdin=input,
      stdout=output,
      stderr=output,
      cwd?=folder.map(path => path[:]),
      no_console_window=true,
    )
    match @async.platform {
      // The start of a program that is not there fails on Windows. The exit code of
      // `rundll32` says nothing.
      Windows => None
      // `explorer.exe` ends with 1 after a success.
      Linux | MacOS if name == "explorer.exe" => None
      Linux | MacOS =>
        @async.with_timeout_opt(browser_limit, () => @process.wait_pid(pid))
    }
  } catch {
    @os_error.OSError(_) as error if error.is_ENOENT() =>
      Err("\{name} is not installed")
    error => Err("\{name} does not start: \{error}")
  } noraise {
    None | Some(0) => Ok(())
    Some(code) => Err("\{name} ended with the code \{code}")
  }
}
