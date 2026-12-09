///|
/// The `kb` section with one table `kb.extensions.<name>`.
fn es_section(name : String, fields : Map[String, Json]) -> Json {
  let tables : Map[String, Json] = Map::from_array([
    (name, Json::object(fields)),
  ])
  Json::object({ "extensions": Json::object(tables) })
}

///|
/// The decoded section, with the configuration file as the origin of each key.
fn es_decode(json : Json) -> (@packs.KbSettings, Array[@packs.SettingProblem]) {
  es_with_structure_problems(
    @packs.KbSettings::of_json(json, origin=_ => Some("mission-control.toml")),
    _ => Some("mission-control.toml"),
  )
}

///|
/// The settings and the problems of a reader, with the problems of the
/// structure plan of the settings after them, as the command reports them.
fn es_with_structure_problems(
  read : (@packs.KbSettings, Array[@packs.SettingProblem]),
  origin : (String) -> String?,
) -> (@packs.KbSettings, Array[@packs.SettingProblem]) {
  let (settings, problems) = read
  (settings, [..problems, ..settings.structure_problems(origin~)])
}

///|
fn es_keys(problems : Array[@packs.SettingProblem]) -> Array[String] {
  problems.map(problem => problem.key)
}

///|
/// The one problem of a reading. A test stops here, before its group of
/// checks, when the reading has no problem or more than one.
fn es_one_problem(
  problems : Array[@packs.SettingProblem],
) -> @packs.SettingProblem raise {
  guard problems is [problem] else {
    fail("the reading has \{problems.length()} problems, not one")
  }
  problem
}

///|
/// The one declaration of the settings. A test stops here, before its group
/// of checks, when the settings have no declaration or more than one.
fn es_one_extension(
  settings : @packs.KbSettings,
) -> @packs.ExtensionDeclaration raise {
  guard settings.extensions[:] is [declaration] else {
    fail(
      "the settings have \{settings.extensions.length()} declarations, not one",
    )
  }
  declaration
}

///|
test "Extension declarations: declaration with limits" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("extensions/team-notes.wasm"),
      "memory_mib": Json::number(128.0),
      "deadline_ms": Json::number(5000.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    s.expect(settings.extensions.length()).to_equal(1)
    let declaration = settings.extensions[0]
    s.expect(declaration.name.as_str()).to_equal("team-notes")
    s.expect(declaration.file.as_str()).to_equal("extensions/team-notes.wasm")
    s.expect(declaration.digest).to_equal(None)
    s.expect(declaration.limits.memory().mebibytes()).to_equal(128)
    s
    .expect(declaration.limits.instructions().instructions())
    .to_equal(4000000000L)
    s.expect(declaration.limits.deadline().milliseconds()).to_equal(5000)
    s.expect(declaration.limits.total().milliseconds()).to_equal(120000)
    s
    .expect(settings.origin_of("kb.extensions.team-notes.file"))
    .to_equal(
      Some(
        Setting(
          file="mission-control.toml",
          key="kb.extensions.team-notes.file",
        ),
      ),
    )
    s
    .expect(settings.origin_of("kb.extensions.team-notes.memory_mib"))
    .to_equal(
      Some(
        Setting(
          file="mission-control.toml",
          key="kb.extensions.team-notes.memory_mib",
        ),
      ),
    )
    s
    .expect(settings.origin_of("kb.extensions.team-notes.sha256"))
    .to_equal(None)
  })
}

///|
test "Extension declarations: each key of a declaration" {
  let digest = "9f2c".repeat(16)
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("/opt/ext/team-notes.wasm"),
      "sha256": Json::string(digest),
      "memory_mib": Json::string("1"),
      "instructions": Json::number(20000000000.0),
      "deadline_ms": Json::number(100.0),
      "total_ms": Json::number(3600000.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    let declaration = settings.extensions[0]
    s.expect(declaration.digest.map(d => d.as_str())).to_equal(Some(digest))
    s.expect(declaration.limits.memory().mebibytes()).to_equal(1)
    s
    .expect(declaration.limits.instructions().instructions())
    .to_equal(20000000000L)
    s.expect(declaration.limits.deadline().milliseconds()).to_equal(100)
    s.expect(declaration.limits.total().milliseconds()).to_equal(3600000)
  })
}

///|
test "Extension declarations: name that is not an extension name" {
  let (settings, problems) = es_decode(
    es_section("Team_Notes", { "file": Json::string("notes.wasm") }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.Team_Notes"])
    s.expect(problems[0].origin).to_equal(Some("mission-control.toml"))
  })
}

///|
test "Extension declarations: digest that is not a digest" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "sha256": Json::string("abc"),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.sha256"])
  })
}

///|
test "Extension declarations: limit outside its range" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "memory_mib": Json::number(4096.0),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s
    .expect(es_keys(problems))
    .to_equal(["kb.extensions.team-notes.memory_mib"])
    s
    .expect(problems[0].message)
    .to_equal(
      "`kb.extensions.team-notes.memory_mib` must be a whole number from 1 to 1024",
    )
  })
}

///|
test "Extension declarations: each limit refuses a number outside its range" {
  let cases : Array[(String, Json)] = [
    ("memory_mib", Json::number(0.0)),
    ("instructions", Json::number(999999.0)),
    ("instructions", Json::number(20000000001.0)),
    ("deadline_ms", Json::number(99.0)),
    ("deadline_ms", Json::number(300001.0)),
    ("total_ms", Json::number(999.0)),
    ("total_ms", Json::number(3600001.0)),
    ("memory_mib", Json::number(1.5)),
    ("memory_mib", Json::string("many")),
    ("deadline_ms", Json::number(-1.0)),
    ("instructions", Json::number(99999999999999999999.0)),
  ]
  @expect.expect_all(s => {
    for pair in cases {
      let (key, value) = pair
      let fields : Map[String, Json] = Map::from_array([
        ("file", Json::string("notes.wasm")),
        (key, value),
      ])
      let (settings, problems) = es_decode(es_section("team-notes", fields))
      s.expect(settings.extensions.length()).to_equal(0)
      s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.\{key}"])
    }
  })
}

///|
test "Extension declarations: unknown key in a declaration" {
  let (settings, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("notes.wasm"),
      "network": Json::string("allow"),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.network"])
  })
}

///|
test "Extension declarations: declaration without a file" {
  let (settings, problems) = es_decode(
    es_section("team-notes", { "memory_mib": Json::number(128.0) }),
  )
  let (empty, empty_problems) = es_decode(
    es_section("team-notes", { "file": Json::string("") }),
  )
  let (wrong, wrong_problems) = es_decode(
    Json::object({
      "extensions": Json::object({ "team-notes": Json::string("notes.wasm") }),
    }),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.file"])
    s.expect(empty.extensions.length()).to_equal(0)
    s
    .expect(es_keys(empty_problems))
    .to_equal(["kb.extensions.team-notes.file"])
    s.expect(wrong.extensions.length()).to_equal(0)
    s.expect(es_keys(wrong_problems)).to_equal(["kb.extensions.team-notes"])
  })
}

///|
test "Extension declarations: a wrong declaration does not remove a valid one" {
  let (settings, problems) = es_decode(
    Json::object({
      "use": Json::array([Json::string("openspec")]),
      "extensions": Json::object({
        "team-score": Json::object({ "file": Json::string("score.wasm") }),
        "team-notes": Json::object({
          "file": Json::string("notes.wasm"),
          "sha256": Json::string("abc"),
        }),
        "team-facts": Json::object({ "file": Json::string("facts.wasm") }),
      }),
    }),
  )
  @expect.expect_all(s => {
    s
    .expect(settings.extensions.map(d => d.name.as_str()))
    .to_equal(["team-facts", "team-score"])
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.sha256"])
    s.expect(settings.uses.length()).to_equal(1)
    s.expect(settings.is_empty()).to_equal(false)
  })
}

///|
test "Knowledge settings: extensions key is a known key" {
  let (_, problems) = es_decode(
    es_section("team-notes", {
      "file": Json::string("extensions/team-notes.wasm"),
    }),
  )
  assert_eq(problems, [])
}

///|
test "Places that cannot declare an extension: key in a bundle" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "team-x/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  extensions:\n    team-notes:\n      file: notes.wasm\n---\n",
      ),
    ]),
  )
  let bundle = knowledge.bundles()[0]
  let (settings, problems) = @packs.KbSettings::of_bundle(bundle)
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["x-mission-control.extensions"])
    s.expect(settings.is_empty()).to_equal(true)
  })
}

///|
test "Extension declarations: file with the separator of Windows" {
  // A file that writes `\` names the same module in each program and on each system.
  @expect.expect(@packs.ExtensionFile("ext\\team\\a.wasm").as_str()).to_equal(
    "ext/team/a.wasm",
  )
  @expect.expect(@packs.ExtensionFile("ext\\a.wasm")).to_equal(
    @packs.ExtensionFile("ext/a.wasm"),
  )
  @expect.expect(@packs.ExtensionFile("ext\\a.wasm").is_absolute()).to_equal(
    false,
  )
  @expect.expect(
    @packs.ExtensionFile("\\\\server\\share\\a.wasm").is_absolute(),
  ).to_equal(true)
  @expect.expect(@packs.ExtensionFile("c:\\ext\\a.wasm").is_absolute()).to_equal(
    true,
  )
}

///|
/// The structure table of a declaration.
fn es_structure(media_type : String, file_extensions : Array[String]) -> Json {
  Json::object({
    "media_type": Json::string(media_type),
    "file_extensions": Json::array(
      file_extensions.map(text => Json::string(text)),
    ),
  })
}

///|
/// The declaration of `team-notes` with a structure table.
fn es_with_structure(structure : Json) -> Json {
  es_section("team-notes", {
    "file": Json::string("extensions/team-notes.wasm"),
    "structure": structure,
  })
}

///|
test "Structure declaration of an extension: valid structure declaration" {
  let (settings, problems) = es_decode(
    es_with_structure(es_structure("text/x-team-notes", ["tnote"])),
  )
  guard es_one_extension(settings).structure is Some(structure) else {
    fail("the declaration has no structure declaration")
  }
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    s.expect(structure.name.as_str()).to_equal("team-notes")
    s.expect(structure.media_type.as_str()).to_equal("text/x-team-notes")
    s.expect(structure.file_extensions.map(e => e.as_str())).to_equal(["tnote"])
    s
    .expect(settings.origin_of("kb.extensions.team-notes.structure"))
    .to_equal(
      Some(
        Setting(
          file="mission-control.toml",
          key="kb.extensions.team-notes.structure",
        ),
      ),
    )
  })
}

///|
test "Structure declaration of an extension: file extensions are in ASCII lower case, each one time" {
  let (settings, problems) = es_decode(
    es_with_structure(
      es_structure("Text/X-Team-Notes", ["TNote", "tnote", "tn2"]),
    ),
  )
  guard es_one_extension(settings).structure is Some(structure) else {
    fail("the declaration has no structure declaration")
  }
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    s.expect(structure.media_type.as_str()).to_equal("text/x-team-notes")
    s
    .expect(structure.file_extensions.map(e => e.as_str()))
    .to_equal(["tnote", "tn2"])
  })
}

///|
test "Structure declaration of an extension: declaration without the key structure" {
  let (settings, problems) = es_decode(
    es_section("team-notes", { "file": Json::string("notes.wasm") }),
  )
  let declaration = es_one_extension(settings)
  @expect.expect_all(s => {
    s.expect(problems).to_equal([])
    s.expect(declaration.structure).to_equal(None)
  })
}

///|
test "Structure declaration of an extension: file extension with a dot" {
  let (settings, problems) = es_decode(
    es_with_structure(es_structure("text/x-team-notes", [".tnote"])),
  )
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s
    .expect(problem.key)
    .to_equal("kb.extensions.team-notes.structure.file_extensions")
    s.expect(problem.origin).to_equal(Some("mission-control.toml"))
  })
}

///|
test "Structure declaration of an extension: empty list of file extensions" {
  let (settings, problems) = es_decode(
    es_with_structure(es_structure("text/x-team-notes", [])),
  )
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s
    .expect(es_keys(problems))
    .to_equal(["kb.extensions.team-notes.structure.file_extensions"])
  })
}

///|
test "Structure declaration of an extension: each wrong key and value" {
  let cases : Array[(Json, String)] = [
    (
      Json::object({ "file_extensions": Json::array([Json::string("tnote")]) }),
      "kb.extensions.team-notes.structure.media_type",
    ),
    (
      Json::object({ "media_type": Json::string("text/x-team-notes") }),
      "kb.extensions.team-notes.structure.file_extensions",
    ),
    (
      es_structure("team-notes", ["tnote"]),
      "kb.extensions.team-notes.structure.media_type",
    ),
    (
      Json::object({
        "media_type": Json::number(1.0),
        "file_extensions": Json::array([Json::string("tnote")]),
      }),
      "kb.extensions.team-notes.structure.media_type",
    ),
    (
      Json::object({
        "media_type": Json::string("text/x-team-notes"),
        "file_extensions": Json::string("tnote"),
      }),
      "kb.extensions.team-notes.structure.file_extensions",
    ),
    (
      es_structure("text/x-team-notes", ["tnote", "t note"]),
      "kb.extensions.team-notes.structure.file_extensions",
    ),
    (
      es_structure("text/x-team-notes", ["tnote", ""]),
      "kb.extensions.team-notes.structure.file_extensions",
    ),
    (
      Json::object({
        "media_type": Json::string("text/x-team-notes"),
        "file_extensions": Json::array([Json::string("tnote")]),
        "kind": Json::string("notes"),
      }),
      "kb.extensions.team-notes.structure.kind",
    ),
    (Json::string("tnote"), "kb.extensions.team-notes.structure"),
  ]
  for pair in cases {
    let (settings, problems) = es_decode(es_with_structure(pair.0))
    let problem = es_one_problem(problems)
    @expect.expect_all(s => {
      // Half of a declaration does not load: a wrong structure key removes
      // the declaration of the extension.
      s.expect(settings.extensions.length()).to_equal(0)
      s.expect(problem.key).to_equal(pair.1)
      s.expect(problem.origin).to_equal(Some("mission-control.toml"))
    })
  }
}

///|
test "Structure declaration of an extension: structure key in a bundle" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "team-x/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  extensions:\n    team-notes:\n      file: notes.wasm\n      structure:\n        media_type: text/x-team-notes\n        file_extensions: [tnote]\n---\n",
      ),
    ]),
  )
  let bundle = knowledge.bundles()[0]
  let (settings, problems) = @packs.KbSettings::of_bundle(bundle)
  @expect.expect_all(s => {
    s.expect(settings.extensions.length()).to_equal(0)
    s.expect(es_keys(problems)).to_equal(["x-mission-control.extensions"])
  })
}

///|
/// Decodes a section in which the file `other` has each key below
/// `kb.extensions.<name>.structure` of the names in `elsewhere`, and the
/// project file has each other key.
fn es_decode_places(
  json : Json,
  elsewhere : Array[String],
  other : String,
) -> (@packs.KbSettings, Array[@packs.SettingProblem]) {
  let is_elsewhere = (key : String) => {
    elsewhere
    .iter()
    .any(name => key.has_prefix("kb.extensions.\{name}.structure"))
  }
  let origin = (key : String) => {
    if is_elsewhere(key) {
      Some(other)
    } else {
      Some("mission-control.toml")
    }
  }
  es_with_structure_problems(
    @packs.KbSettings::of_json(json, origin~, structure_place=key => {
      if is_elsewhere(key) {
        NotInProjectFile(Some(other))
      } else {
        InProjectFile
      }
    }),
    origin,
  )
}

///|
test "Files that can make an extension a structure provider: structure key in the user file" {
  let user_file = "/home/ana/.config/mission-control/mission-control.toml"
  let (settings, problems) = es_decode_places(
    es_section("team-notes", {
      "file": Json::string("/opt/ext/team-notes.wasm"),
      "structure": es_structure("text/x-team-notes", ["tnote"]),
    }),
    ["team-notes"],
    user_file,
  )
  let declaration = es_one_extension(settings)
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    // The extension stays declared, and it is the structure provider of no
    // media type.
    s.expect(declaration.structure).to_equal(None)
    s.expect(problem.key).to_equal("kb.extensions.team-notes.structure")
    s.expect(problem.origin).to_equal(Some(user_file))
    s.expect(problem.message.contains("only in a project file")).to_equal(true)
  })
}

///|
test "Files that can make an extension a structure provider: structure key in the local override file" {
  let (settings, problems) = es_decode_places(
    es_with_structure(es_structure("text/x-team-notes", ["tnote"])),
    ["team-notes"],
    "mission-control.local.toml",
  )
  let declaration = es_one_extension(settings)
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    s.expect(declaration.file.as_str()).to_equal("extensions/team-notes.wasm")
    s.expect(declaration.structure).to_equal(None)
    s.expect(problem.key).to_equal("kb.extensions.team-notes.structure")
    s.expect(problem.origin).to_equal(Some("mission-control.local.toml"))
  })
}

///|
test "Files that can make an extension a structure provider: a wrong structure key outside a project file removes no declaration" {
  // The key has no effect there, so the command does not read its value.
  let (settings, problems) = es_decode_places(
    es_with_structure(es_structure("not a media type", [".tnote"])),
    ["team-notes"],
    "mission-control.local.toml",
  )
  let declaration = es_one_extension(settings)
  @expect.expect_all(s => {
    s.expect(declaration.structure).to_equal(None)
    s.expect(es_keys(problems)).to_equal(["kb.extensions.team-notes.structure"])
  })
}

///|
test "Files that can make an extension a structure provider: the key of one extension does not change another" {
  let tables : Map[String, Json] = Map::from_array([
    (
      "alpha-notes",
      Json::object({
        "file": Json::string("/opt/ext/alpha.wasm"),
        "structure": es_structure("text/x-alpha", ["tnote"]),
      }),
    ),
    (
      "team-notes",
      Json::object({
        "file": Json::string("extensions/team-notes.wasm"),
        "structure": es_structure("text/x-team-notes", ["tnote"]),
      }),
    ),
  ])
  let (settings, problems) = es_decode_places(
    Json::object({ "extensions": Json::object(tables) }),
    ["alpha-notes"],
    "/home/ana/.config/mission-control/mission-control.toml",
  )
  @expect.expect_all(s => {
    s
    .expect(es_keys(problems))
    .to_equal(["kb.extensions.alpha-notes.structure"])
    s
    .expect(
      settings.extensions.map(d => (d.name.as_str(), d.structure is Some(_))),
    )
    .to_equal([("alpha-notes", false), ("team-notes", true)])
  })
}

///|
/// The `kb` section with the declarations of `alpha-notes` and `team-notes`,
/// each with a structure table.
fn es_two_structures(alpha : Json, team : Json) -> Json {
  let tables : Map[String, Json] = Map::from_array([
    (
      "team-notes",
      Json::object({
        "file": Json::string("extensions/team-notes.wasm"),
        "structure": team,
      }),
    ),
    (
      "alpha-notes",
      Json::object({
        "file": Json::string("extensions/alpha-notes.wasm"),
        "structure": alpha,
      }),
    ),
  ])
  Json::object({ "extensions": Json::object(tables) })
}

///|
/// The extension that the structure plan of the settings gives for a path.
fn es_provider_of(settings : @packs.KbSettings, path : String) -> String? {
  let path = @resource.WorkspacePath(path) catch {
    _ => abort("valid test path")
  }
  @packs.structure_plan(settings.extensions[:])
  .extension_for(path)
  .map(name => name.as_str())
}

///|
test "Structure declaration that names a taken media type or file extension: extension that asks for Markdown files" {
  let (by_type, type_problems) = es_decode(
    es_with_structure(es_structure("Text/Markdown", ["tnote"])),
  )
  let (by_extension, extension_problems) = es_decode(
    es_with_structure(es_structure("text/x-team-notes", ["tnote", "MD"])),
  )
  let type_problem = es_one_problem(type_problems)
  let extension_problem = es_one_problem(extension_problems)
  @expect.expect_all(s => {
    s
    .expect(type_problem.key)
    .to_equal("kb.extensions.team-notes.structure.media_type")
    s
    .expect(type_problem.message)
    .to_equal(
      "`kb.extensions.team-notes.structure.media_type`: the extension `team-notes` is not a structure provider: the Markdown provider has the media type `text/markdown`",
    )
    s.expect(type_problem.origin).to_equal(Some("mission-control.toml"))
    s
    .expect(extension_problem.key)
    .to_equal("kb.extensions.team-notes.structure.file_extensions")
    s
    .expect(extension_problem.message)
    .to_equal(
      "`kb.extensions.team-notes.structure.file_extensions`: the extension `team-notes` is not a structure provider: the Markdown provider has the file extension `md`",
    )
    for settings in [by_type, by_extension] {
      // The extension stays declared, and it is the provider of no file.
      s
      .expect(settings.extensions.map(d => d.name.as_str()))
      .to_equal(["team-notes"])
      s.expect(es_provider_of(settings, "releases/1.4.tnote")).to_equal(None)
      s.expect(es_provider_of(settings, "docs/guide.md")).to_equal(None)
      // Each Markdown file keeps the Markdown provider.
      let registry = @packs.structure_plan(settings.extensions[:]).registry(
        @extension.ExtensionSet::empty(),
      )
      s
      .expect(
        registry
        .provider_for_path("docs/guide.md")
        .map(provider => provider.media_type().as_str()),
      )
      .to_equal(Some("text/markdown"))
    }
  })
}

///|
test "Structure declaration that names a taken media type or file extension: two extensions for one file extension" {
  let (settings, problems) = es_decode(
    es_two_structures(
      es_structure("text/x-alpha-notes", ["tnote"]),
      es_structure("text/x-team-notes", ["TNOTE"]),
    ),
  )
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    s
    .expect(problem.key)
    .to_equal("kb.extensions.team-notes.structure.file_extensions")
    s
    .expect(problem.message)
    .to_equal(
      "`kb.extensions.team-notes.structure.file_extensions`: the extension `team-notes` is not a structure provider: the extension `alpha-notes` has the file extension `tnote`",
    )
    s.expect(settings.extensions.length()).to_equal(2)
    s
    .expect(es_provider_of(settings, "releases/1.4.tnote"))
    .to_equal(Some("alpha-notes"))
  })
}

///|
test "Structure declaration that names a taken media type or file extension: two extensions for one media type" {
  let (settings, problems) = es_decode(
    es_two_structures(
      es_structure("text/x-team-notes", ["anote"]),
      es_structure("text/x-team-notes", ["tnote"]),
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(es_keys(problems))
    .to_equal(["kb.extensions.team-notes.structure.media_type"])
    s
    .expect(es_provider_of(settings, "notes/a.anote"))
    .to_equal(Some("alpha-notes"))
    s.expect(es_provider_of(settings, "releases/1.4.tnote")).to_equal(None)
  })
}

///|
test "Structure declaration that names a taken media type or file extension: earlier name in the user file" {
  let user_file = "/home/ana/.config/mission-control/mission-control.toml"
  let (settings, problems) = es_decode_places(
    es_two_structures(
      es_structure("text/x-alpha-notes", ["tnote"]),
      es_structure("text/x-team-notes", ["tnote"]),
    ),
    ["alpha-notes"],
    user_file,
  )
  // One finding, for the key of the user file. No finding says that `tnote`
  // is taken.
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    s.expect(problem.key).to_equal("kb.extensions.alpha-notes.structure")
    s.expect(problem.origin).to_equal(Some(user_file))
    s
    .expect(es_provider_of(settings, "releases/1.4.tnote"))
    .to_equal(Some("team-notes"))
  })
}

///|
test "Structure key of a declaration with its file outside the project: structure key in a project file and the key file in the user file" {
  let user_file = "/home/ana/.config/mission-control/mission-control.toml"
  let (settings, problems) = @packs.KbSettings::of_json(
    es_with_structure(es_structure("text/x-team-notes", ["tnote"])),
    origin=_ => Some("mission-control.toml"),
    structure_place=_ => FileNotInProjectFile(Some(user_file)),
  )
  let declaration = es_one_extension(settings)
  let problem = es_one_problem(problems)
  @expect.expect_all(s => {
    // The server has no declaration of the extension, so the command gives
    // it no file extension. The finding names the file of the key `file`.
    s.expect(declaration.structure).to_equal(None)
    s.expect(problem.key).to_equal("kb.extensions.team-notes.structure")
    s.expect(problem.origin).to_equal(Some(user_file))
    s
    .expect(problem.message)
    .to_equal(
      "`kb.extensions.team-notes.structure` has an effect only when a file of the project has the key `file` of the same declaration, so the extension is not a structure provider",
    )
  })
}
