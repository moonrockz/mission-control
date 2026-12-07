// `fold_threads`: the threads of the notes, from the events of a log in any
// order.

///|
/// A note of a thread, with the envelope of the event that added it.
#derive(Eq, Compare, Hash, Debug)
pub struct ThreadNote {
  priv envelope : Envelope
  priv note : Note
}

///|
pub extend ThreadNote with Eq::{equal, not_equal}

///|
pub extend ThreadNote with Compare::{compare}

///|
pub extend ThreadNote with Hash::{hash_combine}

///|
pub extend ThreadNote with @debug.Debug::{to_repr}

///|
/// The envelope of the event that added the note: its author and its time.
pub fn ThreadNote::envelope(self : ThreadNote) -> Envelope {
  self.envelope
}

///|
/// The note.
pub fn ThreadNote::note(self : ThreadNote) -> Note {
  self.note
}

///|
/// A thread: a note about a resource and its replies.
#derive(Eq, Compare, Hash, Debug)
pub struct Thread {
  priv root : ThreadNote
  priv replies : ReadOnlyArray[ThreadNote]
  priv state : ThreadState
}

///|
pub extend Thread with Eq::{equal, not_equal}

///|
pub extend Thread with Compare::{compare}

///|
pub extend Thread with Hash::{hash_combine}

///|
pub extend Thread with @debug.Debug::{to_repr}

///|
/// The first note of the thread. Its identifier is the identifier of the
/// thread.
pub fn Thread::root(self : Thread) -> ThreadNote {
  self.root
}

///|
/// The identifier of the thread: the identifier of its first note.
pub fn Thread::id(self : Thread) -> NoteId {
  self.root.note.id
}

///|
/// The replies, in the order of their identifiers. A reply to a reply is also
/// a reply of the thread.
pub fn Thread::replies(self : Thread) -> ReadOnlyArray[ThreadNote] {
  self.replies
}

///|
/// The state of the thread: the state of the last `ThreadStateSet` for it, or
/// `Open`.
pub fn Thread::state(self : Thread) -> ThreadState {
  self.state
}

///|
/// The resource that the thread is about.
pub fn Thread::resource(self : Thread) -> ResourceId {
  match self.root.note.target {
    OnResource(resource) => resource
    OnRange(source~, ..) => source
    // The first note of a thread is never a reply.
    OnNote(_) => abort("the first note of a thread is about a resource")
  }
}

///|
/// The selectors of the range of the thread, or `None` for a thread about a
/// full document. A reply has no range of its own.
pub fn Thread::range(self : Thread) -> @text.RangeSelectors? {
  match self.root.note.target {
    OnRange(selectors~, ..) => Some(selectors)
    _ => None
  }
}

///|
/// The threads of a log and the problems of the fold.
#derive(Eq, Debug)
pub struct Threads {
  priv threads : ReadOnlyArray[Thread]
  priv problems : ReadOnlyArray[Problem]
}

///|
pub extend Threads with Eq::{equal, not_equal}

///|
pub extend Threads with @debug.Debug::{to_repr}

///|
/// The threads, in the order of the identifiers of their first notes.
pub fn Threads::threads(self : Threads) -> ReadOnlyArray[Thread] {
  self.threads
}

///|
/// The problems, as a set.
pub fn Threads::problems(self : Threads) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// The threads of the notes, from events in any order.
///
/// - The fold first removes events with the same identifier, with the rule of
///   `read_note_log`.
/// - Two `NoteAdded` events with the same note identifier are a damaged log:
///   the event with the smaller event identifier gives the note, and the
///   result has a problem for each other one.
/// - A reply can be a reply to a reply. The fold follows the targets to the
///   first note of the thread. A reply whose chain of targets does not end at a
///   note about a resource (a parent that is not in the events, or a cycle) is
///   not in a thread, and the result has a problem for it.
/// - The state of a thread is the `ThreadStateSet` with the largest event
///   identifier, or `Open`. A `ThreadStateSet` for a note that is not the first
///   note of a thread has no effect, and the result has a problem for it.
///
/// The result is the same for each order of the events, and when an event is
/// present two times.
pub fn fold_threads(events : ArrayView[NoteEvent]) -> Threads {
  let deduped = dedupe_note_events(events)
  let problems : Array[Problem] = deduped.problems.iter().collect()
  // The notes, by note identifier. The events are in the order of their
  // identifiers, so the first event for a note is the one with the smallest
  // identifier.
  let notes : Map[NoteId, ThreadNote] = Map([])
  let states : Array[(Envelope, NoteId, ThreadState)] = []
  for event in deduped.events {
    match event {
      NoteAdded(envelope, note) =>
        if notes.contains(note.id) {
          problems.push(DuplicateNote(note=note.id, event=envelope.event))
        } else {
          notes[note.id] = { envelope, note, }
        }
      ThreadStateSet(envelope, thread~, state~) =>
        states.push((envelope, thread, state))
    }
  }
  // The first note of the thread of each note, or `None` when the chain of
  // targets does not end at a note about a resource.
  let roots : Map[NoteId, NoteId?] = Map([])
  let root_of = (start : NoteId) => {
    let visited : Array[NoteId] = []
    let result = for current = start {
      if roots.get(current) is Some(known) {
        break known
      }
      if visited.contains(current) {
        // A cycle.
        break None
      }
      visited.push(current)
      match notes.get(current) {
        None => break None
        Some(thread_note) =>
          match thread_note.note.target {
            OnNote(parent) => continue parent
            _ => break Some(current)
          }
      }
    }
    for note in visited {
      roots[note] = result
    }
    result
  }
  let replies : Map[NoteId, Array[ThreadNote]] = Map([])
  let root_ids : Array[NoteId] = []
  let sorted_notes = notes.iter().collect()
  sorted_notes.sort_by((a, b) => a.0.compare(b.0))
  for entry in sorted_notes {
    let (id, thread_note) = entry
    match thread_note.note.target {
      OnNote(_) =>
        match root_of(id) {
          Some(root) =>
            match replies.get(root) {
              Some(list) => list.push(thread_note)
              None => replies[root] = [thread_note]
            }
          None => problems.push(ReplyWithoutThread(note=id))
        }
      _ => root_ids.push(id)
    }
  }
  let thread_states : Map[NoteId, ThreadState] = Map([])
  for entry in states {
    let (envelope, thread, state) = entry
    let is_root = match notes.get(thread) {
      Some(thread_note) => !(thread_note.note.target is OnNote(_))
      None => false
    }
    if is_root {
      thread_states[thread] = state
    } else {
      problems.push(StateOfNonRoot(event=envelope.event, thread~))
    }
  }
  let threads = root_ids.map(id => {
    let root = notes.get(id).unwrap()
    let thread_replies = replies.get(id).unwrap_or([])
    {
      root,
      replies: ReadOnlyArray::from_array(thread_replies),
      state: thread_states.get(id).unwrap_or(Open),
    }
  })
  {
    threads: ReadOnlyArray::from_array(threads),
    problems: problem_set(problems),
  }
}
