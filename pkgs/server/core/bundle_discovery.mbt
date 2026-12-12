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
/// A place that a strategy proposes as a bundle. The composer records the id
/// of the strategy that gave it.
pub(all) struct BundleCandidate {
  location : @app.BundleLocation
}

///|
/// A problem that stops a strategy from searching a scope completely.
#derive(Eq, Debug)
pub(all) enum DiscoveryProblem {
  LimitReached(limit~ : @app.DiscoveryLimit)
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
  let candidates : Array[BundleCandidate] = match scope.container {
    Mount(_) => [{ location: Root, }]
    Workspace =>
      scope.declared.iter().map(d => { location: Subpath(d.path), }).collect()
  }
  Done({ candidates: ReadOnlyArray::from_array(candidates), problems: [], })
}

///|
/// The most top-level names that the `legacy` strategy checks: the first names
/// in character order that are not hidden. Files are included in this count.

///|
/// The most top-level names that the legacy strategy inspects in one scope.
pub let legacy_folder_limit : Int32 = 64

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
  let skip_openspec = scope.container is Workspace
  Look(scope.root.join_index(), root_looked => {
    let root : Array[BundleCandidate] = if root_looked is File {
      [{ location: Root, }]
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
            [LimitReached(limit=Names(legacy_folder_limit))]
          } else {
            []
          }
          legacy_folders(scope, folders, 0, root, problems)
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
      found.push({ location: Subpath(path), })
    }
    legacy_folders(scope, folders, index + 1, found, problems)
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
/// Returns `None` when the block is absent, not closed, has no such key, or
/// has an empty value.
pub fn index_okf_version(text : String) -> String? {
  match @okf.split_header(text).shape {
    Block(raw~) =>
      for entry in @okf.scan_entries(raw) {
        if entry.key == "okf_version" {
          let version = clean_scalar(entry.inline).trim().to_owned()
          return if version.is_empty() { None } else { Some(version) }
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
pub let okf_scan_depth_limit : Int32 = 32

///|
/// The most folders that the `okf-scan` strategy visits in one scope.
pub let okf_scan_folder_limit : Int32 = 8192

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
  /// The canonical keys of the real paths of the visited folders.
  seen : Map[String, Unit]
  /// The links to folders, as names from the scope root. The walk visits them
  /// after the other folders, so that a folder gets its real location first.
  links : Array[Array[String]]
  mut visited : Int32
  mut stopped : Bool
}

///|
pub impl BundleDiscoveryStrategy for OkfScanStrategy with fn discover(_, scope) {
  RealPath(scope.root, answer => {
    // Make the state in the first step, so that each run of the inquiry
    // starts with a new state.
    let state : ScanState = {
      found: [],
      problems: [],
      seen: Map([]),
      links: [],
      visited: 0,
      stopped: false,
    }
    visit_folder(scope, [], None, answer, state, link_ok=false)
    .then(_ => scan_links(scope, 0, state))
    .map(_ => {
      candidates: ReadOnlyArray::from_array(state.found),
      problems: ReadOnlyArray::from_array(state.problems),
    })
  })
}

///|
/// True when a folder name is hidden or is a build or dependency folder. The
/// discovery of bundles and the search for moved documents skip such a folder.
pub fn is_skipped_folder(name : String) -> Bool {
  name.has_prefix(".") ||
  name == "node_modules" ||
  name == "_build" ||
  name == "target"
}

///|
/// Orders names by character, not by length first, so the walk order is the same on each target.
pub fn compare_names(a : String, b : String) -> Int32 {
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
fn add_problem(state : ScanState, problem : DiscoveryProblem) -> Unit {
  if !state.problems.contains(problem) {
    state.problems.push(problem)
  }
}

///|
/// Reads the `index.md` of `folder` only when its real path is inside
/// `real_root`. Gives `None` when the file is missing, cannot be read, cannot
/// be resolved, or is a link to a file outside `real_root`.
fn read_contained_index(
  folder : FolderPath,
  real_root : FolderPath,
) -> Inquiry[String?] {
  let index = folder.join_index()
  RealPath(index, answer => {
    match answer {
      Resolved(real) if real_root.contains(real) =>
        ReadFile(index, text => {
          match text {
            Found(content) => Done(Some(content))
            Missing | TooLarge | TimedOut | Failed(_) => Done(None)
          }
        })
      Resolved(_) | Missing | TimedOut | Failed(_) => Done(None)
    }
  })
}

///|
/// Visits one folder. `rel` is the list of names from the scope root, and
/// `parent_real` is the real path of the folder that holds it.
fn scan_folder(
  scope : DiscoveryScope,
  rel : Array[String],
  parent_real : FolderPath,
  state : ScanState,
) -> Inquiry[Unit] {
  if state.stopped {
    return Done(())
  }
  RealPath(scope.root.join(rel), answer => {
    visit_folder(scope, rel, Some(parent_real), answer, state, link_ok=false)
  })
}

///|
/// Visits the links that the walk put aside, in the order that it found them.
/// The walk adds the links inside a linked folder to the end of the list.
fn scan_links(
  scope : DiscoveryScope,
  at : Int32,
  state : ScanState,
) -> Inquiry[Unit] {
  if state.stopped || at >= state.links.length() {
    return Done(())
  }
  let rel = state.links[at]
  RealPath(scope.root.join(rel), answer => {
    visit_folder(scope, rel, None, answer, state, link_ok=true)
  }).then(_ => scan_links(scope, at + 1, state))
}

///|
/// Visits one folder from the answer to its real path. A folder is a link when
/// its real path is not the real path of its parent plus its name. When
/// `link_ok` is false, the walk puts a link aside for later. The walk does not
/// visit a real folder two times.
fn visit_folder(
  scope : DiscoveryScope,
  rel : Array[String],
  parent_real : FolderPath?,
  answer : RealPathAnswer,
  state : ScanState,
  link_ok~ : Bool,
) -> Inquiry[Unit] {
  let is_root = rel.is_empty()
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
    Resolved(real) => {
      if !scope.real_root.contains(real) {
        return Done(())
      }
      if !link_ok &&
        parent_real is Some(parent) &&
        rel.last() is Some(name) &&
        !parent.join([name]).same_folder(real) {
        state.links.push(rel)
        return Done(())
      }
      let key = real.canonical_key()
      if state.seen.contains(key) {
        return Done(())
      }
      if state.visited >= okf_scan_folder_limit {
        state.stopped = true
        add_problem(state, LimitReached(limit=Folders(okf_scan_folder_limit)))
        return Done(())
      }
      state.seen.set(key, ())
      state.visited += 1
      read_contained_index(scope.root.join(rel), scope.real_root).then(text => {
        match text {
          Some(content) if index_okf_version(content) is Some(_) => {
            let location : @app.BundleLocation? = if is_root {
              Some(Root)
            } else {
              Some(Subpath(@app.TreePath::TreePath(rel.join("/")))) catch {
                _ => None
              }
            }
            if location is Some(location) {
              state.found.push({ location, })
            }
            Done(())
          }
          _ => scan_children(scope, rel, real, state)
        }
      })
    }
  }
}

///|
/// Lists the folder and visits each child folder in sorted name order.
fn scan_children(
  scope : DiscoveryScope,
  rel : Array[String],
  real : FolderPath,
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
        scan_child_at(scope, rel, real, eligible, 0, state)
      }
    }
  })
}

///|
fn scan_child_at(
  scope : DiscoveryScope,
  rel : Array[String],
  real : FolderPath,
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
        add_problem(state, LimitReached(limit=Depth(okf_scan_depth_limit)))
        Done(())
      } else {
        scan_folder(scope, rel + [name], real, state).then(_ => {
          scan_child_at(scope, rel, real, names, index + 1, state)
        })
      }
    } else {
      scan_child_at(scope, rel, real, names, index + 1, state)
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
/// A discovery scope with the access and the root name that its bundles get.
pub(all) struct BundleScope {
  scope : DiscoveryScope
  access : @app.SourceAccess
  /// The name of the bundle at the scope root: `kb-root` for the workspace,
  /// the mount name for a mount.
  root_name : @app.SourceName
}

///|
/// True when the plan lets the strategy run. The plan cannot turn off `declared`
/// or a strategy that it does not know.
fn DiscoveryPlan::runs(
  self : DiscoveryPlan,
  strategy : @app.StrategyId,
) -> Bool {
  if strategy == @app.StrategyId::okf_scan() {
    self.okf_scan
  } else if strategy == @app.StrategyId::legacy() {
    self.legacy
  } else {
    true
  }
}

///|
/// One location in one scope, and the strategies that found it.
priv struct MergedCandidate {
  scope : BundleScope
  location : @app.BundleLocation
  found_by : Array[@app.StrategyId]
}

///|
/// A bundle, and its real path when its status is `Available`. `direct` is
/// true when the location is the real path and not a link to it.
priv struct CheckedBundle {
  bundle : DomainBundleSource
  real : FolderPath?
  direct : Bool
}

///|
/// What one strategy found in one scope.
priv struct StrategyRun {
  scope : BundleScope
  strategy : @app.StrategyId
  result : DiscoveryResult
}

///|
/// Runs the enabled strategies in each scope, merges the candidates, sets the
/// kind and status of each bundle from its folder, and keeps one bundle for
/// each real folder. Gives the bundles sorted by container key, then location
/// key, and the problems of the strategies. Each run of the inquiry makes new
/// state, so the same inquiry can run more than once.
pub fn discover_bundles(
  workspace_id : @app.WorkspaceId,
  scopes : ReadOnlyArray[BundleScope],
  strategies : BundleDiscoveryStrategies,
  plan : DiscoveryPlan,
) -> Inquiry[
  (ReadOnlyArray[DomainBundleSource], ReadOnlyArray[@app.SourceProblem]),
] {
  let order : Array[@app.StrategyId] = strategies
    .all()
    .iter()
    .map(s => s.id())
    .collect()
  let enabled : Array[&BundleDiscoveryStrategy] = strategies
    .all()
    .iter()
    .filter(s => plan.runs(s.id()))
    .collect()
  run_strategies(scopes, enabled, 0, 0).then(runs => {
    let (merged, problems) = merge_runs(runs)
    check_bundles(workspace_id, merged, order, 0).map(checked => {
      (
        ReadOnlyArray::from_array(one_bundle_for_each_folder(checked, order)),
        ReadOnlyArray::from_array(problems),
      )
    })
  })
}

///|
/// Runs the strategy at `strategy_index` in the scope at `scope_index`, then
/// the next ones. Gives the runs in order.
fn run_strategies(
  scopes : ReadOnlyArray[BundleScope],
  strategies : Array[&BundleDiscoveryStrategy],
  scope_index : Int32,
  strategy_index : Int32,
) -> Inquiry[Array[StrategyRun]] {
  if scope_index >= scopes.length() {
    return Done([])
  }
  if strategy_index >= strategies.length() {
    return run_strategies(scopes, strategies, scope_index + 1, 0)
  }
  let bundle_scope = scopes[scope_index]
  let strategy = strategies[strategy_index]
  strategy
  .discover(bundle_scope.scope)
  .then(result => {
    let run : StrategyRun = {
      scope: bundle_scope,
      strategy: strategy.id(),
      result,
    }
    run_strategies(scopes, strategies, scope_index, strategy_index + 1).map(rest => {
      [run] + rest
    })
  })
}

///|
/// Merges the candidates of the runs by container and location, and records
/// the id of the strategy that ran. Gives the problems of the runs with their
/// strategy and container.
fn merge_runs(
  runs : Array[StrategyRun],
) -> (Array[MergedCandidate], Array[@app.SourceProblem]) {
  let merged : Array[MergedCandidate] = []
  let problems : Array[@app.SourceProblem] = []
  let index : Map[(String, String), Int32] = Map([])
  for run in runs {
    let container = run.scope.scope.container
    for candidate in run.result.candidates {
      let key = (container.key(), candidate.location.key())
      match index.get(key) {
        Some(at) =>
          if !merged[at].found_by.contains(run.strategy) {
            merged[at].found_by.push(run.strategy)
          }
        None => {
          index.set(key, merged.length())
          merged.push({
            scope: run.scope,
            location: candidate.location,
            found_by: [run.strategy],
          })
        }
      }
    }
    for problem in run.result.problems {
      problems.push(
        source_problem_of(problem, strategy=run.strategy, container~),
      )
    }
  }
  (merged, problems)
}

///|
/// Adds the strategy and the container to a strategy problem.
fn source_problem_of(
  problem : DiscoveryProblem,
  strategy~ : @app.StrategyId,
  container~ : @app.BundleContainer,
) -> @app.SourceProblem {
  match problem {
    LimitReached(limit~) => DiscoveryLimitReached(strategy~, container~, limit~)
    ScopeUnreadable(reason~) =>
      DiscoveryScopeUnreadable(strategy~, container~, reason~)
  }
}

///|
/// Sorts strategy ids in registry order. An id that is not in the registry goes last.
fn in_registry_order(
  ids : Array[@app.StrategyId],
  order : Array[@app.StrategyId],
) -> ReadOnlyArray[@app.StrategyId] {
  let rank = fn(id : @app.StrategyId) -> Int32 {
    match order.search(id) {
      Some(at) => at
      None => order.length()
    }
  }
  let sorted = ids.copy()
  sorted.sort_by((a, b) => rank(a) - rank(b))
  ReadOnlyArray::from_array(sorted)
}

///|
fn check_bundles(
  workspace_id : @app.WorkspaceId,
  merged : Array[MergedCandidate],
  order : Array[@app.StrategyId],
  at : Int32,
) -> Inquiry[Array[CheckedBundle]] {
  if at >= merged.length() {
    return Done([])
  }
  check_bundle(workspace_id, merged[at], order).then(bundle => {
    check_bundles(workspace_id, merged, order, at + 1).map(rest => {
      [bundle] + rest
    })
  })
}

///|
/// Sets the status and the kind of one bundle. The composer reads `index.md`
/// only in a folder whose real path is inside the real path of the scope root.
fn check_bundle(
  workspace_id : @app.WorkspaceId,
  candidate : MergedCandidate,
  order : Array[@app.StrategyId],
) -> Inquiry[CheckedBundle] {
  let scope = candidate.scope.scope
  let (folder, real_location, name) = match candidate.location {
    Root => (scope.root, scope.real_root, candidate.scope.root_name)
    Subpath(path) =>
      (
        scope.root.join_tree(path),
        scope.real_root.join_tree(path),
        source_name_of_slug(path.segments().last().unwrap_or(""), "kb"),
      )
  }
  let make = fn(
    kind : @app.BundleKind,
    status : @app.BundleStatus,
    real : FolderPath?,
  ) -> CheckedBundle {
    {
      bundle: {
        id: source_id_bundle(
          workspace_id,
          scope.container,
          candidate.location,
          name,
        ),
        name,
        kind,
        container: scope.container,
        location: candidate.location,
        path: folder,
        access: candidate.scope.access,
        status,
        found_by: in_registry_order(candidate.found_by, order),
      },
      real,
      direct: real is Some(real) && real.same_folder(real_location),
    }
  }
  RealPath(folder, answer => {
    match answer {
      Missing => Done(make(Folder, Unavailable("folder missing"), None))
      TimedOut =>
        Done(make(Folder, Unavailable("resolving real path timed out"), None))
      Failed(reason) => Done(make(Folder, Unavailable(reason), None))
      Resolved(real) =>
        if !scope.real_root.contains(real) {
          Done(make(Folder, EscapesContainer, None))
        } else {
          Look(folder, looked => {
            match looked {
              Folder =>
                read_contained_index(folder, scope.real_root).map(text => {
                  let kind : @app.BundleKind = match
                    text.bind(index_okf_version) {
                    Some(version) => Okf(version~)
                    None => Folder
                  }
                  make(kind, Available, Some(real))
                })
              File => Done(make(Folder, Unavailable("not a folder"), None))
              Missing => Done(make(Folder, Unavailable("folder missing"), None))
              TimedOut =>
                Done(
                  make(
                    Folder,
                    Unavailable("checking the folder timed out"),
                    None,
                  ),
                )
              Failed(reason) => Done(make(Folder, Unavailable(reason), None))
            }
          })
        }
    }
  })
}

///|
/// Orders bundles by container key, then location key, in character order.
fn compare_bundles(a : DomainBundleSource, b : DomainBundleSource) -> Int32 {
  let by_container = compare_names(a.container.key(), b.container.key())
  if by_container != 0 {
    by_container
  } else {
    compare_names(a.location.key(), b.location.key())
  }
}

///|
/// The rank of a bundle when two bundles have one real folder. A lower rank
/// wins: a bundle in a mount before a bundle in the workspace, then a location
/// that is the real path before a link to it.
fn CheckedBundle::rank(self : CheckedBundle) -> Int32 {
  let container = if self.bundle.container is Mount(_) { 0 } else { 2 }
  let link = if self.direct { 0 } else { 1 }
  container + link
}

///|
/// Keeps one `Available` bundle for each real folder. The bundle with the
/// lowest rank stays. For the same rank, the first bundle in container and
/// location order stays. The kept bundle gets the strategies of all. Bundles
/// that are not `Available` stay as they are.
fn one_bundle_for_each_folder(
  checked : Array[CheckedBundle],
  order : Array[@app.StrategyId],
) -> Array[DomainBundleSource] {
  let sorted = checked.copy()
  sorted.sort_by((a, b) => compare_bundles(a.bundle, b.bundle))
  let kept : Array[CheckedBundle] = []
  let by_real : Map[String, Int32] = Map([])
  for item in sorted {
    match item.real {
      None => kept.push(item)
      Some(real) => {
        let key = real.canonical_key()
        match by_real.get(key) {
          None => {
            by_real.set(key, kept.length())
            kept.push(item)
          }
          Some(at) => {
            let first = kept[at]
            let winner = if item.rank() < first.rank() { item } else { first }
            let strategies = first.bundle.found_by.iter().collect()
            for strategy in item.bundle.found_by {
              if !strategies.contains(strategy) {
                strategies.push(strategy)
              }
            }
            kept[at] = {
              ..winner,
              bundle: {
                ..winner.bundle,
                found_by: in_registry_order(strategies, order),
              },
            }
          }
        }
      }
    }
  }
  let bundles = kept.map(item => item.bundle)
  bundles.sort_by(compare_bundles)
  bundles
}

///|
pub extend DeclaredRootsStrategy with BundleDiscoveryStrategy::{id, discover}

///|
pub extend LegacyStrategy with BundleDiscoveryStrategy::{id, discover}

///|
pub extend OkfScanStrategy with BundleDiscoveryStrategy::{id, discover}
