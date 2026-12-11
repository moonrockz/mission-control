///|
/// The lock of the factory bundle, and its selection rule: `agents` takes the ids of the table.
pub fn layout() -> @bundle.LockLayout {
  @bundle.factory_layout([
    @bundle.SelectionRule("agents", Agent::all().map(agent => agent.id())),
  ])
}

///|
/// The selection of a lock for these agent tools, in table order.
pub fn selection(agents : ArrayView[Agent]) -> @bundle.Selection {
  @bundle.Selection::single(
    "agents",
    Agent::all()
    .filter(agent => agents.contains(agent))
    .map(agent => agent.id()),
  )
}

///|
/// The agent tools of a selection that this tool version knows, in table order.
pub fn agents_of(selection : @bundle.Selection) -> Array[Agent] {
  let ids = selection.get("agents").unwrap_or([])
  Agent::all().filter(agent => ids.contains(agent.id()))
}

///|
/// The paths of files that earlier releases of the factory bundle wrote and this release does not
/// manage. An install deletes such a file when it has the digest of the lock.
pub let retired : ReadOnlyArray[String] = []

///|
/// A validated source path under `skills/<skill>/<file...>`, parsed once at the boundary.
priv struct SkillSourcePath {
  skill : String
  destination : @bundle.ManagedPath
}

///|
/// Parse a source path into a skill name and its `.agents/skills/<skill>/<file...>` destination.
/// Refuses files outside `skills/` and files placed directly under `skills/`.
fn parse_skill_source(
  source : String,
) -> SkillSourcePath raise FactorySourceError {
  let parsed = managed(source)
  let segments = parsed.segments()
  guard segments.length() >= 3 && segments[0] == "skills" else {
    raise OutsideSkills(source)
  }
  let skill = segments[1]
  let rest = segments[1:].join("/")
  let destination = managed(".agents/skills/\{rest}")
  { skill, destination, }
}

///|
/// Why the source files of the bundle do not give a bundle.
#derive(Debug)
pub(all) suberror FactorySourceError {
  /// A source file is not under `skills/<skill>/`.
  OutsideSkills(String)
  /// The canonical `SKILL.md` of a skill is not in the sources.
  MissingSkillFile(String)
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
    OutsideSkills(path) => "\{path} is not under skills/<skill>/"
    MissingSkillFile(path) => "\{path} is missing"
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
/// The bundle for a selection, from source files under `skills/<skill>/` with their text. The
/// canonical files of each skill go to `.agents/skills/<skill>/`, and each selected agent tool
/// with a wrapper folder gets the wrapper of each skill. The known paths are each wrapper of each
/// agent tool and the retired paths, so that an install retires the wrappers of an agent tool
/// that the selection drops.
pub fn bundle_of(
  sources : Array[(String, String)],
  selection : @bundle.Selection,
) -> @bundle.Bundle raise FactorySourceError {
  let files = []
  let skills : Array[String] = []
  for source in sources {
    let parsed = parse_skill_source(source.0)
    if !skills.contains(parsed.skill) {
      skills.push(parsed.skill)
    }
    files.push(@bundle.ManagedFile(parsed.destination, @utf8.encode(source.1)))
  }
  skills.sort_by((a, b) => a.lexical_compare(b))
  let agents = agents_of(selection)
  let known = []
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
