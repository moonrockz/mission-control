///|
/// One bundle root that the user declared in a Project or Local file.
#derive(Eq, Debug)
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
#derive(Eq, Debug)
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
          sorted.sort_by(compare_names)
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
#derive(Eq, Debug)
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
/// The deepest folder level that the `okf-scan` strategy enters. The scope root has depth 0.
let okf_scan_depth_limit : Int32 = 32

///|
/// The most folders that the `okf-scan` strategy visits in one scope.
let okf_scan_folder_limit : Int32 = 8192

///|
/// Strategy `okf-scan`: walks the scope and reports each folder with an OKF `index.md`.
pub(all) struct OkfScanStrategy {}

///|
/// Builds the `okf-scan` strategy.
pub fn OkfScanStrategy::OkfScanStrategy() -> OkfScanStrategy {
  OkfScanStrategy::{ }
}

///|
pub impl BundleDiscoveryStrategy for OkfScanStrategy with fn id(_) {
  @app.StrategyId::okf_scan()
}

///|
/// The state of one `okf-scan` walk.
priv struct ScanState {
  found : Array[BundleCandidate]
  problems : Array[DiscoveryProblem]
  mut visited : Int32
  mut stopped : Bool
}

///|
pub impl BundleDiscoveryStrategy for OkfScanStrategy with fn discover(_, scope) {
  let state : ScanState = {
    found: [],
    problems: [],
    visited: 0,
    stopped: false,
  }
  scan_folder(scope, [], state).map(_ => {
    candidates: ReadOnlyArray::from_array(state.found),
    problems: ReadOnlyArray::from_array(state.problems),
  })
}

///|
/// True when a folder name is hidden or is a build or dependency folder.
fn is_skipped_folder(name : String) -> Bool {
  name.has_prefix(".") ||
  name == "node_modules" ||
  name == "_build" ||
  name == "target"
}

///|
/// Orders names by character, not by length first, so the walk order is the same on each target.
fn compare_names(a : String, b : String) -> Int32 {
  let left = a.to_array()
  let right = b.to_array()
  let shared = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  for i in 0..<shared {
    if left[i] != right[i] {
      return if left[i].to_int() < right[i].to_int() { -1 } else { 1 }
    }
  }
  left.length() - right.length()
}

///|
/// True when `path` is the scope root or is below it.
fn is_within(root : FolderPath, path : FolderPath) -> Bool {
  let root_key = root.canonical_key()
  let path_key = path.canonical_key()
  if path_key == root_key {
    return true
  }
  let prefix = if root_key.has_suffix("/") || root_key.has_suffix("\\") {
    root_key
  } else {
    root_key + root.separator()
  }
  path_key.has_prefix(prefix)
}

///|
fn add_problem(state : ScanState, problem : DiscoveryProblem) -> Unit {
  if !state.problems.contains(problem) {
    state.problems.push(problem)
  }
}

///|
/// Visits one folder. `rel` is the list of names from the scope root.
fn scan_folder(
  scope : DiscoveryScope,
  rel : Array[String],
  state : ScanState,
) -> Inquiry[Unit] {
  if state.stopped {
    return Done(())
  }
  let folder = scope.root.join(rel)
  let is_root = rel.is_empty()
  RealPath(folder, answer => {
    match answer {
      Missing => Done(())
      TimedOut => {
        if is_root {
          add_problem(state, ScopeUnreadable(reason="timed out"))
        }
        Done(())
      }
      Failed(reason) => {
        if is_root {
          add_problem(state, ScopeUnreadable(reason~))
        }
        Done(())
      }
      Resolved(real) =>
        if !is_within(scope.real_root, real) {
          Done(())
        } else if state.visited >= okf_scan_folder_limit {
          state.stopped = true
          add_problem(state, LimitReached(limit=okf_scan_folder_limit))
          Done(())
        } else {
          state.visited += 1
          ReadFile(folder.join_index(), text => {
            match text {
              Found(content) if index_okf_version(content) is Some(_) => {
                let location : @app.BundleLocation? = if is_root {
                  Some(Root)
                } else {
                  Some(Subpath(@app.TreePath::TreePath(rel.join("/")))) catch {
                    _ => None
                  }
                }
                if location is Some(location) {
                  state.found.push({
                    location,
                    strategy: @app.StrategyId::okf_scan(),
                  })
                }
                Done(())
              }
              _ => scan_children(scope, rel, state)
            }
          })
        }
    }
  })
}

///|
/// Lists the folder and visits each child folder in sorted name order.
fn scan_children(
  scope : DiscoveryScope,
  rel : Array[String],
  state : ScanState,
) -> Inquiry[Unit] {
  let folder = scope.root.join(rel)
  Names(folder, listing => {
    match listing {
      Failed(reason) => {
        if rel.is_empty() {
          add_problem(state, ScopeUnreadable(reason~))
        }
        Done(())
      }
      Missing => Done(())
      Entries(names) => {
        let eligible : Array[String] = names
          .iter()
          .filter(name => !is_skipped_folder(name))
          .collect()
        eligible.sort_by(compare_names)
        scan_child_at(scope, rel, eligible, 0, state)
      }
    }
  })
}

///|
fn scan_child_at(
  scope : DiscoveryScope,
  rel : Array[String],
  names : Array[String],
  index : Int32,
  state : ScanState,
) -> Inquiry[Unit] {
  if state.stopped || index >= names.length() {
    return Done(())
  }
  let name = names[index]
  Look(scope.root.join(rel + [name]), looked => {
    if looked is Folder {
      if rel.length() >= okf_scan_depth_limit {
        add_problem(state, LimitReached(limit=okf_scan_depth_limit))
        Done(())
      } else {
        scan_folder(scope, rel + [name], state).then(_ => {
          scan_child_at(scope, rel, names, index + 1, state)
        })
      }
    } else {
      scan_child_at(scope, rel, names, index + 1, state)
    }
  })
}

///|
/// The strategies that run for each scope, in order: `declared`, `okf-scan`, `legacy`.
pub fn default_bundle_strategies() -> BundleDiscoveryStrategies {
  BundleDiscoveryStrategies::BundleDiscoveryStrategies([
    DeclaredRootsStrategy::DeclaredRootsStrategy(),
    OkfScanStrategy::OkfScanStrategy(),
    LegacyStrategy::LegacyStrategy(),
  ]) catch {
    // The three ids differ, so the registry cannot refuse them.
    _ => abort("default bundle strategies have a duplicate id")
  }
}

///|
pub extend DeclaredRootsStrategy with BundleDiscoveryStrategy::{id, discover}

///|
pub extend LegacyStrategy with BundleDiscoveryStrategy::{id, discover}

///|
pub extend OkfScanStrategy with BundleDiscoveryStrategy::{id, discover}
