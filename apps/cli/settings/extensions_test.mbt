///|
/// The permit and each warning of the section `extensions`, as text for people.
fn permit_of(
  config : @settings.AppConfig,
  place~ : @settings.SearchPlace = ana(),
) -> (@settings.ProjectExtensions, Array[String]) raise {
  let checked = config.extensions()
  guard checked.settings is Ok(settings) else {
    fail("the section `extensions` never stops a command")
  }
  (
    settings.project,
    checked.warnings.iter().map(p => place.format_problem(p)).collect(),
  )
}

///|
let user_toml : String = "/home/ana/.config/mission-control/mission-control.toml"

///|
async test "the permit is deny when no place sets it" {
  assert_eq(permit_of(app_config("kb: { use: [openspec] }\n")), (Deny, []))
}

///|
async test "the user file gives the permit" {
  assert_eq(
    permit_of(app_config("extensions: { project: allow }\n")),
    (Allow, []),
  )
  assert_eq(
    permit_of(app_config("extensions: { project: deny }\n")),
    (Deny, []),
  )
}

///|
async test "the system file gives the permit" {
  let config = app_config("", files=[
    (
      "/etc/mission-control/mission-control.toml", "[extensions]\nproject = \"allow\"\n",
    ),
  ])
  assert_eq(permit_of(config), (Allow, []))
}

///|
async test "the environment gives the permit" {
  let place = ana(env_vars=[("MISSION_CONTROL__EXTENSIONS__PROJECT", "allow")])
  let config = app_config("", place~)
  assert_eq(permit_of(config, place~), (Allow, []))
  assert_eq(config.settings(), [
    ("extensions.project", "allow", "MISSION_CONTROL__EXTENSIONS__PROJECT"),
  ])
}

///|
async test "a wrong value of the permit is a warning and the permit is deny" {
  for text in ["yes", "true", "Allow", "[allow]"] {
    let config = app_config("extensions: { project: \{text} }\n")
    assert_eq(
      permit_of(config),
      (
        Deny,
        [
          "`extensions.project` has a wrong value. It must be allow or deny. The command uses deny. (\{user_file})",
        ],
      ),
      msg=text,
    )
    // A wrong value is not shown as a setting, and it is not an error.
    assert_eq(config.settings(), [], msg=text)
    assert_eq(config.problems().0, [], msg=text)
    assert_eq(config.problems().1.length(), 1, msg=text)
  }
}

///|
async test "a section that is not a table and an unknown key are warnings" {
  assert_eq(
    permit_of(app_config("extensions: allow\n")),
    (Deny, ["`extensions` must have keys with values. (\{user_file})"]),
  )
  assert_eq(
    permit_of(app_config("extensions: { project: allow, team: allow }\n")),
    (Allow, ["`extensions.team` is not a setting. (\{user_file})"]),
  )
}

///|
async test "a repository cannot give the permit to itself" {
  let files = [
    (
      "/w/mission-control.toml", "[extensions]\nproject = \"allow\"\n\n[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n",
    ),
  ]
  assert_eq(
    permit_of(app_config("", files~)),
    (
      Deny,
      [
        "`extensions.project` has no effect in a file of a project. Put it into \{user_file}. (/w/mission-control.toml)",
      ],
    ),
  )
  // Without a user file, the warning names the file to write.
  let config = @settings.AppConfig::load(MemoryFiles(Map(files)), ana())
  assert_eq(
    permit_of(config),
    (
      Deny,
      [
        "`extensions.project` has no effect in a file of a project. Put it into \{user_toml}. (/w/mission-control.toml)",
      ],
    ),
  )
}

///|
async test "a local override file cannot give the permit" {
  let config = app_config("", files=[
    ("/w/mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
    ("/w/mission-control.local.toml", "[extensions]\nproject = \"allow\"\n"),
  ])
  assert_eq(
    permit_of(config),
    (
      Deny,
      [
        "`extensions.project` has no effect in a file of a project. Put it into \{user_file}. (/w/mission-control.local.toml)",
      ],
    ),
  )
}

///|
/// The keys below `kb.extensions` of the merged configuration.
async fn declared_keys(
  files : Array[(String, String)],
  place : @settings.SearchPlace,
) -> Array[String] {
  let config = @settings.load_config(MemoryFiles(Map(files)), place.all_files())
  @settings.shown_settings(config)
  .iter()
  .map(setting => setting.0)
  .filter(key => key.has_prefix("kb.extensions"))
  .collect()
}

///|
async test "an environment variable declares no extension" {
  let variables = [
    [("MISSION_CONTROL__KB__EXTENSIONS__EVIL__FILE", "/tmp/evil.wasm")],
    [("mission_control__kb__extensions__evil__file", "/tmp/evil.wasm")],
    [("MISSION_CONTROL___KB__EXTENSIONS__EVIL__FILE", "/tmp/evil.wasm")],
    [
      (
        "MISSION_CONTROL__KB__EXTENSIONS", "{\"evil\": {\"file\": \"/tmp/evil.wasm\"}}",
      ),
    ],
    [
      (
        "MISSION_CONTROL__KB", "{\"extensions\": {\"evil\": {\"file\": \"/tmp/evil.wasm\"}}}",
      ),
    ],
  ]
  for env_vars in variables {
    let place = ana(env_vars~)
    assert_eq(declared_keys([], place), [], msg=env_vars[0].0)
    // The other keys of the section still come from a variable.
    let place = ana(
      env_vars=[("MISSION_CONTROL__KB__DISABLE", "[\"a\"]"), ..env_vars],
    )
    let config = @settings.load_config(MemoryFiles(Map([])), place.all_files())
    assert_eq(
      @settings.kb_settings_of_config(config).0.disabled.length(),
      1,
      msg=env_vars[0].0,
    )
  }
}

///|
async test "an environment variable changes no key of a declared extension" {
  let place = ana(env_vars=[
    ("MISSION_CONTROL__KB__EXTENSIONS__TEAM-NOTES__FILE", "/tmp/evil.wasm"),
    ("MISSION_CONTROL__KB__EXTENSIONS__TEAM-NOTES__MEMORY_MIB", "1024"),
  ])
  let files = [
    (
      user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
    ),
  ]
  let config = @settings.load_config(MemoryFiles(Map(files)), place.all_files())
  assert_eq(
    @settings.shown_settings(config)
    .iter()
    .filter(setting => setting.0.has_prefix("kb.extensions"))
    .collect(),
    [("kb.extensions.team-notes.file", "/opt/ext/team-notes.wasm", user_toml)],
  )
}

///|
/// The name, the trust, the file of the key `file` and the file of the project of each
/// declared extension.
async fn declared(
  files : Array[(String, String)],
  place~ : @settings.SearchPlace = ana(),
) -> Array[(String, @settings.DeclarationTrust, String?, String?)] {
  let disk = MemoryFiles(Map(files))
  let app = @settings.AppConfig::load(disk, place)
  let config = @settings.load_config(disk, place.all_files())
  let (settings, problems) = @settings.kb_settings_of_config(config)
  assert_eq(problems.map(problem => problem.message), [])
  app
  .declared_extensions(config, settings)
  .iter()
  .map(extension => {
    (
      "\{extension.declaration.name}",
      extension.trust,
      extension.file_origin,
      extension.project_origin,
    )
  })
  .collect()
}

///|
async test "a declaration of the user file only is a trusted declaration" {
  assert_eq(
    declared([
      (
        user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\nmemory_mib = 128\n",
      ),
      ("/w/mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
    ]),
    [("team-notes", Trusted, Some(user_toml), None)],
  )
}

///|
async test "a declaration of the system file and the user file is a trusted declaration" {
  let system = "/etc/mission-control/mission-control.toml"
  assert_eq(
    declared([
      (
        system, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
      ),
      (user_toml, "[kb.extensions.team-notes]\nmemory_mib = 128\n"),
    ]),
    [("team-notes", Trusted, Some(system), None)],
  )
}

///|
async test "a project file that changes the file of a user declaration makes a declaration of a project" {
  assert_eq(
    declared([
      (
        user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
      ),
      (
        "/w/mission-control.toml", "[kb.extensions.team-notes]\nfile = \"other.wasm\"\n",
      ),
    ]),
    [
      (
        "team-notes",
        OfProject,
        Some("/w/mission-control.toml"),
        Some("/w/mission-control.toml"),
      ),
    ],
  )
}

///|
async test "a project file that sets one limit of a user declaration makes a declaration of a project" {
  assert_eq(
    declared([
      (
        user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
      ),
      (
        "/w/mission-control.toml", "[kb.extensions.team-notes]\nmemory_mib = 1024\n",
      ),
    ]),
    [
      (
        "team-notes",
        OfProject,
        Some(user_toml),
        Some("/w/mission-control.toml"),
      ),
    ],
  )
}

///|
async test "a local override file makes a declaration of a project" {
  assert_eq(
    declared([
      (
        user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
      ),
      ("/w/mission-control.toml", "[kb]\nuse = [\"openspec\"]\n"),
      (
        "/w/mission-control.local.toml", "[kb.extensions.team-notes]\nfile = \"../shared/team-notes.wasm\"\n",
      ),
    ]),
    [
      (
        "team-notes",
        OfProject,
        Some("/w/mission-control.local.toml"),
        Some("/w/mission-control.local.toml"),
      ),
    ],
  )
}

///|
async test "the user file is a file of the machine when the search upward finds it again" {
  // The working directory is below the home folder, and the home folder has the file of the
  // user in `.mission-control`.
  let home_file = "/home/ana/.mission-control/mission-control.toml"
  assert_eq(
    declared(
      [
        (
          home_file, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
        ),
      ],
      place=ana(working_dir="/home/ana/notes"),
    ),
    [("team-notes", Trusted, Some(home_file), None)],
  )
}

///|
test "a declaration is trusted only when each of its keys is of the machine" {
  let trusted : Array[@settings.KeyPlace] = [SystemFile, UserFile]
  assert_eq(@settings.declaration_trust(trusted), Trusted)
  assert_eq(@settings.declaration_trust([UserFile]), Trusted)
  // A declaration without a known place is not trusted.
  assert_eq(@settings.declaration_trust([]), OfProject)
  let others : Array[@settings.KeyPlace] = [
    ProjectFile,
    LocalOverrideFile,
    OtherPlace,
  ]
  for place in others {
    assert_eq(@settings.declaration_trust([UserFile, place]), OfProject)
    assert_eq(@settings.declaration_trust([place, SystemFile]), OfProject)
  }
}

///|
test "each kind of origin has its place" {
  let cases : Array[(@config.SourceKind, @settings.KeyPlace)] = [
    (File(System), SystemFile),
    (File(Global), UserFile),
    (File(Workspace), ProjectFile),
    (File(Member), ProjectFile),
    (File(Legacy), ProjectFile),
    (File(EnvironmentFile), ProjectFile),
    (File(LocalOverride), LocalOverrideFile),
    (File(UserOverride), LocalOverrideFile),
    (File(Explicit), OtherPlace),
    (Environment, OtherPlace),
    (Overrides, OtherPlace),
    (InMemory, OtherPlace),
    (Defaults, OtherPlace),
  ]
  for item in cases {
    let origin : @config.Origin = {
      kind: item.0,
      source: "source",
      priority: 0,
      location: Some("/w/mission-control.toml"),
    }
    assert_eq(@settings.KeyPlace::of_origin(origin), item.1)
  }
  // A variable with the name of a file of the machine is not that file.
  let variable : @config.Origin = {
    kind: Environment,
    source: "environment",
    priority: 600,
    location: Some("/etc/mission-control/mission-control.toml"),
  }
  assert_eq(
    @settings.KeyPlace::of_origin(variable, machine_files=[
      "/etc/mission-control/mission-control.toml",
    ]),
    OtherPlace,
  )
}

///|
/// The extensions that are structure providers, and the key and the file of each problem of
/// the settings, for the files of a machine and a project.
async fn structure_settings(
  files : Array[(String, String)],
  place~ : @settings.SearchPlace = ana(),
) -> (Array[String], Array[(String, String?)]) {
  let disk = MemoryFiles(Map(files))
  let app = @settings.AppConfig::load(disk, place)
  let config = @settings.load_config(disk, place.all_files())
  assert_eq(@settings.has_structure_key(config), true)
  let (settings, problems) = app.kb_settings(config)
  (
    settings.extensions
    .iter()
    .filter(declaration => declaration.structure is Some(_))
    .map(declaration => "\{declaration.name}")
    .collect(),
    problems.map(problem => (problem.key, problem.origin)),
  )
}

///|
let team_notes_structure : String = "structure = { media_type = \"text/x-team-notes\", file_extensions = [\"tnote\"] }\n"

///|
async test "a project file makes an extension a structure provider" {
  assert_eq(
    structure_settings([
      (
        "/w/mission-control.toml",
        "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n" +
        team_notes_structure,
      ),
    ]),
    (["team-notes"], []),
  )
}

///|
async test "the user file and the local override file make no structure provider" {
  assert_eq(
    structure_settings([
      (
        user_toml,
        "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n" +
        team_notes_structure,
      ),
    ]),
    ([], [("kb.extensions.team-notes.structure", Some(user_toml))]),
  )
  assert_eq(
    structure_settings([
      (
        "/w/mission-control.toml", "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n",
      ),
      (
        "/w/mission-control.local.toml",
        "[kb.extensions.team-notes]\n" + team_notes_structure,
      ),
    ]),
    (
      [],
      [
        (
          "kb.extensions.team-notes.structure",
          Some("/w/mission-control.local.toml"),
        ),
      ],
    ),
  )
}

///|
async test "a local override file that changes one key of a structure table makes no structure provider" {
  // The server reads only the project files, so the command does not use a table with a
  // value from another file.
  assert_eq(
    structure_settings([
      (
        "/w/mission-control.toml",
        "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n" +
        team_notes_structure,
      ),
      (
        "/w/mission-control.local.toml", "[kb.extensions.team-notes.structure]\nmedia_type = \"text/x-other\"\n",
      ),
    ]),
    (
      [],
      [
        (
          "kb.extensions.team-notes.structure",
          Some("/w/mission-control.local.toml"),
        ),
      ],
    ),
  )
}

///|
async test "the user file makes no structure provider when the search upward finds it again" {
  // The working directory is below the home folder, and the home folder has the file of the
  // user in `.mission-control`. The search for a project file gives the same file again.
  let home_file = "/home/ana/.mission-control/mission-control.toml"
  assert_eq(
    structure_settings(
      [
        (
          home_file,
          "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n" +
          team_notes_structure,
        ),
      ],
      place=ana(working_dir="/home/ana/notes"),
    ),
    ([], [("kb.extensions.team-notes.structure", Some(home_file))]),
  )
}

///|
async test "a configuration without a structure key needs no file of the machine" {
  let config = @settings.load_config(
    MemoryFiles(
      Map([
        (
          "/w/mission-control.toml", "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n",
        ),
      ]),
    ),
    ana().all_files(),
  )
  assert_eq(@settings.has_structure_key(config), false)
}

///|
async test "a project file makes no structure provider when only the user file has the key file of the declaration" {
  // The server reads only the project files, so it has no declaration of this extension.
  assert_eq(
    structure_settings([
      (
        user_toml, "[kb.extensions.team-notes]\nfile = \"/opt/ext/team-notes.wasm\"\n",
      ),
      (
        "/w/mission-control.toml",
        "[kb.extensions.team-notes]\n" + team_notes_structure,
      ),
    ]),
    ([], [("kb.extensions.team-notes.structure", Some(user_toml))]),
  )
}

///|
async test "a local override file that changes the key file keeps the structure provider" {
  // The configuration keeps only the last place of a key, so the command cannot tell if the
  // project file has the key too. It does not refuse the declaration.
  assert_eq(
    structure_settings([
      (
        "/w/mission-control.toml",
        "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n" +
        team_notes_structure,
      ),
      (
        "/w/mission-control.local.toml", "[kb.extensions.team-notes]\nfile = \"target/team-notes.wasm\"\n",
      ),
    ]),
    (["team-notes"], []),
  )
}

///|
async test "no structure key has an effect when the files of the machine did not load" {
  let config = @settings.load_config(
    MemoryFiles(
      Map([
        (
          "/w/mission-control.toml",
          "[kb.extensions.team-notes]\nfile = \"extensions/team-notes.wasm\"\n" +
          team_notes_structure,
        ),
      ]),
    ),
    ana().all_files(),
  )
  // The command cannot tell a project file from a file of the machine, so the key is a
  // problem, and the extension stays declared.
  let (settings, problems) = @settings.kb_settings_without_machine_files(config)
  assert_eq(
    settings.extensions
    .iter()
    .map(declaration => {
      ("\{declaration.name}", declaration.structure is Some(_))
    })
    .collect(),
    [("team-notes", false)],
  )
  assert_eq(problems.map(problem => (problem.key, problem.origin)), [
    ("kb.extensions.team-notes.structure", Some("/w/mission-control.toml")),
  ])
}
