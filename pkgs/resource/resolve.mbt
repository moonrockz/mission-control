// `resolve_bindings`: where each resource is at this time, from the binding
// log and the state of the files. Pure: the shell reads the files and gives
// their states.

///|
/// The state of a file at a path, as the shell found it.
#derive(Eq, Debug)
pub(all) enum FileState {
  /// The folder listing has a file with the same spelling, of at most 2 MiB,
  /// and the text of the file has this fingerprint.
  Present(@text.Fingerprint)
  /// The file is larger than 2 MiB, so it has no fingerprint.
  TooLarge
  /// The folder listing has a file with the same spelling, but the shell
  /// cannot read it, so it has no fingerprint. The file is not missing: its
  /// comments stay on it.
  Unreadable
  /// The folder listing has no file with the same spelling.
  Missing
}

///|
pub extend FileState with Eq::{equal, not_equal}

///|
pub extend FileState with @debug.Debug::{to_repr}

///|
/// A move of a file that a format knows, such as the archive of an OpenSpec
/// change.
///
/// The shell first lists the folders that `folders_to_list` gives, then calls
/// `relocate` with the names of their entries.
pub(open) trait Relocator {
  /// The folders whose listings `relocate` needs for the file at `path`.
  fn folders_to_list(Self, path : WorkspacePath) -> Array[WorkspacePath]
  /// The paths where the format moves the file at `path`, at or after its last
  /// binding at `bound_at`, from the names of the entries of each listed folder.
  fn relocate(
    Self,
    path : WorkspacePath,
    bound_at : Timestamp,
    listings : Map[WorkspacePath, ReadOnlyArray[String]],
  ) -> Array[WorkspacePath]
}

///|
/// The result of the search for moved files.
#derive(Eq, Debug)
pub struct SearchResult {
  priv files : ReadOnlyArray[(WorkspacePath, @text.Fingerprint)]
  priv complete : Bool
}

///|
pub extend SearchResult with Eq::{equal, not_equal}

///|
pub extend SearchResult with @debug.Debug::{to_repr}

///|
/// Makes the result of a search: the files that it found, each with the
/// fingerprint of its text, and `complete` when no limit stopped it.
pub fn SearchResult::SearchResult(
  files : ArrayView[(WorkspacePath, @text.Fingerprint)],
  complete~ : Bool,
) -> SearchResult {
  { files: ReadOnlyArray::from_array(files), complete, }
}

///|
/// What the shell found for the bindings: the state of the file at each bound
/// path, the files that the relocators give for each resource with their
/// states, and the result of the search for moved files when the shell ran it.
///
/// The relocated files are by resource and not by path: a relocator takes the
/// time of the last binding of the resource, so two resources at one path can
/// have different files.
#derive(Eq, Debug)
pub struct BindingFacts {
  priv files : Map[WorkspacePath, FileState]
  priv relocated : Map[ResourceId, ReadOnlyArray[(WorkspacePath, FileState)]]
  priv search : SearchResult?
}

///|
pub extend BindingFacts with Eq::{equal, not_equal}

///|
pub extend BindingFacts with @debug.Debug::{to_repr}

///|
/// Makes the facts. A bound path that `files` does not have is missing, and a
/// resource that `relocated` does not have has no relocated files. The shell
/// runs the search only when the file at a bound path is missing; with no
/// search, a missing file has only the candidates of the relocators. The facts
/// keep copies of the maps, so a later change of a map does not change them.
pub fn BindingFacts::BindingFacts(
  files~ : Map[WorkspacePath, FileState],
  relocated~ : Map[ResourceId, ReadOnlyArray[(WorkspacePath, FileState)]] = Map([],
  ),
  search? : SearchResult,
) -> BindingFacts {
  { files: files.copy(), relocated: relocated.copy(), search, }
}

///|
/// Where a resource is at this time.
#derive(Eq, Debug)
pub(all) enum Resolution {
  /// The document of the resource is the file at `path`. `fingerprint` is the
  /// fingerprint for the log: the fingerprint of the file, or the fingerprint
  /// in the log when the file is larger than 2 MiB. `pending` is `true` when
  /// the log has a different path or fingerprint, so the next write appends a
  /// binding.
  Bound(
    path~ : WorkspacePath,
    fingerprint~ : @text.Fingerprint,
    pending~ : Bool,
  )
  /// The function cannot tell which file is the document. `last` is the path
  /// in the log, and `candidates` are the files that a person can select.
  Detached(last~ : WorkspacePath?, candidates~ : ReadOnlyArray[WorkspacePath])
}

///|
pub extend Resolution with Eq::{equal, not_equal}

///|
pub extend Resolution with @debug.Debug::{to_repr}

///|
/// The current binding of a resource and the paths that are excluded for it.
#derive(Eq, Debug)
pub struct CurrentBinding {
  priv last : ResourceBound
  priv excluded : ReadOnlyArray[WorkspacePath]
}

///|
pub extend CurrentBinding with Eq::{equal, not_equal}

///|
pub extend CurrentBinding with @debug.Debug::{to_repr}

///|
/// The binding event with the largest identifier.
pub fn CurrentBinding::last(self : CurrentBinding) -> ResourceBound {
  self.last
}

///|
/// The excluded paths of the resource.
pub fn CurrentBinding::excluded(
  self : CurrentBinding,
) -> ReadOnlyArray[WorkspacePath] {
  self.excluded
}

///|
/// The current binding of each resource, from the binding events in any order.
///
/// The binding event with the largest identifier gives the binding. The
/// excluded paths come from the events of the resource in the order of their
/// identifiers: each event adds its `excluded` paths and removes its own path.
pub fn current_bindings(
  events : ArrayView[ResourceBound],
) -> Map[ResourceId, CurrentBinding] {
  let sorted = events.to_owned()
  sorted.sort_by((a, b) => a.envelope.event.compare(b.envelope.event))
  let result : Map[ResourceId, CurrentBinding] = Map([])
  let excluded : Map[ResourceId, Array[WorkspacePath]] = Map([])
  for event in sorted {
    let paths = excluded.get(event.resource).unwrap_or([])
    for path in event.excluded {
      if !paths.contains(path) {
        paths.push(path)
      }
    }
    let own = event.path()
    let paths = paths.filter(path => path != own)
    excluded[event.resource] = paths
    result[event.resource] = { last: event, excluded: [], }
  }
  let ordered = result.iter().collect()
  ordered.sort_by((a, b) => a.0.compare(b.0))
  let final_result : Map[ResourceId, CurrentBinding] = Map([])
  for entry in ordered {
    let paths = excluded.get(entry.0).unwrap_or([])
    paths.sort()
    final_result[entry.0] = {
      last: entry.1.last,
      excluded: ReadOnlyArray::from_array(paths),
    }
  }
  final_result
}

///|
/// The resolved bindings and the problems.
#derive(Eq, Debug)
pub struct Resolutions {
  priv resolutions : Map[ResourceId, Resolution]
  priv problems : ReadOnlyArray[Problem]
}

///|
pub extend Resolutions with Eq::{equal, not_equal}

///|
pub extend Resolutions with @debug.Debug::{to_repr}

///|
/// The resolution of each resource of the binding log, as a new map: a change
/// of the map does not change the resolutions.
pub fn Resolutions::resolutions(
  self : Resolutions,
) -> Map[ResourceId, Resolution] {
  self.resolutions.copy()
}

///|
/// The resolution of one resource, or `None` when the log has no binding for
/// it.
pub fn Resolutions::get(
  self : Resolutions,
  resource : ResourceId,
) -> Resolution? {
  self.resolutions.get(resource)
}

///|
/// The problems, as a set.
pub fn Resolutions::problems(self : Resolutions) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// `true` when the search for moved files is necessary: the file at the bound
/// path of a resource is missing.
pub fn needs_search(
  bindings : Map[ResourceId, CurrentBinding],
  files : Map[WorkspacePath, FileState],
) -> Bool {
  bindings
  .values()
  .any(binding => files.get(binding.last.path()).unwrap_or(Missing) is Missing)
}

///|
fn add_unique(paths : Array[WorkspacePath], path : WorkspacePath) -> Unit {
  if !paths.contains(path) {
    paths.push(path)
  }
}

///|
fn sorted_paths(paths : Array[WorkspacePath]) -> ReadOnlyArray[WorkspacePath] {
  paths.sort()
  ReadOnlyArray::from_array(paths)
}

///|
/// Where each resource is at this time. For each resource with the last path
/// `L` and the last fingerprint `F`:
///
/// - The file at `L` is larger than 2 MiB: bound at `L`, the fingerprint in the
///   log stays, with a problem. The relocators are not asked.
/// - The file at `L` is in the listing but the shell cannot read it: the same,
///   with a different problem. A copy never takes the comments while the shell
///   cannot tell that the first document is gone.
/// - The file at `L` has `F`: bound at `L`.
/// - The file at `L` has a different fingerprint: when a relocator gives a file
///   that exists, is at most 2 MiB and is not excluded, the resource is
///   detached with `L` and those files as candidates (a new file can have the
///   old path). Otherwise it is bound at `L` with the new fingerprint pending
///   (an edit).
/// - The file at `L` is missing: the candidates are the files with `F` and the
///   extension of `L` that the search found and the files of the relocators
///   that exist and are at most 2 MiB, without the excluded paths. The search
///   of the shell reads the files of each missing extension together, so a file
///   with another extension is never a move. Extensions compare in ASCII lower
///   case (`WorkspacePath::extension_key`), so `Guide.MD` to `Guide.md` is a
///   move. Exactly one candidate of a complete
///   search is a move: bound there, repair pending. Otherwise the resource is
///   detached with the candidates, and an incomplete search adds a problem.
///
/// A copy of a document thus never takes the comments while the first document
/// is at its path.
pub fn resolve_bindings(
  bindings : Map[ResourceId, CurrentBinding],
  facts : BindingFacts,
) -> Resolutions {
  let resolutions : Map[ResourceId, Resolution] = Map([])
  let problems : Array[Problem] = []
  let ordered = bindings.iter().collect()
  ordered.sort_by((a, b) => a.0.compare(b.0))
  for entry in ordered {
    let (resource, binding) = entry
    let last = binding.last.path()
    let logged = binding.last.fingerprint
    let excluded = binding.excluded
    let relocated_files = facts.relocated.get(resource).unwrap_or([])
    let relocated = relocated_files
      .iter()
      .filter(file => file.1 is Present(_) && !excluded.contains(file.0))
      .map(file => file.0)
      .to_array()
    let resolution = match facts.files.get(last).unwrap_or(Missing) {
      TooLarge => {
        problems.push(DocumentTooLarge(resource~, path=last))
        Bound(path=last, fingerprint=logged, pending=false)
      }
      Unreadable => {
        problems.push(DocumentUnreadable(resource~, path=last))
        Bound(path=last, fingerprint=logged, pending=false)
      }
      Present(fingerprint) if fingerprint == logged =>
        Bound(path=last, fingerprint~, pending=false)
      Present(fingerprint) => {
        let candidates = relocated.filter(path => path != last)
        if candidates.is_empty() {
          Bound(path=last, fingerprint~, pending=true)
        } else {
          let all = [last]
          for path in candidates {
            add_unique(all, path)
          }
          Detached(last=Some(last), candidates=sorted_paths(all))
        }
      }
      Missing => {
        // Each candidate with the fingerprint of its text.
        let found : Map[WorkspacePath, @text.Fingerprint] = Map([])
        let complete = match facts.search {
          Some(search) => {
            let extension = last.extension_key()
            for file in search.files {
              if file.1 == logged &&
                file.0.extension_key() == extension &&
                !excluded.contains(file.0) {
                found[file.0] = file.1
              }
            }
            search.complete
          }
          None => true
        }
        for file in relocated_files {
          if file.1 is Present(fingerprint) && !excluded.contains(file.0) {
            found[file.0] = fingerprint
          }
        }
        let candidates = found.keys().collect()
        if !complete {
          problems.push(SearchIncomplete(resource~))
          Detached(last=Some(last), candidates=sorted_paths(candidates))
        } else if candidates.length() == 1 {
          Bound(
            path=candidates[0],
            fingerprint=found[candidates[0]],
            pending=true,
          )
        } else {
          Detached(last=Some(last), candidates=sorted_paths(candidates))
        }
      }
    }
    resolutions[resource] = resolution
  }
  { resolutions, problems: problem_set(problems), }
}
