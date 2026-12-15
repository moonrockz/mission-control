///|
/// The host supplies verified repository data, never a caller-supplied merge flag.
pub(all) struct PromotionReview {
  request : @app.RevisionId
  location : @execution.SourceLocation
  base : @app.RevisionId
  reviewer : @host_auth.Principal
  reviewed : @app.RevisionId
  reviewed_files : @core.WorkflowFiles
  merged : @app.RevisionId
  merged_files : @core.WorkflowFiles
}

///|
/// Open or unavailable proof can be retried without changing a participant.
pub(all) enum RepositoryReview {
  Open
  Unavailable
  Merged(PromotionReview)
}

///|
/// One immutable authoritative branch snapshot, held until the callback returns.
pub(all) struct PromotionHead {
  repository : @evidence.Reference
  branch : @app.LineName
  commit : @app.RevisionId
  files : @core.WorkflowFiles
  review : RepositoryReview
}

///|
/// Resolve the approved path from the pack, preserving comments and other rules.
pub struct PromotionPatch {
  source : @execution.PromotionSource
  removed : String
  inserted : String
  content : String
}

///|
/// Trusted host boundary. Hold the authoritative branch and synchronized
/// checkout stable for the whole callback. Only return Merged for an actual
/// review of the supplied revision and a merge on the requested branch.
/// Prepare must compare the base and deduplicate by project and request ID.
/// It opens a reviewable change without updating the authoritative branch.
pub(open) trait PromotionRepository {
  async fn with_head(
    Self,
    @app.ProjectId,
    @app.RevisionId?,
    async (PromotionHead) -> Unit,
  ) -> Unit
  fn writable(Self, @app.ProjectId, @execution.SourceLocation) -> Bool
  async fn prepare(Self, @app.ProjectId, @app.RevisionId, PromotionPatch) -> Unit
}

///|
/// Read the same layered inputs as a new run, for a trusted checkout.
pub async fn promotion_files(
  folder : @core.FolderPath,
) -> @core.WorkflowFiles noraise {
  read_project_workflow_files(folder)
}

///|
#derive(Debug)
pub(all) suberror PromotionError {
  ProtectedSource
  ChangedPreview
  PendingReview
  MissingProof
  DifferentMerge
  NotSynchronized
  UnknownDecision
}

///|
/// Unlike the structural digest, this includes the effective resolver's
/// complete input set, including settings, builtins and inherited packs.
fn resolver_revision(
  project : @app.ProjectId,
  name : @app.WireWorkflowName,
  structure : @app.WorkflowDigest,
  files : @core.WorkflowFiles,
) -> @app.RevisionId raise {
  let stable = definition_archive(
    project,
    @app.LiveRunId("promotion"),
    name,
    structure,
    files,
  )
  trial_digest(ToJson::to_json(stable))
}

///|
fn promotion_rule(pin : @execution.TrialPin) -> @workflows.Trigger raise {
  guard pin.temporary.canonical is Some(text) else { raise ProtectedSource }
  @workflows.Trigger::parse(text)
}

///|
fn promotion_patch(
  project : @app.ProjectId,
  head : PromotionHead,
  name : @app.WireWorkflowName,
  pins : ReadOnlyArray[@execution.TrialPin],
) -> PromotionPatch raise {
  let before = resolve_named_effective_workflow(head.files, name)
  let change = promotion_rule(pins[0])
  let structure = @runs.workflow_digest(before)
  guard before.problems.is_empty() &&
    before.triggers.iter().find_first(t => t.rule.id == change.id) is Some(old) &&
    old.source is PackFile(path) &&
    old.rule.allows_trial(change) else {
    raise ProtectedSource
  }
  let effective_layer : @execution.TrialLayer = match old.layer {
    Workspace => Workspace
    PolicyRoot => PolicyRoot
    Preset => Preset
  }
  guard pins
    .iter()
    .any(pin => {
      structure == pin.participant.workflow &&
      old.source.describe() == pin.participant.source &&
      pin.participant.layer == effective_layer &&
      Some(old.rule.canonical()) == pin.original.canonical
    }) else {
    raise ProtectedSource
  }
  let hits = []
  for
    (packs, layer) in [
      (head.files.policy_packs, @execution.TrialLayer::PolicyRoot),
      (head.files.workspace_packs, Workspace),
    ] {
    for file in packs {
      guard file is PackText(path=file_path, text~) else {
        raise ProtectedSource
      }
      if file_path == path.to_string() {
        hits.push((text, layer))
      }
    }
  }
  guard hits is [(original, layer)] else { raise ProtectedSource }
  let location : @execution.SourceLocation = {
    repository: head.repository,
    branch: head.branch,
    layer,
    path: @evidence.Reference(path.to_string()),
  }
  let bytes = @utf8.encode(original)
  let target = @workflows.WorkflowPack::parse(original).name()
  let patch = @trigger_edit.preview(
    bytes,
    target,
    Replace(old.revision),
    change,
  )
  let content = patch.overlay(bytes)
  guard @utf8.encode(content).length().to_int64() <=
    @packs.admission_max_source_bytes else {
    raise ProtectedSource
  }
  let replace = (file : @core.WorkflowPackFile) => {
    if file.path() == path.to_string() {
      @core.WorkflowPackFile::PackText(path=path.to_string(), text=content)
    } else {
      file
    }
  }
  let next = if layer == Workspace {
    { ..head.files, workspace_packs: head.files.workspace_packs.map(replace), }
  } else {
    { ..head.files, policy_packs: head.files.policy_packs.map(replace), }
  }
  let effective = resolve_named_effective_workflow(next, name)
  guard effective.problems.is_empty() &&
    @runs.workflow_digest(effective) == structure &&
    effective.triggers
    .iter()
    .any(t => t.source == old.source && t.layer == old.layer && t.rule == change) &&
    effective.triggers.map(t => t.rule) ==
    before.triggers.map(t => {
      if t.rule.id == change.id {
        change
      } else {
        t.rule
      }
    }) else {
    raise ProtectedSource
  }
  {
    source: {
      location,
      workflow: name,
      structure,
      base: head.commit,
      inputs: resolver_revision(project, name, structure, head.files),
      proposed: resolver_revision(project, name, structure, next),
      original: @app.WorkflowDigest(old.revision.to_string()),
      replacement: @app.WorkflowDigest(change.revision().to_string()),
    },
    removed: patch.removed,
    inserted: patch.inserted,
    content,
  }
}

///|
fn matches_promotion(
  project : @app.ProjectId,
  source : @execution.PromotionSource,
  files : @core.WorkflowFiles,
) -> Bool {
  try {
    guard resolver_revision(project, source.workflow, source.structure, files) ==
      source.proposed else {
      return false
    }
    let wf = resolve_named_effective_workflow(files, source.workflow)
    wf.problems.is_empty() &&
    @runs.workflow_digest(wf) == source.structure &&
    wf.triggers
    .iter()
    .any(t => {
      t.revision.to_string() == source.replacement.to_string() &&
      t.source is PackFile(path) &&
      path.to_string() == source.location.path.text
    })
  } catch {
    _ => false
  }
}

///|
fn PromotionHead::verify(
  self : PromotionHead,
  batch : @execution.PromotionBatch,
) -> @execution.MergeReceipt raise {
  let source = batch.decision.source
  let project = batch.decision.project
  let proof = match self.review {
    Open => raise PendingReview
    Unavailable => raise MissingProof
    Merged(review) => review
  }
  guard proof.reviewer.kind == Person &&
    proof.request == batch.promotion() &&
    proof.location == source.location &&
    proof.base == source.base &&
    self.repository == source.location.repository &&
    self.branch == source.location.branch &&
    proof.reviewed != proof.base &&
    proof.merged != proof.base &&
    matches_promotion(project, source, proof.reviewed_files) &&
    matches_promotion(project, source, proof.merged_files) else {
    raise DifferentMerge
  }
  {
    request: proof.request,
    reviewer: {
      issuer: @evidence.Reference(proof.reviewer.issuer.text()),
      subject: @evidence.Reference(proof.reviewer.subject.text()),
    },
    reviewed: proof.reviewed,
    merged: proof.merged,
  }
}

///|
/// Store by the full input fingerprint. The original structural archive
/// stays immutable even when the trigger change has the same structure.
async fn LiveRunService::promoted_definition(
  self : LiveRunService,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  source : @execution.PromotionSource,
  files? : @core.WorkflowFiles,
) -> @workflows.EffectiveWorkflow {
  let key = @app.WorkflowDigest("sha256:" + source.proposed.to_string())
  let value = files.map(f => {
    definition_archive(project, run, source.workflow, source.structure, f).payload()
  })
  guard self.store.val.definition(project, run, key, value) is Some(saved) else {
    raise missing_definition()
  }
  let archive = read_archive(
    saved,
    project,
    run,
    source.workflow,
    source.structure,
  )
  guard matches_promotion(project, source, archive.files()) &&
    archive.builtins == @workflows.builtin_pack_texts().iter().collect() else {
    raise missing_definition()
  }
  archive.resolve()
}

///|
/// A structural digest does not identify the source layer or sibling rules.
/// Require the original archived resolver inputs and the live rule set.
async fn LiveRunService::original_rules(
  self : LiveRunService,
  project : @app.ProjectId,
  bound : PinnedRun,
  source : @execution.PromotionSource,
  definition : @execution.PromotionSource?,
) -> ReadOnlyArray[@execution.Rule]? {
  let s = bound.summary
  let wf = match definition {
    Some(previous) => {
      guard previous.proposed == source.inputs else { return None }
      self.promoted_definition(project, s.run_id, previous)
    }
    None => {
      guard self.store.val.definition(
          project,
          s.run_id,
          s.workflow_digest,
          None,
        )
        is Some(raw) else {
        return None
      }
      let archive = read_archive(
        raw,
        project,
        s.run_id,
        s.workflow,
        s.workflow_digest,
      )
      guard archive.builtins == @workflows.builtin_pack_texts().iter().collect() &&
        resolver_revision(
          project,
          s.workflow,
          s.workflow_digest,
          archive.files(),
        ) ==
        source.inputs else {
        return None
      }
      archive.resolve()
    }
  }
  let expected = []
  for trigger in wf.triggers {
    if trigger.rule.enabled {
      expected.push(bound.execution_rule(trigger.rule))
    }
  }
  Some(ReadOnlyArray::from_array(expected))
}
