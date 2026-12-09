// Shell operation for `read_resource_view` (SRV-1, VIEW-2, TRUST-1).
// Performs bounded, read-only file reads (document, binding log, optional
// project lexicon `openspec/ears.yaml`, and the file of the extension that is
// the structure provider of the document) and delegates view construction to
// `@core.resource_view_of`. Writes nothing to the workspace.

///|
let binding_log_rel_path : String = ".mission-control/resources.jsonl"

///|
let openspec_lexicon_rel_path : String = "openspec/ears.yaml"

///|
/// Resolves the read-only `Subject` of `path` from `.mission-control/resources.jsonl`,
/// without appending any binding event. When the binding log cannot be checked
/// or read (for example, it is a link or exceeds 16 MiB), returns an unbound
/// subject and records an `InputNotUsed` problem naming `.mission-control/resources.jsonl`.
async fn resolve_view_subject(
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
  limits~ : SearchLimits,
  problems : Array[@app.WireViewProblem],
) -> @view.Subject noraise {
  let at = @resource.Location::InWorkspace(path)
  let folder_ok = paths.check_kind(paths.folder, WantFolder) catch {
    Refusal(reason) => {
      problems.push(InputNotUsed(path=binding_log_rel_path, reason~))
      return Unbound(at~)
    }
  }
  if !folder_ok {
    return Unbound(at~)
  }
  let log_ok = paths.check_kind(paths.resources, WantFile) catch {
    Refusal(reason) => {
      problems.push(InputNotUsed(path=binding_log_rel_path, reason~))
      return Unbound(at~)
    }
  }
  if !log_ok {
    return Unbound(at~)
  }
  let log : &@store.BindingLog = FileBindingLog::{ paths, }
  let bindings = try log.read() catch {
    error => {
      problems.push(
        InputNotUsed(path=binding_log_rel_path, reason=store_error_text(error)),
      )
      return Unbound(at~)
    }
  } noraise {
    read => read.events()
  }
  let current = @resource.current_bindings(bindings)
  let facts = binding_facts(
    paths,
    listings,
    current,
    comments_relocators[:],
    limits~,
  )
  let resolutions = @resource.resolve_bindings(current, facts)
  match @resource.resource_at(resolutions, path) {
    Some(id) => Bound(id~, at~)
    None => Unbound(at~)
  }
}

///|
/// Reads the optional OpenSpec project lexicon `openspec/ears.yaml` via the
/// bounded `read_document` path. Absent files produce `None` and no problem;
/// unreadable, escaping, oversized, or invalid lexicon files produce `None`
/// and an `InputNotUsed` problem naming `openspec/ears.yaml`.
async fn read_openspec_lexicon(
  paths : CommentsPaths,
  listings : Listings,
  problems : Array[@app.WireViewProblem],
) -> @ears.Lexicon? noraise {
  let lexicon_path = @resource.WorkspacePath(openspec_lexicon_rel_path) catch {
    _ => abort("openspec lexicon path is invalid")
  }
  match read_document(paths, listings, lexicon_path) {
    NotThere => None
    Outside => {
      problems.push(
        InputNotUsed(
          path=openspec_lexicon_rel_path,
          reason="Refused to access outside workspace root: \{openspec_lexicon_rel_path} escapes workspace.",
        ),
      )
      None
    }
    Large => {
      problems.push(
        InputNotUsed(
          path=openspec_lexicon_rel_path,
          reason="\{openspec_lexicon_rel_path} is larger than 2 MiB.",
        ),
      )
      None
    }
    Unreadable(reason) => {
      problems.push(InputNotUsed(path=openspec_lexicon_rel_path, reason~))
      None
    }
    DocumentOf(text, _) =>
      try @ears.Lexicon::from_yaml(text.as_str()) catch {
        err => {
          problems.push(
            InputNotUsed(
              path=openspec_lexicon_rel_path,
              reason="invalid lexicon: \{@debug.to_string(err)}",
            ),
          )
          None
        }
      } noraise {
        lex => Some(lex)
      }
  }
}

///|
/// Read-only command `read_resource_view`: builds the resource view of one
/// workspace document without modifying any workspace file, applying the
/// classifiers of the document's rule plan and any built-in `member-of`
/// containment fact for live OpenSpec changes.
async fn App::read_resource_view(
  self : App,
  request : @app.ReadResourceView,
) -> @app.ResourceViewReply raise Refusal {
  let root = self.resolve_workspace_root(request.workspace)
  let paths = CommentsPaths(root)
  let listings = Listings(paths)
  let path = request_path(request.path)
  let (text, _) = command_document(paths, listings, path)
  let problems : Array[@app.WireViewProblem] = []
  let subject = resolve_view_subject(
    paths,
    listings,
    path,
    limits=self.search_limits,
    problems,
  )
  let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  let loaded = load_workspace_rule_plans(
    paths,
    listings,
    dictionary=empty_dict,
    limits=self.classifier_limits.val,
    on_policy_file_read?=self.on_policy_file_read.val,
    extensions=self.extensions,
  )
  if path.to_text().has_prefix("openspec/") {
    for p in loaded.lexicon_problems {
      problems.push(p)
    }
  }
  let (plan, extra_plan_probs, enclosing_bundle, enclosing_doc) = loaded.plan_for_path(
    path.to_text(),
  )
  for pp in plan.plan_problems() {
    problems.push(InputNotUsed(path=pp.file, reason=pp.reason))
  }
  for ep in extra_plan_probs {
    problems.push(InputNotUsed(path=path.to_text(), reason=ep))
  }
  let plan_classifiers = @core.extra_classifiers_from_plan(
    plan,
    bundle?=enclosing_bundle,
    doc?=enclosing_doc,
    limits=loaded.limits,
    include_openspec=@core.should_include_openspec_classifiers(
      path.to_text(),
      bundle?=enclosing_bundle,
    ),
  )
  let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
    @core.live_intent_id_for_path(request.workspace.workspace, path.to_text()) {
    Some(id) =>
      match
        (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
          _ => None
        }) {
        Some(container) => [@scoring.containment_fact(container)]
        None => []
      }
    None => []
  }
  let lexicon = if @core.should_include_openspec_classifiers(
      path.to_text(),
      bundle?=enclosing_bundle,
    ) {
    loaded.lexicon
  } else {
    None
  }
  // The structure providers of the workspace: the Markdown provider, and the provider of
  // each structure declaration of the committed project configuration. The plan asks no
  // set of extensions, so the server learns from it which extension the document needs
  // before it reads a module.
  let structure = @packs.structure_plan(loaded.extensions.declarations[:])
  let refused_structure = match structure.extension_for(path) {
    Some(name) => {
      // This request is a use of the extension: the host and the permit of the program,
      // the checks of the file and one bounded read of its bytes, in that order.
      loaded.extensions.read_used(
        paths,
        [@packs.ExtensionUse(name, PolicyRoot)],
        on_file_read?=self.on_policy_file_read.val,
      )
      None
    }
    // No module is read. A refused declaration that names the file extension of the
    // document is the reason that the view has no outline.
    None => structure.refusal_for(path)
  }
  // A new set of extensions for this request, and so a new call port. The context holds
  // that set, so it is for this request only and nothing keeps it.
  let extensions = loaded.extensions
  let registry = structure.registry(
    @extension.ExtensionSet(name => extensions.state(name)),
  )
  let ctx = @core.ViewContext(
    subject~,
    registry~,
    refused_structure?,
    classifiers=plan_classifiers[:],
    lexicon?,
    caller_facts=caller_facts[:],
    limits=loaded.limits,
    classifier_mode=PlanOrdered,
  )
  let outcome = @core.resource_view_of(text, ctx) catch {
    e => raise Refusal("could not build resource view: \{@debug.to_string(e)}")
  }
  @core.resource_view_to_wire(outcome, extra_problems=problems[:])
}
