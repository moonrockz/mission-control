// Tests of the profile sources with a fake machine: one test for each
// scenario of "Profile sources", "No secrets in profiles" and "Default
// profile" of the spec `app/account`.

///|
/// The answers of `gh` and `git` of a computer.
priv struct FakeComputer {
  /// The answer of `gh auth status`.
  gh : @core.ToolAnswer
  /// The global Git settings.
  git : Map[String, String]
}

///|
fn FakeComputer::answer(
  self : FakeComputer,
  call : @core.ToolCall,
) -> @core.ToolAnswer {
  if call.program == @core.ToolName::gh() {
    return self.gh
  }
  match call.args.iter().collect() {
    ["config", "--global", "--get", name] =>
      match self.git.get(name) {
        Some(value) => Exited(code=0, stdout="\{value}\n", stderr="")
        None => Exited(code=1, stdout="", stderr="")
      }
    _ => Exited(code=129, stdout="", stderr="unknown call")
  }
}

///|
/// The reply of `list_profiles` on the computer, with the user `user` of the
/// operating system.
fn FakeComputer::profiles(self : FakeComputer, user : String?) -> @app.Profiles {
  let sources : Array[&@core.ProfileSource] = [
    @core.GitHubProfileSource::{ github: @core.GhCliSource::{ }, folder, },
    @core.GitProfileSource::{ folder, },
    @core.LocalProfileSource::{ user, },
  ]
  let found = sources.map(source => {
    let mut step = source.profile()
    while true {
      match step {
        Done(value) => break value
        Run(call, next_step) => step = next_step(self.answer(call))
        _ => abort("not a tool call")
      }
    } nobreak {
      abort("unreachable")
    }
  })
  @core.fold_profiles(found[:])
}

///|
let gh_octocat : String =
  #|{"hosts":{"github.com":[{"active":true,"gitProtocol":"https","host":"github.com",
  #|  "login":"octocat","scopes":"repo","state":"success","tokenSource":"keyring",
  #|  "token":"gho_0123456789secret"}]}}

///|
fn summary(profiles : @app.Profiles) -> Array[String] {
  profiles.profiles
  .iter()
  .map(profile => {
    let detail = profile.detail.unwrap_or("-")
    "\{profile.id} \{profile.display_name} \{detail}"
  })
  .collect()
}

///|
test "Profile sources: all three sources" {
  let computer : FakeComputer = {
    gh: Exited(code=0, stdout=gh_octocat, stderr=""),
    git: { "user.name": "Mona Lisa", "user.email": "mona@example.com" },
  }
  let profiles = computer.profiles(Some("mona"))
  assert_eq(summary(profiles), [
    "github:octocat octocat -", "git:mona@example.com Mona Lisa mona@example.com",
    "local:mona mona -",
  ])
  assert_eq(profiles.profiles.iter().map(p => p.source).collect(), [
    GitHub,
    Git,
    Local,
  ])
  assert_eq(profiles.default.map(id => id.to_string()), Some("github:octocat"))
}

///|
test "Profile sources: no gh and no Git identity gives only the Local profile" {
  let computer : FakeComputer = { gh: NotInstalled, git: {}, }
  let profiles = computer.profiles(Some("mona"))
  assert_eq(summary(profiles), ["local:mona mona -"])
  assert_eq(profiles.default.map(id => id.to_string()), Some("local:mona"))
}

///|
test "Profile sources: a failing source gives no profile" {
  let computer : FakeComputer = {
    gh: Exited(code=1, stdout="", stderr="error connecting to api.github.com"),
    git: { "user.email": "mona@example.com" },
  }
  let profiles = computer.profiles(None)
  assert_eq(profiles.profiles.length(), 0)
  assert_eq(profiles.default, None)
  // gh with no login gives exit code 4.
  let no_login : FakeComputer = {
    gh: Exited(code=4, stdout="", stderr="not logged in"),
    git: {},
  }
  assert_eq(summary(no_login.profiles(Some("m"))), ["local:m m -"])
}

///|
test "Profile sources: a Git name with no email has the name as its identity" {
  let computer : FakeComputer = {
    gh: NotInstalled,
    git: { "user.name": "Mona" },
  }
  assert_eq(summary(computer.profiles(None)), ["git:Mona Mona -"])
}

///|
test "No secrets in profiles: a gh login without a token in the reply" {
  let computer : FakeComputer = {
    gh: Exited(code=0, stdout=gh_octocat, stderr=""),
    git: {},
  }
  let profiles = computer.profiles(None)
  let text = profiles.to_json().stringify()
  assert_true(text.contains("octocat"))
  assert_false(text.contains("gho_0123456789secret"))
  assert_false(text.contains("token"))
  assert_false(text.contains("keyring"))
  assert_false(text.contains("scopes"))
}

///|
test "Default profile: with no GitHub login the Git profile is the default" {
  let computer : FakeComputer = {
    gh: Exited(code=4, stdout="", stderr=""),
    git: { "user.name": "Mona Lisa", "user.email": "mona@example.com" },
  }
  let profiles = computer.profiles(Some("mona"))
  assert_eq(profiles.profiles.length(), 2)
  assert_eq(
    profiles.default.map(id => id.to_string()),
    Some("git:mona@example.com"),
  )
}

///|
test "the user of the operating system comes from USER, or USERNAME on Windows" {
  let env = [("USER", "mona"), ("Username", "Mona Lisa")]
  assert_eq(@core.local_user(Linux, env[:]), Some("mona"))
  assert_eq(@core.local_user(MacOs, env[:]), Some("mona"))
  assert_eq(@core.local_user(Windows, env[:]), Some("Mona Lisa"))
  assert_eq(@core.local_user(Linux, [("USER", " ")][:]), None)
  assert_eq(@core.local_user(Windows, [("USER", "mona")][:]), None)
}
