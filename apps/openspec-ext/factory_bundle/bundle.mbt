///|
/// The lock of the factory bundle, and its selection rules: `agents` takes the ids of the table,
/// and `profile` takes one language profile id (required at the same tool version).
pub fn layout() -> @bundle.LockLayout {
  @bundle.factory_layout([
    @bundle.SelectionRule("agents", Agent::all().map(agent => agent.id())),
    @bundle.SelectionRule::single(
      "profile",
      Profile::all().map(profile => profile.id()),
    ),
  ])
}

///|
/// The selection of a lock for these agent tools (in table order) and this language profile.
pub fn selection(
  agents : ArrayView[Agent],
  profile : Profile,
) -> @bundle.Selection {
  @bundle.Selection([
    (
      "agents",
      Agent::all()
      .filter(agent => agents.contains(agent))
      .map(agent => agent.id()),
    ),
    ("profile", [profile.id()]),
  ]) catch {
    // Unreachable: the two keys (`"agents"`, `"profile"`) are distinct non-empty literals.
    error => abort("factory selection: \{error}")
  }
}

///|
/// The agent tools of a selection that this tool version knows, in table order.
pub fn agents_of(selection : @bundle.Selection) -> Array[Agent] {
  let ids = selection.get("agents").unwrap_or([])
  Agent::all().filter(agent => ids.contains(agent.id()))
}

///|
/// The language profile of a selection, or `None` when the lock omits `profile` or does not have
/// one known profile id.
pub fn profile_of(selection : @bundle.Selection) -> Profile? {
  match selection.get("profile") {
    Some([id]) => Profile::parse(id)
    _ => None
  }
}

///|
/// The paths of files that earlier releases of the factory bundle wrote and this release does not
/// manage. An install deletes such a file when it has the digest of the lock.
pub let retired : ReadOnlyArray[String] = []

///|
/// A validated source path of the factory bundle, parsed once at the boundary.
priv enum FactorySource {
  /// `skills/<skill>/<file...>` -> `.agents/skills/<skill>/<file...>`.
  Skill(skill~ : String, destination~ : @bundle.ManagedPath)
  /// `profiles/<id>.md` -> `.agents/factory/profile.md` when that profile is selected.
  ProfileFile(Profile)
  /// `templates/SOFTWARE_FACTORY.template.md` -> `.agents/factory/SOFTWARE_FACTORY.template.md`.
  TemplateFile(@bundle.ManagedPath)
}

///|
/// Parse a source path into its validated factory source kind and managed destination.
/// Refuses files outside `skills/<skill>/`, `profiles/<id>.md`, and
/// `templates/SOFTWARE_FACTORY.template.md`.
fn parse_factory_source(
  source : String,
) -> FactorySource raise FactorySourceError {
  let parsed = managed(source)
  let segments = parsed.segments()
  if segments.length() >= 3 && segments[0] == "skills" {
    let skill = segments[1]
    let rest = segments[1:].join("/")
    let destination = managed(".agents/skills/\{rest}")
    return Skill(skill~, destination~)
  }
  if segments.length() == 2 && segments[0] == "profiles" {
    for profile in Profile::all() {
      if profile.source_path() == Some(source) {
        return ProfileFile(profile)
      }
    }
  }
  if source == template_source {
    return TemplateFile(managed(template_destination))
  }
  raise OutsideSkills(source)
}

///|
/// Why the source files of the bundle do not give a bundle.
#derive(Debug)
pub(all) suberror FactorySourceError {
  /// A source file is not under `skills/<skill>/`, `profiles/<id>.md`, or
  /// `templates/SOFTWARE_FACTORY.template.md`.
  OutsideSkills(String)
  /// The canonical `SKILL.md` of a skill is not in the sources.
  MissingSkillFile(String)
  /// The source file of the selected built-in profile is not in the sources.
  MissingProfileFile(String)
  /// The frontmatter of a canonical `SKILL.md` has no `name` or no `description`.
  MissingFrontmatter(String)
  /// A path of the bundle is not a managed path.
  InvalidPath(String)
  /// Two source files map to the same destination path.
  DuplicateDestination(String)
}

///|
/// A message that describes why the factory source files are invalid.
pub fn FactorySourceError::message(self : FactorySourceError) -> String {
  match self {
    OutsideSkills(path) =>
      "\{path} is not under skills/<skill>/, profiles/<id>.md, or templates/SOFTWARE_FACTORY.template.md"
    MissingSkillFile(path) => "\{path} is missing"
    MissingProfileFile(path) => "\{path} is missing"
    MissingFrontmatter(path) =>
      "the frontmatter of \{path} has no name or no description"
    InvalidPath(path) => "\{path} is not a managed path"
    DuplicateDestination(path) => "duplicate destination path \{path}"
  }
}

///|
fn managed(path : String) -> @bundle.ManagedPath raise FactorySourceError {
  @bundle.ManagedPath(path) catch {
    _ => raise InvalidPath(path)
  }
}

///|
/// The bundle for a selection, from source files under `skills/<skill>/`, `profiles/<id>.md`,
/// and `templates/SOFTWARE_FACTORY.template.md`. The canonical files of each skill go to
/// `.agents/skills/<skill>/`, each selected agent tool with a wrapper folder gets the wrapper of
/// each skill, the selected built-in profile (when not `Custom`) goes to
/// `.agents/factory/profile.md`, and the skeleton template goes to
/// `.agents/factory/SOFTWARE_FACTORY.template.md`. The known paths include every wrapper of every
/// agent tool, `.agents/factory/profile.md`, and the retired paths, so an install retires dropped
/// wrappers and retires `.agents/factory/profile.md` when switching to `Custom`.
pub fn bundle_of(
  sources : Array[(String, String)],
  selection : @bundle.Selection,
) -> @bundle.Bundle raise FactorySourceError {
  let files = []
  let skills : Array[String] = []
  let seen_profiles : Array[Profile] = []
  let profile_contents : Array[(Profile, String)] = []
  for source in sources {
    match parse_factory_source(source.0) {
      Skill(skill~, destination~) => {
        if !skills.contains(skill) {
          skills.push(skill)
        }
        files.push(@bundle.ManagedFile(destination, @utf8.encode(source.1)))
      }
      ProfileFile(profile) => {
        if seen_profiles.contains(profile) {
          raise DuplicateDestination(profile_destination)
        }
        seen_profiles.push(profile)
        profile_contents.push((profile, source.1))
      }
      TemplateFile(destination) =>
        files.push(@bundle.ManagedFile(destination, @utf8.encode(source.1)))
    }
  }
  skills.sort_by((a, b) => a.lexical_compare(b))
  let agents = agents_of(selection)
  let profile_path = managed(profile_destination)
  let known = [profile_path]
  if profile_of(selection) is Some(selected_profile) &&
    selected_profile.source_path() is Some(source_path) {
    match
      profile_contents.iter().find_first(entry => entry.0 == selected_profile) {
      Some((_, text)) =>
        files.push(@bundle.ManagedFile(profile_path, @utf8.encode(text)))
      None => raise MissingProfileFile(source_path)
    }
  }
  for skill in skills {
    let canonical = "skills/\{skill}/SKILL.md"
    guard sources.iter().find_first(source => source.0 == canonical)
      is Some((_, text)) else {
      raise MissingSkillFile(canonical)
    }
    let wrapper = wrapper_text(skill, text)
    for agent in Agent::all() {
      guard agent.wrapper_path(skill) is Some(path) else { continue }
      let path = managed(path)
      known.push(path)
      if agents.contains(agent) {
        files.push(@bundle.ManagedFile(path, @utf8.encode(wrapper)))
      }
    }
  }
  for path in retired {
    known.push(managed(path))
  }
  files.sort_by((a, b) => Compare::compare(a.path(), b.path()))
  @bundle.Bundle(Factory, files~, known~) catch {
    DuplicatePath(path) => raise DuplicateDestination(path.text())
  }
}

///|
/// The factory bundle of this binary for a selection.
pub fn factory_bundle(selection : @bundle.Selection) -> @bundle.Bundle {
  bundle_of(embedded_files(), selection) catch {
    error =>
      abort("the embedded factory bundle is not valid: \{error.message()}")
  }
}

///|
/// The raw lines of each top-level entry of a frontmatter block: the key line and its
/// continuation lines.
fn frontmatter_entries(text : String) -> Map[String, Array[String]] {
  let entries : Map[String, Array[String]] = Map([])
  let lines = text.split("\n").map(line => line.to_owned()).collect()
  guard lines.length() > 0 && lines[0] == "---" else { return entries }
  let mut current : String? = None
  for line in lines[1:] {
    if line == "---" {
      break
    }
    if line != "" && !line.has_prefix(" ") && !line.has_prefix("\t") {
      match line.find(":") {
        Some(index) => {
          let key = line[:index].to_owned()
          entries[key] = [line]
          current = Some(key)
        }
        None => current = None
      }
    } else if current is Some(key) {
      entries[key].push(line)
    }
  }
  entries
}

///|
/// The title of a skill: its name with each word capitalized, for example `Mission Control`.
fn title_of(skill : String) -> String {
  skill
  .split("-")
  .map(word => {
    let word = word.to_owned()
    match word.get_char(0) {
      Some(first) =>
        first.to_ascii_uppercase().to_string() + word[1:].to_owned()
      None => word
    }
  })
  .collect()
  .join(" ")
}

///|
/// The wrapper of `skill` for an agent tool that does not read `.agents/skills/`: the `name` and
/// `description` entries of the canonical frontmatter as they are, and one fixed body.
pub fn wrapper_text(
  skill : String,
  canonical : String,
) -> String raise FactorySourceError {
  let entries = frontmatter_entries(canonical)
  guard entries.get("name") is Some(name) &&
    entries.get("description") is Some(description) else {
    raise MissingFrontmatter("skills/\{skill}/SKILL.md")
  }
  [
    "---",
    ..name,
    ..description,
    "---",
    "",
    "# \{title_of(skill)}",
    "",
    "Read `.agents/skills/\{skill}/SKILL.md` and follow it. That file is the single",
    "source for every agent tool; do not change or copy its rules here.",
    "",
  ].join("\n")
}
