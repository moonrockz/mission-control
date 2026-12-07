// The comments of a workspace: the threads of each document and of each detached
// resource, from the resolved bindings and the threads.

///|
/// A document with comments: its path, the resources bound to it and their
/// threads.
#derive(Eq, Debug)
pub struct DocumentComments {
  priv path : WorkspacePath
  priv resources : ReadOnlyArray[ResourceId]
  priv threads : ReadOnlyArray[Thread]
}

///|
pub extend DocumentComments with Eq::{equal, not_equal}

///|
pub extend DocumentComments with @debug.Debug::{to_repr}

///|
/// The path of the document.
pub fn DocumentComments::path(self : DocumentComments) -> WorkspacePath {
  self.path
}

///|
/// The resources bound to the document, smallest first.
pub fn DocumentComments::resources(
  self : DocumentComments,
) -> ReadOnlyArray[ResourceId] {
  self.resources
}

///|
/// The threads of the document, in the order of their identifiers.
pub fn DocumentComments::threads(
  self : DocumentComments,
) -> ReadOnlyArray[Thread] {
  self.threads
}

///|
/// A resource whose document the repair cannot find.
#derive(Eq, Debug)
pub struct DetachedResource {
  priv resource : ResourceId
  priv last : WorkspacePath?
  priv candidates : ReadOnlyArray[WorkspacePath]
  priv threads : ReadOnlyArray[Thread]
}

///|
pub extend DetachedResource with Eq::{equal, not_equal}

///|
pub extend DetachedResource with @debug.Debug::{to_repr}

///|
/// The resource.
pub fn DetachedResource::resource(self : DetachedResource) -> ResourceId {
  self.resource
}

///|
/// The last path of the resource in the binding log, or `None` when the log
/// has no binding for it.
pub fn DetachedResource::last(self : DetachedResource) -> WorkspacePath? {
  self.last
}

///|
/// The files that a person can attach the resource to.
pub fn DetachedResource::candidates(
  self : DetachedResource,
) -> ReadOnlyArray[WorkspacePath] {
  self.candidates
}

///|
/// The threads of the resource.
pub fn DetachedResource::threads(
  self : DetachedResource,
) -> ReadOnlyArray[Thread] {
  self.threads
}

///|
/// The comments of a workspace.
#derive(Eq, Debug)
pub struct WorkspaceView {
  priv documents : ReadOnlyArray[DocumentComments]
  priv detached : ReadOnlyArray[DetachedResource]
  priv problems : ReadOnlyArray[Problem]
}

///|
pub extend WorkspaceView with Eq::{equal, not_equal}

///|
pub extend WorkspaceView with @debug.Debug::{to_repr}

///|
/// The documents that have comments, in the order of their paths.
pub fn WorkspaceView::documents(
  self : WorkspaceView,
) -> ReadOnlyArray[DocumentComments] {
  self.documents
}

///|
/// The detached resources that have comments, in the order of their identifiers.
pub fn WorkspaceView::detached(
  self : WorkspaceView,
) -> ReadOnlyArray[DetachedResource] {
  self.detached
}

///|
/// The problems, as a set.
pub fn WorkspaceView::problems(self : WorkspaceView) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// The comments of a workspace.
///
/// A thread is on the document of its resource when the resource is bound,
/// and on a detached resource otherwise. A thread whose resource has no
/// binding is on a detached resource without a last path, with a problem, so no
/// thread is absent because of its binding. A resource without a thread is not
/// in the view. The problems are those of the resolutions, of the threads and
/// `extra`.
pub fn workspace_view(
  resolutions : Resolutions,
  threads : Threads,
  extra~ : ArrayView[Problem] = [],
) -> WorkspaceView {
  let problems : Array[Problem] = resolutions.problems.iter().collect() +
    threads.problems.iter().collect() +
    extra.to_owned()
  let by_resource : Map[ResourceId, Array[Thread]] = Map([])
  for thread in threads.threads {
    let resource = thread.resource()
    match by_resource.get(resource) {
      Some(list) => list.push(thread)
      None => by_resource[resource] = [thread]
    }
  }
  let documents : Map[WorkspacePath, (Array[ResourceId], Array[Thread])] = Map([])
  let detached : Array[DetachedResource] = []
  let resources = by_resource.iter().collect()
  resources.sort_by((a, b) => a.0.compare(b.0))
  for entry in resources {
    let (resource, list) = entry
    match resolutions.get(resource) {
      Some(Bound(path~, ..)) =>
        match documents.get(path) {
          Some(document) => {
            document.0.push(resource)
            for thread in list {
              document.1.push(thread)
            }
          }
          None => documents[path] = ([resource], list.copy())
        }
      Some(Detached(last~, candidates~)) =>
        detached.push({
          resource,
          last,
          candidates,
          threads: ReadOnlyArray::from_array(list),
        })
      None => {
        problems.push(ResourceWithoutBinding(resource~))
        detached.push({
          resource,
          last: None,
          candidates: [],
          threads: ReadOnlyArray::from_array(list),
        })
      }
    }
  }
  let paths = documents.iter().collect()
  paths.sort_by((a, b) => a.0.compare(b.0))
  let document_list = paths.map(entry => {
    let (path, (ids, list)) = entry
    ids.sort()
    list.sort_by((a, b) => a.id().compare(b.id()))
    {
      path,
      resources: ReadOnlyArray::from_array(ids),
      threads: ReadOnlyArray::from_array(list),
    }
  })
  {
    documents: ReadOnlyArray::from_array(document_list),
    detached: ReadOnlyArray::from_array(detached),
    problems: problem_set(problems),
  }
}

///|
/// The resource for a new comment on the file at `path`: the resource with the
/// smallest identifier that is bound there, or `None` when no resource is.
pub fn resource_at(
  resolutions : Resolutions,
  path : WorkspacePath,
) -> ResourceId? {
  let bound = resolutions.resolutions
    .iter()
    .filter(entry => entry.1 is Bound(path=bound_path, ..) && bound_path == path)
    .map(entry => entry.0)
    .collect()
  bound.sort()
  bound.get(0)
}

///|
/// A binding that the next write appends: a resource that moved, or whose
/// document changed.
#derive(Eq, Debug)
pub(all) struct PendingBinding {
  resource : ResourceId
  path : WorkspacePath
  fingerprint : @text.Fingerprint
}

///|
pub extend PendingBinding with Eq::{equal, not_equal}

///|
pub extend PendingBinding with @debug.Debug::{to_repr}

///|
/// The bindings that the next write appends: each bound resource whose path or
/// fingerprint is different from the log, in the order of the resources.
pub fn pending_bindings(resolutions : Resolutions) -> Array[PendingBinding] {
  let result = resolutions.resolutions
    .iter()
    .filter_map(entry => {
      match entry.1 {
        Bound(path~, fingerprint~, pending=true) =>
          Some({ resource: entry.0, path, fingerprint, })
        _ => None
      }
    })
    .collect()
  result.sort_by((a, b) => a.resource.compare(b.resource))
  result
}
