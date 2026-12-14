///|
/// An OKF bundle: a directory tree of Markdown documents and other files.
#derive(Eq, Debug)
struct Bundle {
  root : StoreDir
  label : BundleLabel
  documents : ReadOnlyArray[Document]
  by_path : Map[BundlePath, Int32]
  assets : ReadOnlyArray[BundlePath]
  ignored_logs : ReadOnlyArray[BundlePath]
  options : Options
}

///|
fn has_dot_segment(segments : ArrayView[String]) -> Bool {
  segments.iter().any(s => s.has_prefix("."))
}

///|
/// Loads the bundle whose root is the directory `root` of a document set.
/// Each Markdown file under the root becomes a document; other files become
/// assets. Under OKF v0.3 (`options.ignore_dotfiles`), files and directories
/// whose names start with `.` are excluded unless the caller includes them via
/// `as_asset`. Without `label`, the label is the name of the root
/// directory, or `.` for the store root.
pub fn load_bundle(
  set : DocumentSet,
  root~ : StoreDir = StoreDir::root(),
  label? : BundleLabel,
  options~ : Options = Options::default(),
  as_asset~ : (BundlePath) -> Bool = _ => false,
  derive_metadata~ : (Document) -> Fields? = _ => None,
) -> Bundle {
  let documents : Array[Document] = []
  let assets : Array[BundlePath] = []
  let ignored : Array[BundlePath] = []
  for entry in set.entries() {
    guard root.contains(entry.path) else { continue }
    let rel = entry.path
      .segments()
      .exact_view(start=root.segments().length())
      .to_owned()
    let path = BundlePath::of_segments(rel)
    let extra_asset = as_asset(path)
    if options.ignore_dotfiles && has_dot_segment(rel[:]) && !extra_asset {
      continue
    }
    if !is_markdown_name(path.name()) || extra_asset {
      assets.push(path)
      continue
    }
    if options.nested_logs is RootOnly &&
      kind_of(path) is Log &&
      path.depth() > 0 {
      ignored.push(path)
      continue
    }
    let doc = Document(path, entry.path, entry.content.text())
    let doc = if doc.has_frontmatter_block() {
      doc
    } else {
      match derive_metadata(doc) {
        Some(fields) => doc.with_derived(fields)
        None => doc
      }
    }
    documents.push(doc)
  }
  let by_path : Map[BundlePath, Int32] = Map([])
  for i, doc in documents {
    by_path[doc.path()] = i
  }
  let label = match label {
    Some(l) => l
    None => BundleLabel::of_parts([], root.name().unwrap_or("."))
  }
  {
    root,
    label,
    documents: ReadOnlyArray::from_array(documents),
    by_path,
    assets: ReadOnlyArray::from_array(assets),
    ignored_logs: ReadOnlyArray::from_array(ignored),
    options,
  }
}

///|
/// Updates an existing bundle from `set`, keeping the same root, label, and
/// options. Each Markdown entry whose store path and content text match a
/// document in `self` reuses that immutable `Document` without reparsing or
/// re-deriving metadata. Callers must pass the same `as_asset` and `derive_metadata` functions that loaded
/// `self`. When `on_parse` is given, it runs once for each newly parsed
/// document.
pub fn Bundle::update(
  self : Bundle,
  set : DocumentSet,
  as_asset~ : (BundlePath) -> Bool = _ => false,
  derive_metadata~ : (Document) -> Fields? = _ => None,
  on_parse? : (StorePath) -> Unit,
) -> Bundle {
  let prior_by_store_path : Map[StorePath, Document] = Map([])
  for doc in self.documents {
    prior_by_store_path[doc.store_path()] = doc
  }
  let documents : Array[Document] = []
  let assets : Array[BundlePath] = []
  let ignored : Array[BundlePath] = []
  for entry in set.entries() {
    guard self.root.contains(entry.path) else { continue }
    let rel = entry.path
      .segments()
      .exact_view(start=self.root.segments().length())
      .to_owned()
    let path = BundlePath::of_segments(rel)
    let extra_asset = as_asset(path)
    if self.options.ignore_dotfiles && has_dot_segment(rel[:]) && !extra_asset {
      continue
    }
    if !is_markdown_name(path.name()) || extra_asset {
      assets.push(path)
      continue
    }
    if self.options.nested_logs is RootOnly &&
      kind_of(path) is Log &&
      path.depth() > 0 {
      ignored.push(path)
      continue
    }
    let text = entry.content.text()
    let doc = match prior_by_store_path.get(entry.path) {
      Some(prior) if prior.text() == text => prior
      _ => {
        if on_parse is Some(hook) {
          hook(entry.path)
        }
        let parsed = Document(path, entry.path, text)
        if parsed.has_frontmatter_block() {
          parsed
        } else {
          match derive_metadata(parsed) {
            Some(fields) => parsed.with_derived(fields)
            None => parsed
          }
        }
      }
    }
    documents.push(doc)
  }
  let by_path : Map[BundlePath, Int32] = Map([])
  for i, doc in documents {
    by_path[doc.path()] = i
  }
  {
    root: self.root,
    label: self.label,
    documents: ReadOnlyArray::from_array(documents),
    by_path,
    assets: ReadOnlyArray::from_array(assets),
    ignored_logs: ReadOnlyArray::from_array(ignored),
    options: self.options,
  }
}

///|
/// The store directory of the bundle root.
pub fn Bundle::root(self : Bundle) -> StoreDir {
  self.root
}

///|
/// The bundle label: its group and its name, such as `morphir/ir`.
pub fn Bundle::label(self : Bundle) -> BundleLabel {
  self.label
}

///|
/// The bundle name, the last segment of its label.
pub fn Bundle::name(self : Bundle) -> String {
  self.label.name()
}

///|
/// The grouping directories between the discovery root and the bundle.
pub fn Bundle::group(self : Bundle) -> ReadOnlyArray[String] {
  self.label.group()
}

///|
/// The options that the bundle was loaded with.
pub fn Bundle::options(self : Bundle) -> Options {
  self.options
}

///|
/// Every document, sorted by path.
pub fn Bundle::documents(self : Bundle) -> ReadOnlyArray[Document] {
  self.documents
}

///|
pub fn Bundle::concepts(self : Bundle) -> Array[Document] {
  self.documents.iter().filter(d => d.kind() is Concept).collect()
}

///|
/// Non-reserved Markdown files that have no non-empty `type` (OKF v0.3, section 3.2).
pub fn Bundle::non_concepts(self : Bundle) -> Array[Document] {
  self.documents.iter().filter(d => d.kind() is NonConcept).collect()
}

///|
/// The root index and the sub-indexes.
pub fn Bundle::indexes(self : Bundle) -> Array[Document] {
  self.documents.iter().filter(d => d.kind().is_index()).collect()
}

///|
pub fn Bundle::logs(self : Bundle) -> Array[Document] {
  self.documents.iter().filter(d => d.kind() is Log).collect()
}

///|
pub fn Bundle::root_index(self : Bundle) -> Document? {
  self.documents.iter().find_first(d => d.kind() is RootIndex)
}

///|
/// The bundle-root `log.md`.
pub fn Bundle::root_log(self : Bundle) -> Document? {
  self.documents
  .iter()
  .find_first(d => d.kind() is Log && d.path().depth() == 0)
}

///|
/// Non-Markdown files.
pub fn Bundle::assets(self : Bundle) -> ReadOnlyArray[BundlePath] {
  self.assets
}

///|
/// Nested `log.md` files that the `RootOnly` option left out.
pub fn Bundle::ignored_logs(self : Bundle) -> ReadOnlyArray[BundlePath] {
  self.ignored_logs
}

///|
pub fn Bundle::document(self : Bundle, path : BundlePath) -> Document? {
  match self.by_path.get(path) {
    Some(i) => Some(self.documents[i])
    None => None
  }
}

///|
/// The concept with this Concept ID.
pub fn Bundle::concept(self : Bundle, id : ConceptId) -> Document? {
  match self.document(id.to_path()) {
    Some(doc) if doc.kind() is Concept => Some(doc)
    _ => None
  }
}

///|
/// The root index frontmatter: `okf_version`, `title`, `description`, `license`,
/// extension keys and profile bundle keys (OKF v0.3, section 8.1).
pub fn Bundle::config(self : Bundle) -> Metadata {
  match self.root_index() {
    Some(doc) => doc.metadata()
    None => Metadata::empty()
  }
}

///|
/// The `title` declared in the bundle-root `index.md` frontmatter (OKF v0.3, section 8.1).
pub fn Bundle::title(self : Bundle) -> String? {
  self.config().title()
}

///|
/// The `description` declared in the bundle-root `index.md` frontmatter (OKF v0.3, section 8.1).
pub fn Bundle::description(self : Bundle) -> String? {
  self.config().description()
}

///|
/// The `license` declared in the bundle-root `index.md` frontmatter (OKF v0.3, section 8.1):
/// an SPDX expression or a bundle path to a license file.
pub fn Bundle::license(self : Bundle) -> String? {
  self.config().text("license")
}

///|
/// The `okf_version` of the root index.
pub fn Bundle::okf_version(self : Bundle) -> OkfVersion? {
  self.config().text("okf_version").map(OkfVersion::parse)
}

///|
/// True when this library knows the declared OKF version, or none is declared.
pub fn Bundle::knows_version(self : Bundle) -> Bool {
  match self.okf_version() {
    Some(v) => v.is_known()
    None => true
  }
}

///|
/// The replacement concept named by `superseded_by` for a deprecated concept,
/// following chains safely without looping on cycles (OKF v0.3, section 5.4).
pub fn Bundle::replacement_of(self : Bundle, doc : Document) -> Document? {
  let visited : Array[BundlePath] = [doc.path()]
  let mut current = doc
  let mut stepped = false
  while true {
    guard current.metadata().effective_status(options=self.options)
      is Some(Deprecated) else {
      return if stepped { Some(current) } else { None }
    }
    guard current.metadata().superseded_by() is Some(target) else {
      return if stepped { Some(current) } else { None }
    }
    match
      resolve_field_path_in_bundle(self, current, target, options=self.options).resolution {
      StoreTarget(path~, escapes=false, ..) =>
        match self.bundle_path_of(path).bind(rel => self.document(rel)) {
          Some(next) if next.is_concept() => {
            if visited.contains(next.path()) {
              return None
            }
            visited.push(next.path())
            current = next
            stepped = true
          }
          _ => return if stepped { Some(current) } else { None }
        }
      _ => return if stepped { Some(current) } else { None }
    }
  }
  None
}

///|
/// The store path of a bundle path.
pub fn Bundle::store_path_of(self : Bundle, path : BundlePath) -> StorePath {
  let segments = self.root.segments().iter().collect()
  for s in path.segments() {
    segments.push(s)
  }
  StorePath::of_segments(segments)
}

///|
/// The bundle path of a store path, when it is inside this bundle.
pub fn Bundle::bundle_path_of(self : Bundle, path : StorePath) -> BundlePath? {
  if self.root.contains(path) {
    Some(
      BundlePath::of_segments(
        path
        .segments()
        .exact_view(start=self.root.segments().length())
        .to_owned(),
      ),
    )
  } else {
    None
  }
}

///|
pub extend Bundle with Eq::{not_equal, equal}

///|
pub extend Bundle with @debug.Debug::{to_repr}
