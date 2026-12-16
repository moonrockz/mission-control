// The stored verifier of a password and the port that makes it. The application
// has no hash function of its own.

///|
/// The size of the salt and of the result, in bytes.
let salt_bytes : Int32 = 16

///|
let tag_bytes : Int32 = 32

///|
/// A cost of Argon2id that this server makes and accepts. A stored verifier
/// names its cost, so a later release can add a stronger one.
#derive(Eq, Debug)
pub(all) enum PasswordCost {
  /// 19 MiB of memory, two passes and one lane.
  Memory19
}

///|
fn PasswordCost::code(self : PasswordCost) -> String {
  match self {
    Memory19 => "m=19456,t=2,p=1"
  }
}

///|
/// The cost of each new verifier.
let current_cost : PasswordCost = Memory19

///|
/// Raised when a stored verifier has an unknown form.
#derive(Eq, Debug)
pub(all) suberror VerifierError {
  InvalidVerifier
}

///|
/// What the private instance file holds in the place of a password.
#derive(Eq)
struct PasswordVerifier {
  cost : PasswordCost
  salt : Bytes
  tag : Bytes
}

///|
pub impl @debug.Debug for PasswordVerifier with fn to_repr(_) {
  @debug.Repr::literal("<password verifier>")
}

///|
/// The text for the private instance file. The parts are those of the PHC
/// string format, with hexadecimal digits for the two byte strings.
pub fn PasswordVerifier::to_stored(self : PasswordVerifier) -> String {
  "$argon2id$v=19$\{self.cost.code()}$\{hex(self.salt)}$\{hex(self.tag)}"
}

///|
/// Parse the stored text. Only a known cost is accepted, so a damaged file
/// cannot ask for a large amount of memory or for a weak check.
pub fn PasswordVerifier::of_stored(
  text : String,
) -> PasswordVerifier raise VerifierError {
  guard text.split("$").map(part => part.to_owned()).to_array()
    is ["", "argon2id", "v=19", cost, salt, tag] &&
    cost == current_cost.code() &&
    unhex(salt, salt_bytes) is Some(salt) &&
    unhex(tag, tag_bytes) is Some(tag) else {
    raise InvalidVerifier
  }
  { cost: current_cost, salt, tag, }
}

///|
fn unhex(text : String, size : Int32) -> Bytes? {
  fn digit(at : Int32) -> Int32 {
    let code = text[at].to_int()
    if code < 58 {
      code - 48
    } else {
      code - 87
    }
  }

  guard text.length() == 2 * size &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    return None
  }
  Some(
    Bytes::makei(size, i => (digit(2 * i) * 16 + digit(2 * i + 1)).to_byte()),
  )
}

///|
/// The hash function of passwords. `None` says that the function is not
/// available. The caller must then refuse, and it must not try another way.
pub(open) trait PasswordHasher {
  fn hash_password(Self, Bytes, salt~ : Bytes, cost~ : PasswordCost) -> Bytes?
}

///|
/// Argon2id of `moonbitstack/mooncrypt`.
pub(all) struct Argon2id {}

///|
pub impl PasswordHasher for Argon2id with fn hash_password(
  _,
  password,
  salt~,
  cost~,
) {
  let params : @argon2.Params = match cost {
    Memory19 => { memory: 19456, passes: 2, lanes: 1, }
  }
  Some(@argon2.key(password, salt, kind=Argon2id, params~, len=tag_bytes))
}

///|
/// Raised when no password can be set or checked.
#derive(Eq, Debug)
pub(all) suberror HasherError {
  HasherUnavailable
}

///|
/// A hasher that gave the published result, so it can have passwords. Only a
/// probe makes this value.
struct ReadyHasher {
  hasher : &PasswordHasher
  decoy : PasswordVerifier
}

///|
/// Check the function against a result of the reference implementation. Run
/// this before password sign-in is offered and at each start of the server.
pub fn ReadyHasher::probe(
  hasher : &PasswordHasher,
) -> ReadyHasher raise HasherError {
  let salt = Bytes::make(salt_bytes, b'\x07')
  guard hasher.hash_password(probe_password, salt~, cost=current_cost)
    is Some(tag) &&
    hex(tag) == probe_tag else {
    raise HasherUnavailable
  }
  { hasher, decoy: { cost: current_cost, salt, tag, }, }
}

///|
/// Make the verifier of a new password. `salt` has 16 fresh random bytes.
pub fn ReadyHasher::enroll(
  self : ReadyHasher,
  password : NewPassword,
  salt : Bytes,
) -> PasswordVerifier raise HasherError {
  guard salt.length() == salt_bytes &&
    self.hasher.hash_password(password.typed.bytes, salt~, cost=current_cost)
    is Some(tag) &&
    tag.length() == tag_bytes else {
    raise HasherUnavailable
  }
  { cost: current_cost, salt, tag, }
}

///|
/// True when the password agrees with the verifier of the login.
///
/// Give `None` for a login that does not exist. The function then does the same
/// work and gives false, so the time of the reply does not show which logins
/// exist.
pub fn ReadyHasher::agrees(
  self : ReadyHasher,
  stored : PasswordVerifier?,
  password : TypedPassword,
) -> Bool raise HasherError {
  let verifier = stored.unwrap_or(self.decoy)
  guard self.hasher.hash_password(
      password.bytes,
      salt=verifier.salt,
      cost=verifier.cost,
    )
    is Some(tag) else {
    raise HasherUnavailable
  }
  let same = equal_bytes(tag, verifier.tag)
  same && stored is Some(_)
}

///|
/// Compare each byte, so the time does not show the first difference.
fn equal_bytes(a : Bytes, b : Bytes) -> Bool {
  guard a.length() == b.length() else { return false }
  let mut difference = 0
  for i in 0..<a.length() {
    difference = difference | (a[i].to_int() ^ b[i].to_int())
  }
  difference == 0
}
