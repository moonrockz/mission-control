///|
/// Why a text is not a digest or a tool.
pub suberror IdentityError {
  /// The text is not 64 lower-case hexadecimal characters.
  InvalidDigest(String)
  /// The module name is not `owner/name` with lower-case letters, digits and `-`.
  InvalidToolModule(String)
}

///|
pub impl Show for IdentityError with fn output(self, logger) {
  match self {
    InvalidDigest(text) =>
      logger.write_string(
        "expected 64 lower-case hexadecimal SHA-256 characters, found \{text.escape()}",
      )
    InvalidToolModule(text) =>
      logger.write_string(
        "tool module must be owner/name with lower-case letters, digits and -: \{text.escape()}",
      )
  }
}

///|
/// A canonical lower-case SHA-256 digest.
#derive(Eq, Hash)
pub struct Digest {
  priv value : String
}

///|
/// Parse 64 lower-case hexadecimal characters.
pub fn Digest::Digest(text : String) -> Digest raise IdentityError {
  guard text.length() == 64 &&
    text.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) else {
    raise InvalidDigest(text)
  }
  { value: text, }
}

///|
/// The SHA-256 of `content`.
pub fn Digest::of(content : Bytes) -> Digest {
  { value: @crypto.bytes_to_hex_string(@crypto.sha256(content)), }
}

///|
/// The 64 hexadecimal characters.
pub fn Digest::text(self : Digest) -> String {
  self.value
}

///|
pub impl Show for Digest with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The tool that writes and checks a lock: a module name `owner/name` and its version.
#derive(Eq)
pub struct Tool {
  priv module_name : String
  priv version : @contracts.Version
}

///|
/// `module_name` is `owner/name`, each part lower-case letters, digits and `-`, not empty.
pub fn Tool::Tool(
  module_name : String,
  version : @contracts.Version,
) -> Tool raise IdentityError {
  let parts = module_name.split("/").map(p => p.to_owned()).collect()
  let valid_part = (part : String) => {
    !part.is_empty() &&
    part
    .iter()
    .all(c => (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')
  }
  guard parts.length() == 2 && parts.iter().all(valid_part) else {
    raise InvalidToolModule(module_name)
  }
  { module_name, version, }
}

///|
/// The module name, such as `moonrockz/mission-control-tools`.
pub fn Tool::module_name(self : Tool) -> String {
  self.module_name
}

///|
/// The last part of the module name, which is also the executable name.
pub fn Tool::name(self : Tool) -> String {
  match self.module_name.rev_find("/") {
    Some(i) => self.module_name[i + 1:].to_owned()
    None => self.module_name
  }
}

///|
/// The version of the tool.
pub fn Tool::version(self : Tool) -> @contracts.Version {
  self.version
}
