// This test runs the command as a real process in a folder with a planted program.

///|
/// The program and the first arguments that run this command. The test builds it.
async fn built_command() -> Array[String] {
  let root = @fs.realpath("../..")
  // Another folder, because `moon test` uses `_build`.
  let target_dir = "\{root}/_build/cli-program"
  let backend = if is_native { "native" } else { "wasm" }
  let (code, output) = @process.collect_output_merged(
    "moon",
    [
      "build", "apps/cli", "--target", backend, "--target-dir", target_dir, "--debug",
      "--frozen",
    ],
    cwd=root,
    no_console_window=true,
  )
  guard code == 0 else { fail("no command: \{output.text()}") }
  let path = "\{target_dir}/\{backend}/debug/build/moonrockz/mission-control-cli/mission-control-cli"
  if is_native {
    ["\{path}.exe"]
  } else {
    ["moonrun", "\{path}.wasm", "--"]
  }
}

///|
/// The environment of a user who works in `folder`. The variable
/// `NoDefaultCurrentDirectoryInExePath` is not there. It hides the danger on Windows, and
/// the shell of a user does not have it.
fn user_environment(folder : String, browser : String) -> Map[String, String] {
  let env_vars = Map([])
  for name, value in @env.get_env_vars() {
    let upper = name.to_upper()
    if !upper.has_prefix("MISSION_CONTROL_") &&
      !(upper
      is ("NODEFAULTCURRENTDIRECTORYINEXEPATH"
      | "SSH_CONNECTION"
      | "SSH_TTY"
      | "BROWSER"
      | "HOME"
      | "USERPROFILE")) {
      env_vars[name] = value
    }
  }
  if !(@async.platform is Windows) {
    env_vars["PATH"] = ":.:\{env_vars.get("PATH").unwrap_or("")}"
  }
  env_vars["HOME"] = folder
  env_vars["USERPROFILE"] = folder
  env_vars["BROWSER"] = browser
  env_vars["MISSION_CONTROL_HOME"] = "\{folder}/home"
  env_vars["MISSION_CONTROL_INSTANCE"] = "planted"
  env_vars
}

///|
/// A cloned repository can have a program with the name of a browser command.
async test "web does not run a program in the working directory" {
  let command = built_command()
  let folder = @fs.realpath(@fs.tmpdir(prefix="mc-planted-"))
  defer @async.protect_from_cancel(() => @fs.rmdir(folder, recursive=true))
  let browser = "mission-control-planted"
  let planted = "\{folder}/\{browser}"
  match @async.platform {
    Windows => {
      // A program that does nothing.
      let system = @env.get_env_var("SystemRoot").unwrap_or("C:/Windows")
      let program = @fs.read_file("\{system}/System32/whoami.exe").binary()
      @fs.write_file("\{planted}.exe", program, create_mode=CreateNew)
    }
    Linux | MacOS =>
      @fs.write_file(
        planted,
        "#!/bin/sh\n",
        create_mode=CreateNew,
        permission=0o700,
      )
  }
  let env_vars = user_environment(folder, browser)
  let run = async fn(args : Array[String]) {
    let (code, out, err) = @process.collect_output(
      command[0],
      [..command[1:], ..args],
      extra_env=env_vars,
      inherit_env=false,
      cwd=folder,
      no_console_window=true,
    )
    (code, out.text(), err.text())
  }
  defer @async.protect_from_cancel(() => ignore(run(["stop"])))
  let (code, out, err) = run(["web"])
  assert_eq(code, 0, msg=err)
  assert_true(out.has_prefix("http://127.0.0.1:"), msg=out)
  assert_true(
    err.contains("The browser did not open: \{browser} is not installed."),
    msg=err,
  )
}
