// The conversion of the notes log of v0.9.0, `.mission-control/notes.jsonl`,
// into the comment log (CONV-1 of the change `rename-notes-to-comments`).

///|
/// The bytes of the notes log of v0.9.0, after the check of its kind without a
/// link. Refuses a log that is missing or larger than the read limit.
async fn CommentsPaths::notes_bytes(
  self : CommentsPaths,
) -> Bytes raise Refusal {
  let label = self.label(self.notes)
  if !self.check_kind(self.notes, WantFile) {
    raise Refusal("There is no \{label} to convert.")
  }
  let read = read_limited(self.notes.to_string(), log_read_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  match read {
    NoFile => raise Refusal("There is no \{label} to convert.")
    OverLimit =>
      raise Refusal(
        "\{label} is larger than 16 MiB, so it cannot be converted. No file was changed.",
      )
    Content(bytes) => bytes
  }
}

///|
/// The comment log as strict UTF-8, for the comparison of its lines with the
/// mapped lines. A lossy text could make a damaged line equal to a valid line
/// of the old log, and the conversion would then drop the only valid copy.
/// `notes_label` is the label of the old log.
async fn CommentsPaths::comments_text_to_compare(
  self : CommentsPaths,
  notes_label : String,
) -> String raise Refusal {
  let label = self.label(self.comments)
  let read = read_limited(self.comments.to_string(), log_read_limit) catch {
    Refusal(_) as refusal => raise refusal
    error => raise Refusal("Failed reading \{label}: \{reason_of(error)}.")
  }
  match read {
    NoFile => ""
    OverLimit => raise Refusal(too_large_log_text(label))
    Content(bytes) =>
      @utf8.decode(bytes[:]) catch {
        _ =>
          raise Refusal(
            "Refused to convert \{notes_label}: \{label} is not valid UTF-8, so its lines cannot be compared. No file was changed.",
          )
      }
  }
}

///|
/// Converts the notes log of v0.9.0 into the comment log. Under the write lock
/// of the workspace, it checks the kinds of the paths without links, reads the
/// old log as strict UTF-8, maps each line with `convert_notes_line`, appends
/// the mapped lines that are not complete lines of the comment log, and removes
/// the old log only when its bytes did not change since the read. It appends
/// no repair of a binding and makes no identifier. Each stop leaves the old
/// log, so a second conversion continues the work.
async fn App::convert_notes_log(
  self : App,
  target : @app.WorkspaceRef,
) -> @app.WorkspaceComments raise Refusal {
  self.convert_notes(target)
}

///|
/// `convert_notes_log`, with a step before the second read of the old log, so
/// that a test can change the log during the conversion.
async fn App::convert_notes(
  self : App,
  target : @app.WorkspaceRef,
  before_second_read? : async () -> Unit raise Refusal,
) -> @app.WorkspaceComments raise Refusal {
  let (paths, lock) = self.comments_place(target)
  lock.acquire()
  defer lock.release()
  // The folder, the two logs and `.gitattributes`.
  paths.check()
  let label = paths.label(paths.notes)
  match paths.notes_log() {
    NoNotesLog => raise Refusal("There is no \{label} to convert.")
    NotesLogBlocked =>
      raise Refusal(
        "Refused to convert \{label}: it is not a regular file. Comments do not follow links in .mission-control.",
      )
    NotesLogFound => ()
  }
  let before = paths.notes_bytes()
  let text = @utf8.decode(before[:]) catch {
    _ =>
      raise Refusal(
        "Refused to convert \{label}: it is not valid UTF-8. No file was changed.",
      )
  }
  let mapped = @core.notes_log_lines(text).map(@resource.convert_notes_line)
  let existing = paths.comments_text_to_compare(label)
  // `append` refuses a log that would pass the read limit before it changes a
  // file, and adds the line of `.gitattributes` before the lines.
  paths.append(paths.comments, @core.lines_to_append(existing, mapped[:]))
  if before_second_read is Some(step) {
    step()
  }
  // The lines are appended now, so a second read that fails is a change: the
  // old log stays, and the reply says so.
  let after : Bytes? = Some(paths.notes_bytes()) catch { Refusal(_) => None }
  let changed = after != Some(before)
  if !changed {
    @fs.remove(paths.notes.to_string()) catch {
      error =>
        raise Refusal(
          "The comments were converted, but \{label} could not be removed: \{reason_of(error)}. Remove it, or convert again.",
        )
    }
  }
  let state = read_comments_state(paths, limits=self.search_limits)
  if changed {
    state.extra.push(
      "\{label} changed during the conversion, so it was kept. Convert again to add its new lines.",
    )
  }
  state.to_wire(target.workspace)
}
