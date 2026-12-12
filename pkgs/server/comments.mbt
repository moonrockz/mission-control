// The commands of the comments of a workspace: `list_workspace_comments`,
// `read_document_text`, `add_comment`, `set_thread_state` and `attach_resource`.
//
// The decisions are in `moonrockz/resource` and `@core`. This file reads the
// logs and the documents, gives the facts to the pure functions, and appends
// the events that they give.

///|
/// The relocators of the server: the archive of an OpenSpec change.
let comments_relocators : ReadOnlyArray[&@resource.Relocator] = [
  @core.OpenSpecArchive() as &@resource.Relocator,
]

///|
/// The comments of a workspace as a command reads them.
priv struct CommentsState {
  paths : CommentsPaths
  listings : Listings
  comments : @resource.MergedLog
  bindings : Array[@resource.ResourceBound]
  threads : @resource.Threads
  resolutions : @resource.Resolutions
  view : @resource.WorkspaceView
  /// The largest identifier of each valid record of the two logs, also of a
  /// record that the removal of events with the same identifier dropped.
  logged_largest : Array[@resource.Ulid]
  /// Texts for people that are not problems of `moonrockz/resource`.
  extra : Array[String]
  /// Why the commands that write are refused: the logs that were not read,
  /// and a notes log of v0.9.0.
  blocked : Array[String]
  /// The state of the notes log of v0.9.0.
  notes_log : @app.NotesLog
}

///|
/// The text of a failure of a store.
fn store_error_text(error : @store.StoreError) -> String {
  match error {
    StoreFailed(message~) => message
    ReadOnly(store~) => "The store \{store} is not writable."
  }
}

///|
/// Reads the logs and the documents of a workspace, and resolves the bindings.
/// Writes nothing. Refuses a path of the comments with a wrong kind.
async fn read_comments_state(
  paths : CommentsPaths,
  limits~ : SearchLimits,
) -> CommentsState raise Refusal {
  paths.check()
  let listings = Listings(paths)
  let blocked : Array[String] = []
  let extra : Array[String] = []
  let notes_log = paths.notes_log()
  if notes_log_problem(notes_log) is Some(problem) {
    extra.push(problem)
  }
  if notes_log_block(notes_log) is Some(block) {
    blocked.push(block)
  }
  let logged_largest : Array[@resource.Ulid] = []
  let store : &@store.CommentStore = FileCommentStore::{ paths, }
  let read = try store.read() catch {
    error => {
      let message = store_error_text(error)
      blocked.push(message)
      @resource.MergedLog::of_failed_store(store.id(), message)
    }
  } noraise {
    read => {
      if read.largest_id() is Some(largest) {
        logged_largest.push(largest)
      }
      @resource.MergedLog::of_store(store.id(), read)
    }
  }
  let comments = @resource.merge_logs([read])
  let log : &@store.BindingLog = FileBindingLog::{ paths, }
  let (bindings, binding_problems) = try log.read() catch {
    error => {
      let message = store_error_text(error)
      blocked.push(message)
      extra.push(message)
      ([], [])
    }
  } noraise {
    read => {
      if read.largest_id() is Some(largest) {
        logged_largest.push(largest)
      }
      (read.events().iter().collect(), read.problems().iter().collect())
    }
  }
  let threads = @resource.fold_threads(comments.comment_events()[:])
  let current = @resource.current_bindings(bindings[:])
  let facts = binding_facts(
    paths,
    listings,
    current,
    comments_relocators[:],
    limits~,
  )
  let resolutions = @resource.resolve_bindings(current, facts)
  let problems : Array[@resource.Problem] = comments.problems().iter().collect() +
    binding_problems
  let view = @resource.workspace_view(resolutions, threads, extra=problems[:])
  {
    paths,
    listings,
    comments,
    bindings,
    threads,
    resolutions,
    view,
    logged_largest,
    extra,
    blocked,
    notes_log,
  }
}

///|
/// The largest event, comment and resource identifier of the two logs: of each
/// valid record that the reads parsed, also of a record that the removal of
/// events with the same identifier dropped, and of each event that stays.
fn CommentsState::largest_id(self : CommentsState) -> @resource.Ulid? {
  let ids : Array[@resource.Ulid] = self.logged_largest.copy()
  for event in self.comments.comment_events() {
    match event {
      CommentAdded(envelope, comment) => {
        ids.push(envelope.event().ulid())
        ids.push(comment.id().ulid())
        match comment.target() {
          OnResource(resource) => ids.push(resource.ulid())
          OnRange(source~, ..) | OnPreview(source~, ..) =>
            ids.push(source.ulid())
          OnComment(parent) => ids.push(parent.ulid())
        }
      }
      ThreadStateSet(envelope, thread~, ..) => {
        ids.push(envelope.event().ulid())
        ids.push(thread.ulid())
      }
    }
  }
  for binding in self.bindings {
    ids.push(binding.event_id().ulid())
    ids.push(binding.resource().ulid())
  }
  ids.iter().maximum()
}

///|
/// The contract identifier of a comment.
fn wire_comment_id(id : @resource.CommentId) -> @app.CommentId {
  @app.CommentId(id.to_text()) catch {
    _ => abort("a comment identifier is a comment URN")
  }
}

///|
/// The contract identifier of a resource.
fn wire_resource_id(id : @resource.ResourceId) -> @app.ResourceId {
  @app.ResourceId(id.to_text()) catch {
    _ => abort("a resource identifier is a resource URN")
  }
}

///|
fn wire_comment(comment : @resource.ThreadComment) -> @app.WireComment {
  {
    id: wire_comment_id(comment.comment().id()),
    by: comment.envelope().by().to_text(),
    at: comment.envelope().at().to_text(),
    text: comment.comment().body().to_text(),
  }
}

///|
fn wire_thread(thread : @resource.Thread) -> @app.WireCommentThread {
  let range = thread
    .range()
    .map(selectors => {
      let quote = selectors.quote()
      let wire : @app.WireRangeSelectors = {
        exact: quote.exact(),
        prefix: quote.prefix(),
        suffix: quote.suffix(),
        position: selectors
        .position()
        .map(position => { start: position.start(), end: position.end(), }),
      }
      wire
    })
  {
    preview: match thread.root().comment().target() {
      OnPreview(preview~, ..) => Some(wire_preview(preview))
      _ => None
    },
    state: match thread.state() {
      Open => Open
      Resolved => Resolved
    },
    range,
    root: wire_comment(thread.root()),
    replies: ReadOnlyArray::from_array(
      thread.replies().iter().map(wire_comment).collect(),
    ),
  }
}

///|
fn wire_threads(
  threads : ReadOnlyArray[@resource.Thread],
) -> ReadOnlyArray[@app.WireCommentThread] {
  ReadOnlyArray::from_array(threads.iter().map(wire_thread).collect())
}

///|
/// The reply of the commands: the documents with comments, the detached
/// resources and the problems.
fn CommentsState::to_wire(
  self : CommentsState,
  workspace : @app.WorkspaceId,
) -> @app.WorkspaceComments {
  let documents = self.view
    .documents()
    .iter()
    .map(document => {
      let wire : @app.WireCommentedDocument = {
        path: document.path().to_text(),
        threads: wire_threads(document.threads()),
      }
      wire
    })
    .collect()
  let detached = self.view
    .detached()
    .iter()
    .map(resource => {
      let wire : @app.WireDetachedResource = {
        resource: wire_resource_id(resource.resource()),
        last_path: resource.last().map(path => path.to_text()),
        candidates: ReadOnlyArray::from_array(
          resource.candidates().iter().map(path => path.to_text()).collect(),
        ),
        threads: wire_threads(resource.threads()),
      }
      wire
    })
    .collect()
  let problems : Array[String] = self.view
    .problems()
    .iter()
    .map(problem => problem.message())
    .collect() +
    self.extra
  {
    workspace,
    documents: ReadOnlyArray::from_array(documents),
    detached: ReadOnlyArray::from_array(detached),
    problems: ReadOnlyArray::from_array(problems),
    notes_log: self.notes_log,
  }
}

///|
/// Returns the workspace-scoped mutex that serializes the commands of the
/// comments, so the server appends to the logs of one workspace one command at a
/// time.
fn App::comments_lock_for(
  self : App,
  workspace : @app.WorkspaceId,
) -> @async.Mutex {
  match self.comments_locks.get(workspace) {
    Some(mutex) => mutex
    None => {
      let mutex = @async.Mutex()
      self.comments_locks[workspace] = mutex
      mutex
    }
  }
}

///|
/// Takes as the last identifier the largest one of the memory of the server and
/// of the logs, so a clock that goes back between two runs of the server
/// cannot give a smaller identifier than an identifier in a log.
fn App::seed_ids(self : App, state : CommentsState) -> Unit {
  match (self.last_id, state.largest_id()) {
    (Some(last), Some(largest)) if largest > last =>
      self.last_id = Some(largest)
    (None, Some(largest)) => self.last_id = Some(largest)
    _ => ()
  }
}

///|
/// The next identifier of the one identifier source of the server. Refuses the
/// command when the clock is out of range or the random part overflows.
fn App::next_ulid(self : App, now : Int64) -> @resource.Ulid raise Refusal {
  guard (self.random)(10) is Some(bytes) else {
    raise Refusal("The system gave no random bytes for a new identifier.")
  }
  let id = @resource.next_ulid(
    last=self.last_id,
    now~,
    random=@resource.RandomBits::of_bytes(bytes[:]),
  ) catch {
    ClockOutOfRange(time~) =>
      raise Refusal(
        "The clock of the machine gives the time \{time}, which an identifier cannot have.",
      )
    RandomOverflow(_) =>
      raise Refusal(
        "No larger identifier is available in this millisecond. Try again later.",
      )
  }
  self.last_id = Some(id)
  id
}

///|
/// Makes the identifiers and the envelopes of the events of one command.
priv struct EventMaker {
  app : App
  now : Int64
  at : @resource.Timestamp
  by : @resource.Actor
}

///|
fn EventMaker::ulid(self : EventMaker) -> @resource.Ulid raise Refusal {
  self.app.next_ulid(self.now)
}

///|
fn EventMaker::envelope(self : EventMaker) -> @resource.Envelope raise Refusal {
  @resource.Envelope(
    event=@resource.EventId::of_ulid(self.ulid()),
    at=self.at,
    by=self.by,
  )
}

///|
/// The events of a command that writes.
priv struct CommentsWrite {
  bindings : Array[@resource.ResourceBound]
  comments : Array[@resource.CommentEvent]
}

///|
/// The root, the paths of the comments and the lock of a workspace.
async fn App::comments_place(
  self : App,
  target : @app.WorkspaceRef,
) -> (CommentsPaths, @async.Mutex) raise Refusal {
  let root = self.resolve_workspace_root(target)
  (CommentsPaths(root), self.comments_lock_for(target.workspace))
}

///|
/// Reads the comments of a workspace and resolves the bindings in memory. Writes
/// nothing.
async fn App::list_workspace_comments(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceComments raise Refusal {
  let (paths, lock) = self.comments_place(target)
  lock.acquire()
  defer lock.release()
  read_comments_state(paths, limits=self.search_limits).to_wire(
    target.workspace,
  )
}

///|
/// Gives the text of a document, on which the ranges of its comments count, and
/// its fingerprint. Writes nothing.
async fn App::read_document_text(
  self : App,
  request : @app.ReadDocumentText,
) -> @app.DocumentText raise Refusal {
  let root = self.resolve_workspace_root(request.workspace)
  let paths = CommentsPaths(root)
  let path = request_path(request.path)
  let (text, fingerprint) = command_document(paths, Listings(paths), path)
  { text: text.as_str(), fingerprint: fingerprint.as_str(), }
}

///|
/// Runs a command that writes: reads the logs, takes the last identifier from
/// the memory and the logs, plans the events, and appends the pending repairs
/// of the bindings and the bindings of the command to `resources.jsonl` before
/// the comment events to `comments.jsonl`. A refusal writes nothing.
async fn App::write_comments(
  self : App,
  target : @app.WorkspaceRef,
  plan : async (CommentsState, EventMaker) -> CommentsWrite raise Refusal,
) -> @app.WorkspaceComments raise Refusal {
  let (paths, lock) = self.comments_place(target)
  lock.acquire()
  defer lock.release()
  let state = read_comments_state(paths, limits=self.search_limits)
  if !state.blocked.is_empty() {
    raise Refusal("Comments cannot be written: " + state.blocked.join(" "))
  }
  self.seed_ids(state)
  let by = answer(@core.comments_actor(paths.root), self.machine)
  let now = (self.now)().to_int64()
  let at = @resource.Timestamp::of_unix_ms(now) catch {
    _ =>
      raise Refusal(
        "The clock of the machine gives the time \{now}, which an event cannot have.",
      )
  }
  let maker : EventMaker = { app: self, now, at, by, }
  let bindings : Array[@resource.ResourceBound] = []
  for pending in @resource.pending_bindings(state.resolutions) {
    bindings.push(
      @resource.ResourceBound(
        envelope=maker.envelope(),
        resource=pending.resource,
        location=InWorkspace(pending.path),
        fingerprint=pending.fingerprint,
      ),
    )
  }
  let write = plan(state, maker)
  let bindings = bindings + write.bindings
  // Both logs must stay readable: a write that would make one of them larger
  // than the read limit is refused before either log or `.gitattributes`
  // changes.
  paths.check_append(
    paths.resources,
    bindings.map(binding => binding.to_line()),
  )
  paths.check_append(
    paths.comments,
    write.comments.map(event => event.to_line()),
  )
  let log : &@store.BindingLog = FileBindingLog::{ paths, }
  log.append(ReadOnlyArray::from_array(bindings)) catch {
    error => raise Refusal(store_error_text(error))
  }
  let store : &@store.CommentStore = FileCommentStore::{ paths, }
  store.append(ReadOnlyArray::from_array(write.comments)) catch {
    error => raise Refusal(store_error_text(error))
  }
  read_comments_state(paths, limits=self.search_limits).to_wire(
    target.workspace,
  )
}

///|
/// The resource for a new comment on the document at `path`: the resource with
/// the smallest identifier that is bound there, or a new resource with its
/// first binding.
fn resource_for(
  state : CommentsState,
  maker : EventMaker,
  path : @resource.WorkspacePath,
  fingerprint : @text.Fingerprint,
) -> (@resource.ResourceId, Array[@resource.ResourceBound]) raise Refusal {
  match @resource.resource_at(state.resolutions, path) {
    Some(resource) => (resource, [])
    None => {
      let resource = @resource.ResourceId::of_ulid(maker.ulid())
      let binding = @resource.ResourceBound(
        envelope=maker.envelope(),
        resource~,
        location=InWorkspace(path),
        fingerprint~,
      )
      (resource, [binding])
    }
  }
}

///|
/// Parses the text of a comment.
fn request_body(text : String) -> @resource.CommentBody raise Refusal {
  @resource.CommentBody(text) catch {
    InvalidBody(rule=Blank) =>
      raise Refusal(
        "The text of a comment must have a character that is not white space.",
      )
    InvalidBody(rule=TooLarge) =>
      raise Refusal(
        "The text of a comment must have at most 16384 bytes in UTF-8.",
      )
  }
}

///|
/// The selectors of a range of a document, made from the text of the document.
/// Refuses a range that is empty, outside the text or larger than 4096 code
/// points, and a range whose text is not `exact`.
fn range_selectors(
  text : @text.DocumentText,
  path : @resource.WorkspacePath,
  start : Int32,
  end : Int32,
  exact : String,
) -> @text.RangeSelectors raise Refusal {
  let shown = "\{start} to \{end}"
  let range = @text.TextRange(start~, end~) catch {
    _ => raise Refusal("The range \{shown} is not a range of text.")
  }
  let selectors = @text.select(text, range) catch {
    CannotSelect(rule=EmptyRange, ..) =>
      raise Refusal("The range \{shown} is empty.")
    CannotSelect(rule=RangeTooLong, ..) =>
      raise Refusal("The range \{shown} is larger than 4096 code points.")
    CannotSelect(rule=OutsideText, ..) =>
      raise Refusal("The range \{shown} is outside the text of \{path}.")
  }
  let current = text.slice(range) catch {
    _ => raise Refusal("The range \{shown} is outside the text of \{path}.")
  }
  if current != exact {
    raise Refusal(
      "The text of \{path} at \{shown} changed after it was read. Read the document again.",
    )
  }
  selectors
}

///|
/// Appends a comment: on a document, on a range of its text, or a reply. A first
/// comment on a document also appends its first binding.
async fn App::add_comment(
  self : App,
  request : @app.AddComment,
) -> @app.WorkspaceComments raise Refusal {
  let body = request_body(request.text)
  self.write_comments(request.workspace, async fn(
    state : CommentsState,
    maker : EventMaker,
  ) -> CommentsWrite raise Refusal {
    let target : @resource.CommentTarget = match request.target {
      Preview(preview) =>
        return preview_comment(state, maker, request.workspace, preview, body)
      Document(path~) => {
        let path = request_path(path)
        let (_, fingerprint) = command_document(
          state.paths,
          state.listings,
          path,
        )
        let (resource, bindings) = resource_for(state, maker, path, fingerprint)
        return comment_write(maker, bindings, OnResource(resource), body)
      }
      Range(path~, start~, end~, exact~) => {
        let path = request_path(path)
        let (text, fingerprint) = command_document(
          state.paths,
          state.listings,
          path,
        )
        let selectors = range_selectors(text, path, start, end, exact)
        let (resource, bindings) = resource_for(state, maker, path, fingerprint)
        return comment_write(
          maker,
          bindings,
          OnRange(source=resource, selectors~),
          body,
        )
      }
      Reply(comment~) => {
        let parent = @resource.CommentId(comment.to_string()) catch {
          _ => raise Refusal("\{comment} is not the identifier of a comment.")
        }
        let in_thread = state.threads
          .threads()
          .iter()
          .any(thread => {
            thread.id() == parent ||
            thread.replies().iter().any(reply => reply.comment().id() == parent)
          })
        guard in_thread else {
          raise Refusal("The comment \{comment} is not in a thread.")
        }
        OnComment(parent)
      }
    }
    comment_write(maker, [], target, body)
  })
}

///|
/// The events of a new comment.
fn comment_write(
  maker : EventMaker,
  bindings : Array[@resource.ResourceBound],
  target : @resource.CommentTarget,
  body : @resource.CommentBody,
) -> CommentsWrite raise Refusal {
  let comment = @resource.Comment(
    id=@resource.CommentId::of_ulid(maker.ulid()),
    target~,
    body~,
  )
  { bindings, comments: [CommentAdded(maker.envelope(), comment)], }
}

///|
/// Appends the state of a thread.
async fn App::set_thread_state(
  self : App,
  request : @app.SetThreadState,
) -> @app.WorkspaceComments raise Refusal {
  let thread = @resource.CommentId(request.thread.to_string()) catch {
    _ => raise Refusal("\{request.thread} is not the identifier of a comment.")
  }
  let state : @resource.ThreadState = match request.state {
    Open => Open
    Resolved => Resolved
  }
  self.write_comments(request.workspace, fn(
    comments : CommentsState,
    maker : EventMaker,
  ) -> CommentsWrite raise Refusal {
    guard comments.threads.threads().iter().any(found => found.id() == thread) else {
      raise Refusal(
        "The comment \{thread} is not the first comment of a thread.",
      )
    }
    {
      bindings: [],
      comments: [ThreadStateSet(maker.envelope(), thread~, state~)],
    }
  })
}

///|
/// Binds a detached resource to a file. The other candidate files become
/// excluded paths of the resource.
async fn App::attach_resource(
  self : App,
  request : @app.AttachResource,
) -> @app.WorkspaceComments raise Refusal {
  let resource = @resource.ResourceId(request.resource.to_string()) catch {
    _ =>
      raise Refusal("\{request.resource} is not the identifier of a resource.")
  }
  let path = request_path(request.path)
  self.write_comments(request.workspace, async fn(
    state : CommentsState,
    maker : EventMaker,
  ) -> CommentsWrite raise Refusal {
    let candidates = match state.resolutions.get(resource) {
      Some(Bound(path=bound, ..)) =>
        raise Refusal(
          "The resource \{resource} is not detached: it is bound to \{bound}.",
        )
      Some(Detached(candidates~, ..)) => candidates
      None => {
        let has_threads = state.threads
          .threads()
          .iter()
          .any(thread => thread.resource() == resource)
        guard has_threads else {
          raise Refusal("The logs do not have the resource \{resource}.")
        }
        []
      }
    }
    let (_, fingerprint) = command_document(state.paths, state.listings, path)
    let excluded = candidates
      .iter()
      .filter(candidate => candidate != path)
      .collect()
    let binding = @resource.ResourceBound(
      envelope=maker.envelope(),
      resource~,
      location=InWorkspace(path),
      fingerprint~,
      excluded=excluded[:],
    )
    { bindings: [binding], comments: [], }
  })
}
