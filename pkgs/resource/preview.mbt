///|
/// The local files used by a reviewed rendering. All fingerprints here except
/// revision identify the original bytes. Revision identifies the normalized
/// text of the referring packet document.
#derive(Eq, Compare, Hash, Debug)
pub struct PreviewRevision {
  item : @rdf.Iri
  document : WorkspacePath
  revision : @text.Fingerprint
  page : WorkspacePath
  digest : @text.ByteFingerprint
  snapshot : @text.ByteFingerprint
  dependencies : ReadOnlyArray[(WorkspacePath, @text.ByteFingerprint)]
}

///|
/// Build the durable target without any live workspace or browser objects.
pub fn PreviewRevision::PreviewRevision(
  item~ : String,
  document~ : WorkspacePath,
  revision~ : @text.Fingerprint,
  page~ : WorkspacePath,
  digest~ : @text.ByteFingerprint,
  snapshot~ : @text.ByteFingerprint,
  dependencies~ : ReadOnlyArray[(WorkspacePath, @text.ByteFingerprint)],
) -> PreviewRevision raise @rdf.IriError {
  {
    item: @rdf.Iri(item),
    document,
    revision,
    page,
    digest,
    snapshot,
    dependencies,
  }
}

///|
/// Return the identifier of the intent that owns the review.
pub fn PreviewRevision::item_id(self : PreviewRevision) -> String {
  self.item.as_str()
}

///|
fn PreviewRevision::json(self : PreviewRevision) -> Json {
  Json::object({
    "item": Json::string(self.item_id()),
    "document": Json::string(self.document.to_text()),
    "revision": Json::string(self.revision.as_str()),
    "page": Json::string(self.page.to_text()),
    "digest": Json::string(self.digest.as_str()),
    "snapshot": Json::string(self.snapshot.as_str()),
    "dependencies": Json::array(
      self.dependencies
      .iter()
      .map(pair => {
        Json::object({
          "path": Json::string(pair.0.to_text()),
          "digest": Json::string(pair.1.as_str()),
        })
      })
      .collect(),
    ),
  })
}

///|
fn decode_preview(
  fields : Map[String, Json],
) -> PreviewRevision raise DecodeFault {
  guard field(fields, "dependencies") is Array(files) else {
    raise rule_broken("preview dependencies must be a list")
  }
  let dependencies = []
  for file in files {
    guard file is Object(entry) else {
      raise rule_broken("expected a preview dependency")
    }
    dependencies.push(
      (
        parsed("path", () => WorkspacePath(string_field(entry, "path"))),
        parsed("digest", () => {
          @text.ByteFingerprint(string_field(entry, "digest"))
        }),
      ),
    )
  }
  parsed("preview", () => {
    PreviewRevision(
      item=string_field(fields, "item"),
      document=WorkspacePath(string_field(fields, "document")),
      revision=@text.Fingerprint(string_field(fields, "revision")),
      page=WorkspacePath(string_field(fields, "page")),
      digest=@text.ByteFingerprint(string_field(fields, "digest")),
      snapshot=@text.ByteFingerprint(string_field(fields, "snapshot")),
      dependencies=ReadOnlyArray::from_array(dependencies),
    )
  })
}
