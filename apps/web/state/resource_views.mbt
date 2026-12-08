// State, wire conversion, fingerprint pairing, retry-once, and UI-5 notice
// transitions for `read_resource_view` (UI-2, UI-4, UI-5).

///|
/// One validated `(text, view)` pair whose fingerprints are equal, together
/// with any `InputNotUsed` problems reported alongside the view.
#derive(Eq, Debug)
pub struct ViewPair {
  key : CommentDocKey
  text : @text.DocumentText
  view : @view.ResourceView
  problems : ReadOnlyArray[@app.WireViewProblem]
}

///|
pub extend ViewPair with Eq::{equal, not_equal}

///|
pub extend ViewPair with @debug.Debug::{to_repr}

///|
/// Loading state of `read_resource_view` for one workspace document.
#derive(Eq, Debug)
pub(all) enum ResourceViewLoad {
  ViewLoading
  ViewReply(@app.ResourceViewReply)
  ViewRefused(String)
  ViewDecodeFailed(String)
}

///|
pub extend ResourceViewLoad with Eq::{equal, not_equal}

///|
pub extend ResourceViewLoad with @debug.Debug::{to_repr}

///|
/// Notice shown in Structured mode for a failure or partial-input problem (UI-5).
#derive(Eq, Debug)
pub(all) enum StructuredNotice {
  /// The server refused `read_document_text` or `read_resource_view`.
  ViewUnavailable(String)
  /// The reply had a `NoOutline` problem.
  OutlineUnavailable(String)
  /// The UI could not decode the reply ("load the page again").
  ReloadRequired(String)
  /// The reply broke a domain rule of `moonrockz/resource/view`.
  ClassificationUnavailable(String)
  /// The view has an outline and one or more `InputNotUsed` problems.
  InputProblems(ReadOnlyArray[@app.WireViewProblem])
}

///|
pub extend StructuredNotice with Eq::{equal, not_equal}

///|
pub extend StructuredNotice with @debug.Debug::{to_repr}

///|
/// Formats a `StructuredNotice` into plain English for the UI-5 banner.
pub fn StructuredNotice::message(self : StructuredNotice) -> String {
  match self {
    ViewUnavailable(reason) => "Classification is not available: \{reason}"
    OutlineUnavailable(reason) => "Classification is not available: \{reason}"
    ReloadRequired(_) => "Classification is not available. Load the page again."
    ClassificationUnavailable(_) =>
      "Classification is not available for this document."
    InputProblems(problems) => {
      let parts : Array[String] = []
      for p in problems {
        match p {
          InputNotUsed(path~, reason~) => parts.push("\{path}: \{reason}")
          NoOutline(reason~) => parts.push(reason)
        }
      }
      "Some classification inputs were not used: " + parts.join("; ")
    }
  }
}

///|
/// What Structured mode renders for the open document (UI-2, UI-5).
#derive(Eq, Debug)
pub(all) enum StructuredViewState {
  /// No view yet (initial load or mounted document): fallback cards, no notice.
  FallbackOnly
  /// Fallback cards from payload lines with a UI-5 notice.
  FallbackWithNotice(StructuredNotice)
  /// Paired text + validated `ResourceView`, with optional `InputNotUsed`
  /// problems kept on `pair.problems`.
  Paired(ViewPair)
}

///|
pub extend StructuredViewState with Eq::{equal, not_equal}

///|
pub extend StructuredViewState with @debug.Debug::{to_repr}

///|
/// Sub-state tracking `read_resource_view` loads, the last valid pair kept
/// during workspace reloads, any active notice, and one-time mismatch retry.
#derive(Eq, Debug)
pub struct ResourceViewsState {
  loads : ReadOnlyArray[(CommentDocKey, ResourceViewLoad)]
  active_pair : ViewPair?
  notice : (CommentDocKey, StructuredNotice)?
  retried_key : CommentDocKey?
}

///|
pub extend ResourceViewsState with Eq::{equal, not_equal}

///|
pub extend ResourceViewsState with @debug.Debug::{to_repr}

///|
fn ResourceViewsState::initial() -> ResourceViewsState {
  { loads: [], active_pair: None, notice: None, retried_key: None, }
}

///|
fn ResourceViewsState::load_of(
  self : ResourceViewsState,
  key : CommentDocKey,
) -> ResourceViewLoad? {
  self.loads.iter().find_first(pair => pair.0 == key).map(pair => pair.1)
}

///|
fn ResourceViewsState::with_load(
  self : ResourceViewsState,
  key : CommentDocKey,
  load : ResourceViewLoad,
) -> ResourceViewsState {
  let next : Array[(CommentDocKey, ResourceViewLoad)] = []
  let mut replaced = false
  for pair in self.loads {
    if pair.0 == key {
      next.push((key, load))
      replaced = true
    } else {
      next.push(pair)
    }
  }
  if !replaced {
    next.push((key, load))
  }
  { ..self, loads: ReadOnlyArray::from_array(next[:]), }
}

///|
fn ResourceViewsState::without_loads(
  self : ResourceViewsState,
  drop : (CommentDocKey, ResourceViewLoad) -> Bool,
) -> ResourceViewsState {
  let kept = self.loads.iter().filter(pair => !drop(pair.0, pair.1)).collect()
  { ..self, loads: ReadOnlyArray::from_array(kept[:]), }
}

///|
fn ResourceViewsState::clear_in_flight(
  self : ResourceViewsState,
) -> ResourceViewsState {
  self.without_loads((_, load) => load is ViewLoading)
}

///|
/// Whether the active perspective currently renders Structured mode.
pub fn Model::shows_structured(self : Model) -> Bool {
  match self.perspective {
    Review => self.read_mode is Structured
    Knowledge => self.kb_read_mode is KbStructured
    Plan | Build => false
  }
}

///|
/// The current `read_resource_view` load state for `key`, if any.
pub fn Model::resource_view_load(
  self : Model,
  key : CommentDocKey,
) -> ResourceViewLoad? {
  self.resource_views.load_of(key)
}

///|
/// Converts a decoded wire `ResourceViewReply` into a validated
/// `@view.ResourceView` using the constructors of `moonrockz/resource/view`
/// against `text_length` (code points of the paired text).
pub fn view_from_wire(
  reply : @app.ResourceViewReply,
  text_length : Int32,
) -> Result[@view.ResourceView, String] {
  let loc_of = (wl : @app.WireLocation) => {
    match wl {
      InWorkspace(path~) =>
        try @resource.WorkspacePath(path) catch {
          e => Err(@debug.to_string(e))
        } noraise {
          wp => Ok(@resource.Location::InWorkspace(wp))
        }
    }
  }
  let subject : @view.Subject = match reply.subject {
    Bound(id~, at~) => {
      let rid = @resource.ResourceId(id.to_string()) catch {
        e => return Err(@debug.to_string(e))
      }
      match loc_of(at) {
        Ok(loc) => Bound(id=rid, at=loc)
        Err(e) => return Err(e)
      }
    }
    Unbound(at~) =>
      match loc_of(at) {
        Ok(loc) => Unbound(at=loc)
        Err(e) => return Err(e)
      }
  }
  let fingerprint = @text.Fingerprint(reply.fingerprint) catch {
    e => return Err(@debug.to_string(e))
  }
  let flat_parts : Array[@view.FlatPart] = []
  for wp in reply.parts {
    let key = @view.PartKey(wp.key) catch {
      e => return Err(@debug.to_string(e))
    }
    let kind : @view.PartKind = match wp.kind {
      Section(level~) => Section(level~)
      Heading(level~) => Heading(level~)
      Paragraph => Paragraph
      List => List
      ListItem => ListItem
      Table => Table
      CodeBlock => CodeBlock
      Quote => Quote
      Custom(name~) => Custom(name)
    }
    let selector : @view.Selector = match wp.selector {
      TextSpan(start~, end~) => {
        let r = @text.TextRange(start~, end~) catch {
          e => return Err(@debug.to_string(e))
        }
        TextSpan(r)
      }
      Scheme(scheme~, value~) => {
        let sc = @view.SelectorScheme(scheme) catch {
          e => return Err(@debug.to_string(e))
        }
        Scheme(sc, value)
      }
    }
    flat_parts.push(@view.FlatPart(key~, kind~, title?=wp.title, selector~))
  }
  let outline = @view.Outline::from_flat(text_length~, flat_parts=flat_parts[:]) catch {
    e => return Err(@debug.to_string(e))
  }
  let mut classification = @view.Classification::empty(
    subject~,
    fingerprint~,
    outline=outline.digest(),
  )
  for wf in reply.facts {
    let target : @view.Target = match wf.target {
      Whole => Whole
      Part(key~) => {
        let pk = @view.PartKey(key) catch {
          e => return Err(@debug.to_string(e))
        }
        @view.Target::Part(pk)
      }
      Within(key~, start~, end~) => {
        let pk = @view.PartKey(key) catch {
          e => return Err(@debug.to_string(e))
        }
        let r = @text.TextRange(start~, end~) catch {
          e => return Err(@debug.to_string(e))
        }
        Within(pk, r)
      }
    }
    let fk = @view.FactKey(wf.key) catch {
      e => return Err(@debug.to_string(e))
    }
    let fact = @view.Fact(target~, key=fk, value=wf.value)
    for wo in wf.origins {
      let origin : @view.FactOrigin = match wo {
        OfResource => OfResource
        BuiltIn => BuiltIn
        PolicyRoot => PolicyRoot
        BundleLayer(label~) => {
          let l = @view.LayerLabel(label) catch {
            e => return Err(@debug.to_string(e))
          }
          BundleLayer(l)
        }
        CommandLine => CommandLine
      }
      let is_asserted = wf.target is Whole && wf.asserted.contains(wo)
      classification = classification.with_fact(
        fact,
        origin,
        asserted=is_asserted,
      )
    }
  }
  try
    @view.ResourceView(subject~, fingerprint~, outline~, classification~)
  catch {
    e => Err(@debug.to_string(e))
  } noraise {
    v => Ok(v)
  }
}

///|
/// Reconciles the open document's `(text, view)` loads into `active_pair` /
/// `notice`, triggers at most one retry on fingerprint mismatch, and closes an
/// open card composer (keeping its draft) when switching between paired cards
/// and payload fallback cards (UI-2, UI-4, UI-5).
fn Model::reconcile_open_resource_view(self : Model) -> Model {
  let rv = self.resource_views
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    // Switched away from a workspace document (or to a mounted document).
    if rv.active_pair is None && rv.notice is None && rv.retried_key is None {
      return self
    }
    return {
      ..self,
      resource_views: {
        ..rv,
        active_pair: None,
        notice: None,
        retried_key: None,
      },
    }
  }
  // If the open workspace document changed, drop stale pair / notice / retry.
  let rv = {
    ..rv,
    active_pair: match rv.active_pair {
      Some(p) if p.key == key => Some(p)
      _ => None
    },
    notice: match rv.notice {
      Some((k, n)) if k == key => Some((k, n))
      _ => None
    },
    retried_key: match rv.retried_key {
      Some(k) if k == key => Some(k)
      _ => None
    },
  }
  let was_paired = rv.active_pair is Some(_)
  let drop_pair_with_notice = (notice : StructuredNotice) => {
    let next = {
      ..self,
      resource_views: { ..rv, active_pair: None, notice: Some((key, notice)), },
    }
    if was_paired {
      next.with_composer_closed()
    } else {
      next
    }
  }
  let text_load = self.document_text_load(key)
  let view_load = rv.load_of(key)
  // Refusals and decode failures drop any pair immediately.
  match text_load {
    Some(TextRefused(reason)) =>
      return drop_pair_with_notice(ViewUnavailable(reason))
    _ => ()
  }
  match view_load {
    Some(ViewRefused(reason)) =>
      return drop_pair_with_notice(ViewUnavailable(reason))
    Some(ViewDecodeFailed(reason)) =>
      return drop_pair_with_notice(ReloadRequired(reason))
    Some(ViewReply(reply)) => {
      // Check for NoOutline before pairing (NoOutline always drops the pair).
      for p in reply.problems {
        if p is NoOutline(reason~) {
          return drop_pair_with_notice(OutlineUnavailable(reason))
        }
      }
      // Only convert to ResourceView once we have text of the same fingerprint.
      match text_load {
        Some(TextReady(text)) => {
          let text_fp = @text.fingerprint(text)
          if reply.fingerprint != text_fp.as_str() {
            // Fingerprint mismatch: show nothing from this reply and retry
            // both commands at most once.
            if rv.retried_key != Some(key) {
              let comments = self.comments.without_texts((k, _) => k == key)
              let next_rv = {
                ..rv.without_loads((k, _) => k == key),
                retried_key: Some(key),
              }
              return { ..self, comments, resource_views: next_rv, }
            } else {
              return { ..self, resource_views: rv, }
            }
          }
          match view_from_wire(reply, text.length()) {
            Err(err) =>
              return drop_pair_with_notice(ClassificationUnavailable(err))
            Ok(view) => {
              if !view.is_current(text_fp) {
                return drop_pair_with_notice(
                  ClassificationUnavailable("fingerprint mismatch"),
                )
              }
              let input_problems : Array[@app.WireViewProblem] = []
              for p in reply.problems {
                if p is InputNotUsed(..) {
                  input_problems.push(p)
                }
              }
              let pair : ViewPair = {
                key,
                text,
                view,
                problems: ReadOnlyArray::from_array(input_problems[:]),
              }
              let next = {
                ..self,
                resource_views: {
                  ..rv,
                  active_pair: Some(pair),
                  notice: None,
                  retried_key: None,
                },
              }
              if !was_paired {
                next.with_composer_closed()
              } else {
                next
              }
            }
          }
        }
        _ => return { ..self, resource_views: rv, }
      }
    }
    Some(ViewLoading) | None => { ..self, resource_views: rv, }
  }
}

///|
/// Returns the Structured-mode view state for the currently open document.
pub fn Model::structured_view_state(self : Model) -> StructuredViewState {
  guard self.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return FallbackOnly
  }
  match self.resource_views.active_pair {
    Some(pair) if pair.key == key => Paired(pair)
    _ =>
      match self.resource_views.notice {
        Some((k, notice)) if k == key => FallbackWithNotice(notice)
        _ => FallbackOnly
      }
  }
}
