///|
/// The other design of each live change that contains both formats.
/// A change with a single design always uses that design.
pub struct DesignSelection {
  priv related : ReadOnlyArray[String]
}

///|
/// Returns true for the two additional inputs to live design selection.
/// Do not collect metadata or HTML from archives or nested asset folders.
pub fn is_design_input(path : String) -> Bool {
  match path.split("/").to_array() {
    ["openspec", "changes", slug, "design.html" | ".openspec.yaml"] =>
      slug != "" && slug != "archive"
    _ => false
  }
}

///|
fn uses_html_design(metadata : String) -> Bool {
  let guard_ : YamlAliasGuard = { alias_mark: None, }
  @yaml.Parser::Parser(metadata[:]).load(guard_, true) catch {
    _ => return false
  }
  let docs = @yaml.Yaml::load_from_string(metadata[:]) catch {
    _ => return false
  }
  docs is [Map(fields)] && fields.get("schema") is Some(String("html-design"))
}

///|
/// Choose the design from one snapshot, independently of traversal order.
pub fn DesignSelection::DesignSelection(
  files : Iter[(String, String)],
) -> DesignSelection {
  let candidates : Map[String, String] = Map([])
  for pair in files {
    let (path, content) = pair
    if path.has_suffix("/design.md") || is_design_input(path) {
      candidates[path] = content
    }
  }
  let related : Array[String] = []
  for path, _ in candidates {
    guard path.strip_suffix("design.html") is Some(prefix) else { continue }
    let md = prefix.to_owned() + "design.md"
    guard candidates.contains(md) else { continue }
    let metadata = candidates.get(prefix.to_owned() + ".openspec.yaml")
    related.push(
      if metadata is Some(text) && uses_html_design(text) {
        md
      } else {
        path
      },
    )
  }
  { related: ReadOnlyArray::from_array(related), }
}

///|
/// A related file must not contribute to packet progress or score membership.
pub fn DesignSelection::is_related(
  self : DesignSelection,
  path : String,
) -> Bool {
  self.related.contains(path)
}

///|
/// The other file has no step in the packet, even when both formats exist.
pub fn DesignSelection::alternative(
  self : DesignSelection,
  path : String,
) -> String? {
  let alternate = match path.strip_suffix("/design.md") {
    Some(prefix) => prefix.to_owned() + "/design.html"
    None =>
      match path.strip_suffix("/design.html") {
        Some(prefix) => prefix.to_owned() + "/design.md"
        None => return None
      }
  }
  if self.is_related(alternate) {
    Some(alternate)
  } else {
    None
  }
}

///|
/// Get the active design choices for a workspace read.
pub fn workspace_designs(
  bundles : ArrayView[ScoringBundleInput],
) -> DesignSelection? {
  for bundle in bundles {
    if bundle.designs is Some(_) {
      return bundle.designs
    }
  }
  None
}
