// The planning documents of a workspace: milestones, workstreams and roadmaps
// (`add-planning-concepts`). The server and the command read them with the
// loader of the product catalog, so both find the same documents.

///|
/// The bundles and the mounts of a workspace for the planning rules. Each bundle
/// has its stable name, such as `kb/plans` or `shared:auth`. `run_dir` gives a
/// folder of this machine in the store of the run that reports, if any, and
/// `in_run` tells if the run has the bundle of that folder beside the others.
pub fn LoadedWorkspaceProducts::planning_workspace(
  self : LoadedWorkspaceProducts,
  run_dir~ : (FolderPath) -> @okf.StoreDir?,
  in_run~ : (FolderPath) -> Bool = _ => false,
) -> @planning.PlanningWorkspace {
  @planning.PlanningWorkspace(
    self.bundles
    .iter()
    .map(entry => @planning.PlanningBundle::{
      name: entry.stable_label,
      bundle: entry.bundle,
      run_root: run_dir(entry.source.path),
      in_run: in_run(entry.source.path),
    })
    .collect(),
  )
}

///|
/// The folder in a store that has the workspace root as its root, such as the
/// store of the scorecards.
pub fn workspace_run_dir(
  workspace_root : FolderPath,
  folder : FolderPath,
) -> @okf.StoreDir? {
  guard workspace_root.contains(folder) else { return None }
  let names = folder.names()[workspace_root.names().length():].to_owned()
  if names.is_empty() {
    Some(@okf.StoreDir::root())
  } else {
    Some(@okf.StoreDir(names.join("/"))) catch {
      _ => None
    }
  }
}

///|
/// Reads the bundles and the mounts of a workspace root with the sources that
/// the server finds for that folder, for a command that has no server.
pub fn load_root_planning_workspace(
  root : FolderPath,
  host_env : HostEnv,
  types~ : @types.TypeIndex,
  run_dir~ : (FolderPath) -> @okf.StoreDir?,
  in_run~ : (FolderPath) -> Bool = _ => false,
) -> Inquiry[@planning.PlanningWorkspace] {
  load_root_sources(root, host_env).then(sources => {
    load_workspace_product_bundles(root, sources, types~).map(loaded => {
      loaded.planning_workspace(run_dir~, in_run~)
    })
  })
}
