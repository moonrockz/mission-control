///|
/// The canonical `SKILL.md` of the test skill `example`. The description has a colon, quotes and
/// a second line, so that a wrapper that rewrites it would change its value.
let example_skill : String =
  #|---
  #|name: example
  #|description: >-
  #|  Use the example skill when a test needs one: it has "quotes",
  #|  a colon and two lines.
  #|license: Apache-2.0
  #|---
  #|
  #|# Example
  #|
  #|Do the example.
  #|

///|
let example_sources : Array[(String, String)] = [
  ("skills/example/SKILL.md", example_skill),
  ("skills/example/references/notes.md", "Notes.\n"),
  ("profiles/moonbit.md", "# Factory language profile: moonbit\n"),
  ("profiles/scala3-sbt-kyo.md", "# Factory language profile: scala3-sbt-kyo\n"),
  ("templates/SOFTWARE_FACTORY.template.md", "# Software factory\n"),
]

///|
fn agent_error(value : String) -> String {
  let agents = parse_agents(value) catch { error => return error.message() }
  agents.map(agent => agent.id()).join(",")
}

///|
test "the agent list keeps table order and refuses malformed lists" {
  assert_eq(agent_error("codex,claude"), "claude,codex")
  assert_eq(agent_error("all"), Agent::all().map(agent => agent.id()).join(","))
  assert_eq(Agent::all().length(), 9)
  assert_eq(agent_error("claude,vim"), "unknown agent 'vim'")
  for
    value in [
      "", "claude,", ",claude", "claude,claude", "all,claude", "all,all",
    ] {
    assert_eq(agent_error(value), "invalid agent list '\{value}'")
  }
}

///|
test "each agent id parses back to its agent and six agents have a wrapper" {
  for agent in Agent::all() {
    assert_eq(Agent::parse(agent.id()), Some(agent))
  }
  let with_wrapper = Agent::all().filter(agent => {
    agent.wrapper_folder() is Some(_)
  })
  assert_eq(with_wrapper.map(agent => agent.id()), [
    "claude", "cursor", "github-copilot", "gemini", "grok", "opencode",
  ])
  assert_eq(
    GithubCopilot.wrapper_path("example"),
    Some(".github/skills/example/SKILL.md"),
  )
  assert_eq(Codex.wrapper_path("example"), None)
}

///|
/// The `name` and `description` of a frontmatter block, read by a YAML parser.
fn frontmatter_values(text : String) -> (@yaml.Yaml?, @yaml.Yaml?) raise {
  let body = text[4:].to_owned()
  let end = body.find("\n---\n").unwrap()
  guard @yaml.Yaml::load_from_string(body[:end].to_owned()) is [Map(values)] else {
    fail("the frontmatter is not one YAML mapping")
  }
  (values.get("name"), values.get("description"))
}

///|
test "each wrapper has the name and description of its canonical skill" {
  let bundle = bundle_of(example_sources, selection(Agent::all(), Moonbit))
  let canonical = frontmatter_values(example_skill)
  assert_true(canonical.1 is Some(String(text)) && text.contains("\"quotes\""))
  let mut wrappers = 0
  for file in bundle.files() {
    let path = file.path().text()
    if path.has_suffix("/SKILL.md") && !path.has_prefix(".agents/") {
      wrappers += 1
      let text = @utf8.decode(file.content())
      assert_eq(frontmatter_values(text), canonical, msg=path)
      assert_true(text.contains("# Example\n"), msg=path)
      assert_true(
        text.contains("Read `.agents/skills/example/SKILL.md` and follow it."),
        msg=path,
      )
    }
  }
  assert_eq(wrappers, 6)
}

///|
test "the bundle has the canonical files, selected profile, template, and wrappers sorted by path" {
  let bundle = bundle_of(
    example_sources,
    selection([Cursor, Codex, Claude], Scala3SbtKyo),
  )
  assert_eq(bundle.files().map(file => file.path().text()), [
    ".agents/factory/SOFTWARE_FACTORY.template.md", ".agents/factory/profile.md",
    ".agents/skills/example/SKILL.md", ".agents/skills/example/references/notes.md",
    ".claude/skills/example/SKILL.md", ".cursor/skills/example/SKILL.md",
  ])
  let profile_file = bundle
    .file(@bundle.ManagedPath(profile_destination))
    .unwrap()
  assert_eq(
    @utf8.decode(profile_file.content()),
    "# Factory language profile: scala3-sbt-kyo\n",
  )
  // A dropped agent tool can retire its wrappers, because each wrapper path is known.
  let known = bundle.known().map(path => path.text())
  assert_true(known.contains(profile_destination))
  for agent in Agent::all() {
    if agent.wrapper_path("example") is Some(path) {
      assert_true(known.contains(path), msg=path)
    }
  }
  assert_eq(agents_of(selection([Muse, Claude], Moonbit)), [Claude, Muse])
  assert_eq(profile_of(selection([Claude], Scala3SbtKyo)), Some(Scala3SbtKyo))
  // Custom profile omits .agents/factory/profile.md from files while keeping it in known.
  let custom = bundle_of(example_sources, selection([Codex], Custom))
  assert_eq(custom.files().map(file => file.path().text()), [
    ".agents/factory/SOFTWARE_FACTORY.template.md", ".agents/skills/example/SKILL.md",
    ".agents/skills/example/references/notes.md",
  ])
  assert_true(
    custom.known().map(path => path.text()).contains(profile_destination),
  )
  // Every Profile parses back from its id.
  for profile in Profile::all() {
    assert_eq(Profile::parse(profile.id()), Some(profile))
  }
  assert_eq(Profile::parse("rust"), None)
}

///|
test "a source outside skills/profiles/templates and a skill without frontmatter are refused" {
  let refused = (sources : Array[(String, String)]) => {
    let _ = bundle_of(sources, selection([Claude], Custom)) catch {
      error => return error.message()
    }
    "built"
  }
  assert_eq(
    refused([("README.md", "x")]),
    "README.md is not under skills/<skill>/, profiles/<id>.md, or templates/SOFTWARE_FACTORY.template.md",
  )
  assert_eq(
    refused([("skills/README.md", "x")]),
    "skills/README.md is not under skills/<skill>/, profiles/<id>.md, or templates/SOFTWARE_FACTORY.template.md",
  )
  assert_eq(
    refused([("profiles/rust.md", "x")]),
    "profiles/rust.md is not under skills/<skill>/, profiles/<id>.md, or templates/SOFTWARE_FACTORY.template.md",
  )
  assert_eq(
    refused([("skills/example/notes.md", "x")]),
    "skills/example/SKILL.md is missing",
  )
  assert_eq(
    refused([("skills/example/SKILL.md", "# no frontmatter\n")]),
    "the frontmatter of skills/example/SKILL.md has no name or no description",
  )
  assert_eq(
    refused([
      ("skills/example/SKILL.md", example_skill),
      ("skills/example/SKILL.md", example_skill),
    ]),
    "duplicate destination path .agents/skills/example/SKILL.md",
  )
  let missing_profile = try {
    let _ = bundle_of(
      [("skills/example/SKILL.md", example_skill)],
      selection([Claude], Moonbit),
    )
    "built"
  } catch {
    error => error.message()
  }
  assert_eq(missing_profile, "profiles/moonbit.md is missing")
}

///|
test "the embedded factory bundle builds, has LF bytes and no Git file" {
  for source in embedded_files() {
    assert_true(
      source.0.has_prefix("skills/") ||
      source.0.has_prefix("profiles/") ||
      source.0 == template_source,
      msg=source.0,
    )
  }
  for profile in Profile::all() {
    let bundle = factory_bundle(selection(Agent::all(), profile))
    for file in bundle.files() {
      assert_false(
        file.content().iter().any(byte => byte == b'\r'),
        msg=file.path().text(),
      )
    }
    for path in [..bundle.files().map(file => file.path()), ..bundle.known()] {
      for segment in path.segments() {
        // `.github` is the wrapper folder of GitHub Copilot. Each other `.git` name is a file of
        // Git, such as `.gitkeep`, and must not reach a consumer.
        assert_false(
          segment.has_prefix(".git") && segment != ".github",
          msg=path.text(),
        )
      }
    }
  }
}

///|
test "the refusal texts of a factory install name the choice and the tool" {
  let tool = (version : String) => {
    @bundle.Tool(
      "moonrockz/mission-control-tools",
      @contracts.Version::Version(version),
    )
  }
  let older = tool("0.3.0")
  assert_eq(
    refusal_message(UnknownSelection(Key("tier")), older),
    "Factory lock selects tier, which mission-control-tools 0.3.0 does not know. Use the tool version that the lock records.",
  )
  assert_eq(
    refusal_message(UnknownSelection(Value(key="agents", value="zed")), older),
    "Factory lock selects agent zed, which mission-control-tools 0.3.0 does not know. Use the tool version that the lock records.",
  )
  assert_eq(
    refusal_message(
      UnknownSelection(Value(key="profile", value="rust-cargo")),
      older,
    ),
    "Factory lock selects profile rust-cargo, which mission-control-tools 0.3.0 does not know. Use the tool version that the lock records.",
  )
  assert_eq(
    refusal_message(FirstInstallNeedsAgents, older),
    "The first factory install needs --agents, for example --agents claude,codex or --agents all.",
  )
  assert_eq(
    missing_profile_message(),
    "Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom.",
  )
}
