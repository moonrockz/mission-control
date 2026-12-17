///|
/// Studio references cannot silently cross checkouts.
async fn SetupSession::studio_relations(
  self : SetupSession,
  kind : @app.ProductResourceKind,
) -> (@app.ProductRef?, ReadOnlyArray[@app.ProductRef])? raise LaunchFailure {
  if kind is Product {
    return Some((None, []))
  }
  let choices : Array[@app.ProductRef] = []
  let labels = []
  for node in self.report.associations.nodes {
    guard node.item.source is Some(source) &&
      Some(source.target.project) == self.report.project.map(p => p.id) &&
      Some(source.target.workspace) == self.report.workspace.map(ws => ws.id) &&
      (node.kind is Product || (kind is Component && node.kind is Suite)) else {
      continue
    }
    choices.push({
      title: node.item.name,
      bundle_label: source.bundle,
      document_path: source.document,
    })
    labels.push(source_label(self.report, node.item))
  }
  guard !choices.is_empty() else {
    (self.host.write)(Stdout("Create a Product in this checkout first."))
    return None
  }
  if kind is Component {
    guard self.choose(
        "Choose the owning Product or Product Suite",
        labels,
        enter="cancel",
      )
      is Some(i) else {
      return None
    }
    return Some((Some(choices[i]), []))
  }
  let mut members : ReadOnlyArray[@app.ProductRef] = []
  while !self.ended {
    let rows = ["Use selected members"]
    for i, candidate in choices {
      rows.push(
        (if members.contains(candidate) { "[x] " } else { "[ ] " }) + labels[i],
      )
    }
    guard self.choose("Toggle member Products", rows, enter="cancel")
      is Some(index) else {
      return None
    }
    if index == 0 {
      if !members.is_empty() {
        return Some((None, members))
      }
      (self.host.write)(Stdout("Select at least one member Product."))
      continue
    }
    let chosen = choices[index - 1]
    members = if members.contains(chosen) {
      members.filter(p => p != chosen)
    } else {
      ReadOnlyArray::from_array([..members, chosen])
    }
  }
  None
}

///|
async fn SetupSession::create_source(
  self : SetupSession,
  kind : @app.ProductResourceKind,
  title : String,
  component : String?,
) -> @app.SetupProduct? raise LaunchFailure {
  guard self.report.associations.writable else {
    (self.host.write)(
      Stdout(
        "Checkout write permission is required to create Studio documents. You can still link a readable source.",
      ),
    )
    return None
  }
  guard self.studio_relations(kind) is Some((parent_product, member_products)) else {
    return None
  }
  let default_bundle = parent_product.map(p => p.bundle_label).unwrap_or("kb")
  let bundle = setup_optional(
    self.ask("Bundle directory (default " + default_bundle + ")"),
  ).unwrap_or(default_bundle)
  let path = @app.default_product_document_path(
    kind~,
    title~,
    dedicated_bundle=false,
    parent_doc_path=parent_product.map(p => p.document_path),
  )
  let document = setup_optional(
    self.ask("Document path (default " + path + ")"),
  ).unwrap_or(path)
  let description = setup_optional(self.ask("Description (optional)"))
  let version = setup_optional(self.ask("Version (optional)"))
  if self.ended {
    return None
  }
  let mut draft = {
    ..@app.setup_product_draft(title, description, bundle, document, version),
    kind,
    member_products,
    parent_product,
  }
  while !self.ended {
    try {
      match self.review_source(draft, component) {
        EditSource => ()
        CreatedSource(item) => return Some(item)
        CancelSource => return None
      }
    } catch {
      Refused(reason) => {
        (self.host.write)(Stdout(reason))
        guard self.choose(
            "Your Studio draft is still open. Check for saved files before retrying.",
            ["Edit draft", "Refresh and preview again"],
            enter="return to links",
          )
          is Some(i) else {
          return None
        }
        self.save(Status)
        if i == 1 {
          continue
        }
      }
      err => raise err
    }
    let field = async fn(label : String, value : String) raise LaunchFailure {
      setup_optional(self.ask(label + " (Enter to keep “" + value + "”)")).unwrap_or(
        value,
      )
    }
    draft = {
      ..draft,
      title: field("Name", draft.title),
      bundle_dir: field("Bundle directory", draft.bundle_dir),
      document_path: field("Document path", draft.document_path),
      description: setup_optional(
        field("Description", draft.description.unwrap_or("")),
      ),
      version: setup_optional(field("Version", draft.version.unwrap_or(""))),
    }
    if !(kind is Product) &&
      self.ask("Change members or owner? [y/N]").to_lower() == "y" &&
      self.studio_relations(kind) is Some((parent_product, member_products)) {
      draft = { ..draft, parent_product, member_products, }
    }
  }
  None
}

///|
priv enum FileDecision {
  EditSource
  CreatedSource(@app.SetupProduct)
  CancelSource
}

///|
async fn SetupSession::review_source(
  self : SetupSession,
  draft : @app.CreateProductDraft,
  component : String?,
) -> FileDecision raise LaunchFailure {
  self.save(PreviewCreation({ component, draft, }))
  guard self.report.creation is Some(review) &&
    review.draft == draft &&
    review.component == component &&
    review.preview
    is Available(
      markdown~,
      target_bundle~,
      target_path~,
      additional_files~,
      findings~,
    ) else {
    raise Refused("Review the files and destination in Studio.")
  }
  if review.index_text is Some(text) && additional_files.get(0) is Some(file) {
    (self.host.write)(Stdout(file + "\n" + text))
  }
  (self.host.write)(Stdout(target_bundle + target_path + "\n" + markdown))
  if review.document is Some(child) {
    (self.host.write)(
      Stdout(target_bundle + child.path + "\n" + child.markdown),
    )
  }
  for finding in findings {
    (self.host.write)(Stdout(finding.message))
  }
  match
    self
    .ask(
      "Create the reviewed files only? Project links stay unchanged. [y/N, E to edit]",
    )
    .to_lower() {
    "y" => ()
    "e" => return EditSource
    _ => return CancelSource
  }
  self.save(CreateFiles(review))
  (self.host.write)(
    Stdout(
      "Saved Studio files · " +
      [target_bundle + target_path, ..additional_files].join(", ") +
      review.document.map(c => ", " + target_bundle + c.path).unwrap_or("") +
      "\nReview the Project links separately.",
    ),
  )
  let source : @app.CatalogSource = {
    target: review.target,
    bundle: target_bundle,
    document: target_path,
  }
  guard self.report.associations.nodes
    .iter()
    .find_first(n => n.item.source == Some(source) && n.kind == draft.kind)
    is Some(created) else {
    raise Refused(
      "The files were saved. Find the document in the catalog before linking.",
    )
  }
  CreatedSource(created.item)
}
