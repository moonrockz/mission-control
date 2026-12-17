///|
/// Only a review of the corresponding kind can authorize a confirmation.
#derive(Eq, Debug)
pub(all) enum AssociationPage {
  ChooseLinks
  CreateDocument
  ReviewFiles(@app.ReviewedCreation)
  ReviewLinks(@app.AssociationReview)
  SavedLinks
}

///|
/// A selection consists only of direct links. The report supplies all paths.
#derive(Eq, Debug)
pub struct AssociationDraft {
  page : AssociationPage
  kind : @app.ProductResourceKind
  links : ReadOnlyArray[@app.SetupProduct]
  members : ReadOnlyArray[@app.ProductRef]
  parent : @app.ProductRef?
  written : ReadOnlyArray[String]
}

///|
/// Events from the association editor and its two separate reviews.
#derive(Eq, Debug)
pub(all) enum AssociationEvent {
  Filter(@app.ProductResourceKind)
  Toggle(@app.SetupProduct)
  EditLinks
  StartCreation
  Member(@app.ProductRef)
  Parent(@app.ProductRef?)
  Preview
  Revise
  WriteFiles
  ReviewSelection
  SaveLinks
  Refresh
  Discard
}

///|
fn AssociationDraft::initial() -> AssociationDraft {
  {
    page: ChooseLinks,
    kind: Suite,
    links: [],
    members: [],
    parent: None,
    written: [],
  }
}

///|
fn AssociationDraft::saved(report : @app.SetupReport) -> AssociationDraft {
  let mut draft = AssociationDraft::initial()
  for link in report.links() {
    draft = draft.with_item(link.product)
  }
  if draft.links.is_empty() {
    draft
  } else {
    { ..draft, page: SavedLinks, }
  }
}

///|
/// Use source identity even after a Studio rename.
pub fn AssociationDraft::contains(
  self : AssociationDraft,
  item : @app.SetupProduct,
) -> Bool {
  self.links.iter().any(p => p.same_product(item))
}

///|
fn AssociationDraft::with_item(
  self : AssociationDraft,
  item : @app.SetupProduct,
) -> AssociationDraft {
  if self.contains(item) {
    return self
  }
  { ..self, links: ReadOnlyArray::from_array([..self.links, item]), }
}

///|
fn AssociationDraft::unreviewed(self : AssociationDraft) -> AssociationDraft {
  match self.page {
    ReviewFiles(_) => { ..self, page: CreateDocument, }
    ReviewLinks(_) => { ..self, page: ChooseLinks, }
    _ => self
  }
}

///|
/// Suggest a Studio path until the user types an explicit one.
pub fn SetupDraft::document_path(self : SetupDraft) -> String {
  if !self.document.is_empty() {
    return self.document
  }
  @app.default_product_document_path(
    kind=self.association.kind,
    title=self.product,
    dedicated_bundle=false,
    parent_doc_path=self.association.parent.map(p => p.document_path),
  )
}

///|
fn SetupDraft::creation(self : SetupDraft) -> @app.SetupCreation {
  let draft = @app.setup_product_draft(
    self.product.trim().to_owned(),
    optional_setup_text(self.description),
    self.bundle,
    self.document_path(),
    optional_setup_text(self.version),
  )
  {
    component: None,
    draft: {
      ..draft,
      kind: self.association.kind,
      member_products: self.association.members,
      parent_product: self.association.parent,
    },
  }
}

///|
fn Model::association_event(
  self : Model,
  event : AssociationEvent,
) -> (Model, Array[Effect]) {
  let s = self.setup
  guard s.screen is Some(Catalog) &&
    s.report is Some(report) &&
    report.project is Some(_) else {
    return (self, [])
  }
  let d = s.draft
  let a = d.association
  let mut next = d
  let mut focus = false
  let mut remember = true
  match (a.page, event) {
    (ChooseLinks, Filter(kind)) => {
      next = { ..d, association: { ..a, kind, }, search: "", }
      remember = false
    }
    (ChooseLinks, Toggle(item)) => {
      let association = if a.contains(item) {
        { ..a, links: a.links.filter(p => !p.same_product(item)), }
      } else {
        guard report.associations.nodes.iter().any(n => n.item == item) else {
          return (self, [])
        }
        a.with_item(item)
      }
      next = { ..d, association, }
    }
    (ChooseLinks, StartCreation) if report.associations.writable => {
      next = {
        ..d,
        product: d.search,
        description: "",
        version: "",
        document: "",
        bundle: "kb",
        association: { ..a, page: CreateDocument, parent: None, members: [], },
      }
      focus = true
    }
    (CreateDocument, Member(child)) if a.kind is Suite => {
      let members = if a.members.contains(child) {
        a.members.filter(m => m != child)
      } else {
        ReadOnlyArray::from_array([..a.members, child])
      }
      next = { ..d, association: { ..a, members, }, }
    }
    (CreateDocument, Parent(parent)) if a.kind is Component => {
      let bundle = if d.bundle ==
        a.parent.map(p => p.bundle_label).unwrap_or("kb") {
        parent.map(p => p.bundle_label).unwrap_or("kb")
      } else {
        d.bundle
      }
      next = { ..d, bundle, association: { ..a, parent, }, }
    }
    (CreateDocument, Preview) if report.associations.writable => {
      guard !d.product.trim().is_empty() &&
        !(a.kind is Suite && a.members.is_empty()) &&
        !(a.kind is Component && a.parent is None) else {
        return (self, [])
      }
      return self.request_setup(PreviewCreation(d.creation()), Some(Catalog))
    }
    (ReviewFiles(_), Revise) => {
      next = { ..d, association: { ..a, page: CreateDocument, }, }
      focus = true
    }
    (ReviewFiles(review), WriteFiles) if s.problem is None &&
      review.preview is Available(..) &&
      d.creation().draft == review.draft =>
      return self.request_setup(CreateFiles(review), Some(Catalog))
    (ReviewLinks(_) | SavedLinks | CreateDocument, EditLinks) => {
      next = { ..d, association: { ..a, page: ChooseLinks, }, }
      focus = true
      remember = !(a.page is SavedLinks)
    }
    (ChooseLinks, ReviewSelection) if !a.links.is_empty() ||
      !report.links().is_empty() => {
      guard report.review_links(a.links) is Some(review) else {
        return (self, [])
      }
      next = { ..d, association: { ..a, page: ReviewLinks(review), }, }
      focus = true
    }
    (ReviewLinks(review), SaveLinks) if s.problem is None =>
      return self.request_setup(ConfirmLinks(review), Some(Catalog))
    (_, Refresh) => return self.request_setup(Status, Some(Catalog))
    (_, Discard) =>
      return { ..self, setup: s.forget_step(Catalog), }.setup_event(
        Go(ReviewSetup),
      )
    _ => return (self, [])
  }
  let setup = { ..s, draft: next, problem: None, }
  (
    { ..self, setup: if remember { setup.remember_step() } else { setup }, },
    if focus {
      [Focus(LiveItemTrigger("mc-setup-heading"))]
    } else {
      []
    },
  )
}

///|
/// Match only the reviewed source, even when two documents have the same name.
fn SetupDraft::after_creation(
  self : SetupDraft,
  report : @app.SetupReport,
  review : @app.ReviewedCreation,
) -> SetupDraft {
  guard review.preview
    is Available(target_bundle~, target_path~, additional_files~, ..) else {
    return self
  }
  let source : @app.CatalogSource = {
    target: review.target,
    bundle: target_bundle,
    document: target_path,
  }
  let a = self.association
  let selected = match
    report.catalog.iter().find_first(p => p.source == Some(source)) {
    Some(item) => a.with_item(item)
    None => a
  }
  {
    ..self,
    search: "",
    association: {
      ..selected,
      page: ChooseLinks,
      written: ReadOnlyArray::from_array(
        [..a.written, ..additional_files, target_bundle + target_path],
      ),
    },
  }
}

///|
fn AssociationDraft::refreshed(
  self : AssociationDraft,
  report : @app.SetupReport,
) -> AssociationDraft {
  { ..self.unreviewed(), links: report.refresh_selection(self.links), }
}
