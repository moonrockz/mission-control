///|
/// Timeout for a system clipboard command, in milliseconds.
let clipboard_limit : Int32 = 2000

///|
/// The commands that write to the system clipboard on this platform, in the
/// order to try them. Returns `Skipped` in SSH or headless sessions.
fn clipboard_commands(
  platform : @core.Platform,
  env_vars : Map[String, String],
) -> Result[Array[Array[String]], @command.ClipboardOutcome] {
  let is_set = name => env_vars.get(name) is Some(value) && !value.is_blank()
  if is_set("SSH_CONNECTION") || is_set("SSH_TTY") {
    return Err(Skipped("an SSH session"))
  }
  match platform {
    MacOs => Ok([["pbcopy"]])
    Windows => Ok([["clip.exe"], ["clip"]])
    Linux => {
      let cmds : Array[Array[String]] = []
      if is_set("WAYLAND_DISPLAY") {
        cmds.push(["wl-copy"])
      }
      if is_set("DISPLAY") {
        cmds.push(["xclip", "-selection", "clipboard"])
        cmds.push(["xsel", "--clipboard", "--input"])
      }
      if cmds.is_empty() {
        Err(Skipped("a machine without a display"))
      } else {
        Ok(cmds)
      }
    }
  }
}

///|
/// Tries clipboard commands in order until one succeeds.
async fn copy_with(
  commands : Array[Array[String]],
  run : async (Array[String]) -> Result[Unit, String] noraise,
) -> @command.ClipboardOutcome noraise {
  let reasons : Array[String] = []
  for command in commands {
    match run(command) {
      Ok(_) => return Copied
      Err(reason) => reasons.push(reason)
    }
  }
  NotCopied(reasons.join(", "))
}

///|
/// Runs one clipboard command, piping `text` to its stdin while redirecting
/// stdout and stderr to the null device so clipboard helpers never hang.
async fn run_clipboard_command(
  command : Array[String],
  text : String,
  folder : String?,
  env_vars : Map[String, String],
  platform : @core.Platform,
) -> Result[Unit, String] noraise {
  let name = command[0]
  let program = match
    find_program(name, path_folders(env_vars, platform), platform) {
    Some(p) => p
    None => return Err("\{name} is not installed")
  }
  let null_device = match @async.platform {
    Windows => "NUL"
    Linux | MacOS => "/dev/null"
  }
  try {
    let timed = @async.with_timeout_opt(clipboard_limit, () => {
      let output = @process.redirect_to_file(null_device)
      @async.with_task_group(group => {
        let (stdin_in, stdin_write) = @process.write_to_process()
        let child = group.spawn(() => {
          @process.run(
            program,
            command[1:],
            stdin=stdin_in,
            stdout=output,
            stderr=output,
            cwd?=folder.map(path => path[:]),
          )
        })
        stdin_write.write(text)
        stdin_write.close()
        child.wait()
      })
    })
    match timed {
      Some(0) => Ok(())
      Some(code) => Err("\{name} ended with the code \{code}")
      None => Err("\{name} did not finish in time")
    }
  } catch {
    @os_error.OSError(_) as error if error.is_ENOENT() =>
      Err("\{name} is not installed")
    error => Err("\{name} failed: \{error}")
  }
}
