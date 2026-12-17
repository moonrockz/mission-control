///|
/// Keep the Studio projection and the current setup catalog in agreement.
pub struct StudioAssociations {
  nodes : ReadOnlyArray[@app.AssociationNode]
  overviews : ReadOnlyArray[@app.ProductOverview]
}

///|
/// Studio has already resolved the nearest built-in type, active documents,
/// both directions of Suite membership, and the single owner of a Component.
pub fn studio_associations(
  target : @app.WorkspaceRef,
  report : @app.ProductsReport,
) -> StudioAssociations {
  let nodes : Array[@app.AssociationNode] = []
  let overviews : Array[@app.ProductOverview] = []
  let issues : Map[(String, String), Array[String]] = Map([])
  for f in report.findings {
    if f.rule is ("product-invalid-suite" | "component-missing-product") {
      let key = (f.bundle_label, f.document_path)
      let messages = issues.get(key).unwrap_or([])
      messages.push(f.message)
      issues[key] = messages
    }
  }
  fn item(
    name : String,
    bundle : String,
    document : String,
  ) -> @app.SetupProduct {
    { name, source: Some({ target, bundle, document, }), }
  }
  fn add(
    product : @app.SetupProduct,
    kind : @app.ProductResourceKind,
    targets : ReadOnlyArray[@app.SetupProduct],
    access : @app.SourceAccess,
    fingerprint : String?,
    declared : @app.DeclaredType?,
    description : String,
    owner : String?,
    components : ReadOnlyArray[String],
    repositories : ReadOnlyArray[String],
  ) -> Unit {
    guard product.source is Some(source) else { return }
    let inputs = ToJson::to_json((access, fingerprint, declared))
    nodes.push({
      item: product,
      kind,
      targets,
      problems: ReadOnlyArray::from_array(
        issues.get((source.bundle, source.document)).unwrap_or([]),
      ),
      revision: @runs.sha256_hex(@utf8.encode(inputs.stringify())),
    })
    overviews.push({
      source,
      description,
      owner,
      components,
      github_repositories: @app.github_catalog_repositories(repositories),
    })
  }
  fn component(
    c : @app.DeclaredComponent,
    parents : ReadOnlyArray[@app.SetupProduct],
  ) -> Unit {
    add(
      item(c.title, c.bundle_label, c.document_path),
      Component,
      parents,
      c.access,
      c.document_fingerprint,
      c.declared_type,
      c.description,
      c.owner,
      [],
      c.repositories,
    )
  }
  for p in report.products {
    let parent = item(p.title, p.bundle_label, p.document_path)
    let kind : @app.ProductResourceKind = if p.kind is Suite {
      Suite
    } else {
      Product
    }
    let members = p.member_products.map(m => {
      item(m.title, m.bundle_label, m.document_path)
    })
    add(
      parent,
      kind,
      members,
      p.access,
      p.document_fingerprint,
      p.declared_type,
      p.description,
      p.owner,
      p.components.map(c => c.title),
      p.repositories,
    )
    for c in p.components {
      component(c, [parent])
    }
  }
  for c in report.standalone_components {
    component(c, [])
  }
  {
    nodes: ReadOnlyArray::from_array(nodes),
    overviews: ReadOnlyArray::from_array(overviews),
  }
}

///|
/// Hide denied source identities, including titles and legacy Component labels,
/// in both the direct links and the directory. The opaque key lets a person
/// keep or remove one unavailable link without learning the original path.
pub fn visible_setup(
  data : @app.SetupData,
  hidden : Map[@app.CatalogSource, @app.CatalogSource],
) -> @app.SetupData {
  fn visible(p : @app.SetupProduct) -> @app.SetupProduct {
    if p.source is Some(source) && hidden.get(source) is Some(mask) {
      { name: "Unavailable source", source: Some(mask), }
    } else {
      p
    }
  }
  {
    ..data,
    products: data.products.map(link => {
      let product = visible(link.product)
      if product == link.product {
        link
      } else {
        { ..link, product, component: None, }
      }
    }),
    records: data.records.map(record => {
      match record.relation {
        Some(Owns(p)) => { ..record, relation: Some(Owns(visible(p))), }
        _ => record
      }
    }),
  }
}

///|
/// Compare the directory snapshot as it was shown. Never persist a mask
/// or change the ownership of an inaccessible source.
pub fn apply_visible_setup(
  data : @app.SetupData,
  action : @app.SetupAction,
  hidden : Map[@app.CatalogSource, @app.CatalogSource],
) -> @app.SetupData raise SetupError {
  if hidden.is_empty() {
    return apply_setup(data, action)
  }
  fn check_owner(link : @app.PartyLink) -> Unit raise SetupError {
    if link.relation is Some(Owns({ source: Some(source), .. })) &&
      (hidden.contains(source) || hidden.values().any(mask => mask == source)) {
      raise InvalidSetup(
        "Restore access to this source before changing its ownership.",
      )
    }
  }
  match action {
    Directory(edit) => {
      guard same_directory(visible_setup(data, hidden).records, edit.before) else {
        raise InvalidSetup(
          "The directory changed. Reopen it and review your changes.",
        )
      }
      for link in edit.add {
        check_owner(link)
      }
      for link in edit.remove {
        check_owner(link)
      }
      apply_setup(data, Directory({ ..edit, before: data.records, }))
    }
    Record(link) => {
      check_owner(link)
      apply_setup(data, action)
    }
    _ => apply_setup(data, action)
  }
}

///|
/// Replace only this Project's direct edges. Keep independent records when
/// a legacy Product, Component label or ownership outlives its Project link.
pub fn confirm_associations(
  data : @app.SetupData,
  visible : @app.SetupData,
  target : @app.WorkspaceRef,
  catalog : @app.AssociationCatalog,
  review : @app.AssociationReview,
) -> @app.SetupData raise SetupError {
  let id = Some(target.project)
  guard review.target == target &&
    review.catalog == catalog &&
    review.before == visible.products.filter(l => l.project == id) &&
    visible.products.length() == data.products.length() else {
    raise InvalidSetup(
      "The Project, links or catalog changed. Review the links again.",
    )
  }
  let keep : Array[@app.ProductLink] = []
  let retained : Array[@app.SetupProduct] = []
  for i, link in data.products {
    let shown = visible.products[i].product
    if link.project != id {
      keep.push(link)
    } else if review.selected.iter().any(p => p == shown) {
      keep.push(link)
      retained.push(shown)
    } else if link.product.source is None ||
      link.component is Some(_) ||
      data.records
      .iter()
      .any(r => r.relation is Some(Owns(p)) && p.same_product(link.product)) {
      let detached = { ..link, project: None, }
      if !keep.contains(detached) && !data.products.contains(detached) {
        keep.push(detached)
      }
    }
  }
  let mut result = { ..data, products: ReadOnlyArray::from_array(keep), }
  for selected in review.selected {
    if retained.contains(selected) {
      continue
    }
    guard catalog.node(selected) is Some(node) && node.item == selected else {
      raise InvalidSetup(
        "The selection is unavailable. Refresh the catalog and review the links.",
      )
    }
    result = apply_setup(
      result,
      Product({ product: node.item, component: None, project: id, }),
    )
  }
  parse_setup(result)
}

///|
/// Check the reviewed document references against their exact current sources.
pub fn check_creation_refs(
  catalog : @app.AssociationCatalog,
  target : @app.WorkspaceRef,
  draft : @app.CreateProductDraft,
) -> Unit raise SetupError {
  fn find(
    reference : @app.ProductRef,
  ) -> @app.ProductResourceKind raise SetupError {
    let selected : @app.SetupProduct = {
      name: reference.title,
      source: Some({
        target,
        bundle: reference.bundle_label,
        document: reference.document_path,
      }),
    }
    guard catalog.node(selected) is Some(n) && n.item == selected else {
      raise InvalidSetup(
        "The referenced document changed. Review the files again.",
      )
    }
    n.kind
  }
  if draft.kind is Component {
    guard draft.parent_product is Some(parent) &&
      find(parent) is (Product | Suite) else {
      raise InvalidSetup(
        "Choose an active Product or Product Suite for the Component.",
      )
    }
  } else if draft.parent_product is Some(_) {
    raise InvalidSetup("Only a Component can have a parent Product.")
  }
  for child in draft.member_products {
    guard draft.kind is Suite && find(child) is Product else {
      raise InvalidSetup("Choose active Products for the Product Suite.")
    }
  }
}
