// State and pure transitions for the `Products` strip view (design UI-2).
//
// Products and standalone components are keyed by stable `(bundle_label,
// document_path)` so selection survives bundle order changes across refreshes.

///|
/// Loading state of `list_products` for one workspace.
#derive(Eq, Debug)
pub(all) enum ProductsLoad {
  Idle
  Loading
  Ready(@app.WorkspaceProducts)
  Failed(String)
}

///|
pub extend ProductsLoad with Eq::{equal, not_equal}

///|
pub extend ProductsLoad with @debug.Debug::{to_repr}

///|
/// Active selection in the `Products` strip view.
#derive(Eq, Debug)
pub(all) enum ProductsSelection {
  /// Workspace-wide Landscape Graph showing suites, products, components, and connections.
  LandscapeGraph
  /// One declared product or product suite, keyed by stable `(bundle_label, document_path)`.
  SelectedProduct(String, String)
  /// One standalone component (no parent product), keyed by stable `(bundle_label, document_path)`.
  SelectedStandaloneComponent(String, String)
}

///|
pub extend ProductsSelection with Eq::{equal, not_equal}

///|
pub extend ProductsSelection with @debug.Debug::{to_repr}

///|
/// Active detail tab for a selected product, suite, or standalone component.
#derive(Eq, Debug)
pub(all) enum ProductDetailTab {
  Overview
  Graph
}

///|
pub extend ProductDetailTab with Eq::{equal, not_equal}

///|
pub extend ProductDetailTab with @debug.Debug::{to_repr}

///|
/// Returns the user-facing label of a product detail tab.
pub fn ProductDetailTab::label(self : ProductDetailTab) -> String {
  match self {
    Overview => "Overview"
    Graph => "Graph"
  }
}

///|
/// Returns the products load state for one workspace ID.
pub fn Model::products_load(
  self : Model,
  workspace_id : @app.WorkspaceId,
) -> ProductsLoad {
  match self.products.iter().find_first(pair => pair.0 == workspace_id) {
    Some(pair) => pair.1
    None => Idle
  }
}

///|
/// Returns the products load state for the active workspace, or `Idle` when no
/// workspace is active.
pub fn Model::active_products_load(self : Model) -> ProductsLoad {
  match self.active_workspace_id() {
    Some(ws_id) => self.products_load(ws_id)
    None => Idle
  }
}

///|
/// Returns the available `ProductsReport` for the active workspace, if loaded.
pub fn Model::active_products_report(self : Model) -> @app.ProductsReport? {
  match self.active_products_load() {
    Ready(Available(report)) => Some(report)
    _ => None
  }
}

///|
/// Stores the products load state for one workspace ID.
fn Model::with_products_load(
  self : Model,
  workspace_id : @app.WorkspaceId,
  load : ProductsLoad,
) -> Model {
  let next = self.products
    .iter()
    .filter(pair => pair.0 != workspace_id)
    .collect()
  next.push((workspace_id, load))
  { ..self, products: ReadOnlyArray::from_array(next), }
}

///|
/// Ensures `list_products` is requested for `(project_id, workspace_id)` when
/// connected and either not yet loaded or `force` is `true`.
fn Model::ensure_products(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceProducts({ project: project_id, workspace: workspace_id, }),
  )
  match self.products_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_products_load(workspace_id, Loading), [call])
  }
}

///|
/// Reconciles `products_selection` against a freshly loaded `ProductsReport`,
/// keeping a product or standalone component selected whenever its stable
/// `(bundle_label, document_path)` key still exists (regardless of bundle order).
fn Model::reconcile_products_selection(
  self : Model,
  report : @app.ProductsReport,
) -> ProductsSelection {
  match self.products_selection {
    LandscapeGraph => LandscapeGraph
    SelectedProduct(bundle_label, document_path) =>
      if report.products
        .iter()
        .any(p => {
          p.bundle_label == bundle_label && p.document_path == document_path
        }) {
        SelectedProduct(bundle_label, document_path)
      } else {
        LandscapeGraph
      }
    SelectedStandaloneComponent(bundle_label, document_path) =>
      if report.standalone_components
        .iter()
        .any(c => {
          c.bundle_label == bundle_label && c.document_path == document_path
        }) {
        SelectedStandaloneComponent(bundle_label, document_path)
      } else {
        LandscapeGraph
      }
  }
}

///|
/// Returns the currently selected declared product or suite, if any.
pub fn Model::selected_product(self : Model) -> @app.DeclaredProduct? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    SelectedProduct(bundle_label, document_path) =>
      report.products
      .iter()
      .find_first(p => {
        p.bundle_label == bundle_label && p.document_path == document_path
      })
    _ => None
  }
}

///|
/// Returns the currently selected standalone component, if any.
pub fn Model::selected_standalone_component(
  self : Model,
) -> @app.DeclaredComponent? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    SelectedStandaloneComponent(bundle_label, document_path) =>
      report.standalone_components
      .iter()
      .find_first(c => {
        c.bundle_label == bundle_label && c.document_path == document_path
      })
    _ => None
  }
}
