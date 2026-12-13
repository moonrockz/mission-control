///|
/// Loads until done, answering each request from `disk`, a map from file path
/// to text. A directory exists when a file path in `disk` is below it.
fn load_from(
  builder : @config.ConfigBuilder,
  disk : Map[String, String],
  tree~ : @config.FileTree = @config.FileTree::new(),
) -> @config.Config raise {
  match @config.load(builder, tree) {
    Done(config) => config
    Need(requests) => {
      let tree = requests.fold(init=tree, (tree, request) => {
        match request {
          ReadFile(path) =>
            match disk.get(path.to_string()) {
              Some(text) => tree.with_file(path, text)
              None => tree.with_missing(path)
            }
          ListDir(dir) => {
            let entries : Array[@config.DirEntry] = []
            let prefix = if dir.to_string() == "/" {
              "/"
            } else {
              dir.to_string() + "/"
            }
            for text, _ in disk {
              guard text.has_prefix(prefix) else { continue }
              let rest = text[prefix.length():].to_owned()
              let entry : @config.DirEntry = match rest.find("/") {
                Some(at) => { name: rest[:at].to_owned(), kind: Directory, }
                None => { name: rest, kind: File, }
              }
              if !entries.contains(entry) {
                entries.push(entry)
              }
            }
            tree.with_listing(dir, entries)
          }
        }
      })
      load_from(builder, disk, tree~)
    }
  }
}

///|
fn linux(
  working_dir : String,
  env_vars~ : Map[String, String] = Map([]),
) -> @settings.SearchPlace raise {
  @settings.SearchPlace(env_vars~, platform=Some(Linux)).in_folder(working_dir)
}

///|
fn settings_at(
  working_dir : String,
  disk : Map[String, String],
) -> (@settings.KbSettings, Array[@settings.SettingProblem]) raise {
  let builder = linux(working_dir).all_files()
  @settings.kb_settings_of_config(load_from(builder, disk))
}

///|
let project_text : String =
  #|kb:
  #|  use: [openspec, ./rules/house.yaml]
  #|  severity: { concept-missing-title: warn }
  #|  disable: [stale-after-passed]
  #|  overridable: [decision-needs-owner]
  #|

///|
let project_toml : String =
  #|[kb]
  #|use = ["openspec", "./rules/house.yaml"]
  #|disable = ["stale-after-passed"]
  #|overridable = ["decision-needs-owner"]
  #|
  #|[kb.severity]
  #|concept-missing-title = "warn"
  #|

///|
test "each project location is found from a subdirectory in TOML and YAML" {
  for
    item in [
      ("/w/mission-control.toml", project_toml),
      ("/w/.mission-control/mission-control.toml", project_toml),
      ("/w/.config/mission-control/config.toml", project_toml),
      ("/w/mission-control.yaml", project_text),
      ("/w/.mission-control/mission-control.yaml", project_text),
      ("/w/.config/mission-control/config.yaml", project_text),
    ] {
    let (location, content) = item
    let (settings, problems) = settings_at(
      "/w/docs/design",
      Map([(location, content), ("/w/docs/design/index.md", "")]),
    )
    assert_eq(problems, [], msg=location)
    assert_eq(
      settings.uses.iter().collect(),
      [Builtin(OpenSpec), PackPath("./rules/house.yaml")],
      msg=location,
    )
    assert_eq(settings.severities.length(), 1, msg=location)
    assert_eq(settings.disabled.map(n => n.to_string()), ["stale-after-passed"])
    assert_eq(settings.overridable.map(n => n.to_string()), [
      "decision-needs-owner",
    ])
  }
}

///|
test "TOML overrides YAML at the same directory without ambiguity" {
  let builder = linux("/w").all_files()
  let config = load_from(builder, {
    "/w/mission-control.yaml": "kb:\n  severity: { concept-missing-title: warn }\n  disable: [stale-after-passed]\n",
    "/w/mission-control.toml": "[kb.severity]\nconcept-missing-title = \"error\"\n",
  })
  let (settings, problems) = @settings.kb_settings_of_config(config)
  assert_eq(problems, [])
  assert_eq(settings.severities.map(p => p.1), [Error])
  assert_eq(settings.disabled.map(n => n.to_string()), ["stale-after-passed"])
  let origins = @settings.shown_settings(config)
  assert_true(
    origins
    .iter()
    .any(s => {
      s.0 == "kb.severity.concept-missing-title" &&
      s.2 == "/w/mission-control.toml"
    }),
  )
}

///|
test "a local override wins over the project file in TOML and YAML" {
  let (settings, _) = settings_at("/w", {
    "/w/mission-control.toml": "[kb.severity]\nconcept-missing-title = \"warn\"\n",
    "/w/mission-control.local.toml": "[kb.severity]\nconcept-missing-title = \"error\"\n",
  })
  assert_eq(settings.severities.map(p => p.1), [Error])
  let (yaml_settings, _) = settings_at("/w", {
    "/w/mission-control.yaml": "kb:\n  severity: { concept-missing-title: warn }\n",
    "/w/mission-control.local.yaml": "kb:\n  severity: { concept-missing-title: error }\n",
  })
  assert_eq(yaml_settings.severities.map(p => p.1), [Error])
}

///|
test "no configuration gives empty settings" {
  let (settings, problems) = settings_at("/w", { "/w/x.md": "" })
  assert_eq(settings, @settings.KbSettings::empty())
  assert_eq(problems, [])
}

///|
test "a key that is not a setting is a problem with its file" {
  let (_, problems) = settings_at("/w", {
    "/w/mission-control.yaml": "kb:\n  sevrity: { x: error }\n  severity: { concept-missing-title: loud, Bad_Name: error }\n",
  })
  assert_eq(problems.map(p => (p.key, p.origin)), [
    ("kb.sevrity", Some("/w/mission-control.yaml")),
    ("kb.severity.concept-missing-title", Some("/w/mission-control.yaml")),
    ("kb.severity.Bad_Name", Some("/w/mission-control.yaml")),
  ])
  inspect(problems[0].message, content="`kb.sevrity` is not a setting")
}

///|
test "the bundle layer comes from the root index frontmatter" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [.rules/decisions.yaml]\n  disable: [stale-after-passed]\n  overridable: [x]\n---\n",
      ),
      ("plain/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ]),
  )
  let design = knowledge.bundles()[0]
  let (settings, problems) = @settings.KbSettings::of_bundle(design)
  assert_eq(settings.uses.iter().collect(), [PackPath(".rules/decisions.yaml")])
  assert_eq(settings.disabled.map(n => n.to_string()), ["stale-after-passed"])
  // Only the configuration marks rules as overridable.
  assert_eq(settings.overridable.length(), 0)
  assert_eq(problems.map(p => (p.key, p.origin)), [
    ("x-mission-control.overridable", Some("design:/index.md")),
  ])
  let (plain, none) = @settings.KbSettings::of_bundle(knowledge.bundles()[1])
  assert_eq(plain, @settings.KbSettings::empty())
  assert_eq(none, [])
}

///|
async test "the configuration search reads from a document store" {
  let store = @memory.MemoryStore()
  store.put(
    @okf.StorePath("w/.config/mission-control/config.yaml"),
    project_text,
  )
  store.put(@okf.StorePath("w/docs/index.md"), "")
  let config = @settings.load_config(
    @settings.StoreFiles(store),
    linux("/w/docs").all_files(),
  )
  let (settings, problems) = @settings.kb_settings_of_config(config)
  assert_eq(problems, [])
  assert_eq(settings.uses.length(), 2)
}

///|
test "bundle pack paths resolve from the bundle root and stay inside it" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      ("docs/design/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ]),
  )
  let bundle = knowledge.bundles()[0]
  inspect(
    @settings.bundle_pack_path(bundle, ".rules/decisions.yaml"),
    content="docs/design/.rules/decisions.yaml",
  )
  inspect(
    @settings.bundle_pack_path(bundle, "./rules/../rules/x.yaml"),
    content="docs/design/rules/x.yaml",
  )
  let escaped = try @settings.bundle_pack_path(bundle, "../other.yaml") catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(escaped)
}

///|
test "kb.weight decodes texts and numbers and reports invalid weights with key and file" {
  let toml =
    #|[kb]
    #|trust_lower_facts = ["requirement-needs-scenario"]
    #|
    #|[kb.weight]
    #|rule-text = "0.125"
    #|rule-tenth = 0.1
    #|rule-too-big = 250
    #|rule-seven = 0.1234567
    #|rule-num-approx = 100.00000000000000001
    #|rule-text-approx = "100.00000000000000001"
    #|Bad_Rule = "5"
    #|
  let (settings, problems) = settings_at("/w", {
    "/w/mission-control.toml": toml,
  })
  assert_eq(settings.trust_lower_facts.map(n => n.to_string()), [
    "requirement-needs-scenario",
  ])
  let weight_pairs = settings.weights.map(p => {
    (p.0.to_string(), p.1.to_string())
  })
  assert_eq(weight_pairs, [
    ("rule-text", "0.125"),
    ("rule-tenth", "0.1"),
    ("rule-num-approx", "100"),
  ])
  let problem_keys = problems.map(p => (p.key, p.origin))
  assert_eq(problem_keys, [
    ("kb.weight.rule-too-big", Some("/w/mission-control.toml")),
    ("kb.weight.rule-seven", Some("/w/mission-control.toml")),
    ("kb.weight.rule-text-approx", Some("/w/mission-control.toml")),
    ("kb.weight.Bad_Rule", Some("/w/mission-control.toml")),
  ])
}

///|
test "bundle layer accepts weight key in x-mission-control" {
  let knowledge = @okf.discover(
    @okf.DocumentSet::of_texts([
      (
        "design/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  weight:\n    decision-needs-owner: 12\n---\n",
      ),
    ]),
  )
  let (settings, problems) = @settings.KbSettings::of_bundle(
    knowledge.bundles()[0],
  )
  assert_eq(problems, [])
  assert_eq(settings.weights.map(p => (p.0.to_string(), p.1.to_string())), [
    ("decision-needs-owner", "12"),
  ])
}

///|
test "rule scope lists use the same selectors and provenance in TOML and YAML" {
  for
    (file, content) in [
      (
        "/w/mission-control.toml", "[kb]\nexclude = [\"tree:archive\"]\n[kb.scope.stray-markdown]\ntargets = [\"tree:kb\"]\nexclude = [\"path:kb/generated/**\"]\n",
      ),
      (
        "/w/mission-control.yaml", "kb:\n  exclude: ['tree:archive']\n  scope:\n    stray-markdown:\n      targets: ['tree:kb']\n      exclude: ['path:kb/generated/**']\n",
      ),
    ] {
    let (settings, problems) = settings_at("/w", Map([(file, content)]))
    assert_eq(problems, [])
    assert_eq(settings.scopes.length(), 3)
    for setting in settings.scopes {
      assert_eq(setting.origin, Some(file))
    }
  }
}
