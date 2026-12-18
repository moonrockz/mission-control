// Server-side `WorkflowLedgerService` and `App` RPC handlers for
// `add-workflow-ledger` Group 1: discovery, revision, deferral, withdrawal,
// verified Ready intent handoff, and read-only project-scoped queries.
//
// Reads never publish implicitly and never mutate Git references, the factory
// ledger, live runs, or external forge records.

///|
/// Stateful server service coordinating the private outside-Git
/// `WorkflowLedgerStore` with the pure `@workflow_ledger` decider.
pub struct WorkflowLedgerService {
  priv store : Ref[&WorkflowLedgerStore]
  priv git_journal : Ref[&WorkflowLedgerGitJournal]
  priv report_index : Ref[&WorkflowLedgerReportIndex]
  priv before_compaction_commit_hook : Ref[
    (() -> Unit raise WorkflowLedgerStoreError)?,
  ]
  priv tamper_compaction_trial_hook : Ref[
    ((@workflow_ledger.MaterializedReportBundle) -> @workflow_ledger.MaterializedReportBundle)?,
  ]
  priv now : () -> @app.UnixMillis
  priv mut fact_counter : Int64
  priv mut repair_counter : Int64
  priv opened_projects : Map[@app.ProjectId, Unit]
  priv auto_check_states : Map[@app.ProjectId, AutoLedgerCheckState]
  priv on_read_failure : Ref[((@app.ProjectId) -> Unit)?]
  priv applied_repair_suggestions : Map[String, Unit]
}

///|
/// Creates a `WorkflowLedgerService` backed by `store`.
pub fn WorkflowLedgerService::WorkflowLedgerService(
  store~ : &WorkflowLedgerStore,
  now~ : () -> @app.UnixMillis,
  git_journal~ : &WorkflowLedgerGitJournal = default_workflow_ledger_git_journal(),
  report_index~ : &WorkflowLedgerReportIndex = PortableWorkflowLedgerReportIndex()
    as &WorkflowLedgerReportIndex,
) -> WorkflowLedgerService {
  {
    store: Ref(store),
    git_journal: Ref(git_journal),
    report_index: Ref(report_index),
    before_compaction_commit_hook: Ref(None),
    tamper_compaction_trial_hook: Ref(None),
    now,
    fact_counter: 0L,
    repair_counter: 0L,
    opened_projects: Map([]),
    auto_check_states: Map([]),
    on_read_failure: Ref(None),
    applied_repair_suggestions: Map([]),
  }
}

///|
fn WorkflowLedgerService::set_on_read_failure(
  self : WorkflowLedgerService,
  cb : (@app.ProjectId) -> Unit,
) -> Unit {
  self.on_read_failure.val = Some(cb)
}

///|
fn WorkflowLedgerService::notify_read_failure(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
) -> Unit {
  if self.on_read_failure.val is Some(cb) {
    cb(project)
  }
}

///|
fn hex_of_bytes(bytes : Bytes) -> String {
  let digits = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let sb = StringBuilder()
  for b in bytes {
    let n = b.to_int()
    sb.write_char(digits[(n >> 4) & 0xF])
    sb.write_char(digits[n & 0xF])
  }
  sb.to_string()
}

///|
/// Allocates a unique `RepairId` for a confirmed or automatic repair
/// (`rep-<millis>-<seq>` plus random hex entropy when available so IDs do not
/// collide across server restarts or clock adjustments — `SAFE-1`).
fn WorkflowLedgerService::next_repair_id(
  self : WorkflowLedgerService,
  now : @app.UnixMillis,
  entropy~ : Bytes? = None,
) -> @workflow_ledger.RepairId {
  self.repair_counter += 1L
  let suffix = match entropy {
    Some(b) if !b.is_empty() => "-\{hex_of_bytes(b)}"
    _ => ""
  }
  @workflow_ledger.RepairId(
    "rep-\{now.to_int64()}-\{self.repair_counter}\{suffix}",
  ) catch {
    _ => abort("generated repair id must be valid")
  }
}

///|
/// Replaces the underlying `WorkflowLedgerStore` (for testing).
pub fn WorkflowLedgerService::set_store(
  self : WorkflowLedgerService,
  store : &WorkflowLedgerStore,
) -> Unit {
  self.store.val = store
}

///|
/// Replaces the underlying `WorkflowLedgerGitJournal` adapter (for testing
/// unsupported targets or simulated transport failures).
pub fn WorkflowLedgerService::set_git_journal(
  self : WorkflowLedgerService,
  git_journal : &WorkflowLedgerGitJournal,
) -> Unit {
  self.git_journal.val = git_journal
}

///|
/// Returns the active `WorkflowLedgerGitJournal` adapter.
pub fn WorkflowLedgerService::git_journal(
  self : WorkflowLedgerService,
) -> &WorkflowLedgerGitJournal {
  self.git_journal.val
}

///|
/// Replaces the underlying `WorkflowLedgerReportIndex` (for testing portable
/// fallback, mid-refresh interruption, or rebuild verification failures).
pub fn WorkflowLedgerService::set_report_index(
  self : WorkflowLedgerService,
  report_index : &WorkflowLedgerReportIndex,
) -> Unit {
  self.report_index.val = report_index
}

///|
/// Returns the active `WorkflowLedgerReportIndex`.
pub fn WorkflowLedgerService::report_index(
  self : WorkflowLedgerService,
) -> &WorkflowLedgerReportIndex {
  self.report_index.val
}

///|
/// Closes the underlying `WorkflowLedgerStore` and `WorkflowLedgerReportIndex`.
pub async fn WorkflowLedgerService::close(
  self : WorkflowLedgerService,
) -> Unit noraise {
  self.store.val.close() catch {
    _ => ()
  }
  self.report_index.val.close() catch {
    _ => ()
  }
}

///|
fn WorkflowLedgerService::next_fact_id(
  self : WorkflowLedgerService,
  prefix : String,
) -> @workflow_ledger.FactId {
  self.fact_counter += 1L
  let ts = (self.now)().to_int64()
  let raw = "\{prefix}-\{ts}-\{self.fact_counter}"
  @workflow_ledger.FactId(raw) catch {
    _ => abort("generated workflow ledger FactId must be valid")
  }
}

///|
fn domain_discovery_id(
  id : @app.WireDiscoveryId,
) -> @workflow_ledger.DiscoveryId raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.DiscoveryId(id.to_string())
}

///|
fn domain_revision_number(
  rev : @app.WireRevisionNumber,
) -> @workflow_ledger.RevisionNumber raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.RevisionNumber(rev.to_int())
}

///|
fn domain_producer(
  p : @app.WireProducerRef,
) -> @workflow_ledger.ProducerRef raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.ProducerRef(p.to_string())
}

///|
fn domain_source_ref(
  s : @app.WireSourceRef,
) -> @workflow_ledger.SourceRef raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.SourceRef(s.to_string())
}

///|
fn domain_source_digest(
  d : @app.WireSourceDigest,
) -> @workflow_ledger.SourceDigest raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.SourceDigest(d.to_string())
}

///|
fn domain_title(
  t : @app.WireDiscoveryTitle,
) -> @workflow_ledger.DiscoveryTitle raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.DiscoveryTitle(t.to_string())
}

///|
fn domain_rationale(
  r : @app.WireRationale,
) -> @workflow_ledger.Rationale raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.Rationale(r.to_string())
}

///|
fn domain_status(
  s : @app.WireRevisionStatus,
) -> @workflow_ledger.RevisionStatus {
  match s {
    Draft => Draft
    Ready => Ready
  }
}

///|
fn domain_status_from_intent(
  s : @intent.ProductIntentStatus,
) -> @workflow_ledger.RevisionStatus {
  match s {
    Ready => Ready
    _ => Draft
  }
}

///|
fn expected_version_of(last_seq : Int64) -> @eventing.ExpectedVersion {
  if last_seq <= 0L {
    NoStream
  } else {
    let sv = @eventing.StreamVersion(last_seq) catch {
      _ => abort("positive sequence is a valid StreamVersion")
    }
    Exact(sv)
  }
}

///|
async fn WorkflowLedgerService::load_state(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
  discovery_id : @workflow_ledger.DiscoveryId,
) -> @workflow_ledger.WorkflowLedgerState raise WorkflowLedgerStoreError {
  errdefer self.notify_read_failure(project)
  let events = self.store.val.read_stream(project, discovery_id)
  @workflow_ledger.WorkflowLedgerState::fold_checked(events[:]) catch {
    InvalidEventOrder(sequence~, reason~) =>
      raise LedgerCorruptEvent(
        stream=@workflow_ledger.discovery_stream_name(discovery_id),
        sequence~,
        reason~,
      )
    err =>
      raise LedgerCorruptEvent(
        stream=@workflow_ledger.discovery_stream_name(discovery_id),
        sequence=0L,
        reason=err.message(),
      )
  }
}

///|
async fn WorkflowLedgerService::apply_command(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
  discovery_id : @workflow_ledger.DiscoveryId,
  build_cmd : (@workflow_ledger.WorkflowLedgerState) -> Result[
    @workflow_ledger.WorkflowLedgerCommand,
    (@app.WireLedgerRefusalCode, String),
  ],
) -> @app.LedgerDiscoveryReply noraise {
  let outcome : Ref[@app.LedgerDiscoveryReply] = Ref(
    Refused(code=StorageFailure, reason="uninitialized ledger reply"),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = try {
    self.store.val.with_project_lock(project, async fn() -> Unit raise WorkflowLedgerStoreError {
      let current = self.load_state(project, discovery_id)
      let cmd = match build_cmd(current) {
        Ok(c) => c
        Err((code, reason)) => {
          outcome.val = Refused(code~, reason~)
          return
        }
      }
      match @workflow_ledger.decide(current, cmd) {
        Err(rejection) =>
          outcome.val = Refused(
            code=@workflow_ledger.rejection_to_wire_code(rejection),
            reason=rejection.message(),
          )
        Ok(new_events) => {
          let expected = expected_version_of(current.last_sequence())
          let _ = self.store.val.append(
            project, discovery_id, expected, new_events,
          )
          let updated = self.load_state(project, discovery_id)
          let projected = @workflow_ledger.state_to_wire_detail(
            updated,
            verified_at=(self.now)(),
          ) catch {
            err => {
              outcome.val = Refused(code=StorageFailure, reason=err.message())
              return
            }
          }
          match projected {
            Some(detail) => outcome.val = Ready(detail~)
            None =>
              outcome.val = Refused(
                code=StorageFailure,
                reason="failed to project workflow ledger discovery after append",
              )
          }
        }
      }
    })
    Ok(())
  } catch {
    err => Err(err)
  }
  match lock_res {
    Ok(_) => outcome.val
    Err(err) => Refused(code=StorageFailure, reason=err.message())
  }
}

///|
/// Resolves either the explicitly provided `workspace` or the default workspace
/// of `project`, returning `None` if the project has no present workspace.
async fn App::resolve_ledger_workspace(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
) -> Result[ResolvedWorkspace, String] noraise {
  match workspace {
    Some(ws_ref) => {
      if ws_ref.project != project {
        return Err(
          "Workspace '\{ws_ref.workspace.to_string()}' does not belong to project '\{project.to_string()}'.",
        )
      }
      self.resolve_sync_workspace(ws_ref)
    }
    None => {
      let ws_res = self.list_workspaces(project) catch {
        Refusal(reason) => return Err(reason)
      }
      match ws_res {
        Populated(set) =>
          self.resolve_sync_workspace({ project, workspace: set.default_id(), })
        Empty =>
          Err(
            "Project '\{project.to_string()}' has no registered workspace for source verification.",
          )
        Unavailable(reason~, ..) => Err(@debug.to_string(reason))
      }
    }
  }
}

///|
fn App::ensure_project_registered(
  self : App,
  project : @app.ProjectId,
) -> Result[Unit, String] {
  for entry in self.projects.entries() {
    if entry.id == project {
      return Ok(())
    }
  }
  Err("Project '\{project.to_string()}' is not registered in this instance.")
}

///|
/// `record_ledger_discovery`: records a product discovery without requiring a
/// branch, OpenSpec change, or live run.
async fn App::record_ledger_discovery(
  self : App,
  request : @app.RecordLedgerDiscoveryRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let title = domain_title(request.title) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let producer = domain_producer(request.producer) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let source_ref = domain_source_ref(request.source_ref) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = domain_rationale(request.rationale) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let fact_id = self.workflow_ledger.next_fact_id("disc")
  let recorded_at = (self.now)()
  self.workflow_ledger.apply_command(request.project, discovery_id, _ => {
    Ok(
      RecordDiscovery(
        fact_id~,
        project=request.project,
        discovery_id~,
        title~,
        producer~,
        source_ref~,
        rationale~,
        recorded_at~,
      ),
    )
  })
}

///|
/// `record_ledger_revision`: records a new intent revision linked to its
/// preceding revision. When `source_digest` is omitted, reads the contained
/// markdown file from the project workspace to derive the exact-byte digest,
/// portable intent URI, and readiness status.
async fn App::record_ledger_revision(
  self : App,
  request : @app.RecordLedgerRevisionRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let producer = domain_producer(request.producer) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let source_ref = domain_source_ref(request.source_ref) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = domain_rationale(request.rationale) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let (source_digest, intent_uri, status) : (
    @workflow_ledger.SourceDigest,
    @intent.PortableIntentUri?,
    @workflow_ledger.RevisionStatus,
  ) = match request.source_digest {
    Some(explicit_digest) => {
      let dig = domain_source_digest(explicit_digest) catch {
        err => return Refused(code=InvalidInput, reason=err.message())
      }
      let uri : @intent.PortableIntentUri? = match request.intent_uri {
        None => None
        Some(raw_uri) =>
          Some(
            @intent.PortableIntentUri(raw_uri.to_string()) catch {
              err =>
                return Refused(code=InvalidInput, reason=@debug.to_string(err))
            },
          )
      }
      let st = match request.status {
        Some(s) => domain_status(s)
        None => Draft
      }
      (dig, uri, st)
    }
    None => {
      let ws = match
        self.resolve_ledger_workspace(request.project, request.workspace) {
        Ok(rw) => rw
        Err(reason) => return Refused(code=WorkspaceUnavailable, reason~)
      }
      let (doc_path, raw_text, exact_digest) = match
        read_contained_markdown(ws.root, source_ref.as_str()) {
        Ok(Some(triple)) => triple
        Ok(None) =>
          return Refused(
            code=InvalidInput,
            reason="Source document '\{source_ref.as_str()}' does not exist in workspace '\{ws.name}'.",
          )
        Err(reason) => return Refused(code=InvalidInput, reason~)
      }
      let dig = @workflow_ledger.SourceDigest::from_exact_byte_digest(
        exact_digest,
      ) catch {
        err => return Refused(code=InvalidInput, reason=err.message())
      }
      let default_urn = default_product_urn_for(ws)
      let parsed_doc : @intent.ProductIntentDoc? = Some(
        @intent.parse_product_intent_document(
          path=doc_path,
          raw_text~,
          default_product_urn=default_urn,
          exact_digest~,
        ),
      ) catch {
        _ => None
      }
      let uri : @intent.PortableIntentUri? = match request.intent_uri {
        Some(raw_uri) =>
          Some(
            @intent.PortableIntentUri(raw_uri.to_string()) catch {
              err =>
                return Refused(code=InvalidInput, reason=@debug.to_string(err))
            },
          )
        None =>
          parsed_doc.map(doc => {
            @intent.PortableIntentUri::build(
              product_urn=doc.product_urn(),
              intent_id=doc.intent_id(),
              path=doc.path(),
            )
          })
      }
      let st = match request.status {
        Some(s) => domain_status(s)
        None =>
          match parsed_doc {
            Some(doc) => domain_status_from_intent(doc.status())
            None => Draft
          }
      }
      (dig, uri, st)
    }
  }
  let fact_id = self.workflow_ledger.next_fact_id("rev")
  let recorded_at = (self.now)()
  self.workflow_ledger.apply_command(request.project, discovery_id, _ => {
    Ok(
      RecordRevision(
        fact_id~,
        intent_uri~,
        source_ref~,
        source_digest~,
        status~,
        producer~,
        rationale~,
        recorded_at~,
      ),
    )
  })
}

///|
/// `defer_ledger_discovery`: defers a discovery with rationale without creating
/// a branch or live run.
async fn App::defer_ledger_discovery(
  self : App,
  request : @app.DispositionLedgerDiscoveryRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let producer = domain_producer(request.producer) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = domain_rationale(request.rationale) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let fact_id = self.workflow_ledger.next_fact_id("defer")
  let recorded_at = (self.now)()
  self.workflow_ledger.apply_command(request.project, discovery_id, _ => {
    Ok(DeferDiscovery(fact_id~, producer~, rationale~, recorded_at~))
  })
}

///|
/// `withdraw_ledger_discovery`: withdraws a discovery with rationale without
/// creating a branch or live run.
async fn App::withdraw_ledger_discovery(
  self : App,
  request : @app.DispositionLedgerDiscoveryRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let producer = domain_producer(request.producer) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = domain_rationale(request.rationale) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let fact_id = self.workflow_ledger.next_fact_id("withdraw")
  let recorded_at = (self.now)()
  self.workflow_ledger.apply_command(request.project, discovery_id, _ => {
    Ok(WithdrawDiscovery(fact_id~, producer~, rationale~, recorded_at~))
  })
}

///|
/// Reads workspace workflow files for `record_ledger_handoff` in fail-closed
/// mode: rejects unreadable, oversized, or escaping `.mission-control/workflow.toml`
/// and escaping/unreadable `.mission-control/workflows/` rather than silently
/// falling back to the default workflow.
async fn App::read_workflow_files_strict_for(
  self : App,
  target : @app.WorkspaceRef,
) -> Result[@core.WorkflowFiles, String] noraise {
  let ws_root = self.resolve_workspace_root(target) catch {
    Refusal(reason) => return Err(reason)
  }
  match self.machine.real_path(ws_root) {
    Resolved(_) => ()
    Missing =>
      return Err("Workspace folder is missing: \{ws_root.to_string()}.")
    TimedOut =>
      return Err(
        "Timed out resolving workspace folder: \{ws_root.to_string()}.",
      )
    Failed(reason) => return Err("Cannot access workspace folder: \{reason}.")
  }
  let workflow_paths = CommentsPaths(ws_root) catch {
    Refusal(reason) => return Err(reason)
  }
  let listings = Listings(workflow_paths)
  let wf_path = @resource.WorkspacePath(@core.workflow_settings_file) catch {
    _ => abort(".mission-control/workflow.toml is valid")
  }
  match read_document(workflow_paths, listings, wf_path) {
    DocumentOf(_, _) | NotThere => ()
    Outside =>
      return Err(
        "Workflow settings file '\{@core.workflow_settings_file}' resolves outside the workspace root.",
      )
    Large =>
      return Err(
        "Workflow settings file '\{@core.workflow_settings_file}' exceeds the maximum readable size.",
      )
    Unreadable(reason) =>
      return Err(
        "Workflow settings file '\{@core.workflow_settings_file}' is unreadable: \{reason}.",
      )
  }
  let packs_dir_raw = ws_root.child(@core.workflow_packs_folder).to_string()
  let packs_dir_exists = @fs.exists(packs_dir_raw) catch { _ => false }
  if packs_dir_exists {
    match listings.names_of(@core.workflow_packs_folder) {
      Listed(_) => ()
      OutsideRoot =>
        return Err(
          "Workflow packs folder '\{@core.workflow_packs_folder}' resolves outside the workspace root.",
        )
      Unlisted =>
        return Err(
          "Workflow packs folder '\{@core.workflow_packs_folder}' could not be listed.",
        )
    }
  }
  Ok(read_workspace_workflow_files(workflow_paths, listings))
}

///|
/// Reads a contained workspace Markdown file and computes BOTH its `fnv1a64`
/// `ExactByteDigest` and `sha256` digest from the exact same raw bytes.
async fn read_contained_markdown_digests(
  ws_root : @core.FolderPath,
  rel_path : String,
) -> Result[
  (
    @intent.DocumentPath,
    String,
    @intent.ExactByteDigest,
    @workflow_ledger.LiveSourceDigests,
  )?,
  String,
] noraise {
  let (clean_rel, target_abs, _) = match
    verify_sync_workspace_target(ws_root, rel_path) {
    Ok(triple) => triple
    Err(reason) => return Err(reason)
  }
  let exists = @fs.exists(target_abs) catch { _ => false }
  if !exists {
    return Ok(None)
  }
  let bytes = @fs.read_file(target_abs).binary() catch {
    err =>
      return Err("Could not read '\{clean_rel.as_str()}': \{reason_of(err)}")
  }
  guard @core.decode_lossless_utf8(bytes) is Some(text) else {
    return Err("File '\{clean_rel.as_str()}' is not valid lossless UTF-8.")
  }
  let doc_path = @intent.DocumentPath(clean_rel.as_str()) catch {
    _ => return Err("Invalid document path '\{clean_rel.as_str()}'.")
  }
  let exact_digest = @intent.ExactByteDigest::of_bytes(bytes)
  let fnv = @workflow_ledger.SourceDigest::from_exact_byte_digest(exact_digest) catch {
    err => return Err(err.message())
  }
  let sha = @workflow_ledger.SourceDigest("sha256:\{@runs.sha256_hex(bytes)}") catch {
    err => return Err(err.message())
  }
  let live_digests = @workflow_ledger.LiveSourceDigests(fnv1a64=fnv, sha256=sha) catch {
    err => return Err(err.message())
  }
  Ok(Some((doc_path, text, exact_digest, live_digests)))
}

///|
/// `record_ledger_handoff`: acquires the shared canonical workspace lock and
/// the ledger project lock, then rechecks the live product intent document
/// exact-byte digest (matching the declared algorithm), portable intent
/// identity, Ready status, effective workflow digest, and active workflow
/// ready exit gate before recording an immutable intent handoff for the
/// current revision.
async fn App::record_ledger_handoff(
  self : App,
  request : @app.RecordLedgerHandoffRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let revision = domain_revision_number(request.revision) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let producer = domain_producer(request.producer) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let rationale = domain_rationale(request.rationale) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let expected_source_digest : @workflow_ledger.SourceDigest? = match
    request.expected_source_digest {
    None => None
    Some(d) =>
      Some(
        domain_source_digest(d) catch {
          err => return Refused(code=InvalidInput, reason=err.message())
        },
      )
  }
  let caller_evidence : Array[@workflow_ledger.EvidenceRef] = []
  for raw_ev in request.evidence_refs {
    let ev = @workflow_ledger.EvidenceRef(raw_ev.to_string()) catch {
      err => return Refused(code=InvalidInput, reason=err.message())
    }
    caller_evidence.push(ev)
  }
  let ws = match
    self.resolve_ledger_workspace(request.project, request.workspace) {
    Ok(rw) => rw
    Err(reason) => return Refused(code=WorkspaceUnavailable, reason~)
  }
  // Hold the shared canonical workspace lock across source/workflow/gate reads
  // and ledger append so concurrent agent authoring or intent sync writes
  // cannot race with verification.
  let locked_reply = with_canonical_workspace_locks(
    self.agents.workspace_apply_locks,
    self.folder.base().locks(),
    [ws.root][:],
    index_path=None,
    timeout_ms=intent_sync_lock_timeout_ms,
    async fn() -> @app.LedgerDiscoveryReply noraise {
      let outcome : Ref[@app.LedgerDiscoveryReply] = Ref(
        Refused(code=StorageFailure, reason="uninitialized ledger reply"),
      )
      let lock_res : Result[Unit, WorkflowLedgerStoreError] = try {
        self.workflow_ledger.store.val.with_project_lock(request.project, async fn() -> Unit raise WorkflowLedgerStoreError {
          let current = self.workflow_ledger.load_state(
            request.project,
            discovery_id,
          )
          if !current.exists() {
            outcome.val = Refused(
              code=DiscoveryNotFound,
              reason=@workflow_ledger.WorkflowLedgerRejection::DiscoveryNotFound.message(),
            )
            return
          }
          if !(current.lifecycle() is Active) {
            let rej = @workflow_ledger.WorkflowLedgerRejection::DiscoveryNotActive(
              lifecycle=current.lifecycle(),
            )
            outcome.val = Refused(
              code=@workflow_ledger.rejection_to_wire_code(rej),
              reason=rej.message(),
            )
            return
          }
          guard current.find_revision(revision) is Some(target_rev) else {
            let rej = @workflow_ledger.WorkflowLedgerRejection::RevisionNotFound(
              requested=revision,
            )
            outcome.val = Refused(code=RevisionNotFound, reason=rej.message())
            return
          }
          guard current.current_revision() is Some(current_rev) else {
            let rej = @workflow_ledger.WorkflowLedgerRejection::RevisionNotFound(
              requested=revision,
            )
            outcome.val = Refused(code=RevisionNotFound, reason=rej.message())
            return
          }
          if current_rev.revision() != revision {
            let rej = @workflow_ledger.WorkflowLedgerRejection::StaleRevision(
              requested=revision,
              current=current_rev.revision(),
            )
            outcome.val = Refused(code=StaleRevision, reason=rej.message())
            return
          }
          let (prod_path, prod_text, prod_digest, live_digests) = match
            read_contained_markdown_digests(
              ws.root,
              target_rev.source_ref().as_str(),
            ) {
            Ok(Some(quad)) => quad
            Ok(None) => {
              outcome.val = Refused(
                code=InvalidInput,
                reason="Product intent file '\{target_rev.source_ref().as_str()}' does not exist in workspace '\{ws.name}'.",
              )
              return
            }
            Err(reason) => {
              outcome.val = Refused(code=InvalidInput, reason~)
              return
            }
          }
          let default_urn = default_product_urn_for(ws)
          let prod_doc = @intent.parse_product_intent_document(
            path=prod_path,
            raw_text=prod_text,
            default_product_urn=default_urn,
            exact_digest=prod_digest,
          ) catch {
            err => {
              outcome.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          let current_status = domain_status_from_intent(prod_doc.status())
          let wf_files = match self.read_workflow_files_strict_for(ws.ws_ref) {
            Ok(files) => files
            Err(reason) => {
              outcome.val = Refused(
                code=GateNotSatisfied,
                reason="Cannot evaluate active workflow ready exit gate: \{reason}",
              )
              return
            }
          }
          let ws_wf = @core.WorkspaceWorkflow::of_files(wf_files)
          let workflow_name = @app.WireWorkflowName(
            ws_wf.effective.name.to_string(),
          ) catch {
            err => {
              outcome.val = Refused(code=InvalidInput, reason=err.message())
              return
            }
          }
          let workflow_digest = @runs.workflow_digest(ws_wf.effective)
          let gate_name = @workflow_ledger.GateName::ready()
          let links_state = self.workflow_ledger.load_links_state(
            request.project,
          )
          let mut disputed_evidence_reason : String? = None
          for ev in caller_evidence {
            if links_state.references_disputed_fact(ev) is Some(fid) {
              disputed_evidence_reason = Some(
                "Evidence '\{ev.as_str()}' cites disputed or retracted ledger fact '\{fid.as_str()}'; a discrepancy or dispute cannot authorize a workflow gate.",
              )
              break
            }
          }
          let gate_check : @workflow_ledger.GateEvidenceStatus = if disputed_evidence_reason
            is Some(reason) {
            Unsatisfied(gate=gate_name, unmet_condition=reason)
          } else if !ws_wf.file_problems.is_empty() {
            let first_problem = ws_wf.file_problems[0].message
            Unsatisfied(
              gate=gate_name,
              unmet_condition="Workflow configuration has validation problems (\{first_problem}); ready exit gate cannot be verified.",
            )
          } else if !ws_wf.effective.problems.is_empty() {
            let first_eff = ws_wf.effective.problems[0].message
            Unsatisfied(
              gate=gate_name,
              unmet_condition="Effective workflow has merge problems (\{first_eff}); ready exit gate cannot be verified.",
            )
          } else if !ws_wf.notes.is_empty() {
            let first_note = ws_wf.notes[0]
            Unsatisfied(
              gate=gate_name,
              unmet_condition="Workflow settings file could not be parsed cleanly (\{first_note}); ready exit gate cannot be verified.",
            )
          } else if ws_wf.unloaded_policy_file is Some(policy_file) {
            Unsatisfied(
              gate=gate_name,
              unmet_condition="Workflow policy file '\{policy_file}' could not be loaded; ready exit gate cannot be verified.",
            )
          } else if @core.has_active_ready_exit_gate(ws_wf) {
            let bundle_opt = load_contained_okf_bundle(ws.root, prod_path)
            let live_items = self.inspect_live_intent_items_for_gate(ws)
            let observed = @okf.Instant::of_millis((self.now)().to_int64())
            match
              @core.evaluate_ready_exit_gate_for_bundle(
                ws_wf,
                bundle_opt,
                prod_path.as_str(),
                prod_doc.product_urn(),
                prod_doc.intent_id(),
                live_items[:],
                observed~,
              ) {
              GateUnsatisfied(reason~, ..) =>
                Unsatisfied(gate=gate_name, unmet_condition=reason)
              GateSatisfied => {
                let refs : Array[@workflow_ledger.EvidenceRef] = []
                let gate_ref = @workflow_ledger.EvidenceRef(
                  "gate:\{ws_wf.effective.name.to_string()}:refine->deliver:ready:satisfied",
                ) catch {
                  _ => abort("generated gate evidence ref must be valid")
                }
                refs.push(gate_ref)
                for ev in caller_evidence {
                  if !refs.contains(ev) {
                    refs.push(ev)
                  }
                }
                Satisfied(
                  gate=gate_name,
                  evidence_refs=ReadOnlyArray::from_array(refs),
                )
              }
              GateNotActive =>
                if caller_evidence.is_empty() {
                  Unsatisfied(
                    gate=gate_name,
                    unmet_condition="No active workflow ready gate or verified gate evidence is present for '\{prod_path.as_str()}'.",
                  )
                } else {
                  Satisfied(
                    gate=gate_name,
                    evidence_refs=ReadOnlyArray::from_array(caller_evidence),
                  )
                }
            }
          } else if caller_evidence.is_empty() {
            Unsatisfied(
              gate=gate_name,
              unmet_condition="Workflow '\{ws_wf.effective.name.to_string()}' has no active refine -> deliver ready exit gate and no gate evidence reference was provided.",
            )
          } else {
            Satisfied(
              gate=gate_name,
              evidence_refs=ReadOnlyArray::from_array(caller_evidence),
            )
          }
          let gate_check : @workflow_ledger.GateEvidenceStatus = match
            gate_check {
            Satisfied(gate~, evidence_refs~) =>
              match
                links_state.check_evidence_against_markers(evidence_refs[:]) {
                Ok(_) => Satisfied(gate~, evidence_refs~)
                Err(reason) => Unsatisfied(gate~, unmet_condition=reason)
              }
            other => other
          }
          let fact_id = self.workflow_ledger.next_fact_id("handoff")
          let recorded_at = (self.now)()
          let cmd : @workflow_ledger.WorkflowLedgerCommand = RecordIntentHandoff(
            workspace=Some(ws.ws_ref),
            fact_id~,
            revision~,
            intent_uri=@intent.PortableIntentUri::build(
              product_urn=prod_doc.product_urn(),
              intent_id=prod_doc.intent_id(),
              path=prod_doc.path(),
            ),
            expected_source_digest~,
            live_digests~,
            current_status~,
            workflow=workflow_name,
            workflow_digest~,
            gate_check~,
            producer~,
            rationale~,
            recorded_at~,
          )
          match @workflow_ledger.decide(current, cmd) {
            Err(rejection) =>
              outcome.val = Refused(
                code=@workflow_ledger.rejection_to_wire_code(rejection),
                reason=rejection.message(),
              )
            Ok(new_events) => {
              let expected = expected_version_of(current.last_sequence())
              let _ = self.workflow_ledger.store.val.append(
                request.project,
                discovery_id,
                expected,
                new_events,
              )
              let updated = self.workflow_ledger.load_state(
                request.project,
                discovery_id,
              )
              let projected = @workflow_ledger.state_to_wire_detail(
                updated,
                verified_at=(self.now)(),
              ) catch {
                err => {
                  outcome.val = Refused(
                    code=StorageFailure,
                    reason=err.message(),
                  )
                  return
                }
              }
              match projected {
                Some(detail) => outcome.val = Ready(detail~)
                None =>
                  outcome.val = Refused(
                    code=StorageFailure,
                    reason="failed to project workflow ledger discovery after append",
                  )
              }
            }
          }
        })
        Ok(())
      } catch {
        err => Err(err)
      }
      match lock_res {
        Ok(_) => outcome.val
        Err(err) => Refused(code=StorageFailure, reason=err.message())
      }
    },
  )
  match locked_reply {
    Ok(reply) => reply
    Err(reason) => Refused(code=WorkspaceUnavailable, reason~)
  }
}

///|
/// `show_ledger_discovery`: read-only project-scoped query returning one
/// discovery's full history and source freshness with no implicit publication.
async fn App::show_ledger_discovery(
  self : App,
  request : @app.ShowLedgerDiscoveryRequest,
) -> @app.LedgerDiscoveryReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let discovery_id = domain_discovery_id(request.discovery_id) catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  let state = self.workflow_ledger.load_state(request.project, discovery_id) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let pub_snap = self.read_ledger_publication_freshness_snapshot(
    request.project,
  )
  let publication_state = pub_snap.stream_state(
    @workflow_ledger.published_discovery_stream_id(discovery_id),
  )
  let projected = @workflow_ledger.state_to_wire_detail(
    state,
    verified_at=(self.now)(),
    journal_configured=pub_snap.journal_configured,
    publication_state~,
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  match projected {
    Some(detail) => Ready(detail~)
    None => NotFound(discovery_id=request.discovery_id)
  }
}

///|
/// `list_ledger_discoveries`: read-only project-scoped query listing all
/// discoveries and source freshness with no implicit publication.
async fn App::list_ledger_discoveries(
  self : App,
  project : @app.ProjectId,
) -> @app.ListLedgerDiscoveriesReply noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let ids = self.workflow_ledger.store.val.list_project_discoveries(project) catch {
    err => {
      self.workflow_ledger.notify_read_failure(project)
      return Refused(code=StorageFailure, reason=err.message())
    }
  }
  let now = (self.now)()
  let pub_snap = self.read_ledger_publication_freshness_snapshot(project)
  let summaries : Array[@app.WireLedgerDiscoverySummary] = []
  let mut max_seq : Int64 = 0L
  for id in ids {
    let state = self.workflow_ledger.load_state(project, id) catch {
      err => return Refused(code=StorageFailure, reason=err.message())
    }
    if state.last_sequence() > max_seq {
      max_seq = state.last_sequence()
    }
    let item_pub_state = pub_snap.stream_state(
      @workflow_ledger.published_discovery_stream_id(id),
    )
    let summary_opt = @workflow_ledger.state_to_wire_summary(
      state,
      verified_at=now,
      journal_configured=pub_snap.journal_configured,
      publication_state=item_pub_state,
    ) catch {
      err => return Refused(code=StorageFailure, reason=err.message())
    }
    if summary_opt is Some(summary) {
      summaries.push(summary)
    }
  }
  Ready(project~, discoveries=ReadOnlyArray::from_array(summaries), freshness={
    local_sequence: max_seq,
    journal_configured: pub_snap.journal_configured,
    publication_state: pub_snap.aggregate_state(),
    verified_at: now,
  })
}

///|
async fn WorkflowLedgerService::load_links_state(
  self : WorkflowLedgerService,
  project : @app.ProjectId,
) -> @workflow_ledger.LedgerLinkState raise WorkflowLedgerStoreError {
  errdefer self.notify_read_failure(project)
  let stored = self.store.val.read_links_stream(project)
  @workflow_ledger.LedgerLinkState::fold_checked(project, stored[:]) catch {
    InvalidEventOrder(sequence~, reason~) =>
      raise LedgerCorruptEvent(
        stream=@workflow_ledger.project_links_stream_name,
        sequence~,
        reason~,
      )
    err =>
      raise LedgerCorruptEvent(
        stream=@workflow_ledger.project_links_stream_name,
        sequence=0L,
        reason=err.message(),
      )
  }
}

///|
fn domain_link_relation(
  r : @app.WireLinkRelation,
) -> @workflow_ledger.LinkRelation {
  match r {
    ContributesTo => ContributesTo
    DeliversRevision => DeliversRevision
    ExecutesFor => ExecutesFor
    ProducesArtifact => ProducesArtifact
    FeedbackFrom => FeedbackFrom
    Corrects => Corrects
  }
}

///|
fn domain_pr_state(
  s : @app.WirePullRequestObservedState,
) -> @workflow_ledger.PullRequestObservedState {
  match s {
    Open => Open
    Merged => Merged
    ClosedUnmerged => ClosedUnmerged
  }
}

///|
fn domain_run_outcome(
  o : @app.WireRunObservedOutcome,
) -> @workflow_ledger.RunObservedOutcome {
  match o {
    Running => Running
    Succeeded => Succeeded
    Failed => Failed
    Cancelled => Cancelled
    Unknown => Unknown
  }
}

///|
fn domain_goal_outcome(
  g : @app.WireGoalOutcomeStatus,
) -> @workflow_ledger.GoalOutcomeStatus {
  match g {
    Unknown => Unknown
    Achieved => Achieved
    PartiallyAchieved => PartiallyAchieved
    NotAchieved => NotAchieved
  }
}

///|
fn domain_entity_ref(
  entity : @app.WireLedgerEntityRef,
) -> @workflow_ledger.LedgerEntityRef raise @workflow_ledger.WorkflowLedgerError {
  match entity {
    Effort(project~, effort_id~, effort_kind~) =>
      Effort(
        project~,
        effort_id=@workflow_ledger.EffortId(effort_id.to_string()),
        kind=@workflow_ledger.EffortKind::of_wire(effort_kind),
      )
    DiscoveryRevision(project~, discovery_id~, revision~) =>
      DiscoveryRevision(
        project~,
        discovery_id=domain_discovery_id(discovery_id),
        revision=domain_revision_number(revision),
      )
    WorkItem(project~, work_item_id~) =>
      WorkItem(
        project~,
        work_item_id=@workflow_ledger.WorkItemKey(work_item_id.to_string()),
      )
    LiveRun(project~, run_id~) => LiveRun(project~, run_id~)
    PullRequest(project~, forge~, repository~, number~) =>
      PullRequest(
        project~,
        forge=@workflow_ledger.ForgeHost(forge.to_string()),
        repository=@workflow_ledger.RepositorySlug(repository.to_string()),
        number=@workflow_ledger.PullRequestNumber(number.to_int()),
      )
    Release(project~, forge~, repository~, tag~) =>
      Release(
        project~,
        forge=@workflow_ledger.ForgeHost(forge.to_string()),
        repository=@workflow_ledger.RepositorySlug(repository.to_string()),
        tag=@workflow_ledger.ReleaseTag(tag.to_string()),
      )
    Artifact(project~, source~, source_ref~) =>
      Artifact(
        project~,
        source=@workflow_ledger.SourceAuthorityId(source.to_string()),
        source_ref=domain_source_ref(source_ref),
      )
    Milestone(project~, milestone_id~) =>
      Milestone(
        project~,
        milestone_id=@workflow_ledger.MilestoneId(milestone_id.to_string()),
      )
  }
}

///|
fn domain_pr_ref(
  pr : @app.WirePullRequestRef,
) -> @workflow_ledger.PullRequestRef raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.PullRequestRef(
    project=pr.project,
    forge=@workflow_ledger.ForgeHost(pr.forge.to_string()),
    repository=@workflow_ledger.RepositorySlug(pr.repository.to_string()),
    number=@workflow_ledger.PullRequestNumber(pr.number.to_int()),
  )
}

///|
fn domain_release_ref(
  rel : @app.WireReleaseRef,
) -> @workflow_ledger.ReleaseRef raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.ReleaseRef(
    project=rel.project,
    forge=@workflow_ledger.ForgeHost(rel.forge.to_string()),
    repository=@workflow_ledger.RepositorySlug(rel.repository.to_string()),
    tag=@workflow_ledger.ReleaseTag(rel.tag.to_string()),
  )
}

///|
fn domain_discovery_rev_ref(
  rev : @app.WireDiscoveryRevisionRef,
) -> @workflow_ledger.DiscoveryRevisionRef raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.DiscoveryRevisionRef(
    project=rev.project,
    discovery_id=domain_discovery_id(rev.discovery_id),
    revision=domain_revision_number(rev.revision),
  )
}

///|
fn domain_live_run_ref(
  run : @app.WireLiveRunRef,
) -> @workflow_ledger.LiveRunRef {
  @workflow_ledger.LiveRunRef(project=run.project, run_id=run.run_id)
}

///|
fn domain_observation_payload(
  obs : @app.WireLedgerObservationPayload,
) -> @workflow_ledger.LedgerObservationPayload raise @workflow_ledger.WorkflowLedgerError {
  match obs {
    PullRequestStateObserved(pr~, state~, authoritative~) =>
      PullRequestStateObserved(
        pr=domain_pr_ref(pr),
        state=domain_pr_state(state),
        authoritative~,
      )
    RunOutcomeObserved(run~, outcome~) =>
      RunOutcomeObserved(
        run=domain_live_run_ref(run),
        outcome=domain_run_outcome(outcome),
      )
    ReleasePublished(release~, delivered_revision~) => {
      let deliv : @workflow_ledger.DiscoveryRevisionRef? = match
        delivered_revision {
        Some(r) => Some(domain_discovery_rev_ref(r))
        None => None
      }
      ReleasePublished(
        release=domain_release_ref(release),
        delivered_revision=deliv,
      )
    }
    OutcomeAssessed(subject~, status~, summary~) =>
      OutcomeAssessed(
        subject=domain_entity_ref(subject),
        status=domain_goal_outcome(status),
        summary=domain_rationale(summary),
      )
    ReleaseFeedbackRecorded(
      release~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      ReleaseFeedbackRecorded(
        release=domain_release_ref(release),
        origin_discovery=domain_discovery_id(origin_discovery),
        origin_revision=domain_revision_number(origin_revision),
        followup_discovery=domain_discovery_id(followup_discovery),
        summary=domain_rationale(summary),
      )
  }
}

///|
fn domain_correction_resolution(
  res : @app.WireCorrectionResolution,
) -> @workflow_ledger.CorrectionResolution raise @workflow_ledger.WorkflowLedgerError {
  match res {
    Superseded => Superseded
    Retracted => Retracted
    Disputed(authoritative_fact~) => {
      let auth : @workflow_ledger.FactId? = match authoritative_fact {
        Some(fid) => Some(@workflow_ledger.FactId(fid.to_string()))
        None => None
      }
      Disputed(authoritative_fact=auth)
    }
  }
}

///|
fn domain_provenance(
  producer : @app.WireProducerRef,
  source : @app.WireSourceAuthorityId,
  source_revision : @app.WireSourceRevision,
  observed_at : @app.UnixMillis,
  effective_at : @app.UnixMillis?,
  rationale : @app.WireRationale,
) -> @workflow_ledger.ObservationProvenance raise @workflow_ledger.WorkflowLedgerError {
  @workflow_ledger.ObservationProvenance(
    producer=domain_producer(producer),
    source=@workflow_ledger.SourceAuthorityId(source.to_string()),
    source_revision=@workflow_ledger.SourceRevision(source_revision.to_string()),
    observed_at~,
    effective_at~,
    rationale=domain_rationale(rationale),
  )
}

///|
/// Reads what the dictionary of the main folder of the project says about the
/// kinds of effort with these names. A command with only built-in kinds has no
/// name to resolve. When the dictionary is not available, a command for a
/// registered effort still has an effect.
async fn App::read_effort_kinds(
  self : App,
  project : @app.ProjectId,
  names : ReadOnlyArray[String],
) -> @workflow_ledger.EffortKinds noraise {
  if names.is_empty() {
    return @workflow_ledger.EffortKinds()
  }
  let workspace = match self.resolve_ledger_workspace(project, None) {
    Ok(main) => main.ws_ref
    Err(reason) => return @workflow_ledger.EffortKinds(unavailable=reason)
  }
  let found = self
    .analysis_executor()
    .resolve_effort_kinds({ workspace, names, }) catch {
      Refusal(reason) => return @workflow_ledger.EffortKinds(unavailable=reason)
    }
  let answers : Map[String, Result[@workflow_ledger.EffortKind, String]] = Map([])
  for answer in found.answers {
    match (answer.kind, answer.reason) {
      (Some(kind), _) =>
        answers[answer.name] = Ok(@workflow_ledger.EffortKind::of_wire(kind))
      (None, Some(reason)) => answers[answer.name] = Err(reason)
      (None, None) => ()
    }
  }
  @workflow_ledger.EffortKinds(
    answers~,
    declared=found.declared,
    more_declared=found.more_declared,
  )
}

///|
/// Reads the milestone documents of the main folder of the project. The profile
/// `planning` has no effect on this answer.
async fn App::read_milestone_documents(
  self : App,
  project : @app.ProjectId,
) -> @workflow_ledger.MilestoneDocuments noraise {
  let workspace = match self.resolve_ledger_workspace(project, None) {
    Ok(main) => main.ws_ref
    Err(reason) => return @workflow_ledger.MilestoneDocuments(unread=reason)
  }
  let found = self.analysis_executor().list_planning_documents(workspace) catch {
      Refusal(reason) =>
        return @workflow_ledger.MilestoneDocuments(unread=reason)
    }
  let milestones : Array[@workflow_ledger.MilestoneDocument] = []
  for milestone in found.milestones {
    if milestone.id is Some(id) {
      milestones.push({
        // The document and the ledger have the same rule for an identifier.
        id: @workflow_ledger.MilestoneId(id.to_string()) catch {
          _ => continue
        },
        name: milestone.document.name,
        archived: milestone.archived,
      })
    }
  }
  @workflow_ledger.MilestoneDocuments(
    documents=ReadOnlyArray::from_array(milestones),
    unread?=if found.problems.is_empty() {
      None
    } else {
      Some(found.problems.iter().join(" "))
    },
  )
}

///|
async fn App::apply_ledger_link_command(
  self : App,
  project : @app.ProjectId,
  build_command : () -> @workflow_ledger.LedgerLinkCommand raise @workflow_ledger.WorkflowLedgerError,
) -> @app.LedgerLinksReply noraise {
  match self.ensure_project_registered(project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let cmd = build_command() catch {
    err => return Refused(code=InvalidInput, reason=err.message())
  }
  // The analysis can take some time, so it ends before the ledger takes the
  // lock. The decision in the lock compares the answers with the registration.
  let kinds = self.read_effort_kinds(project, cmd.effort_kind_names())
  let milestones = if cmd.milestone() is Some(_) {
    self.read_milestone_documents(project)
  } else {
    @workflow_ledger.MilestoneDocuments()
  }
  let updated = match
    self.commit_ledger_links(project, kinds~, milestones~, _ => Ok([cmd])) {
    Ok(updated) => updated
    Err((code, reason)) => return Refused(code~, reason~)
  }
  let view = @workflow_ledger.link_state_to_wire_view(
    updated,
    verified_at=(self.now)(),
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  Ready(view~)
}

///|
/// Why the ledger has no new record.
type LedgerRefusal = (@app.WireLedgerRefusalCode, String)

///|
/// Records the events of all the commands, or no event. `commands` gets the
/// links as they are under the lock of the project. The answer is the state
/// after the change.
async fn App::commit_ledger_links(
  self : App,
  project : @app.ProjectId,
  kinds~ : @workflow_ledger.EffortKinds,
  milestones~ : @workflow_ledger.MilestoneDocuments,
  require_clean_ledger~ : Bool = false,
  commands : (@workflow_ledger.LedgerLinkState) -> Result[
    ReadOnlyArray[@workflow_ledger.LedgerLinkCommand],
    LedgerRefusal,
  ],
) -> Result[@workflow_ledger.LedgerLinkState, LedgerRefusal] noraise {
  let outcome : Ref[Result[@workflow_ledger.LedgerLinkState, LedgerRefusal]] = Ref(
    Err((StorageFailure, "uninitialized")),
  )
  let lock_res : Result[Unit, WorkflowLedgerStoreError] = try {
    self.workflow_ledger.store.val.with_project_lock(project, () => {
      if require_clean_ledger {
        let files = self.workflow_ledger.store.val.read_files_under_lock(
          project,
        )
        let check = @workflow_ledger.check_ledger(files.folder)
        if check.fault() is Some(Damaged) {
          outcome.val = Err(
            (
              InvalidInput,
              "Confirm the repair first before adding this record.",
            ),
          )
          return
        }
        if check.fault() is Some(NewerVersion) {
          outcome.val = Err(
            (
              InvalidInput,
              "Update Mission Control before adding records to this ledger.",
            ),
          )
          return
        }
      }
      let current = self.workflow_ledger.load_links_state(project)
      let commands = match commands(current) {
        Ok(commands) => commands
        Err(refusal) => {
          outcome.val = Err(refusal)
          return
        }
      }
      match
        @workflow_ledger.decide_all_links(
          current,
          commands,
          kinds~,
          milestones~,
        ) {
        Err(rejection) =>
          outcome.val = Err(
            (
              @workflow_ledger.link_rejection_to_wire_code(rejection),
              rejection.message(),
            ),
          )
        Ok(new_events) => {
          if !new_events.is_empty() {
            let expected = expected_version_of(current.last_sequence())
            let _ = self.workflow_ledger.store.val.append_links(
              project, expected, new_events,
            )
          }
          // The records are saved now. A second read could fail, and the person
          // would then repeat a change that is in the ledger.
          let mut state = current
          for event in new_events {
            state = state.apply_event(state.last_sequence() + 1L, event)
          }
          outcome.val = Ok(state)
        }
      }
    })
    Ok(())
  } catch {
    err => Err(err)
  }
  match lock_res {
    Ok(_) => outcome.val
    Err(err) => Err((StorageFailure, err.message()))
  }
}

///|
/// `register_ledger_effort`: registers an epic, sprint, spree, campaign,
/// workstream, or an effort of a kind that the project declares in the project's
/// single owning link stream (`g_links`).
async fn App::register_ledger_effort(
  self : App,
  request : @app.RegisterLedgerEffortRequest,
) -> @app.LedgerLinksReply noraise {
  self.apply_ledger_link_command(request.project, () => {
    let prov = domain_provenance(
      request.producer,
      request.source,
      request.source_revision,
      (self.now)(),
      request.effective_at,
      request.rationale,
    )
    RegisterEffort(
      fact_id=self.workflow_ledger.next_fact_id("effort"),
      project=request.project,
      effort_id=@workflow_ledger.EffortId(request.effort_id.to_string()),
      kind=@workflow_ledger.EffortKind::of_wire(request.effort_kind),
      title=domain_title(request.title),
      provenance=prov,
    )
  })
}

///|
/// `add_ledger_link`: records a typed relationship link between two qualified
/// entities in the same project.
async fn App::add_ledger_link(
  self : App,
  request : @app.AddLedgerLinkRequest,
) -> @app.LedgerLinksReply noraise {
  self.apply_ledger_link_command(request.project, () => {
    let prov = domain_provenance(
      request.producer,
      request.source,
      request.source_revision,
      (self.now)(),
      request.effective_at,
      request.rationale,
    )
    AddLink(
      fact_id=self.workflow_ledger.next_fact_id("link"),
      link_id=@workflow_ledger.LinkId(request.link_id.to_string()),
      from_ref=domain_entity_ref(request.from_ref),
      to_ref=domain_entity_ref(request.to_ref),
      relation=domain_link_relation(request.relation),
      provenance=prov,
    )
  })
}

///|
/// `remove_ledger_link`: removes an active relationship link while preserving
/// its earlier history.
async fn App::remove_ledger_link(
  self : App,
  request : @app.RemoveLedgerLinkRequest,
) -> @app.LedgerLinksReply noraise {
  self.apply_ledger_link_command(request.project, () => {
    let prov = domain_provenance(
      request.producer,
      request.source,
      request.source_revision,
      (self.now)(),
      request.effective_at,
      request.rationale,
    )
    RemoveLink(
      fact_id=self.workflow_ledger.next_fact_id("unlink"),
      link_id=@workflow_ledger.LinkId(request.link_id.to_string()),
      provenance=prov,
    )
  })
}

///|
/// `record_ledger_observation`: records a PR state, live run outcome, release
/// publication, explicit goal outcome assessment, or post-release feedback.
async fn App::record_ledger_observation(
  self : App,
  request : @app.RecordLedgerObservationRequest,
) -> @app.LedgerLinksReply noraise {
  self.apply_ledger_link_command(request.project, () => {
    let prov = domain_provenance(
      request.producer,
      request.source,
      request.source_revision,
      (self.now)(),
      request.effective_at,
      request.rationale,
    )
    RecordObservation(
      fact_id=self.workflow_ledger.next_fact_id("obs"),
      observation=domain_observation_payload(request.observation),
      provenance=prov,
    )
  })
}

///|
/// `correct_ledger_fact`: records a superseding, retracting, or disputing
/// correction against an earlier fact in the project's link stream.
async fn App::correct_ledger_fact(
  self : App,
  request : @app.CorrectLedgerFactRequest,
) -> @app.LedgerLinksReply noraise {
  self.apply_ledger_link_command(request.project, () => {
    let prov = domain_provenance(
      request.producer,
      request.source,
      request.source_revision,
      (self.now)(),
      request.effective_at,
      request.rationale,
    )
    CorrectFact(
      fact_id=self.workflow_ledger.next_fact_id("corr"),
      corrects_fact=@workflow_ledger.FactId(request.corrects_fact.to_string()),
      resolution=domain_correction_resolution(request.resolution),
      provenance=prov,
    )
  })
}

///|
/// `show_ledger_links`: read-only project-scoped query returning efforts,
/// active and historical links, distinct counts, release outcomes, and
/// discrepancies with no implicit publication.
async fn App::show_ledger_links(
  self : App,
  request : @app.ShowLedgerLinksRequest,
) -> @app.LedgerLinksReply noraise {
  match self.ensure_project_registered(request.project) {
    Err(reason) => return Refused(code=InvalidInput, reason~)
    Ok(_) => ()
  }
  let filter_effort : @workflow_ledger.EffortId? = match request.effort_id {
    Some(eid) =>
      Some(
        @workflow_ledger.EffortId(eid.to_string()) catch {
          err => return Refused(code=InvalidInput, reason=err.message())
        },
      )
    None => None
  }
  let state = self.workflow_ledger.load_links_state(request.project) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  let pub_snap = self.read_ledger_publication_freshness_snapshot(
    request.project,
  )
  let view = @workflow_ledger.link_state_to_wire_view(
    state,
    effort_filter=filter_effort,
    verified_at=(self.now)(),
    journal_configured=pub_snap.journal_configured,
    publication_state=pub_snap.stream_state(
      @workflow_ledger.published_links_stream_id(),
    ),
  ) catch {
    err => return Refused(code=StorageFailure, reason=err.message())
  }
  Ready(view~)
}
