// Server shell for `list_workspace_problems`: the sources of the list of
// problems that the evaluation of a workspace does not have in a bundle
// (design SRV-1 and SRC-1 of the change `add-problems-panel`).

///|
/// Read-only command `list_workspace_problems`: the problems of a workspace
/// from each check of its evaluation, through `AnalysisExecutor`.
async fn App::list_workspace_problems(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceProblems raise Refusal {
  self.analysis_executor().list_workspace_problems(target)
}

///|
/// The Markdown files of a workspace that are in no bundle.
priv struct MarkdownOutsideBundles {
  /// The paths from the workspace root, in the order of the scan.
  paths : ReadOnlyArray[String]
  /// True when the scan stopped at its file limit.
  truncated : Bool
  /// The file limit of the scan.
  limit : Int32
}

///|
/// Finds the Markdown files of a workspace that are in no bundle. It reads the
/// names in the folders and no file, because no rule reads the text of such a
/// file: the rule `stray-markdown` reports each of them by its path. The scan
/// has the order, the skipped folders and the file limit of the scan of a
/// bundle. A workspace with a bundle at its root has no such file.
async fn markdown_paths_outside_bundles(
  paths : CommentsPaths,
  listings : Listings,
  loaded : LoadedWorkspaceRulePlans,
) -> MarkdownOutsideBundles noraise {
  let limit = loaded.max_bundle_files
  guard loaded.has_okf_bundle() && !loaded.all_skip_dirs.contains("") else {
    return { paths: [], truncated: false, limit, }
  }
  let (files, truncated) = read_bundle_markdown_files(
    paths,
    listings,
    "",
    loaded.all_skip_dirs[:],
    max_files=limit,
    descend=dir => loaded.root_plan.may_contain_strays(dir),
    accept=path => loaded.root_plan.includes_stray(path),
    read_text=false,
  )
  {
    paths: ReadOnlyArray::from_array(files.map(pair => pair.0)),
    truncated,
    limit,
  }
}

///|
/// A digest of the sources of the list of problems that are in no bundle: the
/// paths of the Markdown files outside the bundles, and the problems of the
/// configuration with their subjects. The cache of the scorecards has it in
/// its digest, so a new file outside the bundles or a change of a
/// configuration file of the user gives a new evaluation.
fn problem_sources_digest(
  outside : MarkdownOutsideBundles,
  configuration : ReadOnlyArray[@core.ConfigurationProblem],
) -> String {
  let entries : Array[(String, String)] = [
    ("outside-truncated", if outside.truncated { "1" } else { "0" }),
  ]
  for path in outside.paths {
    entries.push(("outside", path))
  }
  for input in configuration {
    entries.push(
      (
        "configuration",
        input.subject.to_json().stringify() +
        input.problem.to_json().stringify(),
      ),
    )
  }
  @core.PolicySignature::from_entries(entries[:]).as_str()
}

///|
/// What the evaluation of a workspace gets for the list of problems, besides
/// the rule plans, the bundles and the dictionary: the paths of the Markdown
/// files outside the bundles, the configuration file of the policy root, the
/// setting problems and the files that did not load of the policy root and of
/// each bundle, the problems of the configuration, and each scan that stopped
/// at its file limit.
fn problem_sources_of(
  loaded : LoadedWorkspaceRulePlans,
  outside : MarkdownOutsideBundles,
  configuration : ReadOnlyArray[@core.ConfigurationProblem],
  host_roots : ReadOnlyArray[@core.FolderPath],
) -> @core.ProblemSources {
  let root_config_file = @core.root_config_file_of(
    loaded.effective_settings,
    loaded.root_setting_problems,
    loaded.config_failure,
  )
  let plan_problems : Array[@core.RulePlanProblemInput] = []
  if loaded.config_failure is Some((file, reason)) {
    plan_problems.push(NotLoaded(file=ConfigurationFile(file), reason~))
  }
  for problem in loaded.root_setting_problems {
    plan_problems.push(
      Setting(
        file=ConfigurationFile(problem.origin.unwrap_or(root_config_file)),
        key=problem.key,
        message=problem.message,
      ),
    )
  }
  let scan_limits : Array[@core.ScanLimit] = []
  // The order of the bundles of the evaluation, so the same files give the
  // same inputs.
  for bundle in loaded.bundles {
    guard loaded.bundle_rule_metas.get(bundle.root_rel) is Some(meta) else {
      continue
    }
    if meta.index_failed is Some(reason) {
      plan_problems.push(NotLoaded(file=BundleIndex(meta.index_rel), reason~))
    }
    for problem in meta.own_problems {
      plan_problems.push(
        Setting(
          file=BundleIndex(meta.index_rel),
          key=problem.key,
          message=problem.message,
        ),
      )
    }
    if meta.truncated {
      if (Some(
          @core.ScanLimit::bundle(
            root=bundle.root_rel,
            limit=loaded.max_bundle_files,
          ),
        ) catch {
          _ => None
        })
        is Some(limit) {
        scan_limits.push(limit)
      }
    }
  }
  if outside.truncated {
    if (Some(@core.ScanLimit::outside_bundles(limit=outside.limit)) catch {
        _ => None
      })
      is Some(limit) {
      scan_limits.push(limit)
    }
  }
  @core.ProblemSources(
    stray_paths=outside.paths,
    root_config_file~,
    plan_problems=ReadOnlyArray::from_array(plan_problems),
    configuration~,
    scan_limits=ReadOnlyArray::from_array(scan_limits),
    host_roots~,
  )
}
