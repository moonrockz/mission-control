///|
/// A location relative to the selection folder, or a public HTTPS address.
pub enum Location {
  Local(Path)
  Https(ArtifactUrl)
}

///|
/// The exact address approved by the consumer.
pub fn Location::text(self : Location) -> String {
  match self {
    Local(path) => path.text()
    Https(url) => url.text()
  }
}

///|
fn simple_char(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.')
}

///|
/// Accept a conservative subset of HTTPS artifact addresses. Never carry
/// query strings, credentials, fragments or curl glob expressions in a lock.
fn Location::Location(text : String) -> Location raise Problem {
  if !text.has_prefix("https://") {
    guard !text.contains(":") else {
      raise Invalid("expected HTTPS or a relative file")
    }
    return Local(Path(text))
  }
  Https(ArtifactUrl(text))
}

///|
/// An HTTPS artifact address with no credentials, query or fragment.
pub struct ArtifactUrl {
  priv value : String
}

///|
/// The complete approved address for the transfer.
pub fn ArtifactUrl::text(self : ArtifactUrl) -> String {
  self.value
}

///|
fn ArtifactUrl::ArtifactUrl(text : String) -> ArtifactUrl raise Problem {
  guard text.has_prefix("https://") else { raise Invalid("expected HTTPS") }
  let parts = text[8:].split("/").collect()
  guard text.length() <= 1024 &&
    parts.length() >= 2 &&
    parts[0]
    .split(".")
    .all(label => {
      !label.is_empty() &&
      !label.has_prefix("-") &&
      !label.has_suffix("-") &&
      label.iter().all(c => simple_char(c) && c != '_')
    }) &&
    parts[1:]
    .iter()
    .all(p => {
      !p.is_empty() &&
      p != "." &&
      p != ".." &&
      p.iter().all(c => simple_char(c) || c is ('@' | '+'))
    }) else {
    raise Invalid("expected a public HTTPS artifact address")
  }
  { value: text, }
}

///|
/// A full Git SHA-1 object name in lowercase hexadecimal.
pub struct GitCommit {
  priv value : String
}

///|
/// The object name for the fetch and comparison.
pub fn GitCommit::text(self : GitCommit) -> String {
  self.value
}

///|
fn GitCommit::GitCommit(text : String) -> GitCommit raise Problem {
  guard text.length() == 40 &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise Invalid("expected a full lowercase Git commit")
  }
  { value: text, }
}

///|
/// The approved tag name relative to refs/tags/.
pub struct GitTag {
  priv value : String
}

///|
/// The name as written in the selection.
pub fn GitTag::text(self : GitTag) -> String {
  self.value
}

///|
fn GitTag::GitTag(text : String) -> GitTag raise Problem {
  guard text.length() <= 128 &&
    !text.contains("..") &&
    text
    .split("/")
    .all(p => {
      !p.is_empty() &&
      !p.has_prefix(".") &&
      !p.has_suffix(".") &&
      !p.has_suffix(".lock") &&
      p.iter().all(c => simple_char(c) || c == '+')
    }) else {
    raise Invalid("invalid Git tag")
  }
  { value: text, }
}

///|
/// An exact Git revision. When present, the tag must resolve to this commit.
pub struct GitSource {
  location : Location
  commit : GitCommit
  tag : GitTag?
}

///|
/// A data package. The channel determines the accepted archive format.
pub enum Channel {
  Zip
  TarGz
  Npm
  Maven
  GitHub
}

///|
/// The key used for this package in selections and locks.
pub fn Channel::text(self : Channel) -> String {
  match self {
    Zip => "Zip"
    TarGz => "TarGz"
    Npm => "Npm"
    Maven => "Maven"
    GitHub => "GitHub"
  }
}

///|
/// The checksum covers the complete artifact including package metadata.
pub struct PackageSource {
  channel : Channel
  location : Location
  checksum : @managed.Digest
}

///|
/// An approved source for a single release, independent of the bundle digest.
pub enum Source {
  Directory
  Git(GitSource)
  Package(PackageSource)
}

///|
fn git_source(
  fields : Map[String, Json],
  location : Location,
) -> Source raise Problem {
  guard fields.get("commit") is Some(String(commit)) else {
    raise Invalid("missing Git commit")
  }
  let tag = match fields.get("tag") {
    None if fields.length() == 2 => None
    Some(String(tag)) if fields.length() == 3 => Some(GitTag(tag))
    _ => raise Invalid("invalid Git tag or unexpected field")
  }
  Git({ location, commit: GitCommit(commit), tag, })
}

///|
fn package_source(
  name : String,
  fields : Map[String, Json],
  location : Location,
) -> Source raise Problem {
  guard fields.length() == 2 && fields.get("sha256") is Some(String(hash)) else {
    raise Invalid("expected package location and SHA-256")
  }
  let checksum = @managed.Digest(hash) catch {
    _ => raise Invalid("invalid package SHA-256")
  }
  let text = location.text()
  let gzip = text.has_suffix(".tgz") || text.has_suffix(".tar.gz")
  let zip = text.has_suffix(".zip")
  let channel : Channel = match name {
    "Zip" if zip => Zip
    "TarGz" if gzip => TarGz
    "Npm" if gzip => Npm
    "Maven" if text.has_suffix(".jar") => Maven
    "GitHub" if (zip || gzip) &&
      text.split("/").collect()
      is ["https:", "", "github.com", _, _, "releases", "download", _, _] =>
      GitHub
    _ => raise Invalid("unknown source or incorrect package location")
  }
  Package({ channel, location, checksum, })
}

///|
/// Both wire formats are closed. A missing approval in format 2 cannot
/// silently select a local directory.
fn Source::parse(format : Int32, value : Json?) -> Source raise Problem {
  match (format, value) {
    (1, None) | (2, Some(String("Directory"))) => Directory
    (2, Some(Object(tagged))) if tagged.length() == 1 => {
      for name, payload in tagged {
        guard payload is Object(fields) &&
          fields.get("location") is Some(String(address)) else {
          raise Invalid("missing source location")
        }
        let location = Location(address)
        return if name == "Git" {
          git_source(fields, location)
        } else {
          package_source(name, fields, location)
        }
      }
      raise Invalid("missing source")
    }
    _ => raise Invalid("source does not match format \{format}")
  }
}

///|
fn Source::wire(self : Source) -> Json {
  match self {
    Directory => "Directory"
    Git(repo) => {
      let fields : Map[String, Json] = {
        "location": Json::string(repo.location.text()),
        "commit": Json::string(repo.commit.text()),
      }
      if repo.tag is Some(tag) {
        fields["tag"] = Json::string(tag.text())
      }
      { "Git": Json::object(fields) }
    }
    Package(pkg) => {
      let fields : Json = {
        "location": Json::string(pkg.location.text()),
        "sha256": Json::string(pkg.checksum.text()),
      }
      Json::object(Map([(pkg.channel.text(), fields)]))
    }
  }
}

///|
/// Include the exact revision and selected directory in reports. For a
/// directory the content digest already identifies the revision.
pub fn Pin::origin(self : Pin) -> String {
  let dir = self.directory.text()
  match self.source {
    Directory => dir
    Git(repo) => {
      let tag = match repo.tag {
        Some(t) => " tag=" + t.text()
        None => ""
      }
      "Git \{repo.location.text()}\{tag} commit=\{repo.commit.text()} directory=\{dir}"
    }
    Package(pkg) =>
      "\{pkg.channel.text()} \{pkg.location.text()} sha256=\{pkg.checksum.text()} directory=\{dir}"
  }
}
