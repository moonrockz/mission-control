///|
/// A malformed instance or GitHub identifier. Keep raw inputs out of diagnostics.
pub suberror AccountIdentifierError {
  InvalidAccountId
  InvalidGitHubUserId
}

///|
/// A stable local reference. It carries no authority.
#derive(Eq, Hash, Debug)
struct AccountId {
  text : String
}

///|
/// Parse the lower-case hexadecimal digest of 32 random bytes.
pub fn AccountId::AccountId(
  text : String,
) -> AccountId raise AccountIdentifierError {
  guard text.length() == 64 &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise InvalidAccountId
  }
  { text, }
}

///|
/// The exact reference used in this instance.
pub fn AccountId::to_string(self : AccountId) -> String {
  self.text
}

///|
/// The numeric github.com subject, independent of the current login.
#derive(Eq, Hash, Debug)
struct GitHubUserId {
  text : String
}

///|
/// Parse the decimal representation without conversion through floating point.
pub fn GitHubUserId::GitHubUserId(
  text : String,
) -> GitHubUserId raise AccountIdentifierError {
  guard !text.is_empty() &&
    text.length() <= 20 &&
    !text.has_prefix("0") &&
    text.iter().all(c => c is ('0'..<='9')) else {
    raise InvalidGitHubUserId
  }
  { text, }
}

///|
/// The canonical positive decimal subject.
pub fn GitHubUserId::to_string(self : GitHubUserId) -> String {
  self.text
}
