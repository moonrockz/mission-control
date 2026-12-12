///|
/// The bytes of a file set are requested only after the manifest arrives.
#derive(Eq, Debug)
pub enum ReviewFilesLoad {
  NoDocument
  Fetching(@app.ReadReviewFiles)
  Available(@app.ReviewFiles)
  Unavailable(String)
}

///|
/// A generation changes when a request starts. A reply from a previous
/// selection cannot populate a later reader, even for the same document.
#derive(Eq, Debug)
pub struct ReviewFilesState {
  priv generation : Int32
  priv owner : @app.ReadReviewFiles?
  load : ReviewFilesLoad
  attachment : ReviewAttachment?
  interaction : Interaction
  checking_access : Bool
  expanded : Bool
}

///|
/// An attachment belongs to the current manifest. It never replaces the
/// open packet document or changes the reader's document mode.
#derive(Eq, Debug)
pub struct ReviewAttachment {
  file : @app.ReviewFile
  mode : AttachmentMode
  source : String?
}

///|
/// A linked page can show either the rendering or its original source.
#derive(Eq, Debug)
pub enum AttachmentMode {
  Preview
  Source
}

///|
fn ReviewFilesState::initial() -> ReviewFilesState {
  {
    generation: 0,
    owner: None,
    load: NoDocument,
    attachment: None,
    interaction: Static,
    checking_access: false,
    expanded: false,
  }
}

///|
fn ReviewFilesState::clear(self : ReviewFilesState) -> ReviewFilesState {
  { ..ReviewFilesState::initial(), generation: self.generation, }
}

///|
fn Model::review_files_request(self : Model) -> @app.ReadReviewFiles? {
  guard self.connection is Connected &&
    self.perspective is Review &&
    self.review_surface is ReviewReader &&
    self.main_surface is PerspectiveSurface &&
    !self.is_over() else {
    return None
  }
  guard self.open_id() is Some(project) &&
    self.active_workspace_value() is Some(ws) else {
    return None
  }
  guard self.intent_load(ws.id) is Ready(intent) &&
    self.open_review_document(intent) is Some(doc) &&
    doc.role is (Proposal | Design) &&
    doc.review is Some(review) else {
    return None
  }
  Some({
    workspace: { project, workspace: ws.id, },
    document: doc.path,
    revision: review.revision,
    snapshot: review.snapshot,
  })
}

///|
fn Model::fetch_review_files(
  self : Model,
  request : @app.ReadReviewFiles,
) -> (Model, Array[Effect]) {
  let generation = self.review_files.generation + 1
  let files : ReviewFilesState = {
    generation,
    owner: Some(request),
    load: Fetching(request),
    attachment: None,
    interaction: Static,
    checking_access: false,
    expanded: false,
  }
  (
    { ..self, review_files: files, },
    [Call(ReadReviewFiles(generation, request))],
  )
}

///|
fn Model::sync_review_files(self : Model) -> (Model, Array[Effect]) {
  let owner = self.review_files_request()
  if self.review_files.owner == owner {
    return (self, [])
  }
  match owner {
    Some(request) if request.snapshot is None =>
      (
        {
          ..self,
          review_files: {
            ..self.review_files.clear(),
            owner,
            load: Unavailable("No files are available for this revision."),
          },
        },
        [],
      )
    Some(request) => self.fetch_review_files(request)
    None => ({ ..self, review_files: self.review_files.clear(), }, [])
  }
}

///|
fn Model::receive_review_files(
  self : Model,
  generation : Int32,
  reply : Result[@app.ReviewFiles, String],
) -> (Model, Array[Effect]) {
  let current = self.review_files
  if current.generation == generation &&
    current.checking_access &&
    current.interaction is (Checking(_) | Interactive(_)) &&
    current.load is Available(previous) {
    let review_files = match reply {
      Ok(files) if files.document == previous.document &&
        files.revision == previous.revision &&
        files.snapshot == previous.snapshot =>
        {
          ..current,
          interaction: current.interaction.permitted(generation),
          checking_access: false,
        }
      _ =>
        {
          ..current.clear(),
          owner: current.owner,
          load: Unavailable(
            "This preview is no longer available. Check access and refresh the files.",
          ),
        }
    }
    return ({ ..self, review_files, }, [])
  }
  guard current.generation == generation && current.load is Fetching(request) else {
    return (self, [])
  }
  let load : ReviewFilesLoad = match reply {
    Err(reason) => Unavailable(reason)
    Ok(files) if files.document != request.document ||
      files.revision != request.revision ||
      (request.snapshot is Some(snapshot) && files.snapshot != snapshot) =>
      Unavailable("The review changed. Refresh the document.")
    Ok(files) => Available(files)
  }
  ({ ..self, review_files: { ..current, load, }, }, [])
}

///|
/// Look up an already authorized link from the document itself. Nested
/// dependencies are private to the renderer.
pub fn ReviewFilesState::linked_file(
  self : ReviewFilesState,
  destination : String,
) -> @app.ReviewFile? {
  guard self.load is Available(files) else { return None }
  for link in files.links {
    if link.from_path == files.document &&
      link.destination == destination &&
      link.target is Some(path) {
      for f in files.files {
        if f.path == path && f.content is Some(_) {
          return Some(f)
        }
      }
    }
  }
  None
}

///|
fn ReviewFilesState::open(
  self : ReviewFilesState,
  destination : String,
) -> ReviewFilesState {
  guard self.linked_file(destination) is Some(file) &&
    (
      file.media_type == "text/html" ||
      file.media_type == "text/markdown" ||
      file.media_type.has_prefix("image/")
    ) else {
    return self
  }
  let mode : AttachmentMode = if file.media_type == "text/markdown" {
    Source
  } else {
    Preview
  }
  let source = if file.media_type.has_prefix("image/") {
    None
  } else {
    guard file.content is Some(content) else { return self }
    let bytes = @base64.decode(content[:]) catch { _ => return self }
    Some(@utf8.decode_lossy(bytes[:]))
  }
  {
    ..self,
    attachment: Some({ file, mode, source, }),
    interaction: Static,
    expanded: false,
  }
}

///|
fn Model::preview_target(self : Model) -> @app.PreviewTarget? {
  guard self.review_files.load is Available(files) else { return None }
  let page = match self.review_files.attachment {
    Some(page) if page.file.media_type == "text/html" => page.file.path
    None if files.document.has_suffix("/design.html") => files.document
    _ => return None
  }
  Some({
    document: files.document,
    revision: files.revision,
    snapshot: files.snapshot,
    page,
    selection: None,
  })
}

///|
fn ReviewFilesState::toggle_source(self : ReviewFilesState) -> ReviewFilesState {
  guard self.attachment is Some(page) && page.file.media_type == "text/html" else {
    return self
  }
  let mode : AttachmentMode = match page.mode {
    Preview => Source
    Source => Preview
  }
  { ..self, attachment: Some({ ..page, mode, }), interaction: Static, }
}
