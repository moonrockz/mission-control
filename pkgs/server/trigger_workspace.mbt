///|
/// Derive every file and identity from the registered workspace and the
/// parsed rule. The client cannot supply a qualified key or effective policy.
priv struct DraftTarget {
  draft : @app.TriggerDraft
  root : @core.FolderPath
  path : @core.AuthoringRelPath
  workflow : @workflows.WorkflowName
  rule : @workflows.Trigger
  id : @execution.Reference
  location : @app.RevisionId
}

///|
fn edit_digest(text : String) -> @app.RevisionId raise {
  @app.RevisionId(@runs.sha256_hex(@utf8.encode(text)))
}

///|
fn DraftTarget::DraftTarget(
  root : @core.FolderPath,
  draft : @app.TriggerDraft,
) -> DraftTarget raise {
  guard @core.workspace_id_of(root) == draft.workspace.workspace &&
    draft.file.has_suffix(".yaml") &&
    @utf8.encode(draft.definition).length().to_int64() <=
    @packs.admission_max_source_bytes else {
    raise ControlRefused
  }
  let path = @core.AuthoringRelPath(draft.file, Windows)
  guard path.as_str() == draft.file else { raise ControlRefused }
  let workflow = @workflows.WorkflowName(draft.workflow.to_string())
  let rule = @workflows.Trigger::parse(draft.definition)
  if rule.source is TimeSchedule(schedule) {
    ignore(@trigger_sources.Zone::named(schedule.zone.to_string()))
  }
  let iri = @rdf.Iri(draft.workspace.project.to_string())
  let id = @execution.Reference(
    @workflows.TriggerIdentity(iri, workflow, rule.id).to_string(),
  )
  let location = edit_digest(
    ToJson::to_json([
      root.canonical_key(),
      path.as_str(),
      draft.policy_root.to_string(),
    ]).stringify(),
  )
  { draft, root, path, workflow, rule, id, location, }
}

///|
fn DraftTarget::editor(
  self : DraftTarget,
  service : TriggerExecution,
  now : @app.UnixMillis,
) -> @trigger_auth.Editor raise {
  let project = self.draft.workspace.project
  guard service.access is Some(host) &&
    host.caller(project, now) is Some(caller) &&
    caller.project == project &&
    caller.now == now else {
    raise ControlRefused
  }
  caller.editor(self.id)
}

///|
async fn DraftTarget::read(self : DraftTarget) -> Bytes {
  guard verify_product_target_confined(self.root, self.path) is Ok((file, _)) &&
    read_limited(file, @packs.admission_max_source_bytes) is Content(source) else {
    raise ControlRefused
  }
  source
}

///|
priv struct ReviewedEdit {
  diff : @app.TriggerDiff
  original : Bytes
  proposed : Bytes
}

///|
async fn DraftTarget::review(
  self : DraftTarget,
  editor : @trigger_auth.Editor,
  issued : @app.UnixMillis,
  now : @app.UnixMillis,
) -> ReviewedEdit {
  let draft = self.draft
  let paths = CommentsPaths(self.root)
  let files = read_workspace_workflow_files(paths, Listings(paths))
  let selected = if draft.policy_root {
    files.policy_packs
  } else {
    files.workspace_packs
  }
  let sources = []
  for file in selected {
    if file is PackText(path~, text~) && path == draft.file {
      sources.push(text)
    }
  }
  guard sources is [text] else { raise StaleReview }
  let original = self.read()
  guard original == @utf8.encode(text) else { raise StaleReview }
  let patch = @trigger_edit.draft_patch(
    original,
    self.workflow,
    create=draft.create,
    self.rule,
  )
  let replacement = patch.overlay(original)
  guard @utf8.encode(replacement).length().to_int64() <=
    @packs.admission_max_source_bytes else {
    raise ControlRefused
  }
  let layers = [files.digest(), files.settings_text.unwrap_or("")]
  for packs in [files.policy_packs, files.workspace_packs] {
    layers.push(packs.length().to_string())
    for pack in packs {
      guard pack is PackText(path~, text~) else { raise ControlRefused }
      layers.push(path)
      layers.push(@runs.sha256_hex(@utf8.encode(text)))
    }
  }
  let packs = selected.map(file => {
    if file is PackText(path~, ..) && path == draft.file {
      @core.WorkflowPackFile::PackText(path~, text=replacement)
    } else {
      file
    }
  })
  let overlay = if draft.policy_root {
    { ..files, policy_packs: packs, }
  } else {
    { ..files, workspace_packs: packs, }
  }
  let resolved = @core.WorkspaceWorkflow::of_files(overlay)
  guard resolved.effective.name == self.workflow &&
    resolved.file_problems.is_empty() &&
    resolved.notes.is_empty() else {
    raise ControlRefused
  }
  let selection : @trigger_edit.Selection = {
    project: draft.workspace.project,
    actor: @app.ActorRef(editor.actor.to_string()),
    path: @workflows.PackPath(draft.file),
    layer: if draft.policy_root {
      PolicyRoot
    } else {
      Workspace
    },
    revision: edit_digest(ToJson::to_json(layers).stringify()),
  }
  let review = patch.review_effective(selection, resolved.effective, issued)
  let proposed = review.confirm(selection, original, now)
  let reference = edit_digest(
    ToJson::to_json([
      "trigger.save",
      editor.key(selection.revision).to_string(),
      editor.policy.to_string(),
      self.location.to_string(),
      issued.to_int64().to_string(),
      ToJson::to_json(draft).stringify(),
      @runs.sha256_hex(proposed),
    ]).stringify(),
  )
  let diff : @app.TriggerDiff = {
    draft,
    rule: @app.TriggerKey(self.id.text),
    previous: patch.before.map(r => r.canonical()).unwrap_or(""),
    effective: review.effective.rule.canonical(),
    revision: @app.WorkflowDigest(review.effective.revision.to_string()),
    line: patch.line,
    removed: patch.removed,
    inserted: patch.inserted,
    permitted: editor.permitted,
    issued,
    review: reference,
  }
  { diff, original, proposed, }
}

///|
pub async fn TriggerExecution::preview_trigger_edit(
  self : TriggerExecution,
  root : @core.FolderPath,
  draft : @app.TriggerDraft,
) -> @app.TriggerDiff {
  let target = DraftTarget(root, draft)
  let now = (self.locks.now)()
  let editor = target.editor(self, now)
  let reviewed = target.review(editor, now, now)
  let current = target.editor(self, (self.locks.now)())
  guard current.actor == editor.actor &&
    current.policy == editor.policy &&
    current.permitted == editor.permitted else {
    raise ControlRefused
  }
  reviewed.diff
}
