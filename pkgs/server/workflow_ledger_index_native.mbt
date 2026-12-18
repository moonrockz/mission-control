// Native SQLite workflow ledger report index (`add-workflow-ledger` IDX-1).
//
// Stores derived read-model rows, dual-end typed link indexes, processed fact
// identities, and per-source progress clocks (`local_seq` vs published Git
// `(version, digest)`) in an application-owned SQLite database strictly outside
// any Git repository (`<ledger_dir>/projects/<project_dir>/reports_index.sqlite`).
//
// Invariants enforced here:
// - Private (`scope = 'private'`) and published (`scope = 'published'`) rows
//   are strictly partitioned in every table and every query.
// - Every refresh commits derived rows, processed identities, source progress,
//   and projection schema version in one `BEGIN IMMEDIATE` transaction.
// - Interrupted refreshes roll back completely so readers keep seeing the
//   previous complete snapshot.
// - Projection schema changes automatically rebuild into a staged SQLite file,
//   verify equivalence against the portable fold oracle, and swap atomically.
// - Published prefix lineage replacement marks affected cached reports `Stale`
//   until an explicit `rebuild` stages a fresh SQLite file, verifies exact
//   equivalence against the portable fold oracle (snapshots + tables), and
//   swaps it atomically via `replace_file` (leaving the old index intact if
//   verification fails).

///|
let sqlite_report_index_file_name : String = "reports_index.sqlite"

///|
let sqlite_report_index_ddl : String =
  #|PRAGMA journal_mode = WAL;
  #|PRAGMA synchronous = NORMAL;
  #|PRAGMA busy_timeout = 5000;
  #|PRAGMA foreign_keys = ON;
  #|PRAGMA user_version = 1;
  #|
  #|CREATE TABLE IF NOT EXISTS wl_index_meta (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  projection_schema_version INTEGER NOT NULL,
  #|  coverage_json TEXT NOT NULL,
  #|  published_commit_id TEXT,
  #|  state_fingerprint TEXT NOT NULL,
  #|  verified_at_ms INTEGER NOT NULL,
  #|  entity_count INTEGER NOT NULL,
  #|  link_count INTEGER NOT NULL,
  #|  processed_identity_count INTEGER NOT NULL,
  #|  PRIMARY KEY (project_id, scope)
  #|) STRICT;
  #|
  #|CREATE TABLE IF NOT EXISTS wl_source_progress (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  source_kind TEXT NOT NULL CHECK (source_kind IN ('local_stream', 'published_stream')),
  #|  stream_key TEXT NOT NULL,
  #|  local_seq INTEGER,
  #|  published_version INTEGER,
  #|  published_digest TEXT,
  #|  PRIMARY KEY (project_id, scope, source_kind, stream_key)
  #|) STRICT;
  #|
  #|CREATE TABLE IF NOT EXISTS wl_processed_identities (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  stream_key TEXT NOT NULL,
  #|  sequence_num INTEGER NOT NULL,
  #|  fact_id TEXT NOT NULL,
  #|  payload_json TEXT NOT NULL,
  #|  PRIMARY KEY (project_id, scope, stream_key, sequence_num, fact_id)
  #|) STRICT;
  #|
  #|CREATE TABLE IF NOT EXISTS wl_entities (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  entity_kind TEXT NOT NULL,
  #|  entity_key TEXT NOT NULL,
  #|  revision_key TEXT NOT NULL,
  #|  source_stream TEXT NOT NULL,
  #|  payload_json TEXT NOT NULL,
  #|  PRIMARY KEY (project_id, scope, entity_kind, entity_key, revision_key)
  #|) STRICT;
  #|
  #|CREATE TABLE IF NOT EXISTS wl_links (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  link_id TEXT NOT NULL,
  #|  from_key TEXT NOT NULL,
  #|  to_key TEXT NOT NULL,
  #|  relation TEXT NOT NULL,
  #|  active INTEGER NOT NULL CHECK (active IN (0, 1)),
  #|  payload_json TEXT NOT NULL,
  #|  PRIMARY KEY (project_id, scope, link_id)
  #|) STRICT;
  #|
  #|CREATE INDEX IF NOT EXISTS idx_wl_links_from
  #|  ON wl_links (project_id, scope, from_key, relation, active);
  #|
  #|CREATE INDEX IF NOT EXISTS idx_wl_links_to
  #|  ON wl_links (project_id, scope, to_key, relation, active);
  #|
  #|CREATE TABLE IF NOT EXISTS wl_report_snapshots (
  #|  project_id TEXT NOT NULL,
  #|  scope TEXT NOT NULL CHECK (scope IN ('private', 'published')),
  #|  report_kind TEXT NOT NULL CHECK (report_kind IN ('handoffs', 'progress', 'outcomes', 'history')),
  #|  payload_json TEXT NOT NULL,
  #|  PRIMARY KEY (project_id, scope, report_kind)
  #|) STRICT;

///|
/// Native SQLite-backed `WorkflowLedgerReportIndex`.
pub struct SqliteWorkflowLedgerReportIndex {
  priv ledger_dir : @core.FolderPath
  priv workspace_roots_fn : () -> ReadOnlyArray[@core.FolderPath]
  priv probe : Ref[ContainmentProbe]
  priv locks_mutex : @async.Mutex
  priv project_locks : Map[@app.ProjectId, @async.Mutex]
  priv before_commit_hook : Ref[
    (() -> Unit raise WorkflowLedgerReportIndexError)?,
  ]
  priv tamper_staged_bundle_hook : Ref[
    ((@workflow_ledger.MaterializedReportBundle) -> @workflow_ledger.MaterializedReportBundle)?,
  ]
  priv mut rebuild_nonce : Int64
}

///|
/// Creates a native `SqliteWorkflowLedgerReportIndex` rooted strictly outside
/// Git under `ledger_dir`.
pub fn SqliteWorkflowLedgerReportIndex::SqliteWorkflowLedgerReportIndex(
  ledger_dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath] = () => [],
) -> SqliteWorkflowLedgerReportIndex {
  {
    ledger_dir,
    workspace_roots_fn: workspace_roots,
    probe: Ref(os_containment_probe()),
    locks_mutex: @async.Mutex(),
    project_locks: Map([]),
    before_commit_hook: Ref(None),
    tamper_staged_bundle_hook: Ref(None),
    rebuild_nonce: 0L,
  }
}

///|
/// Returns the default `WorkflowLedgerReportIndex` for native targets
/// (`SqliteWorkflowLedgerReportIndex`).
pub fn default_workflow_ledger_report_index(
  ledger_dir~ : @core.FolderPath,
  workspace_roots~ : () -> ReadOnlyArray[@core.FolderPath] = () => [],
) -> &WorkflowLedgerReportIndex {
  SqliteWorkflowLedgerReportIndex(ledger_dir~, workspace_roots~)
  as &WorkflowLedgerReportIndex
}

///|
fn SqliteWorkflowLedgerReportIndex::project_dir(
  self : SqliteWorkflowLedgerReportIndex,
  project_id : @app.ProjectId,
) -> @core.FolderPath {
  self.ledger_dir
  .child("projects")
  .child(@workflow_ledger.project_store_dir_name(project_id))
}

///|
async fn SqliteWorkflowLedgerReportIndex::project_lock(
  self : SqliteWorkflowLedgerReportIndex,
  project_id : @app.ProjectId,
) -> @async.Mutex noraise {
  self.locks_mutex.acquire()
  defer self.locks_mutex.release()
  match self.project_locks.get(project_id) {
    Some(m) => m
    None => {
      let m = @async.Mutex()
      self.project_locks[project_id] = m
      m
    }
  }
}

///|
fn map_index_containment_err(
  err : LiveRunStoreError,
) -> WorkflowLedgerReportIndexError {
  match err {
    StoreInsideGitRepository(store_path~, git_root~) =>
      ReportIndexInsideGitRepository(index_path=store_path, git_root~)
    StorePathEscapesRoot(store_path~, expected_root~) =>
      ReportIndexPathEscapesRoot(index_path=store_path, expected_root~)
    IoError(operation~, reason~) => ReportIndexIoError(operation~, reason~)
    other => ReportIndexIoError(operation="containment", reason=other.message())
  }
}

///|
async fn verify_sqlite_file_and_sidecars(
  canonical_proj_dir : @core.FolderPath,
  file_name : String,
  ws_roots : ReadOnlyArray[@core.FolderPath],
  probe : ContainmentProbe,
) -> String raise WorkflowLedgerReportIndexError {
  for suffix in ["", "-wal", "-shm", "-journal"] {
    let child = canonical_proj_dir.child("\{file_name}\{suffix}")
    let resolved = verify_folder_outside_git_with(child, ws_roots, probe) catch {
      err => raise map_index_containment_err(err)
    }
    if !canonical_proj_dir.contains(resolved) {
      raise ReportIndexPathEscapesRoot(
        index_path=resolved.to_string(),
        expected_root=canonical_proj_dir.to_string(),
      )
    }
  }
  canonical_proj_dir.child(file_name).to_string()
}

///|
/// Verifies `ledger_dir`, `projects/`, the project directory, and
/// `reports_index.sqlite` plus its `-wal`/`-shm`/`-journal` sidecars are all
/// strictly outside any Git repository and contained within the canonical root.
/// Returns the canonical project directory path.
async fn SqliteWorkflowLedgerReportIndex::verify_project_dir(
  self : SqliteWorkflowLedgerReportIndex,
  project_id : @app.ProjectId,
) -> @core.FolderPath raise WorkflowLedgerReportIndexError {
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  let resolved_root = verify_folder_outside_git_with(
    self.ledger_dir,
    ws_roots,
    probe,
  ) catch {
    err => raise map_index_containment_err(err)
  }
  let projects_dir = self.ledger_dir.child("projects")
  let resolved_projects = verify_folder_outside_git_with(
    projects_dir, ws_roots, probe,
  ) catch {
    err => raise map_index_containment_err(err)
  }
  if !resolved_root.contains(resolved_projects) {
    raise ReportIndexPathEscapesRoot(
      index_path=resolved_projects.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  let proj_dir = self.project_dir(project_id)
  let resolved_proj = verify_folder_outside_git_with(proj_dir, ws_roots, probe) catch {
    err => raise map_index_containment_err(err)
  }
  if !resolved_root.contains(resolved_proj) {
    raise ReportIndexPathEscapesRoot(
      index_path=resolved_proj.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  @fs.mkdir(
    proj_dir.to_string(),
    permission=0o700,
    recursive=true,
    allow_exist=true,
  ) catch {
    err =>
      raise ReportIndexIoError(
        operation="mkdir(\{proj_dir.to_string()})",
        reason=err.to_string(),
      )
  }
  // Re-verify after mkdir and verify target DB + sidecars to close TOCTOU symlink races.
  let post_proj = verify_folder_outside_git_with(proj_dir, ws_roots, probe) catch {
    err => raise map_index_containment_err(err)
  }
  if !resolved_root.contains(post_proj) {
    raise ReportIndexPathEscapesRoot(
      index_path=post_proj.to_string(),
      expected_root=resolved_root.to_string(),
    )
  }
  let _ = verify_sqlite_file_and_sidecars(
    post_proj, sqlite_report_index_file_name, ws_roots, probe,
  )
  post_proj
}

///|
fn scope_column_value(scope : @app.WireReportScope) -> String {
  match scope {
    Private => "private"
    Published => "published"
  }
}

///|
fn other_scope_column_value(scope : @app.WireReportScope) -> String {
  match scope {
    Private => "published"
    Published => "private"
  }
}

///|
fn link_relation_label(rel : @workflow_ledger.LinkRelation) -> String {
  match rel {
    ContributesTo => "ContributesTo"
    DeliversRevision => "DeliversRevision"
    ExecutesFor => "ExecutesFor"
    ProducesArtifact => "ProducesArtifact"
    FeedbackFrom => "FeedbackFrom"
    Corrects => "Corrects"
  }
}

///|
fn map_db_err(
  operation : String,
  err : @moondb.DbError,
) -> WorkflowLedgerReportIndexError {
  ReportIndexIoError(operation~, reason=err.to_string())
}

///|
fn open_sqlite_report_db(
  path : String,
) -> @moonsqlite.SqliteDriver raise WorkflowLedgerReportIndexError {
  let driver = @moonsqlite.SqliteDriver::open(path) catch {
    err => raise map_db_err("SqliteDriver::open(\{path})", err)
  }
  driver.exec_script(sqlite_report_index_ddl) catch {
    err => {
      driver.close()
      raise map_db_err("exec_script(ddl)", err)
    }
  }
  driver
}

///|
fn close_sqlite_cleanly(driver : @moonsqlite.SqliteDriver) -> Unit {
  ignore(
    driver.exec_script("PRAGMA wal_checkpoint(TRUNCATE);") catch {
      _ => ()
    },
  )
  driver.close()
}

///|
/// Flushes all WAL frames into the primary database file and switches to
/// `DELETE` journal mode, verifying the checkpoint row `(busy == 0, log ==
/// checkpointed)` and the resulting mode before the caller swaps or unlinks
/// sidecar files.
fn checkpoint_and_switch_delete_mode(
  driver : @moonsqlite.SqliteDriver,
) -> Result[Unit, String] {
  let ck_rows = driver.query("PRAGMA wal_checkpoint(TRUNCATE)", []) catch {
    err =>
      return Err("PRAGMA wal_checkpoint(TRUNCATE) failed: \{err.to_string()}")
  }
  if ck_rows.is_empty() {
    return Err("PRAGMA wal_checkpoint(TRUNCATE) returned no status row")
  }
  let busy = ck_rows[0].int64(0) catch { _ => 1L }
  let log_frames = ck_rows[0].int64(1) catch { _ => -1L }
  let ckpt_frames = ck_rows[0].int64(2) catch { _ => -2L }
  if busy != 0L {
    return Err(
      "PRAGMA wal_checkpoint(TRUNCATE) reported busy=\{busy} (active reader/writer holds WAL)",
    )
  }
  if log_frames >= 0L && ckpt_frames != log_frames {
    return Err(
      "PRAGMA wal_checkpoint(TRUNCATE) checkpointed \{ckpt_frames}/\{log_frames} frames",
    )
  }
  let mode_rows = driver.query("PRAGMA journal_mode = DELETE", []) catch {
    err => return Err("PRAGMA journal_mode = DELETE failed: \{err.to_string()}")
  }
  if mode_rows.is_empty() {
    return Err("PRAGMA journal_mode = DELETE returned no status row")
  }
  let mode = (mode_rows[0].text(0) catch { _ => "" }).to_lower()
  if mode != "delete" {
    return Err("PRAGMA journal_mode = DELETE left database in mode '\{mode}'")
  }
  Ok(())
}

///|
async fn remove_sqlite_sidecars(db_path : String) -> Unit noraise {
  for suffix in ["-wal", "-shm", "-journal"] {
    let sidecar = "\{db_path}\{suffix}"
    let exists = @fs.exists(sidecar) catch { _ => false }
    if exists {
      ignore(@fs.remove(sidecar) catch { _ => () })
    }
  }
}

///|
async fn remove_sqlite_file_and_sidecars(db_path : String) -> Unit noraise {
  remove_sqlite_sidecars(db_path)
  let exists = @fs.exists(db_path) catch { _ => false }
  if exists {
    ignore(@fs.remove(db_path) catch { _ => () })
  }
}

///|
priv struct StoredIndexMetaRow {
  projection_schema_version : Int32
  state_fingerprint : String
  entity_count : Int32
  link_count : Int32
  processed_identity_count : Int32
}

///|
fn[T : @json.FromJson] decode_json_text(
  label : String,
  raw : String,
) -> T raise WorkflowLedgerReportIndexError {
  let parsed = @json.parse(raw) catch {
    err =>
      raise ReportIndexCorrupt(
        reason="invalid JSON in \{label}: \{err.to_string()}",
      )
  }
  @json.from_json(parsed) catch {
    err =>
      raise ReportIndexCorrupt(
        reason="failed to decode \{label}: \{err.to_string()}",
      )
  }
}

///|
fn read_stored_meta(
  driver : @moonsqlite.SqliteDriver,
  project_id : String,
  scope_str : String,
) -> StoredIndexMetaRow? raise WorkflowLedgerReportIndexError {
  let rows = driver.query(
    "SELECT projection_schema_version, coverage_json, published_commit_id, state_fingerprint, verified_at_ms, entity_count, link_count, processed_identity_count FROM wl_index_meta WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("select wl_index_meta", err)
  }
  if rows.is_empty() {
    return None
  }
  let row = rows[0]
  let schema_ver = row.int(0) catch {
    err => raise map_db_err("wl_index_meta.projection_schema_version", err)
  }
  let state_fingerprint = row.text(3) catch {
    err => raise map_db_err("wl_index_meta.state_fingerprint", err)
  }
  let entity_count = (row.int(5) catch {
    err => raise map_db_err("wl_index_meta.entity_count", err)
  }).to_int()
  let link_count = (row.int(6) catch {
    err => raise map_db_err("wl_index_meta.link_count", err)
  }).to_int()
  let processed_identity_count = (row.int(7) catch {
    err => raise map_db_err("wl_index_meta.processed_identity_count", err)
  }).to_int()
  // Only strictly validate current-schema metadata fields so an older schema
  // row still returns `schema_ver != current` cleanly for automatic rebuild.
  if schema_ver == @workflow_ledger.workflow_ledger_report_schema_version {
    let coverage_raw = row.text(1) catch {
      err => raise map_db_err("wl_index_meta.coverage_json", err)
    }
    let _ : @app.WireCoverageStatus = decode_json_text(
      "wl_index_meta.coverage_json", coverage_raw,
    )
    let commit_null = row.is_null(2) catch {
      err => raise map_db_err("wl_index_meta.published_commit_id", err)
    }
    if !commit_null {
      let raw_cid = row.text(2) catch {
        err => raise map_db_err("wl_index_meta.published_commit_id", err)
      }
      let _ = @app.WireGitCommitId(raw_cid) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid published_commit_id '\{raw_cid}': \{err.message()}",
          )
      }
    }
    let verified_at_ms = row.int64(4) catch {
      err => raise map_db_err("wl_index_meta.verified_at_ms", err)
    }
    let _ = @app.UnixMillis(verified_at_ms) catch {
      err =>
        raise ReportIndexCorrupt(
          reason="invalid verified_at_ms \{verified_at_ms}: \{@debug.to_string(err)}",
        )
    }
  }
  Some({
    projection_schema_version: schema_ver,
    state_fingerprint,
    entity_count,
    link_count,
    processed_identity_count,
  })
}

///|
fn read_stored_progress(
  driver : @moonsqlite.SqliteDriver,
  project_id : String,
  scope_str : String,
) -> ReadOnlyArray[@app.WireStreamSourceProgress] raise WorkflowLedgerReportIndexError {
  let rows = driver.query(
    "SELECT source_kind, stream_key, local_seq, published_version, published_digest FROM wl_source_progress WHERE project_id = ? AND scope = ? ORDER BY source_kind ASC, stream_key ASC",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("select wl_source_progress", err)
  }
  let out : Array[@app.WireStreamSourceProgress] = []
  for row in rows {
    let kind = row.text(0) catch {
      err => raise map_db_err("wl_source_progress.source_kind", err)
    }
    let key = row.text(1) catch {
      err => raise map_db_err("wl_source_progress.stream_key", err)
    }
    if kind == "local_stream" {
      let seq = row.int64(2) catch {
        err => raise map_db_err("wl_source_progress.local_seq", err)
      }
      let stream_key = @app.WireStreamKey(key) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid local stream key in wl_source_progress: \{err.message()}",
          )
      }
      let sequence = @app.WireStreamPosition(seq) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid local sequence in wl_source_progress: \{err.message()}",
          )
      }
      out.push(LocalStream(stream=stream_key, sequence~))
    } else if kind == "published_stream" {
      let ver = row.int64(3) catch {
        err => raise map_db_err("wl_source_progress.published_version", err)
      }
      let dig = row.text(4) catch {
        err => raise map_db_err("wl_source_progress.published_digest", err)
      }
      let stream_id = @app.WireStreamKey(key) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid published stream_id in wl_source_progress: \{err.message()}",
          )
      }
      let version = @app.WireStreamPosition(ver) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid published version in wl_source_progress: \{err.message()}",
          )
      }
      let digest = @app.WireStreamDigest(dig) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="invalid published digest in wl_source_progress: \{err.message()}",
          )
      }
      out.push(PublishedStream(stream_id~, version~, digest~))
    } else {
      raise ReportIndexCorrupt(
        reason="unknown source_kind '\{kind}' in wl_source_progress",
      )
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn read_stored_reports(
  driver : @moonsqlite.SqliteDriver,
  project_id : String,
  scope_str : String,
) -> (
  @app.WireHandoffReportView,
  @app.WireProgressReportView,
  @app.WireOutcomeReportView,
  @app.WireHistoryReportView,
) raise WorkflowLedgerReportIndexError {
  let rows = driver.query(
    "SELECT report_kind, payload_json FROM wl_report_snapshots WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("select wl_report_snapshots", err)
  }
  let mut handoffs : @app.WireHandoffReportView? = None
  let mut progress : @app.WireProgressReportView? = None
  let mut outcomes : @app.WireOutcomeReportView? = None
  let mut history : @app.WireHistoryReportView? = None
  for row in rows {
    let kind = row.text(0) catch {
      err => raise map_db_err("wl_report_snapshots.report_kind", err)
    }
    let raw = row.text(1) catch {
      err => raise map_db_err("wl_report_snapshots.payload_json", err)
    }
    if kind == "handoffs" {
      handoffs = Some(decode_json_text("wl_report_snapshots.handoffs", raw))
    } else if kind == "progress" {
      progress = Some(decode_json_text("wl_report_snapshots.progress", raw))
    } else if kind == "outcomes" {
      outcomes = Some(decode_json_text("wl_report_snapshots.outcomes", raw))
    } else if kind == "history" {
      history = Some(decode_json_text("wl_report_snapshots.history", raw))
    }
  }
  match (handoffs, progress, outcomes, history) {
    (Some(h), Some(p), Some(o), Some(hi)) => (h, p, o, hi)
    _ =>
      raise ReportIndexCorrupt(
        reason="missing one or more report snapshots for (\{project_id}, \{scope_str})",
      )
  }
}

///|
fn count_table_rows_for_scope(
  driver : @moonsqlite.SqliteDriver,
  table_name : String,
  project_id : String,
  scope_str : String,
) -> Int32 raise WorkflowLedgerReportIndexError {
  let rows = driver.query(
    "SELECT COUNT(*) FROM \{table_name} WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("count \{table_name}", err)
  }
  if rows.is_empty() {
    0
  } else {
    (rows[0].int64(0) catch {
      err => raise map_db_err("count \{table_name}", err)
    }).to_int()
  }
}

///|
fn write_materialized_scope_txn(
  driver : @moonsqlite.SqliteDriver,
  materialized : @workflow_ledger.MaterializedReportBundle,
  state_fingerprint : String,
  verified_at : @app.UnixMillis,
  before_commit_hook : (() -> Unit raise WorkflowLedgerReportIndexError)?,
) -> Unit raise WorkflowLedgerReportIndexError {
  let project_id = Show::to_string(materialized.project)
  let scope_str = scope_column_value(materialized.scope)
  ignore(
    driver.execute("BEGIN IMMEDIATE", []) catch {
      err => raise map_db_err("BEGIN IMMEDIATE", err)
    },
  )
  errdefer (ignore(driver.execute("ROLLBACK", [])) catch { _ => () })
  // Delete only rows belonging to `(project_id, scope_str)` so the opposite
  // scope partition (`private` vs `published`) is strictly untouched.
  ignore(
    driver.execute(
      "DELETE FROM wl_index_meta WHERE project_id = ? AND scope = ?",
      [Text(project_id), Text(scope_str)],
    ) catch {
      err => raise map_db_err("delete wl_index_meta", err)
    },
  )
  ignore(
    driver.execute(
      "DELETE FROM wl_source_progress WHERE project_id = ? AND scope = ?",
      [Text(project_id), Text(scope_str)],
    ) catch {
      err => raise map_db_err("delete wl_source_progress", err)
    },
  )
  ignore(
    driver.execute(
      "DELETE FROM wl_processed_identities WHERE project_id = ? AND scope = ?",
      [Text(project_id), Text(scope_str)],
    ) catch {
      err => raise map_db_err("delete wl_processed_identities", err)
    },
  )
  ignore(
    driver.execute(
      "DELETE FROM wl_entities WHERE project_id = ? AND scope = ?",
      [Text(project_id), Text(scope_str)],
    ) catch {
      err => raise map_db_err("delete wl_entities", err)
    },
  )
  ignore(
    driver.execute("DELETE FROM wl_links WHERE project_id = ? AND scope = ?", [
      Text(project_id),
      Text(scope_str),
    ]) catch {
      err => raise map_db_err("delete wl_links", err)
    },
  )
  ignore(
    driver.execute(
      "DELETE FROM wl_report_snapshots WHERE project_id = ? AND scope = ?",
      [Text(project_id), Text(scope_str)],
    ) catch {
      err => raise map_db_err("delete wl_report_snapshots", err)
    },
  )

  // 1. Source progress clocks (local_seq and published (version, digest) kept separate).
  for sp in materialized.stream_progress {
    match sp {
      LocalStream(stream~, sequence~) =>
        ignore(
          driver.execute(
            "INSERT OR REPLACE INTO wl_source_progress (project_id, scope, source_kind, stream_key, local_seq, published_version, published_digest) VALUES (?, ?, 'local_stream', ?, ?, NULL, NULL)",
            [
              Text(project_id),
              Text(scope_str),
              Text(stream.to_string()),
              Int64(sequence.to_int64()),
            ],
          ) catch {
            err => raise map_db_err("insert wl_source_progress(local)", err)
          },
        )
      PublishedStream(stream_id~, version~, digest~) =>
        ignore(
          driver.execute(
            "INSERT OR REPLACE INTO wl_source_progress (project_id, scope, source_kind, stream_key, local_seq, published_version, published_digest) VALUES (?, ?, 'published_stream', ?, NULL, ?, ?)",
            [
              Text(project_id),
              Text(scope_str),
              Text(stream_id.to_string()),
              Int64(version.to_int64()),
              Text(digest.to_string()),
            ],
          ) catch {
            err => raise map_db_err("insert wl_source_progress(published)", err)
          },
        )
    }
  }

  // 2. Processed fact identities (keyed by (project, scope, stream, sequence, fact_id)
  //    so multi-clone published streams with colliding local fact_ids never violate UNIQUE).
  for id_row in materialized.identities {
    let payload_json = Json::object({
      "stream_key": Json::string(id_row.stream_key),
      "sequence_num": @json.to_json(id_row.sequence_num),
      "fact_id": Json::string(id_row.fact_id.as_str()),
      "fact_kind": id_row.fact_kind.to_json(),
    }).stringify()
    ignore(
      driver.execute(
        "INSERT OR REPLACE INTO wl_processed_identities (project_id, scope, stream_key, sequence_num, fact_id, payload_json) VALUES (?, ?, ?, ?, ?, ?)",
        [
          Text(project_id),
          Text(scope_str),
          Text(id_row.stream_key),
          Int64(id_row.sequence_num),
          Text(id_row.fact_id.as_str()),
          Text(payload_json),
        ],
      ) catch {
        err => raise map_db_err("insert wl_processed_identities", err)
      },
    )
  }

  // 3. Derived entities keyed by (project, scope, kind, key, revision).
  for ent in materialized.entities {
    ignore(
      driver.execute(
        "INSERT OR REPLACE INTO wl_entities (project_id, scope, entity_kind, entity_key, revision_key, source_stream, payload_json) VALUES (?, ?, ?, ?, ?, ?, ?)",
        [
          Text(project_id),
          Text(scope_str),
          Text(ent.entity_kind.label()),
          Text(ent.entity_key),
          Text(ent.revision_key),
          Text(ent.source_stream),
          Text(ent.summary_json.stringify()),
        ],
      ) catch {
        err => raise map_db_err("insert wl_entities", err)
      },
    )
  }

  // 4. Dual-end indexed typed links (`idx_wl_links_from`, `idx_wl_links_to`).
  for link in materialized.links {
    let rel_str = link_relation_label(link.relation)
    let payload_json = Json::object({
      "link_id": Json::string(link.link_id.as_str()),
      "from": Json::string(link.from_key),
      "to": Json::string(link.to_key),
      "relation": Json::string(rel_str),
      "active": Json::boolean(link.active),
    }).stringify()
    ignore(
      driver.execute(
        "INSERT OR REPLACE INTO wl_links (project_id, scope, link_id, from_key, to_key, relation, active, payload_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        [
          Text(project_id),
          Text(scope_str),
          Text(link.link_id.as_str()),
          Text(link.from_key),
          Text(link.to_key),
          Text(rel_str),
          Int(if link.active { 1 } else { 0 }),
          Text(payload_json),
        ],
      ) catch {
        err => raise map_db_err("insert wl_links", err)
      },
    )
  }

  // 5. Materialized unfiltered report snapshots.
  let snapshots : ReadOnlyArray[(String, String)] = [
    ("handoffs", materialized.handoffs.to_json().stringify()),
    ("progress", materialized.progress.to_json().stringify()),
    ("outcomes", materialized.outcomes.to_json().stringify()),
    ("history", materialized.history.to_json().stringify()),
  ]
  for pair in snapshots {
    ignore(
      driver.execute(
        "INSERT OR REPLACE INTO wl_report_snapshots (project_id, scope, report_kind, payload_json) VALUES (?, ?, ?, ?)",
        [Text(project_id), Text(scope_str), Text(pair.0), Text(pair.1)],
      ) catch {
        err => raise map_db_err("insert wl_report_snapshots", err)
      },
    )
  }

  // 6. Metadata row with projection schema version and coverage.
  let commit_val : @moondb.Value = match materialized.published_commit_id {
    Some(cid) => Text(cid.to_string())
    None => Null
  }
  ignore(
    driver.execute(
      "INSERT OR REPLACE INTO wl_index_meta (project_id, scope, projection_schema_version, coverage_json, published_commit_id, state_fingerprint, verified_at_ms, entity_count, link_count, processed_identity_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
      [
        Text(project_id),
        Text(scope_str),
        Int(@workflow_ledger.workflow_ledger_report_schema_version),
        Text(materialized.handoffs.freshness.coverage.to_json().stringify()),
        commit_val,
        Text(state_fingerprint),
        Int64(verified_at.to_int64()),
        Int(materialized.entities.length()),
        Int(materialized.links.length()),
        Int(materialized.identities.length()),
      ],
    ) catch {
      err => raise map_db_err("insert wl_index_meta", err)
    },
  )

  // Deterministic interruption injection hook (whitebox crash-rollback tests).
  if before_commit_hook is Some(hook) {
    hook()
  }

  ignore(
    driver.execute("COMMIT", []) catch {
      err => raise map_db_err("COMMIT", err)
    },
  )
}

///|
/// Copies all rows belonging to `scope_str` from `src` (opened read-only with
/// zero write DDL) into `dst` so rebuilding one scope (`private` vs
/// `published`) into a staged SQLite file never drops the sibling scope's
/// cached progress or staleness cursor.
fn copy_scope_partition(
  src : @moonsqlite.SqliteDriver,
  dst : @moonsqlite.SqliteDriver,
  project_id : String,
  scope_str : String,
) -> Unit raise WorkflowLedgerReportIndexError {
  // Check whether `wl_index_meta` exists in `src`; an older or empty DB has no
  // sibling partition to preserve, whereas lock/IO errors propagate cleanly.
  let has_meta = src.query(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'wl_index_meta'",
    [],
  ) catch {
    err => raise map_db_err("inspect sqlite_master for sibling copy", err)
  }
  if has_meta.is_empty() {
    return
  }
  let meta_rows = src.query(
    "SELECT projection_schema_version, coverage_json, published_commit_id, state_fingerprint, verified_at_ms, entity_count, link_count, processed_identity_count FROM wl_index_meta WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_index_meta", err)
  }
  if meta_rows.is_empty() {
    return
  }
  let prog_rows = src.query(
    "SELECT source_kind, stream_key, local_seq, published_version, published_digest FROM wl_source_progress WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_source_progress", err)
  }
  let id_rows = src.query(
    "SELECT stream_key, sequence_num, fact_id, payload_json FROM wl_processed_identities WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_processed_identities", err)
  }
  let ent_rows = src.query(
    "SELECT entity_kind, entity_key, revision_key, source_stream, payload_json FROM wl_entities WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_entities", err)
  }
  let link_rows = src.query(
    "SELECT link_id, from_key, to_key, relation, active, payload_json FROM wl_links WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_links", err)
  }
  let snap_rows = src.query(
    "SELECT report_kind, payload_json FROM wl_report_snapshots WHERE project_id = ? AND scope = ?",
    [Text(project_id), Text(scope_str)],
  ) catch {
    err => raise map_db_err("read sibling wl_report_snapshots", err)
  }
  ignore(
    dst.execute("BEGIN IMMEDIATE", []) catch {
      err => raise map_db_err("sibling copy BEGIN IMMEDIATE", err)
    },
  )
  errdefer (ignore(dst.execute("ROLLBACK", [])) catch { _ => () })
  for row in meta_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling meta col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling meta col 1", err)
      },
      row.get(2) catch {
        err => raise map_db_err("sibling meta col 2", err)
      },
      row.get(3) catch {
        err => raise map_db_err("sibling meta col 3", err)
      },
      row.get(4) catch {
        err => raise map_db_err("sibling meta col 4", err)
      },
      row.get(5) catch {
        err => raise map_db_err("sibling meta col 5", err)
      },
      row.get(6) catch {
        err => raise map_db_err("sibling meta col 6", err)
      },
      row.get(7) catch {
        err => raise map_db_err("sibling meta col 7", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_index_meta (project_id, scope, projection_schema_version, coverage_json, published_commit_id, state_fingerprint, verified_at_ms, entity_count, link_count, processed_identity_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_index_meta", err)
      },
    )
  }
  for row in prog_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling prog col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling prog col 1", err)
      },
      row.get(2) catch {
        err => raise map_db_err("sibling prog col 2", err)
      },
      row.get(3) catch {
        err => raise map_db_err("sibling prog col 3", err)
      },
      row.get(4) catch {
        err => raise map_db_err("sibling prog col 4", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_source_progress (project_id, scope, source_kind, stream_key, local_seq, published_version, published_digest) VALUES (?, ?, ?, ?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_source_progress", err)
      },
    )
  }
  for row in id_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling id col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling id col 1", err)
      },
      row.get(2) catch {
        err => raise map_db_err("sibling id col 2", err)
      },
      row.get(3) catch {
        err => raise map_db_err("sibling id col 3", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_processed_identities (project_id, scope, stream_key, sequence_num, fact_id, payload_json) VALUES (?, ?, ?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_processed_identities", err)
      },
    )
  }
  for row in ent_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling ent col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling ent col 1", err)
      },
      row.get(2) catch {
        err => raise map_db_err("sibling ent col 2", err)
      },
      row.get(3) catch {
        err => raise map_db_err("sibling ent col 3", err)
      },
      row.get(4) catch {
        err => raise map_db_err("sibling ent col 4", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_entities (project_id, scope, entity_kind, entity_key, revision_key, source_stream, payload_json) VALUES (?, ?, ?, ?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_entities", err)
      },
    )
  }
  for row in link_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling link col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling link col 1", err)
      },
      row.get(2) catch {
        err => raise map_db_err("sibling link col 2", err)
      },
      row.get(3) catch {
        err => raise map_db_err("sibling link col 3", err)
      },
      row.get(4) catch {
        err => raise map_db_err("sibling link col 4", err)
      },
      row.get(5) catch {
        err => raise map_db_err("sibling link col 5", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_links (project_id, scope, link_id, from_key, to_key, relation, active, payload_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_links", err)
      },
    )
  }
  for row in snap_rows {
    let params : Array[@moondb.Value] = [
      Text(project_id),
      Text(scope_str),
      row.get(0) catch {
        err => raise map_db_err("sibling snap col 0", err)
      },
      row.get(1) catch {
        err => raise map_db_err("sibling snap col 1", err)
      },
    ]
    ignore(
      dst.execute(
        "INSERT OR REPLACE INTO wl_report_snapshots (project_id, scope, report_kind, payload_json) VALUES (?, ?, ?, ?)",
        params,
      ) catch {
        err => raise map_db_err("write sibling wl_report_snapshots", err)
      },
    )
  }
  ignore(
    dst.execute("COMMIT", []) catch {
      err => raise map_db_err("sibling copy COMMIT", err)
    },
  )
}

///|
/// Core staged rebuild implementation (caller MUST already hold `project_lock`).
async fn SqliteWorkflowLedgerReportIndex::rebuild_locked(
  self : SqliteWorkflowLedgerReportIndex,
  bundle : @workflow_ledger.ReportSourceBundle,
  verified_at~ : @app.UnixMillis,
) -> (@app.WireReportIndexStatusView, @workflow_ledger.MaterializedReportBundle) raise WorkflowLedgerReportIndexError {
  let project_id = bundle.project()
  let scope = bundle.scope()
  let project_str = Show::to_string(project_id)
  let scope_str = scope_column_value(scope)
  let other_scope_str = other_scope_column_value(scope)
  let ws_roots = (self.workspace_roots_fn)()
  let probe = self.probe.val
  let canonical_proj_dir = self.verify_project_dir(project_id)
  let target_path = canonical_proj_dir
    .child(sqlite_report_index_file_name)
    .to_string()
  self.rebuild_nonce += 1L
  let staged_name = "reports_index.rebuild.\{verified_at.to_int64()}.\{self.rebuild_nonce}.sqlite"
  let staged_path = verify_sqlite_file_and_sidecars(
    canonical_proj_dir, staged_name, ws_roots, probe,
  )
  remove_sqlite_file_and_sidecars(staged_path)

  let sig = @workflow_ledger.compute_report_source_signature(bundle)
  let oracle = @workflow_ledger.materialize_report_index_bundle(
    bundle,
    index_backend=Sqlite,
    verified_at~,
  ) catch {
    err =>
      raise ReportIndexCorrupt(
        reason="portable fold oracle wire encoding failed: \{err.message()}",
      )
  }
  let to_stage = match self.tamper_staged_bundle_hook.val {
    Some(tamper) => tamper(oracle)
    None => oracle
  }

  let staged_driver = open_sqlite_report_db(staged_path)
  let mut staged_closed = false
  errdefer {
    if !staged_closed {
      ignore(checkpoint_and_switch_delete_mode(staged_driver))
      staged_driver.close()
      staged_closed = true
    }
    @async.protect_from_cancel(() => {
      remove_sqlite_file_and_sidecars(staged_path)
    }) catch {
      _ => ()
    }
  }

  // Preserve sibling scope rows (`private` <-> `published`) from existing DB
  // without running write DDL on the live DB before staging/verification.
  let target_exists_before = @fs.exists(target_path) catch { _ => false }
  if target_exists_before {
    let prev_driver = @moonsqlite.SqliteDriver::open(target_path) catch {
      err =>
        raise map_db_err(
          "SqliteDriver::open(existing \{target_path}) for sibling copy",
          err,
        )
    }
    defer prev_driver.close()
    copy_scope_partition(
      prev_driver, staged_driver, project_str, other_scope_str,
    )
  }

  write_materialized_scope_txn(
    staged_driver,
    to_stage,
    sig.fingerprint,
    verified_at,
    self.before_commit_hook.val,
  )

  // Verify ALL four materialized reports AND normalized table counts against
  // the pure portable fold oracle BEFORE swapping the file into place.
  let (h_read, p_read, o_read, hi_read) = read_stored_reports(
    staged_driver, project_str, scope_str,
  )
  if h_read != oracle.handoffs {
    raise ReportIndexVerificationFailed(
      reason="handoffs report mismatch against portable fold",
    )
  }
  if p_read != oracle.progress {
    raise ReportIndexVerificationFailed(
      reason="progress report mismatch against portable fold",
    )
  }
  if o_read != oracle.outcomes {
    raise ReportIndexVerificationFailed(
      reason="outcomes report mismatch against portable fold",
    )
  }
  if hi_read != oracle.history {
    raise ReportIndexVerificationFailed(
      reason="history report mismatch against portable fold",
    )
  }
  let ent_cnt = count_table_rows_for_scope(
    staged_driver, "wl_entities", project_str, scope_str,
  )
  let link_cnt = count_table_rows_for_scope(
    staged_driver, "wl_links", project_str, scope_str,
  )
  let id_cnt = count_table_rows_for_scope(
    staged_driver, "wl_processed_identities", project_str, scope_str,
  )
  let prog_cnt = count_table_rows_for_scope(
    staged_driver, "wl_source_progress", project_str, scope_str,
  )
  if ent_cnt != oracle.entities.length() ||
    link_cnt != oracle.links.length() ||
    id_cnt != oracle.identities.length() ||
    prog_cnt != oracle.stream_progress.length() {
    raise ReportIndexVerificationFailed(
      reason="materialized SQLite table row counts (entities=\{ent_cnt}, links=\{link_cnt}, identities=\{id_cnt}, progress=\{prog_cnt}) diverged from portable fold",
    )
  }

  // Verification succeeded: flush staged DB to a single self-contained file and
  // verify checkpoint + DELETE journal mode BEFORE closing and swapping.
  match checkpoint_and_switch_delete_mode(staged_driver) {
    Ok(_) => ()
    Err(reason) =>
      raise ReportIndexIoError(
        operation="checkpoint_staged(\{staged_path})",
        reason~,
      )
  }
  staged_driver.close()
  staged_closed = true
  remove_sqlite_sidecars(staged_path)

  // Checkpoint existing target before swap so no active WAL/journal survives
  // across `replace_file`; refuse to delete uncheckpointed WAL if target is busy.
  let target_exists = @fs.exists(target_path) catch { _ => false }
  if target_exists {
    let prev_driver = @moonsqlite.SqliteDriver::open(target_path) catch {
      err =>
        raise map_db_err(
          "SqliteDriver::open(target \{target_path}) before swap",
          err,
        )
    }
    let ck_res = checkpoint_and_switch_delete_mode(prev_driver)
    prev_driver.close()
    match ck_res {
      Ok(_) => ()
      Err(reason) =>
        raise ReportIndexIoError(
          operation="checkpoint_target(\{target_path})",
          reason~,
        )
    }
  }

  replace_file(staged_path, target_path) catch {
    err =>
      raise ReportIndexIoError(
        operation="replace_file(\{staged_path}, \{target_path})",
        reason=err.to_string(),
      )
  }
  // Remove any leftover sidecars on target AFTER atomic swap succeeded.
  remove_sqlite_sidecars(target_path)

  let status : @app.WireReportIndexStatusView = {
    project: project_id,
    scope,
    index_backend: Sqlite,
    projection_schema_version: @workflow_ledger.workflow_ledger_report_schema_version,
    rebuilt: true,
    processed_fact_count: oracle.identities.length(),
    indexed_entity_count: oracle.entities.length(),
    indexed_link_count: oracle.links.length(),
    elapsed_ms: 0L,
    freshness: oracle.handoffs.freshness,
  }
  (status, oracle)
}

///|
pub impl WorkflowLedgerReportIndex for SqliteWorkflowLedgerReportIndex with fn backend(
  _self,
) {
  Sqlite
}

///|
pub impl WorkflowLedgerReportIndex for SqliteWorkflowLedgerReportIndex with fn load_or_refresh(
  self,
  bundle,
  verified_at~,
) {
  let project_id = bundle.project()
  let scope = bundle.scope()
  let project_str = Show::to_string(project_id)
  let scope_str = scope_column_value(scope)
  let lock = self.project_lock(project_id)
  lock.acquire()
  defer lock.release()
  let canonical_proj_dir = self.verify_project_dir(project_id)
  let db_path = canonical_proj_dir
    .child(sqlite_report_index_file_name)
    .to_string()

  let sig = @workflow_ledger.compute_report_source_signature(bundle)
  let mut needs_schema_rebuild = false
  {
    let driver = open_sqlite_report_db(db_path)
    defer close_sqlite_cleanly(driver)
    let existing_meta = read_stored_meta(driver, project_str, scope_str)
    match existing_meta {
      Some(meta) =>
        if meta.projection_schema_version !=
          @workflow_ledger.workflow_ledger_report_schema_version {
          // Projection schema changed: rebuild cleanly into a staged SQLite file
          // and swap after verifying equivalence against portable folds (`IDX-1`).
          needs_schema_rebuild = true
        } else {
          let stored_progress = read_stored_progress(
            driver, project_str, scope_str,
          )
          let stored_repair_rev = @workflow_ledger.repair_revision_token_from_fingerprint(
            meta.state_fingerprint,
          )
          let current_repair_rev = sig.repair_revision.map(r => r.token())
          let allow_local_repair = current_repair_rev is Some(_) &&
            current_repair_rev != stored_repair_rev
          let lineage_mismatches = @workflow_ledger.detect_prefix_lineage_mismatch(
            indexed_progress=stored_progress[:],
            current_progress=sig.stream_progress[:],
            current_published_history=sig.published_history,
            allow_local_repair~,
          )
          if !lineage_mismatches.is_empty() {
            let reason = lineage_mismatches.iter().collect().join("; ")
            let (h, p, o, hi) = read_stored_reports(
              driver, project_str, scope_str,
            )
            let h_stale : @app.WireHandoffReportView = {
              ..h,
              freshness: @workflow_ledger.mark_freshness_stale(
                h.freshness,
                reason,
                verified_at~,
              ),
            }
            let p_stale : @app.WireProgressReportView = {
              ..p,
              freshness: @workflow_ledger.mark_freshness_stale(
                p.freshness,
                reason,
                verified_at~,
              ),
            }
            let o_stale : @app.WireOutcomeReportView = {
              ..o,
              freshness: @workflow_ledger.mark_freshness_stale(
                o.freshness,
                reason,
                verified_at~,
              ),
            }
            let hi_stale : @app.WireHistoryReportView = {
              ..hi,
              freshness: @workflow_ledger.mark_freshness_stale(
                hi.freshness,
                reason,
                verified_at~,
              ),
            }
            let status : @app.WireReportIndexStatusView = {
              project: project_id,
              scope,
              index_backend: Sqlite,
              projection_schema_version: meta.projection_schema_version,
              rebuilt: false,
              processed_fact_count: meta.processed_identity_count,
              indexed_entity_count: meta.entity_count,
              indexed_link_count: meta.link_count,
              elapsed_ms: 0L,
              freshness: h_stale.freshness,
            }
            return {
              handoffs: h_stale,
              progress: p_stale,
              outcomes: o_stale,
              history: hi_stale,
              index_status: status,
              reused_cache: true,
            }
          }
          if meta.state_fingerprint == sig.fingerprint {
            // Fast-path cache hit: zero re-folding, zero SQLite writes!
            let (h, p, o, hi) = read_stored_reports(
              driver, project_str, scope_str,
            )
            let status : @app.WireReportIndexStatusView = {
              project: project_id,
              scope,
              index_backend: Sqlite,
              projection_schema_version: meta.projection_schema_version,
              rebuilt: false,
              processed_fact_count: meta.processed_identity_count,
              indexed_entity_count: meta.entity_count,
              indexed_link_count: meta.link_count,
              elapsed_ms: 0L,
              freshness: h.freshness,
            }
            return {
              handoffs: h,
              progress: p,
              outcomes: o,
              history: hi,
              index_status: status,
              reused_cache: true,
            }
          }
        }
      None => ()
    }
    if !needs_schema_rebuild {
      // Cold build or forward-progress incremental refresh inside one transaction.
      let materialized = @workflow_ledger.materialize_report_index_bundle(
        bundle,
        index_backend=Sqlite,
        verified_at~,
      ) catch {
        err =>
          raise ReportIndexCorrupt(
            reason="report wire encoding failed: \{err.message()}",
          )
      }
      write_materialized_scope_txn(
        driver,
        materialized,
        sig.fingerprint,
        verified_at,
        self.before_commit_hook.val,
      )
      let status : @app.WireReportIndexStatusView = {
        project: project_id,
        scope,
        index_backend: Sqlite,
        projection_schema_version: @workflow_ledger.workflow_ledger_report_schema_version,
        rebuilt: false,
        processed_fact_count: materialized.identities.length(),
        indexed_entity_count: materialized.entities.length(),
        indexed_link_count: materialized.links.length(),
        elapsed_ms: 0L,
        freshness: materialized.handoffs.freshness,
      }
      return {
        handoffs: materialized.handoffs,
        progress: materialized.progress,
        outcomes: materialized.outcomes,
        history: materialized.history,
        index_status: status,
        reused_cache: false,
      }
    }
  }
  // `driver` is now closed; perform automatic verified staged rebuild!
  let (status, oracle) = self.rebuild_locked(bundle, verified_at~)
  {
    handoffs: oracle.handoffs,
    progress: oracle.progress,
    outcomes: oracle.outcomes,
    history: oracle.history,
    index_status: status,
    reused_cache: false,
  }
}

///|
/// Rebuilds the SQLite report index into a fresh staged file, preserves the
/// sibling scope partition, verifies exact equivalence of all four materialized
/// reports and normalized table counts against the pure portable fold oracle,
/// and swaps the staged file into place atomically (`IDX-1`). If verification
/// fails, the staged file is removed and any previous index remains untouched.
pub impl WorkflowLedgerReportIndex for SqliteWorkflowLedgerReportIndex with fn rebuild(
  self,
  bundle,
  verified_at~,
) {
  let lock = self.project_lock(bundle.project())
  lock.acquire()
  defer lock.release()
  let (status, _) = self.rebuild_locked(bundle, verified_at~)
  status
}

///|
pub impl WorkflowLedgerReportIndex for SqliteWorkflowLedgerReportIndex with fn close(
  _self,
) {
  ()
}
