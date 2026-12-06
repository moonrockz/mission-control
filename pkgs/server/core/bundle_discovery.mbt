///|
/// One bundle root that the user declared in a Project or Local file.
pub(all) struct DeclaredRoot {
  name : @app.SourceName
  path : @app.TreePath
  origin : @app.ConfigOrigin
}

///|
/// The folder tree that one discovery run searches.
pub(all) struct DiscoveryScope {
  container : @app.BundleContainer
  root : FolderPath
  real_root : FolderPath
  declared : ReadOnlyArray[DeclaredRoot]
}

///|
/// A place that a strategy proposes as a bundle, and the strategy that found it.
pub(all) struct BundleCandidate {
  location : @app.BundleLocation
  strategy : @app.StrategyId
}

///|
/// A problem that stops a strategy from searching a scope completely.
pub(all) enum DiscoveryProblem {
  LimitReached(limit~ : Int32)
  ScopeUnreadable(reason~ : String)
}

///|
/// What one strategy found in one scope.
pub(all) struct DiscoveryResult {
  candidates : ReadOnlyArray[BundleCandidate]
  problems : ReadOnlyArray[DiscoveryProblem]
}

///|
/// A result with no candidates and no problems.
pub fn DiscoveryResult::empty() -> DiscoveryResult {
  { candidates: [], problems: [], }
}

///|
/// Open-closed extension point for finding bundle roots in a scope.
pub(open) trait BundleDiscoveryStrategy {
  /// Stable strategy identifier (`declared`, `okf-scan`, `legacy`).
  fn id(Self) -> @app.StrategyId
  /// Finds the bundle candidates inside `scope`.
  fn discover(Self, DiscoveryScope) -> Inquiry[DiscoveryResult]
}

///|
/// Strategy `declared`: reports the roots that the user named.
pub(all) struct DeclaredRootsStrategy {}

///|
/// Builds the `declared` strategy.
pub fn DeclaredRootsStrategy::DeclaredRootsStrategy() -> DeclaredRootsStrategy {
  DeclaredRootsStrategy::{ }
}

///|
/// The `declared` strategy does not check the folders. The composer does.
pub impl BundleDiscoveryStrategy for DeclaredRootsStrategy with fn id(_) {
  @app.StrategyId::declared()
}

///|
pub impl BundleDiscoveryStrategy for DeclaredRootsStrategy with fn discover(
  _,
  scope,
) {
  let strategy = @app.StrategyId::declared()
  let candidates : Array[BundleCandidate] = match scope.container {
    Mount(_) => [{ location: Root, strategy, }]
    Workspace =>
      scope.declared
      .iter()
      .map(d => { location: Subpath(d.path), strategy, })
      .collect()
  }
  Done({ candidates: ReadOnlyArray::from_array(candidates), problems: [], })
}

///|
/// The most top-level folders that the `legacy` strategy checks.
let legacy_folder_limit : Int32 = 64

///|
/// Strategy `legacy`: reports the root and each top-level folder with an `index.md`.
pub(all) struct LegacyStrategy {}

///|
/// Builds the `legacy` strategy.
pub fn LegacyStrategy::LegacyStrategy() -> LegacyStrategy {
  LegacyStrategy::{ }
}

///|
pub impl BundleDiscoveryStrategy for LegacyStrategy with fn id(_) {
  @app.StrategyId::legacy()
}

///|
pub impl BundleDiscoveryStrategy for LegacyStrategy with fn discover(_, scope) {
  let strategy = @app.StrategyId::legacy()
  let skip_openspec = scope.container is Workspace
  Look(scope.root.join_index(), root_looked => {
    let root : Array[BundleCandidate] = if root_looked is File {
      [{ location: Root, strategy, }]
    } else {
      []
    }
    Names(scope.root, listing => {
      match listing {
        Failed(reason) =>
          Done({
            candidates: ReadOnlyArray::from_array(root),
            problems: [ScopeUnreadable(reason~)],
          })
        Missing =>
          Done({ candidates: ReadOnlyArray::from_array(root), problems: [], })
        Entries(names) => {
          // The cap counts top-level names, as the old OKF adapter did.
          // A name is a folder candidate when it is not hidden and is a valid path.
          let eligible : Array[@app.TreePath] = []
          let sorted = names
            .iter()
            .filter(name => {
              !name.has_prefix(".") && !(skip_openspec && name == "openspec")
            })
            .collect()
          sorted.sort()
          for name in sorted {
            let parsed : @app.TreePath? = Some(@app.TreePath::TreePath(name)) catch {
              _ => None
            }
            if parsed is Some(path) {
              eligible.push(path)
            }
          }
          let limited = eligible.length() > legacy_folder_limit
          let folders = if limited {
            eligible[:legacy_folder_limit].to_owned()
          } else {
            eligible
          }
          let problems : Array[DiscoveryProblem] = if limited {
            [LimitReached(limit=legacy_folder_limit)]
          } else {
            []
          }
          legacy_folders(scope, folders, 0, root, problems, strategy)
        }
      }
    })
  })
}

///|
fn FolderPath::join_index(self : FolderPath) -> FolderPath {
  self.join(["index.md"])
}

///|
fn legacy_folders(
  scope : DiscoveryScope,
  folders : Array[@app.TreePath],
  index : Int32,
  found : Array[BundleCandidate],
  problems : Array[DiscoveryProblem],
  strategy : @app.StrategyId,
) -> Inquiry[DiscoveryResult] {
  if index >= folders.length() {
    return Done({
      candidates: ReadOnlyArray::from_array(found),
      problems: ReadOnlyArray::from_array(problems),
    })
  }
  let path = folders[index]
  Look(scope.root.join_tree(path).join_index(), looked => {
    if looked is File {
      found.push({ location: Subpath(path), strategy, })
    }
    legacy_folders(scope, folders, index + 1, found, problems, strategy)
  })
}

///|
/// Raised when a registry gets two strategies with the same id.
#derive(Eq, Debug)
pub(all) suberror DuplicateStrategy {
  DuplicateStrategy(@app.StrategyId)
}

///|
/// Ordered registry of bundle discovery strategies with unique ids.
struct BundleDiscoveryStrategies {
  list : ReadOnlyArray[&BundleDiscoveryStrategy]
}

///|
/// Builds a registry and refuses duplicate strategy ids.
pub fn BundleDiscoveryStrategies::BundleDiscoveryStrategies(
  strategies : ArrayView[&BundleDiscoveryStrategy],
) -> BundleDiscoveryStrategies raise DuplicateStrategy {
  let seen : Array[@app.StrategyId] = []
  let items : Array[&BundleDiscoveryStrategy] = []
  for strategy in strategies {
    let strategy_id = strategy.id()
    if seen.contains(strategy_id) {
      raise DuplicateStrategy(strategy_id)
    }
    seen.push(strategy_id)
    items.push(strategy)
  }
  { list: ReadOnlyArray::from_array(items), }
}

///|
/// Returns the strategies in the order that they run.
pub fn BundleDiscoveryStrategies::all(
  self : BundleDiscoveryStrategies,
) -> ReadOnlyArray[&BundleDiscoveryStrategy] {
  self.list
}

///|
/// Which strategies run for a workspace, and the roots that the user declared.
pub(all) struct DiscoveryPlan {
  okf_scan : Bool
  legacy : Bool
  declared : ReadOnlyArray[DeclaredRoot]
}

///|
/// The plan with both scans on and no declared roots.
pub fn DiscoveryPlan::default() -> DiscoveryPlan {
  { okf_scan: true, legacy: true, declared: [], }
}

///|
/// Reads `okf_version` from the frontmatter of an `index.md` text.
/// Returns `None` when the block is absent, not closed, or has no such key.
pub fn index_okf_version(text : String) -> String? {
  match @okf.split_header(text).shape {
    Block(raw~) =>
      for entry in @okf.scan_entries(raw) {
        if entry.key == "okf_version" {
          return Some(clean_scalar(entry.inline))
        }
      } nobreak {
        None
      }
    _ => None
  }
}

///|
/// Removes a trailing comment, outer spaces and one pair of matching quotes.
fn clean_scalar(inline : String) -> String {
  let value = strip_comment(inline).trim().to_owned()
  let chars = value.to_array()
  if chars.length() >= 2 {
    let first = chars[0]
    let last = chars[chars.length() - 1]
    if (first == '"' || first == '\'') && first == last {
      return String::from_array(chars[1:chars.length() - 1])
    }
  }
  value
}

///|
/// Cuts the text at the first ` #` that is outside quotes.
fn strip_comment(text : String) -> String {
  let mut quote : Char? = None
  let mut prev = ' '
  let out = StringBuilder()
  for c in text {
    match quote {
      Some(q) => if c == q { quote = None }
      None =>
        if c == '"' || c == '\'' {
          quote = Some(c)
        } else if c == '#' && (prev == ' ' || prev == '\t') {
          break
        }
    }
    out.write_char(c)
    prev = c
  }
  out.to_string()
}

///|
pub extend DeclaredRootsStrategy with BundleDiscoveryStrategy::{id, discover}

///|
pub extend LegacyStrategy with BundleDiscoveryStrategy::{id, discover}
