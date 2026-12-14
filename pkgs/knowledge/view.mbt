// Document metadata facts and document resource view builder (VIEW-1, RULE-1, TRUST-1).

///|
/// The outcome of building a resource view for an OKF document: the view and
/// an optional problem message when the structure provider returned an error.
#derive(Eq, Debug)
pub struct DocumentViewOutcome {
  priv view : @view.ResourceView
  priv problem : String?
}

///|
pub extend DocumentViewOutcome with Eq::{equal, not_equal}

///|
pub extend DocumentViewOutcome with @debug.Debug::{to_repr}

///|
/// Constructs a `DocumentViewOutcome` from a validated view and optional
/// structure or view problem message.
pub fn DocumentViewOutcome::DocumentViewOutcome(
  view~ : @view.ResourceView,
  problem~ : String? = None,
) -> DocumentViewOutcome {
  { view, problem, }
}

///|
/// The resource view produced for the document.
pub fn DocumentViewOutcome::view(
  self : DocumentViewOutcome,
) -> @view.ResourceView {
  self.view
}

///|
/// The problem reported by the structure provider, if it failed to produce an
/// outline.
pub fn DocumentViewOutcome::problem(self : DocumentViewOutcome) -> String? {
  self.problem
}

///|
fn structure_error_message(err : @view.StructureError) -> String {
  match err {
    ParseFailed(message~, ..) => message
    InvalidOutline(outline_err) =>
      "invalid outline: \{@debug.to_string(outline_err)}"
  }
}

///|
/// Extracts full-resource facts from `meta` with `origin`:
/// one `type` fact for the concept type, one `tag` fact for each tag, and one
/// fact for each scalar text value of every other metadata field.
///
/// Pass the result to `@view.build_view` as `metadata_facts` (apart from
/// `caller_facts`) so selectors distinguish metadata facts from asserted facts.
pub fn metadata_facts_of(
  meta : @okf.Metadata,
  origin~ : @view.FactOrigin,
) -> ReadOnlyArray[(@view.Fact, @view.FactOrigin)] {
  let out : Array[(@view.Fact, @view.FactOrigin)] = []
  if meta.concept_type() is Some(ct) {
    out.push(
      (
        @view.Fact(
          target=Whole,
          key=@view.FactKey::type_key(),
          value=ct.to_string(),
        ),
        origin,
      ),
    )
  }
  let tag_key = @view.FactKey("tag") catch {
    _ => abort("'tag' is a valid fact key")
  }
  for tag in meta.tags() {
    out.push((@view.Fact(target=Whole, key=tag_key, value=tag), origin))
  }
  for entry in meta.fields().entries() {
    let (raw_key, value) = entry
    if raw_key == "type" || raw_key == "tags" {
      continue
    }
    let key = @view.FactKey(raw_key) catch { _ => continue }
    for text_val in value.as_texts() {
      out.push((@view.Fact(target=Whole, key~, value=text_val), origin))
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Extracts full-resource facts from a document's written frontmatter (with
/// origin `OfResource`) or derived metadata (with origin `BuiltIn`).
pub fn metadata_facts(
  doc : @okf.Document,
) -> ReadOnlyArray[(@view.Fact, @view.FactOrigin)] {
  let origin : @view.FactOrigin = if doc.is_derived() {
    BuiltIn
  } else {
    OfResource
  }
  metadata_facts_of(doc.metadata(), origin~)
}

///|
/// Builds the resource view of `doc` from `registry`, `metadata_facts(doc)`
/// (kept separate from `caller_facts`), and `classifiers` with their origins.
///
/// If the structure provider raises a `StructureError`, returns a view with an
/// empty outline and the error message in `problem`.
pub fn document_view(
  doc : @okf.Document,
  subject~ : @view.Subject,
  registry~ : @view.ProviderRegistry,
  caller_facts~ : ArrayView[(@view.Fact, @view.FactOrigin)] = [],
  classifiers~ : ArrayView[(&@view.Classifier, @view.FactOrigin)] = [],
) -> DocumentViewOutcome raise @view.ViewError {
  let text = @text.document_text(doc.text())
  let (outline, problem) : (@view.Outline, String?) = (
    registry.outline_for_path(doc.path().to_string(), text),
    None,
  ) catch {
    err => (@view.Outline::empty_for(text), Some(structure_error_message(err)))
  }
  let meta_facts = metadata_facts(doc)
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    metadata_facts=meta_facts[:],
    caller_facts~,
    classifiers~,
  )
  { view, problem, }
}
