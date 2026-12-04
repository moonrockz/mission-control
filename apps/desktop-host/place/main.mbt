// `scripts/desktop-install.mbtx` runs this program. A script cannot import a module of the
// workspace, so this program gives it the rules of `InstallPlace`.

///|
let usage : String = "Usage: mise run desktop:install [-- --instance NAME]"

///|
/// Writes a text to the standard error and ends the program.
async fn stop(text : String, exit~ : Int32) -> Unit {
  @stdio.stderr.write("\{text}\n")
  @env.exit(exit)
}

///|
/// The problem of the environment, as text for people.
fn problem(error : @core.BaseFolderError) -> String {
  match error {
    MissingVariable(variable) =>
      "The environment variable \{variable} is not set."
    NotAbsolute(variable~, value~) =>
      "The environment variable \{variable} has the value '\{value}', which is not an absolute path."
  }
}

///|
/// Prints the place of the app for the arguments `[--instance NAME]` as one line of JSON, with
/// its entry in the application menu or `null`.
/// The exit code is 2 for a wrong argument and 1 without a base folder.
async fn main {
  let platform : @core.Platform = match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
  let env = @env.get_env_vars()
  let base = @core.BaseFolder::of_env(platform, env) catch {
    error => return stop(problem(error), exit=1)
  }
  let place = @desktop.InstallPlace::parse(@env.args()[1:], base, platform) catch {
    error => return stop("\{error.message()}\n\{usage}", exit=2)
  }
  let menu = @desktop.MenuEntry::of_env(place, platform, env) catch {
    error => return stop(problem(error), exit=1)
  }
  let menu = match menu {
    Some(entry) => entry.to_json()
    None => null
  }
  let result : Json = { "place": place.to_json(), "menu": menu }
  @stdio.stdout.write("\{result.stringify()}\n")
}
