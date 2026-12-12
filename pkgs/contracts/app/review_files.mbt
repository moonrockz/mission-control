///|
/// Read the local files of one live packet document. The first request
/// omits the snapshot and returns a manifest. Pass that snapshot back for
/// the bytes of that exact set of files.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReadReviewFiles {
  workspace : WorkspaceRef
  document : String
  revision : String
  snapshot : String?
}

///|
/// Metadata and optional base64 content of one file in a review snapshot.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReviewFile {
  path : String
  media_type : String
  fingerprint : String
  content : String?
}

///|
/// A link relative to its referring file. Multiple links may use one file.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ReviewLink {
  from_path : String
  destination : String
  description : String
  target : String?
  problem : String?
}

///|
/// The files and links selected by the server for one review document.
#derive(Eq, Debug, ToJson)
pub(all) struct ReviewFiles {
  document : String
  revision : String
  snapshot : String
  files : ReadOnlyArray[ReviewFile]
  links : ReadOnlyArray[ReviewLink]
}

///|
pub impl @json.FromJson for ReviewFiles with fn from_json(json, path) {
  {
    document: required_field(json, path, "document"),
    revision: required_field(json, path, "revision"),
    snapshot: required_field(json, path, "snapshot"),
    files: ReadOnlyArray::from_array(required_field(json, path, "files")),
    links: ReadOnlyArray::from_array(required_field(json, path, "links")),
  }
}

///|
/// A selection in the original HTML source, counted in Unicode code points.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PreviewSelection {
  start : Int32
  end : Int32
  exact : String
}

///|
/// The client identifies an already reviewed snapshot. Only the server
/// determines the intent, page digest and dependent files to persist.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PreviewTarget {
  document : String
  revision : String
  snapshot : String
  page : String
  selection : PreviewSelection?
}

///|
/// The workspace path and digest of a file used by the reviewed page.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct PreviewDependency {
  path : String
  digest : String
}

///|
/// The immutable context of a preview thread. The optional text range stays
/// in the ordinary range field of the thread.
#derive(Eq, Debug, ToJson)
pub(all) struct WirePreview {
  item : String
  document : String
  revision : String
  snapshot : String
  page : String
  digest : String
  dependencies : ReadOnlyArray[PreviewDependency]
}

///|
pub impl @json.FromJson for WirePreview with fn from_json(json, path) {
  {
    item: required_field(json, path, "item"),
    document: required_field(json, path, "document"),
    revision: required_field(json, path, "revision"),
    snapshot: required_field(json, path, "snapshot"),
    page: required_field(json, path, "page"),
    digest: required_field(json, path, "digest"),
    dependencies: ReadOnlyArray::from_array(
      required_field(json, path, "dependencies"),
    ),
  }
}
