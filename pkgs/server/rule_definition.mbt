// Server shell for `read_rule_definition`: resolves a rule or gate target and
// reads at most one workspace policy file under C14 containment and admission
// byte limits, then delegates source extraction to `@core`.

///|
/// Reads one policy file under C14 containment and size bounds and extracts the
/// requested YAML or Rego rule definition.
async fn read_and_extract_policy_rule_definition(
  relative_path~ : String,
  display_path~ : String,
  base_root~ : @core.FolderPath,
  required_root~ : @core.FolderPath,
  is_rego~ : Bool,
  rule_name~ : String,
) -> @app.WireRuleDefinitionReply noraise {
  guard resolve_candidate_path(base_root, relative_path) is Some(target) else {
    return Unavailable(
      path=Some(display_path),
      reason="invalid policy file path `\{display_path}`",
    )
  }
  match
    inspect_policy_file_checked(display_path~, target, base_root, required_root) {
    InspectMissing =>
      NotFound(reason="Policy file `\{display_path}` was not found.")
    InspectRefused(reason) => Unavailable(path=Some(display_path), reason~)
    InspectTooLarge(size~) =>
      Unavailable(
        path=Some(display_path),
        reason="\{display_path}: source is \{size} bytes, which exceeds the limit of \{@packs.admission_max_source_bytes} bytes",
      )
    InspectOk(real_path~, size~) =>
      if size > @packs.admission_max_source_bytes {
        Unavailable(
          path=Some(display_path),
          reason="\{display_path}: source is \{size} bytes, which exceeds the limit of \{@packs.admission_max_source_bytes} bytes",
        )
      } else {
        match
          read_inspected_policy_file(
            display_path~,
            real_path,
            @packs.admission_max_source_bytes,
          ) {
          PolicyMissing =>
            NotFound(reason="Policy file `\{display_path}` was not found.")
          PolicyRefused(reason) => Unavailable(path=Some(display_path), reason~)
          PolicyText(raw_text) =>
            if is_rego {
              @core.extract_rego_rule_definition(
                path=display_path,
                raw_text~,
                rule_name~,
              )
            } else {
              @core.extract_yaml_rule_definition(
                path=display_path,
                raw_text~,
                rule_name~,
              )
            }
        }
      }
  }
}

///|
/// Finds the workspace-relative bundle folder matching `source` among the
/// workspace-tree OKF bundles.
async fn find_workspace_bundle_rel_by_source(
  ws_id : @app.WorkspaceId,
  paths : CommentsPaths,
  source : @app.SourceId,
) -> String? noraise {
  let (has_openspec, okf_roots) = discover_workspace_bundles_for_scoring(
    Listings(paths),
  )
  let candidates : Array[String] = okf_roots.copy()
  if has_openspec && !candidates.contains("openspec") {
    candidates.push("openspec")
  }
  for root_rel in candidates {
    let candidate : @app.SourceId? = Some(
      @core.workspace_bundle_source_id(ws_id, root_rel),
    ) catch {
      _ => None
    }
    if candidate == Some(source) {
      return Some(root_rel)
    }
  }
  None
}

///|
/// Reports whether `path_str` is declared as a policy file of the requested
/// kind (`is_rego`) in the committed workspace-root configuration.
async fn is_declared_root_policy_path(
  paths : CommentsPaths,
  path_str : String,
  is_rego~ : Bool,
) -> Bool noraise {
  match load_committed_project_config(paths) {
    Loaded(settings~, ..) =>
      settings.uses
      .iter()
      .any(src_ref => {
        match src_ref {
          PackPath(p) => p == path_str && p.has_suffix(".rego") == is_rego
          _ => false
        }
      })
    Failed(..) => false
  }
}

///|
/// Reports whether `path_str` is declared as a policy file of the requested
/// kind (`is_rego`) in the `x-mission-control.use` frontmatter of `bundle_rel`'s
/// `index.md`. Reads only that bundle's `index.md`.
async fn is_declared_bundle_policy_path(
  paths : CommentsPaths,
  bundle_rel : String,
  path_str : String,
  is_rego~ : Bool,
) -> Bool noraise {
  let index_rel = if bundle_rel.is_empty() {
    "index.md"
  } else {
    "\{bundle_rel}/index.md"
  }
  guard (Some(@resource.WorkspacePath(index_rel)) catch { _ => None })
    is Some(wp) else {
    return false
  }
  guard read_document_raw(paths, Listings(paths), wp) is RawOf(index_content) else {
    return false
  }
  guard (Some(@okf.DocumentSet::of_texts([(index_rel, index_content)])) catch {
      _ => None
    })
    is Some(set) else {
    return false
  }
  let label_text = if bundle_rel.is_empty() { "." } else { bundle_rel }
  guard (Some(@okf.BundleLabel(label_text)) catch { _ => None }) is Some(label) else {
    return false
  }
  let store_dir = if bundle_rel.is_empty() {
    @okf.StoreDir::root()
  } else {
    match (Some(@okf.StoreDir(bundle_rel)) catch { _ => None }) {
      Some(d) => d
      None => return false
    }
  }
  let plain = @okf.load_bundle(set, root=store_dir, label~)
  let (own, _) = @packs.KbSettings::of_bundle(plain)
  own.uses
  .iter()
  .any(src_ref => {
    match src_ref {
      PackPath(p) => p == path_str && p.has_suffix(".rego") == is_rego
      _ => false
    }
  })
}

///|
async fn read_bundle_policy_rule_definition(
  ws_id : @app.WorkspaceId,
  paths : CommentsPaths,
  policy_str : String,
  source : @app.SourceId,
  path : String,
  is_rego~ : Bool,
  rule_name~ : String,
) -> @app.WireRuleDefinitionReply noraise {
  let ws_root = paths.root
  guard find_workspace_bundle_rel_by_source(ws_id, paths, source)
    is Some(bundle_rel) else {
    return NotFound(
      reason="Workspace bundle `\{source.to_string()}` was not found.",
    )
  }
  guard is_declared_bundle_policy_path(paths, bundle_rel, path, is_rego~) else {
    return NotFound(
      reason="Policy `\{policy_str}` is not declared in this workspace.",
    )
  }
  let display_path = if bundle_rel.is_empty() {
    path
  } else {
    "\{bundle_rel}/\{path}"
  }
  let bundle_folder : @core.FolderPath = if bundle_rel.is_empty() {
    ws_root
  } else {
    match resolve_candidate_path(ws_root, bundle_rel) {
      Some(p) => p
      None =>
        return Unavailable(
          path=Some(display_path),
          reason="cannot resolve bundle folder `\{bundle_rel}`",
        )
    }
  }
  let real_bundle_root = real_path(bundle_folder) catch {
    err =>
      return Unavailable(
        path=Some(display_path),
        reason="cannot resolve real path of bundle `\{bundle_rel}`: \{reason_of(err)}",
      )
  }
  read_and_extract_policy_rule_definition(
    relative_path=path,
    display_path~,
    base_root=bundle_folder,
    required_root=real_bundle_root,
    is_rego~,
    rule_name~,
  )
}

///|
/// Read-only command `read_rule_definition`: returns the declarative YAML or
/// Rego source definition of a rule or built-in gate. Writes nothing.
async fn App::read_rule_definition(
  self : App,
  request : @app.ReadRuleDefinition,
) -> @app.WireRuleDefinitionReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  match request.target {
    Gate(name~) => @core.extract_gate_definition(name.as_str())
    Rule(policy~, name~) => {
      let policy_str = policy.as_str()
      let name_str = name.as_str()
      let parsed : @core.ParsedRulePolicyKey? = Some(
        @core.ParsedRulePolicyKey(policy_str),
      ) catch {
        _ => None
      }
      match parsed {
        None => NotFound(reason="Unknown policy key `\{policy_str}`.")
        Some(GatePolicyKey) => @core.extract_gate_definition(name_str)
        Some(BuiltInEnginePolicy(label~)) =>
          BuiltInEngine(
            policy=policy_str,
            name=name_str,
            summary="Implemented in the built-in engine (\{label.as_str()}).",
          )
        Some(RootYamlPack(path~)) => {
          let paths = CommentsPaths(ws_root)
          let path_str = path.as_str()
          guard is_declared_root_policy_path(paths, path_str, is_rego=false) else {
            return NotFound(
              reason="Policy `\{policy_str}` is not declared in this workspace.",
            )
          }
          read_and_extract_policy_rule_definition(
            relative_path=path_str,
            display_path=path_str,
            base_root=paths.root,
            required_root=paths.real_root,
            is_rego=false,
            rule_name=name_str,
          )
        }
        Some(RootRegoPolicy(path~)) => {
          let paths = CommentsPaths(ws_root)
          let path_str = path.as_str()
          guard is_declared_root_policy_path(paths, path_str, is_rego=true) else {
            return NotFound(
              reason="Policy `\{policy_str}` is not declared in this workspace.",
            )
          }
          read_and_extract_policy_rule_definition(
            relative_path=path_str,
            display_path=path_str,
            base_root=paths.root,
            required_root=paths.real_root,
            is_rego=true,
            rule_name=name_str,
          )
        }
        Some(BundleYamlPack(source~, path~)) => {
          let paths = CommentsPaths(ws_root)
          read_bundle_policy_rule_definition(
            request.workspace.workspace,
            paths,
            policy_str,
            source,
            path.as_str(),
            is_rego=false,
            rule_name=name_str,
          )
        }
        Some(BundleRegoPolicy(source~, path~)) => {
          let paths = CommentsPaths(ws_root)
          read_bundle_policy_rule_definition(
            request.workspace.workspace,
            paths,
            policy_str,
            source,
            path.as_str(),
            is_rego=true,
            rule_name=name_str,
          )
        }
      }
    }
  }
}
