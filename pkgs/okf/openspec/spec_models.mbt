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
/// The largest number of models that `SpecModels` keeps for one document. One
/// validation reads a document through its full view and through the view of
/// each rule layer, with a given capability and without one.
let kept_models_per_document : Int32 = 4

///|
/// The spec models that the rules of one rule set read.
///
/// Each rule reads the model of each spec document, and the projection of a
/// model reads each part of the document. One projection for each rule thus
/// makes validation slow. `SpecModels` keeps the model of a document and gives
/// it again when the view, the text and the capability are equal to those of
/// an earlier call. `SpecModel::of_view` is a pure function, so a kept model
/// is equal to a new projection.
priv struct SpecModels {
  dialects : Array[&@ears.Dialect]
  /// The kept models, by the workspace path of the document.
  kept : Map[@resource.WorkspacePath, Array[KeptModel]]
}

///|
/// An empty set of models for requirement texts that parse with `dialects`.
fn SpecModels::SpecModels(dialects : Array[&@ears.Dialect]) -> SpecModels {
  { dialects, kept: Map([]), }
}

///|
/// The dialects that the models parse requirement texts with.
fn SpecModels::dialects(self : SpecModels) -> ArrayView[&@ears.Dialect] {
  self.dialects[:]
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
