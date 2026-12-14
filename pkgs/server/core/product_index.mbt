///|
/// A legacy folder has no OKF index. An existing index must still match
/// its original text when the server commits the product.
pub(all) enum ProductIndexPlan {
  LegacyFolder
  NewIndex(AuthoringRelPath, String)
  ExistingIndex(AuthoringRelPath, original~ : String, replacement~ : String?)
}

///|
/// The target and the index for one normalized create request.
pub struct ProductCreationPlan {
  priv bundle_label : String
  document_path : @okf.BundlePath
  priv existing_bundle_idx : Int32?
  index : ProductIndexPlan
}

///|
/// The validated workspace-relative bundle label, or "." at the root.
pub fn ProductCreationPlan::target_bundle(self : ProductCreationPlan) -> String {
  self.bundle_label
}

///|
/// Returns the index text for setup review, including an existing entry
/// that makes an edit unnecessary.
pub fn ProductIndexPlan::review_text(self : ProductIndexPlan) -> String? {
  match self {
    LegacyFolder => None
    NewIndex(_, text) => Some(text)
    ExistingIndex(_, original~, replacement~) =>
      Some(replacement.unwrap_or(original))
  }
}

///|
/// Plans the root index from the same snapshot used for product validation.
/// Only parsed list entries count. A prose link can point at the same path.
pub fn plan_product_creation(
  loaded : LoadedWorkspaceProducts,
  draft : @app.CreateProductDraft,
) -> Result[ProductCreationPlan, (@app.ProductMutationRefusalCode, String)] {
  let (bundle_label, doc, existing_bundle_idx) = match
    resolve_create_bundle_target(loaded, draft) {
    ExistingOkfBundle(bundle_label~, document_path~, existing_bundle_idx~)
    | ExistingFolderBundle(bundle_label~, document_path~, existing_bundle_idx~) =>
      (bundle_label, document_path, Some(existing_bundle_idx))
    BootstrapNewBundle(bundle_label~, document_path~) =>
      (bundle_label, document_path, None)
    Refused(code~, message~) => return Err((code, message))
  }
  let document_path = @okf.BundlePath(doc) catch {
    _ => return Err((InvalidPath, "Invalid product path '\{doc}'."))
  }
  let path = match bundle_index_rel_path(bundle_label) {
    Ok(p) => p
    Err(msg) => return Err((InvalidPath, msg))
  }
  let description = match draft.description {
    Some(text) if !text.trim().is_empty() => Some(text.trim().to_owned())
    _ => None
  }
  let line = @okf.index_entry_markdown(
    draft.title.trim().to_owned(),
    @okf.BundlePath::root_index(),
    document_path,
    FileDirectory,
    description,
  )
  let index : ProductIndexPlan = match existing_bundle_idx {
    None => {
      let title = if bundle_label == "." {
        draft.title
      } else {
        match bundle_label.rev_find("/") {
          Some(at) => bundle_label[at + 1:].to_owned()
          None => bundle_label
        }
      }
      let header = @product.new_bundle_index_text(title) catch {
        err => return Err((InvalidPath, format_product_authoring_error(err)))
      }
      NewIndex(path, "\{header}\n\{line}\n")
    }
    Some(i) => {
      let entry = loaded.bundles[i]
      if entry.source.kind is Folder {
        LegacyFolder
      } else {
        guard entry.files.iter().find_first(f => f.0 == "/index.md")
          is Some((_, _, original)) &&
          index_okf_version(original) is Some(_) else {
          return Err(
            (
              BundleIndexMissingVersion,
              "Cannot read an OKF version from '\{path.as_str()}'.",
            ),
          )
        }
        let replacement = if entry.bundle
          .index_entries_for(document_path)
          .is_empty() {
          let newline = if original.contains("\r\n") { "\r\n" } else { "\n" }
          Some("\{original}\{newline}\{line}\{newline}")
        } else {
          None
        }
        ExistingIndex(path, original~, replacement~)
      }
    }
  }
  // An unclosed code fence can hide the appended line. Require the same
  // parsed target that OKF validation will use before allowing any write.
  match index {
    NewIndex(_, text) | ExistingIndex(_, replacement=Some(text), ..) => {
      // Discovery reads the root index with a smaller limit than the
      // knowledge loader. A larger write would hide the entire bundle.
      let limit = ReadLimit::standard().bytes()
      if @utf8.encode(text).length() > limit {
        return Err(
          (
            InvalidPath,
            "Adding the product would make '\{path.as_str()}' larger than the \{limit}-byte discovery limit.",
          ),
        )
      }
      let set = @okf.DocumentSet([
        {
          path: @okf.StoreDir::root().resolve(@okf.BundlePath::root_index()),
          content: Text(text),
        },
      ])
      guard @okf.load_bundle(set).index_entries_for(document_path).length() == 1 else {
        return Err(
          (
            InvalidPath,
            "Cannot add an entry to '\{path.as_str()}'. Check the index for an unclosed code fence.",
          ),
        )
      }
    }
    LegacyFolder | ExistingIndex(_, replacement=None, ..) => ()
  }
  Ok({ bundle_label, document_path, existing_bundle_idx, index, })
}
