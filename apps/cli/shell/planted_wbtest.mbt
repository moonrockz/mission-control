// These tests run the command as a real process in a folder with a planted program.

///|
/// The program and the first arguments that run this command. The test builds it.
async fn built_command() -> Array[String] {
  let root = @fs.realpath("../..")
  // Another folder, because `moon test` uses `_build`.
  let target_dir = "\{root}/_build/cli-program"
  let backend = if is_native { "native" } else { "wasm" }
  // The native form of the command is the package `apps/cli/native`, and moon names its
  // program after the folder.
  let (package_dir, program) = if is_native {
    ("apps/cli/native", "native/native")
  } else {
    ("apps/cli", "mission-control-cli")
  }
  let (code, output) = @process.collect_output_merged(
    "moon",
    [
      "build", package_dir, "--target", backend, "--target-dir", target_dir, "--debug",
      "--frozen",
    ],
    cwd=root,
    no_console_window=true,
  )
  guard code == 0 else { fail("no command: \{output.text()}") }
  let path = "\{target_dir}/\{backend}/debug/build/moonrockz/mission-control-cli/\{program}"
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
/// Makes a program that does nothing. On Windows its name gets `.exe`.
async fn plant(path : String) -> Unit {
  match @async.platform {
    Windows => {
      let system = @env.get_env_var("SystemRoot").unwrap_or("C:/Windows")
      let program = @fs.read_file("\{system}/System32/whoami.exe").binary()
      @fs.write_file("\{path}.exe", program, create_mode=CreateNew)
    }
    Linux | MacOS =>
      @fs.write_file(
        path,
        "#!/bin/sh\n",
        create_mode=CreateNew,
        permission=0o700,
      )
  }
}

///|
/// Removes the folder of a test in which `web` starts a server.
///
/// When `web` fails, for example because the server did not answer in time on a busy
/// machine, the server can still start after `stop`. Its working directory is the folder
/// of its instance, and Windows does not delete the working directory of a process. The
/// error of that removal must not hide the failure of the test, so after a failure the
/// function writes it and does not raise it. After a test that passed, a folder that
/// stays fails the test.
async fn remove_test_folder(
  folder : String,
  test_passed~ : Bool,
) -> Unit nocancel {
  let path = @core.FolderPath(folder, @server.machine_platform())
  if test_passed {
    @server.remove_tree(path)
  } else {
    @server.remove_tree(path) catch {
      error => println("note: the folder \{folder} stays: \{error}")
    }
  }
}

///|
/// A cloned repository can have a program with the name of the desktop app.
async test "desktop does not run a program in the working directory" {
  let command = built_command()
  let folder = @fs.realpath(@fs.tmpdir(prefix="mc-planted-"))
  defer @async.protect_from_cancel(() => @fs.rmdir(folder, recursive=true))
  let planted = "mission-control-desktop"
  plant("\{folder}/\{planted}")
  for value in [planted, "\{planted}.exe", "./\{planted}", ".\\\{planted}.exe"] {
    let env_vars = user_environment(folder, "mission-control-no-browser")
    env_vars["MISSION_CONTROL_DESKTOP"] = value
    let (code, out, err) = @process.collect_output(
      command[0],
      [..command[1:], "desktop"],
      extra_env=env_vars,
      inherit_env=false,
      cwd=folder,
      no_console_window=true,
    )
    assert_eq(code, 1, msg=err.text())
    assert_eq(out.text(), "")
    assert_true(
      err.text().contains("the desktop app is not installed"),
      msg=err.text(),
    )
    assert_true(err.text().contains("has the value '\{value}'"), msg=err.text())
  }
}

///|
/// A cloned repository can have a program with the name of a browser command.
async test "web does not run a program in the working directory" {
  let command = built_command()
  let folder = @fs.realpath(@fs.tmpdir(prefix="mc-planted-"))
  let passed = Ref(false)
  defer remove_test_folder(folder, test_passed=passed.val)
  let browser = "mission-control-planted"
  plant("\{folder}/\{browser}")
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
  passed.val = true
}
