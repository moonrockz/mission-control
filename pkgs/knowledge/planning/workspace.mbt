// The bundles of a workspace in which a planning document looks for other
// documents (design DOC-4). A command can check one bundle, and a link of that
// bundle can name a document of another bundle or of a mount.

///|
/// One bundle of a workspace or of a mount of it.
pub(all) struct PlanningBundle {
  /// The name that a person can write: the path of the folder from the workspace
  /// root, or `<mount>:<path>` for a bundle of a mount, with `.` for the root.
  name : String
  bundle : @okf.Bundle
  /// The folder of the bundle in the store of the run that reports, when the run
  /// can read it. A mount can be a folder in the workspace.
  run_root : @okf.StoreDir?
  /// True when the run has this bundle beside each bundle that it reports on, so
  /// the graph of the run can connect a document to it.
  in_run : Bool
}

///|
/// The bundles of one workspace in which the planning rules look.
pub struct PlanningWorkspace {
  priv bundles : ReadOnlyArray[PlanningBundle]
  priv knowledge : @okf.Knowledge
}

///|
pub fn PlanningWorkspace::PlanningWorkspace(
  bundles : ArrayView[PlanningBundle],
) -> PlanningWorkspace {
  {
    bundles: ReadOnlyArray::from_array(bundles.to_owned()),
    knowledge: @okf.Knowledge(bundles.map(item => item.bundle)),
  }
}

///|
/// The concepts of each bundle.
pub fn PlanningWorkspace::concepts(
  self : PlanningWorkspace,
) -> Array[(@okf.Bundle, @okf.Document)] {
  self.knowledge.concepts()
}

///|
/// The name of a bundle of the workspace.
pub fn PlanningWorkspace::bundle_name(
  self : PlanningWorkspace,
  bundle : @okf.Bundle,
) -> String {
  match
    self.bundles
    .iter()
    .find_first(item => item.bundle.label() == bundle.label()) {
    Some(item) => item.name
    None => bundle.label().to_string()
  }
}

///|
/// The short name of the bundle at the root of a mount: `shared` for `shared:.`.
/// `None` for another bundle, and when a bundle of the workspace has that name.
fn PlanningWorkspace::mount_name(
  self : PlanningWorkspace,
  name : String,
) -> String? {
  guard name.strip_suffix(":.") is Some(mount) else { return None }
  let mount = mount.to_owned()
  if self.bundles.iter().any(item => item.name == mount) {
    None
  } else {
    Some(mount)
  }
}

///|
/// The text that names a document in a message and that a link can have, such
/// as `kb/plans:/beta.md`, `shared:auth:/beta.md` or `shared:/beta.md`.
pub fn PlanningWorkspace::document_name(
  self : PlanningWorkspace,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> String {
  let name = self.bundle_name(bundle)
  "\{self.mount_name(name).unwrap_or(name)}:\{doc.path().to_string()}"
}

///|
/// The document that a path in `doc` names. `bundle` and `doc` are of this
/// workspace. The path has the forms of a product link, or the name of a bundle
/// before it.
pub fn PlanningWorkspace::resolve(
  self : PlanningWorkspace,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  raw : String,
) -> (@okf.Bundle, @okf.Document)? {
  let text = raw.trim().to_owned()
  for item in self.bundles {
    let { name, bundle: target, .. } = item
    let names = match self.mount_name(name) {
      Some(mount) => [name, mount]
      None => [name]
    }
    for name in names {
      if text.strip_prefix("\{name}:/") is Some(rest) {
        let path : @okf.BundlePath? = Some(
          @okf.BundlePath::BundlePath("/\{rest}"),
        ) catch {
          _ => None
        }
        if path.bind(path => target.document(path)) is Some(found) {
          return Some((target, found))
        }
      }
    }
  }
  @product.resolve_path_ref(self.knowledge, bundle, doc, text)
}

///|
/// The document of this workspace that is the same file as a document of the
/// run that reports.
fn PlanningWorkspace::same_document(
  self : PlanningWorkspace,
  doc : @okf.Document,
) -> (@okf.Bundle, @okf.Document)? {
  let path = doc.store_path()
  let mut found : (Int32, @okf.Bundle, @okf.Document)? = None
  for item in self.bundles {
    guard item.run_root is Some(root) && root.contains(path) else { continue }
    let depth = root.segments().length()
    let below = path.segments()[depth:].to_owned().join("/")
    let own : @okf.BundlePath? = Some(@okf.BundlePath::BundlePath("/\{below}")) catch {
      _ => None
    }
    // A bundle can be in the folder of a different bundle.
    if own.bind(own => item.bundle.document(own)) is Some(same) &&
      !(found is Some((known, _, _)) && known >= depth) {
      found = Some((depth, item.bundle, same))
    }
  }
  found.map(item => (item.1, item.2))
}

///|
/// The path that names a document of this workspace in the graph of the run.
/// `doc` is the document of the run with the link, and `own` is the bundle of
/// this workspace that has the same file. `None` when the run does not have the
/// bundle of the target.
fn PlanningWorkspace::run_path(
  self : PlanningWorkspace,
  doc : @okf.Document,
  own : @okf.Bundle,
  target_bundle : @okf.Bundle,
  target : @okf.Document,
) -> String? {
  if target_bundle.label() == own.label() {
    return Some(target.path().to_string())
  }
  guard self.bundles
    .iter()
    .find_first(item => item.bundle.label() == target_bundle.label())
    is Some({ in_run: true, run_root: Some(root), .. }) else {
    return None
  }
  let up = "../".repeat(doc.store_path().segments().length() - 1)
  let folder = root.segments().iter().map(name => "\{name}/").join("")
  let file = target.path().to_string()
  Some(
    "\{up}\{folder}\{file.strip_prefix("/").map(rest => rest.to_owned()).unwrap_or(file)}",
  )
}

///|
/// The text of each document that the planning rules can read. An answer that
/// has findings of these rules is old when this text changes.
pub fn PlanningWorkspace::canonical_text(
  self : PlanningWorkspace,
  types~ : @types.TypeIndex,
) -> String {
  let entries : Array[(String, String)] = []
  for pair in self.knowledge.concepts() {
    let (bundle, doc) = pair
    if doc_type(doc, types~) is Some(_) ||
      @product.doc_type(doc, types~) is Some(Product | ProductSuite) {
      entries.push((self.document_name(bundle, doc), doc.text()))
    }
  }
  entries.sort_by((a, b) => a.0.lexical_compare(b.0))
  let out = StringBuilder()
  for entry in entries {
    out.write_string("\{entry.0}\n\{entry.1.length()}\n\{entry.1}\n")
  }
  out.to_string()
}
