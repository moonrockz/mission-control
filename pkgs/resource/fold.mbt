// `fold_threads`: the threads of the comments, from the events of a log in any
// order.

///|
/// A comment of a thread, with the envelope of the event that added it.
#derive(Eq, Compare, Hash, Debug)
pub struct ThreadComment {
  priv envelope : Envelope
  priv comment : Comment
}

///|
pub extend ThreadComment with Eq::{equal, not_equal}

///|
pub extend ThreadComment with Compare::{compare}

///|
pub extend ThreadComment with Hash::{hash_combine}

///|
pub extend ThreadComment with @debug.Debug::{to_repr}

///|
/// The envelope of the event that added the comment: its author and its time.
pub fn ThreadComment::envelope(self : ThreadComment) -> Envelope {
  self.envelope
}

///|
/// The comment.
pub fn ThreadComment::comment(self : ThreadComment) -> Comment {
  self.comment
}

///|
/// A thread: a comment about a resource and its replies.
#derive(Eq, Compare, Hash, Debug)
pub struct Thread {
  priv root : ThreadComment
  priv replies : ReadOnlyArray[ThreadComment]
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
/// The first comment of the thread. Its identifier is the identifier of the
/// thread.
pub fn Thread::root(self : Thread) -> ThreadComment {
  self.root
}

///|
/// The identifier of the thread: the identifier of its first comment.
pub fn Thread::id(self : Thread) -> CommentId {
  self.root.comment.id
}

///|
/// The replies, in the order of their identifiers. A reply to a reply is also
/// a reply of the thread.
pub fn Thread::replies(self : Thread) -> ReadOnlyArray[ThreadComment] {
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
  match self.root.comment.target {
    OnResource(resource) => resource
    OnRange(source~, ..) | OnPreview(source~, ..) => source
    // The first comment of a thread is never a reply.
    OnComment(_) => abort("the first comment of a thread is about a resource")
  }
}

///|
/// The selectors of the range of the thread, or `None` for a thread about a
/// full document. A reply has no range of its own.
pub fn Thread::range(self : Thread) -> @text.RangeSelectors? {
  match self.root.comment.target {
    OnRange(selectors~, ..) => Some(selectors)
    OnPreview(selectors~, ..) => selectors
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
/// The threads, in the order of the identifiers of their first comments.
pub fn Threads::threads(self : Threads) -> ReadOnlyArray[Thread] {
  self.threads
}

///|
/// The problems, as a set.
pub fn Threads::problems(self : Threads) -> ReadOnlyArray[Problem] {
  self.problems
}

///|
/// The threads of the comments, from events in any order.
///
/// - The fold first removes events with the same identifier, with the rule of
///   `read_comment_log`.
/// - Two `CommentAdded` events with the same comment identifier are a damaged log:
///   the event with the smaller event identifier gives the comment, and the
///   result has a problem for each other one.
/// - A reply can be a reply to a reply. The fold follows the targets to the
///   first comment of the thread. A reply whose chain of targets does not end at a
///   comment about a resource (a parent that is not in the events, or a cycle) is
///   not in a thread, and the result has a problem for it.
/// - The state of a thread is the `ThreadStateSet` with the largest event
///   identifier, or `Open`. A `ThreadStateSet` for a comment that is not the first
///   comment of a thread has no effect, and the result has a problem for it.
///
/// The result is the same for each order of the events, and when an event is
/// present two times.
pub fn fold_threads(events : ArrayView[CommentEvent]) -> Threads {
  let deduped = dedupe_comment_events(events)
  let problems : Array[Problem] = deduped.problems.iter().collect()
  // The comments, by comment identifier. The events are in the order of their
  // identifiers, so the first event for a comment is the one with the smallest
  // identifier.
  let comments : Map[CommentId, ThreadComment] = Map([])
  let states : Array[(Envelope, CommentId, ThreadState)] = []
  for event in deduped.events {
    match event {
      CommentAdded(envelope, comment) =>
        if comments.contains(comment.id) {
          problems.push(
            DuplicateComment(comment=comment.id, event=envelope.event),
          )
        } else {
          comments[comment.id] = { envelope, comment, }
        }
      ThreadStateSet(envelope, thread~, state~) =>
        states.push((envelope, thread, state))
    }
  }
  // The first comment of the thread of each comment, or `None` when the chain of
  // targets does not end at a comment about a resource.
  let roots : Map[CommentId, CommentId?] = Map([])
  let root_of = (start : CommentId) => {
    let visited : Array[CommentId] = []
    let result = for current = start {
      if roots.get(current) is Some(known) {
        break known
      }
      if visited.contains(current) {
        // A cycle.
        break None
      }
      visited.push(current)
      match comments.get(current) {
        None => break None
        Some(thread_comment) =>
          match thread_comment.comment.target {
            OnComment(parent) => continue parent
            _ => break Some(current)
          }
      }
    }
    for comment in visited {
      roots[comment] = result
    }
    result
  }
  let replies : Map[CommentId, Array[ThreadComment]] = Map([])
  let root_ids : Array[CommentId] = []
  let sorted_comments = comments.iter().collect()
  sorted_comments.sort_by((a, b) => a.0.compare(b.0))
  for entry in sorted_comments {
    let (id, thread_comment) = entry
    match thread_comment.comment.target {
      OnComment(_) =>
        match root_of(id) {
          Some(root) =>
            match replies.get(root) {
              Some(list) => list.push(thread_comment)
              None => replies[root] = [thread_comment]
            }
          None => problems.push(ReplyWithoutThread(comment=id))
        }
      _ => root_ids.push(id)
    }
  }
  let thread_states : Map[CommentId, ThreadState] = Map([])
  for entry in states {
    let (envelope, thread, state) = entry
    let is_root = match comments.get(thread) {
      Some(thread_comment) => !(thread_comment.comment.target is OnComment(_))
      None => false
    }
    if is_root {
      thread_states[thread] = state
    } else {
      problems.push(StateOfNonRoot(event=envelope.event, thread~))
    }
  }
  let threads = root_ids.map(id => {
    let root = comments.get(id).unwrap()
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
