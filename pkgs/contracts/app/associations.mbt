///|
/// The built-in behavior of the exact Studio type.
pub fn ProductResourceKind::label(self : ProductResourceKind) -> String {
  match self {
    Product => "Product"
    Suite => "Product Suite"
    Component => "Component"
  }
}

///|
/// A readable Studio document or an independent instance Product.
/// Targets are members of a Suite or the single owner of a Component.
#derive(Eq, Debug, ToJson)
pub(all) struct AssociationNode {
  item : SetupProduct
  kind : ProductResourceKind
  targets : ReadOnlyArray[SetupProduct]
  problems : ReadOnlyArray[String]
  revision : String
}

///|
pub impl @json.FromJson for AssociationNode with fn from_json(json, path) {
  {
    item: required_field(json, path, "item"),
    kind: required_field(json, path, "kind"),
    targets: ReadOnlyArray::from_array(required_field(json, path, "targets")),
    problems: ReadOnlyArray::from_array(required_field(json, path, "problems")),
    revision: required_field(json, path, "revision"),
  }
}

///|
/// The live projection. Never store this value in Config DB.
#derive(Eq, Debug, ToJson)
pub(all) struct AssociationCatalog {
  nodes : ReadOnlyArray[AssociationNode]
  writable : Bool
  unavailable : ReadOnlyArray[CatalogSource]
}

///|
pub impl @json.FromJson for AssociationCatalog with fn from_json(json, path) {
  {
    nodes: ReadOnlyArray::from_array(required_field(json, path, "nodes")),
    writable: required_field(json, path, "writable"),
    unavailable: ReadOnlyArray::from_array(
      required_field(json, path, "unavailable"),
    ),
  }
}

///|
/// An empty catalog grants no access.
pub fn AssociationCatalog::empty() -> AssociationCatalog {
  { nodes: [], writable: false, unavailable: [], }
}

///|
/// Only an unambiguous source can identify a document.
pub fn AssociationCatalog::node(
  self : AssociationCatalog,
  item : SetupProduct,
) -> AssociationNode? {
  let mut result = None
  for node in self.nodes {
    if node.item.same_product(item) {
      if result is Some(_) {
        return None
      }
      result = Some(node)
    }
  }
  result
}

///|
/// A route from an explicit link to one leaf or one diagnostic.
#derive(Eq, Debug)
pub(all) struct AssociationPath {
  items : ReadOnlyArray[SetupProduct]
  problem : String?
}

///|
/// Include source labels so that equal titles stay distinct.
pub fn AssociationPath::label(self : AssociationPath) -> String {
  self.items.iter().map(i => i.label()).collect().join(" → ") +
  self.problem.map(p => " · " + p).unwrap_or("")
}

///|
/// A leaf counts once even when several direct links lead to it.
#derive(Eq, Debug)
pub(all) struct ProductResolution {
  products : ReadOnlyArray[SetupProduct]
  paths : ReadOnlyArray[AssociationPath]
}

///|
/// Walk a stack of paths, with a separate ancestry for each branch.
/// A cycle in one branch cannot hide a reachable sibling.
pub fn AssociationCatalog::resolve(
  self : AssociationCatalog,
  selected : ReadOnlyArray[SetupProduct],
) -> ProductResolution {
  let products : Array[SetupProduct] = []
  let paths : Array[AssociationPath] = []
  let pending : Array[(SetupProduct, ReadOnlyArray[SetupProduct])] = []
  let roots : Array[SetupProduct] = []
  for item in selected {
    if !roots.iter().any(r => r.same_product(item)) {
      roots.push(item)
    }
  }
  for item in roots.rev_iter() {
    pending.push((item, []))
  }
  while pending.pop() is Some((item, ancestors)) {
    let node = self.node(item)
    let items = ReadOnlyArray::from_array(
      [..ancestors, node.map(n => n.item).unwrap_or(item)],
    )
    let report = (message : String) => {
      paths.push({ items, problem: Some(message), })
    }
    if ancestors.iter().any(a => a.same_product(item)) {
      report("Cycle in Suite membership.")
      continue
    }
    guard node is Some(n) else {
      if item.source is Some(s) && self.unavailable.contains(s) {
        report("Source unavailable. Restore access or remove the link.")
      } else if self.nodes.iter().any(other => other.item.same_product(item)) {
        report("Ambiguous source. Check the Studio catalog.")
      } else {
        report("Missing or archived document. Review this link.")
      }
      continue
    }
    for message in n.problems {
      report(message)
    }
    match n.kind {
      Product => {
        if !products.iter().any(p => p.same_product(n.item)) {
          products.push(n.item)
        }
        paths.push({ items, problem: None, })
      }
      Component if n.targets.length() != 1 =>
        report("No single active Product or Product Suite owns this Component.")
      Suite if n.targets.is_empty() =>
        report("No active members in this Product Suite.")
      Component | Suite => {
        let seen : Array[SetupProduct] = []
        for target in n.targets.rev_iter() {
          if !seen.iter().any(t => t.same_product(target)) {
            pending.push((target, items))
            seen.push(target)
          }
        }
      }
    }
  }
  {
    products: ReadOnlyArray::from_array(products),
    paths: ReadOnlyArray::from_array(paths),
  }
}

///|
/// Resolve a draft without modifying its explicit choices.
pub fn SetupReport::resolve_products(
  self : SetupReport,
  selected : ReadOnlyArray[SetupProduct],
) -> ProductResolution {
  self.associations.resolve(selected)
}

///|
/// Optional steps and stored skip flags cannot complete Project setup.
pub fn SetupReport::project_complete(self : SetupReport) -> Bool {
  self.project is Some(_) &&
  !self.resolve_products(self.links().map(l => l.product)).products.is_empty()
}

///|
/// The review binds the exact checkout, previous choices, access, and graph.
#derive(Eq, Debug, ToJson)
pub(all) struct AssociationReview {
  target : WorkspaceRef
  before : ReadOnlyArray[ProductLink]
  selected : ReadOnlyArray[SetupProduct]
  catalog : AssociationCatalog
}

///|
pub impl @json.FromJson for AssociationReview with fn from_json(json, path) {
  {
    target: required_field(json, path, "target"),
    before: ReadOnlyArray::from_array(required_field(json, path, "before")),
    selected: ReadOnlyArray::from_array(required_field(json, path, "selected")),
    catalog: required_field(json, path, "catalog"),
  }
}

///|
/// Rebind a parked draft to the visible catalog. Never replay cached labels
/// when access changes. A masked saved link cannot be matched to its old
/// source, so retain it until the user explicitly removes it in this view.
pub fn SetupReport::refresh_selection(
  self : SetupReport,
  selected : ReadOnlyArray[SetupProduct],
) -> ReadOnlyArray[SetupProduct] {
  let saved = self.links()
  let fresh : Array[SetupProduct] = []
  let mut lost = false
  let mut lost_mask = false
  for item in selected {
    let current = match self.associations.node(item) {
      Some(node) => Some(node.item)
      None =>
        saved
        .iter()
        .find_first(l => l.product.same_product(item))
        .map(l => l.product)
    }
    if current is Some(visible) {
      if !fresh.iter().any(p => p.same_product(visible)) {
        fresh.push(visible)
      }
    } else {
      lost = true
      if item.masked_token() is Some(_) {
        lost_mask = true
      }
    }
  }
  if lost {
    for link in saved {
      // A restored source cannot be identified by its opaque mask. Keep
      // saved links for review instead of proposing an implicit removal.
      guard link.product.source is Some(source) else { continue }
      if (lost_mask || self.associations.unavailable.contains(source)) &&
        !fresh.iter().any(p => p.same_product(link.product)) {
        fresh.push(link.product)
      }
    }
  }
  ReadOnlyArray::from_array(fresh)
}

///|
/// An empty selection deliberately removes the last link.
pub fn SetupReport::review_links(
  self : SetupReport,
  selected : ReadOnlyArray[SetupProduct],
) -> AssociationReview? {
  guard self.project is Some(p) && self.workspace is Some(ws) else {
    return None
  }
  Some({
    target: { project: p.id, workspace: ws.id, },
    before: self.links(),
    selected: selected.map(item => {
      self.associations.node(item).map(n => n.item).unwrap_or(item)
    }),
    catalog: self.associations,
  })
}

///|
/// One Project and only the paths that pass through the inspected item.
#derive(Eq, Debug)
pub(all) struct LinkedProject {
  project : ProjectId
  paths : ReadOnlyArray[AssociationPath]
}

///|
/// Invert the forward paths. Keep unresolved direct links visible.
pub fn SetupReport::linked_projects(
  self : SetupReport,
  item : SetupProduct,
) -> Array[LinkedProject] {
  let result : Array[LinkedProject] = []
  let seen : Set[ProjectId] = Set([])
  for link in self.data.products {
    guard link.project is Some(project) && !seen.contains(project) else {
      continue
    }
    seen.insert(project)
    let direct = self.data.products
      .filter(l => l.project == Some(project))
      .map(l => l.product)
    let paths = self.resolve_products(direct).paths.filter(path => {
      path.items.iter().any(i => i.same_product(item))
    })
    if !paths.is_empty() {
      result.push({ project, paths, })
    }
  }
  result
}
