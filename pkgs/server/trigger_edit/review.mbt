///|
/// Supplied by the host after it resolves the verified caller and the
/// writable file. The revision covers all input layers and settings.
#derive(Eq, Debug)
pub(all) struct Selection {
  project : @app.ProjectId
  actor : @app.ActorRef
  path : @workflows.PackPath
  layer : @workflows.Layer
  revision : @app.RevisionId
}

///|
/// A review is retained on the server. A client can confirm its reference
/// but cannot manufacture a replacement payload or select another file.
pub struct Review {
  priv selection : Selection
  priv issued : @app.UnixMillis
  patch : Patch
  effective : @workflows.EffectiveTrigger
}

///|
fn Patch::substitute(
  self : Patch,
  path : @workflows.PackPath,
  packs : ReadOnlyArray[@workflows.SourcedPack],
) -> Array[@workflows.SourcedPack] raise EditError {
  let matches = packs.iter().filter(p => p.path == path).collect()
  guard matches is [selected] else { raise Conflict }
  let text = @utf8.decode(self.original) catch { _ => raise InvalidEncoding }
  guard selected.pack == read_pack(text) else { raise Conflict }
  packs
  .iter()
  .map(p => {
    if p.path == path {
      @workflows.SourcedPack(self.pack, path)
    } else {
      p
    }
  })
  .collect()
}

///|
/// Re-run the pack resolver with just the proposed bytes substituted. Refuse
/// a discarded override, a missing workflow and an ineffective selection.
pub fn Patch::review(
  self : Patch,
  selection : Selection,
  policy : @workflows.PolicyLayer,
  workspace : @workflows.WorkspaceLayer,
  now : @app.UnixMillis,
) -> Review raise EditError {
  let (policy, workspace) = match selection.layer {
    Preset => raise IneffectiveEdit
    PolicyRoot => {
      let packs = self.substitute(selection.path, policy.packs)
      (@workflows.PolicyLayer(preset=policy.preset, packs~), workspace)
    }
    Workspace => {
      let packs = self.substitute(selection.path, workspace.packs)
      (
        policy,
        @workflows.WorkspaceLayer(
          preset?=workspace.preset,
          packs~,
          settings=workspace.settings[:],
        ),
      )
    }
  }
  let merged = @workflows.merge(policy~, workspace~)
  self.review_effective(selection, merged, now)
}

///|
/// The server resolves an in-memory overlay using the same settings,
/// committed policy and workspace loader as a future run.
pub fn Patch::review_effective(
  self : Patch,
  selection : Selection,
  merged : @workflows.EffectiveWorkflow,
  now : @app.UnixMillis,
) -> Review raise EditError {
  guard selection.layer != Preset else { raise IneffectiveEdit }
  // A definition contributes the preset, even in a workspace file. The
  // selected layer above identifies its owner, not its role in the merge.
  let layer : @workflows.Layer = match self.pack {
    Defines(_) => Preset
    Changes(_) => selection.layer
  }
  guard merged.problems.is_empty() &&
    merged.applied
    .iter()
    .any(p => {
      p.layer == layer &&
      p.name == self.pack.name() &&
      p.source == PackFile(selection.path)
    }) &&
    merged.triggers.iter().find_first(t => t.rule.id == self.after.id)
    is Some(effective) &&
    effective.steps
    .iter()
    .any(step => {
      step.layer == layer &&
      step.source == PackFile(selection.path) &&
      step.result == Ok(self.after.revision())
    }) else {
    raise IneffectiveEdit
  }
  { selection, issued: now, patch: self, effective, }
}

///|
/// Re-read the inputs and verify current edit permission inside the write
/// lock before calling this function. Refuse clock rollback and reviews
/// that have been open for five minutes or longer.
pub fn Review::confirm(
  self : Review,
  current : Selection,
  bytes : Bytes,
  now : @app.UnixMillis,
) -> Bytes raise EditError {
  let age = now.to_int64() - self.issued.to_int64()
  guard age >= 0L && age < 300000L && current == self.selection else {
    raise Conflict
  }
  self.patch.apply(bytes)
}
