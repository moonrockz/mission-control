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
/// Prints the place of the app for the arguments `[--instance NAME]` as one line of JSON.
/// The exit code is 2 for a wrong argument and 1 without a base folder.
async fn main {
  let platform : @core.Platform = match @async.platform {
    Windows => Windows
    MacOS => MacOs
    Linux => Linux
  }
  let base = @core.BaseFolder::of_env(platform, @env.get_env_vars()) catch {
    MissingVariable(variable) =>
      return stop("The environment variable \{variable} is not set.", exit=1)
    NotAbsolute(variable~, value~) =>
      return stop(
        "The environment variable \{variable} has the value '\{value}', which is not an absolute path.",
        exit=1,
      )
  }
  let place = @desktop.InstallPlace::parse(@env.args()[1:], base, platform) catch {
    error => return stop("\{error.message()}\n\{usage}", exit=2)
  }
  @stdio.stdout.write("\{place.to_json().stringify()}\n")
}
