// The spec models that the rules of one rule set share.

///|
/// One model that `SpecModels` keeps, with the inputs that it came from.
priv struct KeptModel {
  view : @view.ResourceView
  text : @text.DocumentText
  capability : CapabilityPath?
  model : SpecModel
}

///|
/// One standalone view and text snapshot that `SpecModels` keeps when the
/// validation context supplies no view lookup, paired with the exact document
/// that produced it.
priv struct KeptStandaloneView {
  doc : @okf.Document
  view : @view.ResourceView
  text : @text.DocumentText
}

///|
/// The largest number of models that `SpecModels` keeps for one document. One
/// validation reads a document through its full view and through the view of
/// each rule layer, with a given capability and without one.
let kept_models_per_document : Int32 = 4

///|
/// The spec models and standalone views that the rules of one rule set share.
///
/// Each rule reads the view and model of each spec document, and building the
/// resource view or projecting a model reads each part of the document. Doing
/// that work once for each rule makes validation slow. `SpecModels` keeps the
/// standalone view (when `ValidationContext::view_of` returns `None`) and the
/// projected model of a document, and gives them again when the inputs are
/// equal to those of an earlier call. Both `standalone_view_and_text` and
/// `SpecModel::of_view` are pure functions, so a kept result is equal to a new
/// run.
priv struct SpecModels {
  dialects : Array[&@ears.Dialect]
  /// The kept models, by the workspace path of the document.
  kept : Map[@resource.WorkspacePath, Array[KeptModel]]
  /// The kept standalone views, by the store path of the document.
  standalone_views : Map[@okf.StorePath, Array[KeptStandaloneView]]
}

///|
/// An empty set of models for requirement texts that parse with `dialects`.
fn SpecModels::SpecModels(dialects : Array[&@ears.Dialect]) -> SpecModels {
  { dialects, kept: Map([]), standalone_views: Map([]), }
}

///|
/// The dialects that the models parse requirement texts with.
fn SpecModels::dialects(self : SpecModels) -> ArrayView[&@ears.Dialect] {
  self.dialects[:]
}

///|
/// The resource view and text of `doc` in `bundle`, preferring the view lookup
/// on `ctx` when supplied and otherwise reusing a standalone view cached for
/// the exact `doc` and `self.dialects`.
fn SpecModels::view_and_text_of(
  self : SpecModels,
  ctx : @knowledge.ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> (@view.ResourceView, @text.DocumentText) {
  match ctx.view_of(bundle, doc) {
    Some(view) => (view, @text.document_text(doc.text()))
    None => {
      let key = doc.store_path()
      let kept = match self.standalone_views.get(key) {
        Some(entries) => entries
        None => {
          let entries : Array[KeptStandaloneView] = []
          self.standalone_views[key] = entries
          entries
        }
      }
      for entry in kept {
        if entry.doc == doc {
          return (entry.view, entry.text)
        }
      }
      let (view, text) = standalone_view_and_text(doc, self.dialects[:])
      if kept.length() >= kept_models_per_document {
        ignore(kept.remove(0))
      }
      kept.push({ doc, view, text, })
      (view, text)
    }
  }
}

///|
/// The model of `view` and `text`: the result of `SpecModel::of_view` with the
/// dialects of `self`.
fn SpecModels::of_view(
  self : SpecModels,
  view : @view.ResourceView,
  text : @text.DocumentText,
  capability? : CapabilityPath,
) -> SpecModel {
  let path = view.subject().workspace_path()
  let kept = match self.kept.get(path) {
    Some(models) => models
    None => {
      let models : Array[KeptModel] = []
      self.kept[path] = models
      models
    }
  }
  for entry in kept {
    if entry.capability == capability &&
      entry.view == view &&
      entry.text == text {
      return entry.model
    }
  }
  let model = SpecModel::of_view(
    view,
    text,
    capability?,
    dialects=self.dialects[:],
  )
  if kept.length() >= kept_models_per_document {
    ignore(kept.remove(0))
  }
  kept.push({ view, text, capability, model, })
  model
}
