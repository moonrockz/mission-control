///|
/// Get the identifiers shown to the user. Keep them across a server restart.
fn Place::setup_workspace(self : Place) -> @app.WorkspaceRef raise {
  for run in self.runs.rev_iter() {
    let output = lines(run.stdout)
    guard output is [.., project, workspace] &&
      project.strip_prefix("Project · ") is Some(id) &&
      workspace.strip_prefix("Workspace · ") is Some(ws) else {
      continue
    }
    return {
      project: @app.ProjectId(id.to_owned()),
      workspace: @app.WorkspaceId(ws.to_owned()),
    }
  }
  fail("Setup did not return a project and workspace.")
}

///|
fn repository_setup_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given0("an isolated home for repository setup", () => {
    world.step(place => {
      let home = place.path("/home")
      place.make_folder("/home")
      for key in ["HOME", "USERPROFILE", "XDG_CONFIG_HOME", "GH_CONFIG_DIR"] {
        place.variables[key] = home
      }
      for
        key in [
          "GH_TOKEN", "GITHUB_TOKEN", "GH_ENTERPRISE_TOKEN", "GITHUB_ENTERPRISE_TOKEN",
        ] {
        place.variables[key] = ""
      }
      place.variables["GIT_CONFIG_NOSYSTEM"] = "1"
      place.variables["GIT_ATTR_NOSYSTEM"] = "1"
      place.variables["GIT_CONFIG_GLOBAL"] = place.path("/home/.gitconfig")
    })
  })
  setup.when1("a user confirms {string} with the last review", (line : String) => {
    world.step(place => {
      let output = lines(place.last().stdout)
      guard output.last() is Some(last) &&
        last.split_once("--confirm ") is Some((_, digest)) else {
        fail("No confirmation digest in the last review.")
      }
      ignore(place.run(line + " --confirm " + digest.to_owned()))
    })
  })
  setup.when0("a user reviews the returned project and workspace", () => {
    world.step(place => {
      let ws = place.setup_workspace()
      ignore(
        place.run(
          "mission-control setup --project \{ws.project.to_string()} --workspace \{ws.workspace.to_string()}",
        ),
      )
    })
  })
  setup.when1("a user confirms {string} for the returned project", (
    action : String,
  ) => {
    world.step(place => {
      let project = place.setup_workspace().project
      ignore(
        place.run(
          "mission-control setup \{action} \{project.to_string()} --interactive",
          stdin_text=Some("yes\n"),
        ),
      )
    })
  })
}
