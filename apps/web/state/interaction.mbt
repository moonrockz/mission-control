///|
/// Each attempt has a fresh generation, even after closing and reopening the
/// same file. The host can only report readiness for a permitted attempt.
#derive(Eq, Debug)
pub enum Interaction {
  Static
  Checking(Int32)
  Starting(Int32)
  Interactive(Int32)
  Failed(String)
}

///|
/// Discard an active preview or pending request.
pub fn Interaction::stop(_self : Interaction) -> Interaction {
  Static
}

///|
/// A new start must pass the permission check before mounting a frame.
pub fn Interaction::begin(generation : Int32) -> Interaction {
  Checking(generation)
}

///|
/// Only the access reply for this attempt can authorize mounting a frame.
pub fn Interaction::permitted(
  self : Interaction,
  generation : Int32,
) -> Interaction {
  match self {
    Checking(pending) if pending == generation => Starting(generation)
    _ => self
  }
}

///|
/// Accept a start or failure only while its originating attempt is active.
pub fn Interaction::host_reply(
  self : Interaction,
  generation : Int32,
  result : Result[Unit, String],
) -> Interaction {
  match (self, result) {
    (Starting(pending), Ok(_)) if pending == generation =>
      Interactive(generation)
    (Starting(pending) | Interactive(pending) | Checking(pending), Err(reason)) if pending ==
      generation => Failed(reason)
    _ => self
  }
}

///|
fn Model::start_review_interaction(self : Model) -> (Model, Array[Effect]) {
  let current = self.review_files
  guard current.load is Available(files) && current.owner is Some(request) else {
    return (self, [])
  }
  let can_start = match current.attachment {
    Some(page) => page.file.media_type == "text/html" && page.mode is Preview
    None =>
      files.document.has_suffix("/design.html") && self.read_mode != Source
  }
  guard can_start && !(self.surface is Desktop) else { return (self, []) }
  let generation = current.generation + 1
  let review_files = {
    ..current,
    generation,
    interaction: Interaction::begin(generation),
    checking_access: true,
  }
  let check = { ..request, snapshot: None, }
  ({ ..self, review_files, }, [Call(ReadReviewFiles(generation, check))])
}

///|
fn Model::recheck_interaction(
  self : Model,
  generation : Int32,
) -> (Model, Array[Effect]) {
  let current = self.review_files
  guard current.interaction is Interactive(id) &&
    id == generation &&
    !current.checking_access &&
    current.owner is Some(request) else {
    return (self, [])
  }
  (
    { ..self, review_files: { ..current, checking_access: true, }, },
    [Call(ReadReviewFiles(generation, { ..request, snapshot: None, }))],
  )
}

///|
fn Model::expire_review_access(
  self : Model,
  generation : Int32,
) -> (Model, Array[Effect]) {
  let current = self.review_files
  guard current.generation == generation &&
    current.checking_access &&
    current.interaction is (Checking(_) | Interactive(_)) else {
    return (self, [])
  }
  self.receive_review_files(generation, Err("The access check timed out."))
}
