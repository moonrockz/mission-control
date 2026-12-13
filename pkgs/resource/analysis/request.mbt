///|
fn Source::identity(self : Source) -> Json {
  {
    "side": self.side.name(),
    "repo": self.repo,
    "revision": self.revision,
    "id": self.id.to_text(),
    "path": self.path.to_text(),
    "fingerprint": self.fingerprint.as_str(),
    "language": self.language,
    "package_name": self.package_name,
    "targets": self.targets,
  }
}

///|
/// The scope token correlates responses. Permission uses a separate SHA-256
/// pin over the original stream. The token is not an authorization decision.
fn Collection::scope(self : Collection) -> String {
  let identities = self.sources.iter().map(file => file.identity()).to_array()
  @text.fingerprint(@text.document_text(Json::array(identities).stringify())).as_str()
}

///|
/// The only bytes supplied to a provider. Indices are local to this request.
pub fn Collection::request(self : Collection) -> Bytes {
  let files : Array[Json] = []
  for index, source in self.sources {
    files.push({
      "index": index,
      "source": source.identity(),
      "text": source.document.as_str(),
    })
  }
  let request : Json = {
    "format": 1,
    "scope": self.scope(),
    "provider": nullable(self.provider),
    "files": files,
  }
  @utf8.encode(request.stringify())
}

///|
/// Encode a missing observation as JSON null. The default Option codec
/// would wrap each present scalar in an array.
fn[T : ToJson] nullable(value : T?) -> Json {
  match value {
    Some(item) => ToJson::to_json(item)
    None => Json::null()
  }
}
