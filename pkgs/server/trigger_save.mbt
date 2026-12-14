///|
/// Use the same mutex table and cross-process lock directory as workspace
/// authoring. Keep the lock through the receipt append and conflict checks.
pub struct TriggerEditor {
  priv service : TriggerExecution
  priv root : @core.FolderPath
  priv locks : @core.FolderPath
  priv after_stage : (async () -> Unit)?
  priv mutexes : Map[String, @async.Mutex]
}

///|
pub fn TriggerEditor::TriggerEditor(
  service : TriggerExecution,
  root : @core.FolderPath,
  locks : @core.FolderPath,
  after_stage? : async () -> Unit,
  mutexes~ : Map[String, @async.Mutex] = Map([]),
) -> TriggerEditor {
  { service, root, locks, mutexes, after_stage, }
}

///|
pub async fn TriggerEditor::save(
  self : TriggerEditor,
  input : @app.TriggerSave,
) -> @app.TriggerReceipt {
  let result : Result[Result[@app.TriggerReceipt, Error], String] = with_canonical_workspace_locks(
    self.mutexes,
    self.locks,
    [self.root],
    index_path=None,
    timeout_ms=workspace_apply_lock_timeout_ms,
    async fn() noraise { Ok(self.save_locked(input)) catch { err => Err(err) } },
  )
  match result {
    Ok(Ok(receipt)) => receipt
    Ok(Err(error)) => raise error
    Err(_) => raise ControlRefused
  }
}

///|
async fn TriggerEditor::save_locked(
  self : TriggerEditor,
  input : @app.TriggerSave,
) -> @app.TriggerReceipt {
  let service = self.service
  let project = input.draft.workspace.project
  let target = DraftTarget(self.root, input.draft)
  let now = (service.locks.now)()
  let editor = target.editor(service, now)
  let key = editor.key(input.mutation)
  let payload = edit_digest(ToJson::to_json(input).stringify())
  let prior = service.transact(project, _ => None).view
  guard prior.receipt(key) is None else { raise MutationConflict }
  let pending = prior.save_intent(key)
  if pending is Some((intent, done)) {
    guard intent.target == target.location && intent.payload == payload else {
      raise MutationConflict
    }
    if done {
      return intent.receipt
    }
    if @runs.sha256_hex(target.read()) == intent.after.to_string() {
      ignore(service.transact(project, _ => Some(Saved(key))))
      return intent.receipt
    }
  }
  guard editor.permitted else { raise ControlRefused }
  let checked = target.review(editor, input.issued, now)
  guard checked.diff.review == input.review else { raise StaleReview }
  let after = @app.RevisionId(@runs.sha256_hex(checked.proposed))
  let intent : @execution.SaveIntent = match pending {
    Some((prior, _)) => {
      guard prior.after == after else { raise StaleReview }
      prior
    }
    None => {
      let next : @execution.SaveIntent = {
        key,
        payload,
        actor: editor.actor,
        policy: editor.policy,
        target: target.location,
        after,
        receipt: { reference: key, at: now, },
      }
      ignore(
        service.transact(project, view => {
          guard view.receipt(key) is None && view.save_intent(key) is None else {
            raise MutationConflict
          }
          Some(Saving(next))
        }),
      )
      next
    }
  }
  // Stage first. Reopen the reviewed inputs after both the journal append
  // and staging, while holding the workspace's cross-process lock.
  guard verify_product_target_confined(self.root, target.path)
    is Ok((absolute, _)) else {
    raise ControlRefused
  }
  let (staged, file) = create_beside_with_mode(absolute, 0o644)
  let published = Ref(false)
  defer (if !published.val { remove_made(staged) catch { _ => () } })
  {
    defer file.close()
    file.write(checked.proposed)
  }
  if self.after_stage is Some(hook) {
    hook()
  }
  let current = (service.locks.now)()
  let fresh = target.editor(service, current)
  guard fresh.permitted &&
    fresh.actor == editor.actor &&
    fresh.policy == editor.policy else {
    raise ControlRefused
  }
  let latest = target.review(fresh, input.issued, current)
  guard latest.diff == checked.diff &&
    latest.proposed == checked.proposed &&
    read_limited(staged, @packs.admission_max_source_bytes) is Content(bytes) &&
    bytes == checked.proposed &&
    target.read() == checked.original else {
    raise StaleReview
  }
  let final_editor = target.editor(service, (service.locks.now)())
  guard final_editor.permitted &&
    final_editor.actor == editor.actor &&
    final_editor.policy == editor.policy else {
    raise ControlRefused
  }
  replace_file(staged, absolute)
  published.val = true
  ignore(service.transact(project, _ => Some(Saved(key))))
  intent.receipt
}

///|
async fn App::preview_trigger_edit(
  self : App,
  draft : @app.TriggerDraft,
) -> @app.TriggerDiff raise Refusal {
  let service = self.trigger_service()
  let root = self.resolve_workspace_root(draft.workspace)
  service.preview_trigger_edit(root, draft) catch {
    error => raise trigger_edit_refusal(error, "trigger.preview_refused")
  }
}

///|
fn trigger_edit_refusal(error : Error, fallback : String) -> Refusal {
  match error {
    @trigger_sources.SourceError::UnsupportedZone(_) =>
      Refusal(
        "[trigger.unsupported_zone] Choose UTC or a supported IANA time zone.",
      )
    @trigger_edit.EditError::AmbiguousLayout(line) =>
      Refusal(
        "[trigger.ambiguous_layout] Review the YAML layout at line \{line}.",
      )
    @trigger_edit.EditError::Conflict | StaleReview =>
      Refusal(
        "[trigger.stale_review] Keep the draft and preview the change again.",
      )
    MutationConflict =>
      Refusal("[trigger.mutation_conflict] This ID identifies another command.")
    _ =>
      Refusal("[\{fallback}] Check file, layer, declaration and permissions.")
  }
}

///|
async fn App::save_trigger_edit(
  self : App,
  input : @app.TriggerSave,
) -> @app.TriggerReceipt raise Refusal {
  let service = self.trigger_service()
  let root = self.resolve_workspace_root(input.draft.workspace)
  let editor = TriggerEditor(
    service,
    root,
    self.folder.base().locks(),
    mutexes=self.agents.workspace_apply_locks,
  )
  editor.save(input) catch {
    error => raise trigger_edit_refusal(error, "trigger.save_refused")
  }
}
