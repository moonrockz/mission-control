///|
/// One setting of a Git repository. Only `isolated_git_settings` makes one.
#derive(Eq, Debug)
pub struct GitSetting {
  name : String
  value : String
}

///|
/// The settings that a test gives to each Git repository that it makes. A
/// setting of a repository wins over the settings of the user and of the
/// system, so the test has the same result on each machine:
///
/// - `user.name` and `user.email`: a commit needs an identity.
/// - `commit.gpgsign` and `tag.gpgsign`: a signature needs a key of the user.
/// - `core.autocrlf` and `core.eol`: Git for Windows changes line ends by
///   default, and then a file of the work tree is not the file of the commit.
/// - `core.hooksPath`: the hooks of the user do not run. The value is a
///   folder that the repository does not have.
/// - `gc.auto`, `maintenance.auto` and `core.fsmonitor`: no process of Git
///   has a file of the repository open after the test, so the test can
///   remove the folder.
///
/// Give each setting to the repository with `git config <name> <value>`
/// immediately after `git init`.
pub fn isolated_git_settings() -> ReadOnlyArray[GitSetting] {
  [
    { name: "user.name", value: "Test User", },
    { name: "user.email", value: "test@example.com", },
    { name: "commit.gpgsign", value: "false", },
    { name: "tag.gpgsign", value: "false", },
    { name: "core.autocrlf", value: "false", },
    { name: "core.eol", value: "lf", },
    { name: "core.hooksPath", value: "no-hooks", },
    { name: "gc.auto", value: "0", },
    { name: "maintenance.auto", value: "false", },
    { name: "core.fsmonitor", value: "false", },
  ]
}
