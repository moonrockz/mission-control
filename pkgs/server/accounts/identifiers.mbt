// The identifiers of the private account records (design ACC-1). Each kind has
// its own type, so an identifier of one kind cannot stand in for another kind.
// An identifier carries no authority.

///|
/// The identifier that did not parse. The raw text stays out of diagnostics.
#derive(Eq, Debug)
pub(all) enum IdentifierKind {
  Instance
  Individual
  Invitation
  InvitationValue
  Client
  ServerRun
  UserSession
}

///|
/// Raised when a text is not the lower-case hexadecimal digest of 32 bytes.
#derive(Eq, Debug)
pub(all) suberror IdentifierError {
  InvalidIdentifier(IdentifierKind)
}

///|
fn digest_text(
  text : String,
  kind : IdentifierKind,
) -> String raise IdentifierError {
  guard text.length() == 64 &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    raise InvalidIdentifier(kind)
  }
  text
}

///|
/// The permanent identity of one instance. Its name can be used again.
#derive(Eq, Hash, Debug)
struct InstanceId {
  text : String
}

///|
/// Parse the stored identifier.
pub fn InstanceId::InstanceId(
  text : String,
) -> InstanceId raise IdentifierError {
  { text: digest_text(text, Instance), }
}

///|
/// The exact stored text.
pub fn InstanceId::to_string(self : InstanceId) -> String {
  self.text
}

///|
/// One directory record of a person. It does not change when the name changes.
#derive(Eq, Hash, Debug)
struct IndividualId {
  text : String
}

///|
/// Parse the stored identifier.
pub fn IndividualId::IndividualId(
  text : String,
) -> IndividualId raise IdentifierError {
  { text: digest_text(text, Individual), }
}

///|
/// The exact stored text.
pub fn IndividualId::to_string(self : IndividualId) -> String {
  self.text
}

///|
/// The public reference of an invitation, for its withdrawal and its history.
/// It cannot redeem the invitation.
#derive(Eq, Hash, Debug)
struct InvitationId {
  text : String
}

///|
/// Parse the stored identifier.
pub fn InvitationId::InvitationId(
  text : String,
) -> InvitationId raise IdentifierError {
  { text: digest_text(text, Invitation), }
}

///|
/// The exact stored text.
pub fn InvitationId::to_string(self : InvitationId) -> String {
  self.text
}

///|
/// The digest of the private invitation value. The value itself is never in a
/// record.
#derive(Eq, Hash)
struct InvitationDigest {
  text : String
}

///|
/// Parse the digest that the server computed from the presented value.
pub fn InvitationDigest::InvitationDigest(
  text : String,
) -> InvitationDigest raise IdentifierError {
  { text: digest_text(text, InvitationValue), }
}

///|
/// The exact stored text. Use it only for the private instance file.
pub fn InvitationDigest::to_string(self : InvitationDigest) -> String {
  self.text
}

///|
pub impl @debug.Debug for InvitationDigest with fn to_repr(_) {
  @debug.Repr::literal("<invitation digest>")
}

///|
/// One browser view, desktop window or CLI process.
#derive(Eq, Hash, Debug)
struct ClientId {
  text : String
}

///|
/// Parse the identifier that the server gave to the client.
pub fn ClientId::ClientId(text : String) -> ClientId raise IdentifierError {
  { text: digest_text(text, Client), }
}

///|
/// The exact text, for the connection of the client. It is not a login.
pub fn ClientId::to_string(self : ClientId) -> String {
  self.text
}

///|
/// One run of the server process. A restart gives a new value.
#derive(Eq, Hash, Debug)
struct ServerRunId {
  text : String
}

///|
/// Parse the value that the server made at its start.
pub fn ServerRunId::ServerRunId(
  text : String,
) -> ServerRunId raise IdentifierError {
  { text: digest_text(text, ServerRun), }
}

///|
/// The server-side reference of a user session. Keep it out of diagnostics.
#derive(Eq, Hash)
struct UserSessionId {
  text : String
}

///|
/// Parse the value that the server made for a new session.
pub fn UserSessionId::UserSessionId(
  text : String,
) -> UserSessionId raise IdentifierError {
  { text: digest_text(text, UserSession), }
}

///|
pub impl @debug.Debug for UserSessionId with fn to_repr(_) {
  @debug.Repr::literal("<user session>")
}

///|
/// A rule of a local login.
#derive(Eq, Debug)
pub(all) enum LocalLoginRule {
  /// The login has 1 to 64 characters.
  Length
  /// The first character is an ASCII letter or a digit.
  Start
  /// Each character is an ASCII letter, a digit, `.`, `_` or `-`.
  Character
}

///|
/// Raised when a text is not a local login. It names only the broken rule.
#derive(Eq, Debug)
pub(all) suberror LocalLoginError {
  InvalidLocalLogin(LocalLoginRule)
}

///|
/// The name that a user types with a password. It is unique in one instance
/// and does not come from the operating system, GitHub or the directory.
#derive(Eq, Hash, Debug)
struct LocalLogin {
  text : String
}

///|
/// Parse a login. Letters change to lower case, so `Lee` and `lee` are one
/// login. Other alphabets are refused because some of their letters look the
/// same as ASCII letters.
pub fn LocalLogin::LocalLogin(
  text : String,
) -> LocalLogin raise LocalLoginError {
  guard text.length() is (1..<=64) else { raise InvalidLocalLogin(Length) }
  guard text
    .iter()
    .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | '_' | '-')) else {
    raise InvalidLocalLogin(Character)
  }
  guard !(text is ['.' | '_' | '-', ..]) else { raise InvalidLocalLogin(Start) }
  { text: text.to_lower(), }
}

///|
/// The canonical login.
pub fn LocalLogin::to_string(self : LocalLogin) -> String {
  self.text
}
