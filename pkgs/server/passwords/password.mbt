// The password of a local login (design AUTH-1): its rules, its stored
// verifier, and the port of the hash function. The password exists only in
// memory, and no diagnostic shows it.

///|
/// The fewest characters of a new password.
pub let min_characters : Int32 = 15

///|
/// The most bytes of a password in UTF-8. The limit stops a large input before
/// expensive work, and it leaves room for more than 64 characters of any
/// alphabet.
pub let max_bytes : Int32 = 1024

///|
/// A rule of a new password. A person can correct each of them.
#derive(Eq, Debug)
pub(all) enum PasswordRule {
  /// The password has fewer than 15 characters.
  TooShort
  /// The password has more than 1024 bytes.
  TooLong
  /// The password has a control character, such as a tab, which many password
  /// fields cannot take.
  Character
  /// Many people use the password, or it repeats or counts.
  Common
  /// The password is the login with little else.
  Login
}

///|
/// Raised when a new password breaks a rule. It does not show the password.
#derive(Eq, Debug)
pub(all) suberror PasswordError {
  InvalidPassword(PasswordRule)
}

///|
/// The text that a person typed, in one Unicode form. Two keyboards can write
/// the same letter in two ways.
struct TypedPassword {
  bytes : Bytes
}

///|
pub impl @debug.Debug for TypedPassword with fn to_repr(_) {
  @debug.Repr::literal("<password>")
}

///|
/// Read the password of a sign-in. Only the length has a limit, because the
/// rules for a new password can change after the user made theirs. `None` is a
/// text that no password can be.
pub fn TypedPassword::read(text : String) -> TypedPassword? {
  // A UTF-16 unit has at most three bytes in UTF-8, and the normal form can be
  // longer than the text. The first check stops a large input early.
  guard !text.is_empty() && text.length() <= max_bytes else { return None }
  let bytes = @utf8.encode(@normalize.normalize(NFC, text))
  guard bytes.length() <= max_bytes else { return None }
  Some({ bytes, })
}

///|
/// A password that a user can enroll with.
struct NewPassword {
  typed : TypedPassword
}

///|
pub impl @debug.Debug for NewPassword with fn to_repr(_) {
  @debug.Repr::literal("<new password>")
}

///|
/// Check a new password for `login`. There is no rule about kinds of
/// characters, and spaces and all alphabets are permitted.
pub fn NewPassword::NewPassword(
  text : String,
  login~ : @accounts.LocalLogin,
) -> NewPassword raise PasswordError {
  guard text.length() <= max_bytes else { raise InvalidPassword(TooLong) }
  let normal = @normalize.normalize(NFC, text)
  let letters = normal.to_array()
  guard letters.length() >= min_characters else {
    raise InvalidPassword(TooShort)
  }
  guard TypedPassword::read(text) is Some(typed) else {
    raise InvalidPassword(TooLong)
  }
  guard letters.iter().all(c => !is_control(c)) else {
    raise InvalidPassword(Character)
  }
  // Only these checks see one form of capitals and of wide letters. The
  // verifier keeps the difference.
  let folded = @moonucd.fold(@normalize.normalize(NFKC, text))
  guard !is_common(folded) else { raise InvalidPassword(Common) }
  let rest = folded.replace_all(old=login.to_string(), new="")
  guard rest == folded || rest.to_array().length() >= min_characters / 2 else {
    raise InvalidPassword(Login)
  }
  { typed, }
}

///|
fn is_control(c : Char) -> Bool {
  let code = c.to_int()
  code < 32 || (code >= 127 && code < 160)
}

///|
fn is_common(folded : String) -> Bool {
  let letters = folded.to_array()
  repeats(letters) ||
  counts(letters) ||
  common_digests.contains(
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(folded)))[:16].to_owned(),
  )
}

///|
/// True for one short part again and again, such as `abcabcabcabcabc`. The
/// last part can be incomplete.
fn repeats(letters : Array[Char]) -> Bool {
  let n = letters.length()
  for size in 1..<(n / 2 + 1) {
    let mut same = true
    for i in size..<n {
      if letters[i] != letters[i - size] {
        same = false
        break
      }
    }
    if same {
      return true
    }
  }
  false
}

///|
/// True when almost each character is the next or the previous one, such as
/// `1234567890123456` or `abcdefghijklmnop`.
fn counts(letters : Array[Char]) -> Bool {
  let mut steps = 0
  for i in 1..<letters.length() {
    let step = letters[i].to_int() - letters[i - 1].to_int()
    if step == 1 || step == -1 {
      steps += 1
    }
  }
  steps >= letters.length() - 3
}

///|
fn hex(bytes : BytesView) -> String {
  let digits = "0123456789abcdef"
  let out = StringBuilder()
  for byte in bytes {
    let n = byte.to_int()
    out.write_char(digits.get_char(n / 16).unwrap())
    out.write_char(digits.get_char(n % 16).unwrap())
  }
  out.to_string()
}
