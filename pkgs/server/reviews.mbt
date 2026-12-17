// Workspace review routing and response persistence RPCs:
// `list_workspace_reviews` and `submit_review_response`.
//
// Reuses the `comments_files.mbt` filesystem safeguards for
// `.mission-control/reviews-history.jsonl`:
// - Per-workspace async mutex (`App::reviews_lock`) serializing writes
// - No-follow `@fs.kind(..., follow_symlink=false)` checks catching regular and
//   dangling symlinks BEFORE open/append
// - Canonical `real_path` workspace containment check
// - Pre-append 4 MiB size limit check before modifying any file
// - Torn-last-line tolerance and corrupt-line diagnostics via
//   `@core.parse_reviews_history_jsonl`

///|
/// Maximum size of `.mission-control/reviews-history.jsonl` (4 MiB).
let reviews_history_limit : Int64 = 4_194_304L

///|
/// Paths of `.mission-control/reviews-history.jsonl` below a workspace root.
priv struct ReviewsHistoryPaths {
  real_root : @core.FolderPath
  folder : @core.FolderPath
  history : @core.FolderPath
  attributes : @core.FolderPath
}

///|
async fn ReviewsHistoryPaths::ReviewsHistoryPaths(
  root : @core.FolderPath,
) -> ReviewsHistoryPaths raise Refusal {
  let real_root = real_path(root) catch {
    error if is_missing(error) =>
      raise Refusal("Workspace folder is missing: \{root.to_string()}.")
    error =>
      raise Refusal("Cannot access workspace folder: \{reason_of(error)}.")
  }
  let below = (text : String) => root.join_tree(constant_tree_path(text))
  {
    real_root,
    folder: below(".mission-control"),
    history: below(".mission-control/reviews-history.jsonl"),
    attributes: below(".mission-control/.gitattributes"),
  }
}

///|
fn ReviewsHistoryPaths::label(
  self : ReviewsHistoryPaths,
  path : @core.FolderPath,
) -> String {
  if path == self.folder {
    ".mission-control"
  } else if path == self.history {
    ".mission-control/reviews-history.jsonl"
  } else {
    ".mission-control/.gitattributes"
  }
}

///|
async fn ReviewsHistoryPaths::check_kind(
  self : ReviewsHistoryPaths,
  path : @core.FolderPath,
  wanted : WantedKind,
) -> Bool raise Refusal {
  let label = self.label(path)
  let kind = @fs.kind(path.to_string(), follow_symlink=false) catch {
    error if is_missing(error) => return false
    error =>
      raise Refusal("Cannot read the kind of \{label}: \{reason_of(error)}.")
  }
  match (wanted, kind) {
    (WantFolder, Directory) | (WantFile, Regular) => ()
    (_, SymLink) =>
      raise Refusal(
        "Refused to use \{label}: it is a link. Reviews history does not follow links in .mission-control.",
      )
    (WantFolder, _) =>
      raise Refusal("Refused to use \{label}: it is not a folder.")
    (WantFile, _) =>
      raise Refusal("Refused to use \{label}: it is not a regular file.")
  }
  let real = real_path(path) catch {
    error =>
      raise Refusal(
        "Could not verify canonical path of \{label}: \{reason_of(error)}.",
      )
  }
  if !self.real_root.contains(real) {
    raise Refusal(
      "Refused to access outside workspace root: \{label} escapes workspace.",
    )
  }
  true
}

///|
async fn ReviewsHistoryPaths::check(
  self : ReviewsHistoryPaths,
) -> Unit raise Refusal {
  if self.check_kind(self.folder, WantFolder) {
    self.check_kind(self.history, WantFile) |> ignore
    self.check_kind(self.attributes, WantFile) |> ignore
  }
}

///|
async fn reviews_log_end_of(path : String, label : String) -> (Int64, Byte?) {
  let file = @fs.open(path, mode=ReadOnly) catch {
    error if is_missing(error) => return (0L, None)
    error => raise error
  }
  defer file.close()
  let size = file.size()
  if size > reviews_history_limit {
    raise Refusal(
      "\{label} is larger than 4 MiB, so it was not read or modified.",
    )
  }
  guard size > 0L else { return (0L, None) }
  let last = file.read_exactly_at(1, position=size - 1L)
  (size, Some(last[0]))
}

///|
async fn ReviewsHistoryPaths::read_history(
  self : ReviewsHistoryPaths,
) -> (
  ReadOnlyArray[@core.PersistedReviewResponse],
  ReadOnlyArray[String],
  String?,
) raise Refusal {
  self.check()
  let label = self.label(self.history)
  let read = read_limited(self.history.to_string(), reviews_history_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  match read {
    NoFile => ([], [], None)
    OverLimit => {
      let msg = "\{label} is larger than 4 MiB, so it was not read. Review submissions are refused until the file is smaller."
      ([], [msg], Some(msg))
    }
    Content(bytes) => {
      let text = @utf8.decode_lossy(bytes[:])
      let (records, problems) = @core.parse_reviews_history_jsonl(text)
      (records, problems, None)
    }
  }
}

///|
async fn ReviewsHistoryPaths::ensure_folder(
  self : ReviewsHistoryPaths,
) -> Unit raise Refusal {
  ensure_folder(self.folder.to_string()) catch {
    error =>
      raise Refusal(
        "Could not create .mission-control folder: \{reason_of(error)}",
      )
  }
  if !self.check_kind(self.folder, WantFolder) {
    raise Refusal("Could not verify canonical path of .mission-control.")
  }
}

///|
async fn ReviewsHistoryPaths::keep_attributes(
  self : ReviewsHistoryPaths,
) -> Unit raise Refusal {
  self.check_kind(self.attributes, WantFile) |> ignore
  let label = self.label(self.attributes)
  let read = read_limited(self.attributes.to_string(), reviews_history_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  let text = match read {
    NoFile => ""
    OverLimit => raise Refusal("\{label} is larger than 4 MiB.")
    Content(bytes) => @utf8.decode_lossy(bytes[:])
  }
  guard @core.with_jsonl_attributes(text) is Some(updated) else { return }
  write_config_file(self.attributes.to_string(), updated) catch {
    error => raise Refusal("Failed writing \{label}: \{reason_of(error)}")
  }
}

///|
async fn ReviewsHistoryPaths::append_line(
  self : ReviewsHistoryPaths,
  line : String,
) -> Unit raise Refusal {
  let lines : Array[String] = [line]
  let label = self.label(self.history)
  self.check()
  let (size, last_byte) = reviews_log_end_of(self.history.to_string(), label) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  if projected_log_size(size, last_byte, lines[:]) > reviews_history_limit {
    raise Refusal(
      "The write would make \{label} larger than 4 MiB, so it was refused and no file was changed.",
    )
  }
  self.ensure_folder()
  self.keep_attributes()
  self.check_kind(self.history, WantFile) |> ignore
  let (_, fresh_last_byte) = reviews_log_end_of(self.history.to_string(), label) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  let text = @resource.append_text(last_byte=fresh_last_byte, lines[:])
  try {
    let file = @fs.open(
      self.history.to_string(),
      mode=WriteOnly,
      append=true,
      create_mode=OpenOrCreate,
      permission=comments_file_mode,
    )
    defer file.close()
    guard file.kind() is Regular else {
      raise Refusal("Refused to use \{label}: it is not a regular file.")
    }
    file.write(text)
  } catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed writing \{label}: \{reason_of(error)}.")
  }
}

///|
fn App::reviews_lock(self : App, workspace : @app.WorkspaceId) -> @async.Mutex {
  match self.reviews_locks.get(workspace) {
    Some(mutex) => mutex
    None => {
      let mutex = @async.Mutex()
      self.reviews_locks[workspace] = mutex
      mutex
    }
  }
}

///|
async fn App::load_reviews_inputs_with_catalog(
  self : App,
  ws_root : @core.FolderPath,
) -> @core.WorkspaceReviewsInputs noraise {
  let offline = self.demo_area.contains(ws_root)
  let raw = answer(
    @core.load_workspace_reviews_inputs(ws_root, offline~),
    self.machine,
  )
  if !raw.reviews_config.has_configured_sources() {
    return raw
  }
  let catalog = derive_products(
    self.machine,
    ws_root,
    self.workspace_environment(Some(ws_root)),
  )
  { ..raw, catalog_products: Some(catalog), }
}

///|
/// Lists routed review requests, `Informed` notices, independence/participation
/// summaries, and actor authority for one peer workspace.
async fn App::list_workspace_reviews(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceReviewsReport raise Refusal {
  let ws_root = self.resolve_workspace_root(target)
  let inputs = self.load_reviews_inputs_with_catalog(ws_root)
  let paths = ReviewsHistoryPaths(ws_root)
  let (history, history_problems, _) = paths.read_history() catch {
    Refusal(msg) => ([], [msg], Some(msg))
  }
  let now_ms = (self.now)().to_int64()
  @core.build_workspace_reviews_report(
    target.workspace,
    inputs,
    history,
    history_problems,
    now_ms,
  )
}

///|
/// Submits a revision-bound, idempotent response to a routed review request
/// under the workspace's exclusive reviews lock.
async fn App::submit_review_response(
  self : App,
  request : @app.SubmitReviewResponse,
) -> @app.SubmitReviewResponseReply raise Refusal {
  let ws_root = self.resolve_workspace_root(request.workspace)
  let lock = self.reviews_lock(request.workspace.workspace)
  lock.acquire()
  defer lock.release()
  let inputs = self.load_reviews_inputs_with_catalog(ws_root)
  let paths = ReviewsHistoryPaths(ws_root) catch {
    Refusal(msg) => return Unavailable(reason=msg)
  }
  let (history, history_problems, write_block) = paths.read_history() catch {
    Refusal(msg) => return Unavailable(reason=msg)
  }
  if write_block is Some(msg) {
    return Unavailable(reason=msg)
  }
  let now_ms = (self.now)().to_int64()
  match
    @core.evaluate_submit_review_response(
      request.workspace.workspace,
      inputs,
      history,
      history_problems,
      request,
      now_ms,
    ) {
    Immediate(reply) => reply
    Persist(persisted~, reply~) => {
      let line = persisted.to_jsonl_line()
      paths.append_line(line) catch {
        Refusal(msg) => return Unavailable(reason=msg)
      }
      reply
    }
  }
}
