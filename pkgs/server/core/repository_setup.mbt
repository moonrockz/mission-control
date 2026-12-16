///|
/// A portable single directory name for a local repository.
#derive(Eq, Debug)
pub struct RepositoryName {
  value : String
}

///|
/// The name does not identify one safe child on every supported platform.
#derive(Eq, Debug)
pub suberror RepositoryNameError {
  InvalidRepositoryName(String)
}

///|
/// Accept a simple name, including on hosts where a Windows device name
/// would otherwise appear to be a valid directory.
pub fn RepositoryName::RepositoryName(
  raw : String,
) -> RepositoryName raise RepositoryNameError {
  guard raw.length() > 0 &&
    raw.length() <= 64 &&
    raw
    .to_array()
    .iter()
    .all(c => {
      match c {
        'a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.' => true
        _ => false
      }
    }) &&
    !raw.has_prefix(".") &&
    !raw.has_prefix("-") else {
    raise InvalidRepositoryName(raw)
  }
  ignore(AuthoringRelPath(raw, Windows)) catch {
    _ => raise InvalidRepositoryName(raw)
  }
  { value: raw, }
}

///|
/// The directory immediately under the selected local repository area.
pub fn RepositoryName::under(
  self : RepositoryName,
  parent : FolderPath,
) -> FolderPath {
  parent.child(self.value)
}

///|
/// The private directory that holds the demo checkouts of this instance.
pub fn InstanceFolder::demos(self : InstanceFolder) -> FolderPath {
  self.folder.child("demos")
}

///|
/// New starters have their own location outside the resettable demos.
pub fn InstanceFolder::starters(self : InstanceFolder) -> FolderPath {
  self.folder.child("repositories")
}
