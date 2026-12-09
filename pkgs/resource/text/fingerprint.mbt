// The fingerprint of the text of a document.

///|
const FNV64_OFFSET : UInt64 = 0xcbf29ce484222325UL

///|
const FNV64_PRIME : UInt64 = 0x100000001b3UL

///|
/// The name of the hash algorithm that `fingerprint` uses.
pub let fnv1a64_algorithm : String = "fnv1a64"

///|
/// The rule that the text of a fingerprint broke.
#derive(Eq, Debug)
pub(all) enum FingerprintRule {
  /// The text has no `:` between the algorithm and the digest.
  MissingSeparator
  /// The algorithm is empty or has a character that is not `a`-`z` or `0`-`9`.
  InvalidAlgorithm
  /// The digest is empty or has a character that is not `0`-`9` or `a`-`f`.
  InvalidDigest
  /// The algorithm is `fnv1a64` and the digest does not have 16 characters.
  WrongDigestLength
}

///|
pub extend FingerprintRule with Eq::{equal, not_equal}

///|
pub extend FingerprintRule with @debug.Debug::{to_repr}

///|
/// The text of a fingerprint broke a rule.
#derive(Eq, Debug)
pub suberror FingerprintError {
  InvalidFingerprint(input~ : String, rule~ : FingerprintRule)
}

///|
pub extend FingerprintError with Eq::{equal, not_equal}

///|
pub extend FingerprintError with @debug.Debug::{to_repr}

///|
/// The fingerprint of the text of a document: `<algorithm>:<digest>`, such as
/// `fnv1a64:9f3c0a17b2d44e01`.
///
/// The name of the algorithm lets a later version use a stronger hash. A
/// fingerprint of an algorithm that this version does not know is valid, and
/// it is not equal to each fingerprint that this version makes.
#derive(Eq, Compare, Hash, Debug)
pub struct Fingerprint {
  priv value : String
}

///|
pub extend Fingerprint with Eq::{equal, not_equal}

///|
pub extend Fingerprint with Compare::{compare}

///|
pub extend Fingerprint with Hash::{hash_combine}

///|
pub extend Fingerprint with @debug.Debug::{to_repr}

///|
/// Parses the text of a fingerprint.
pub fn Fingerprint::Fingerprint(
  text : String,
) -> Fingerprint raise FingerprintError {
  guard text.find(":") is Some(colon) else {
    raise InvalidFingerprint(input=text, rule=MissingSeparator)
  }
  let algorithm = text.unsafe_substring(start=0, end=colon)
  let digest = text.unsafe_substring(start=colon + 1, end=text.length())
  if algorithm.is_empty() ||
    !algorithm
    .iter()
    .all(ch => (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) {
    raise InvalidFingerprint(input=text, rule=InvalidAlgorithm)
  }
  if digest.is_empty() ||
    !digest
    .iter()
    .all(ch => (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')) {
    raise InvalidFingerprint(input=text, rule=InvalidDigest)
  }
  if algorithm == fnv1a64_algorithm && digest.length() != 16 {
    raise InvalidFingerprint(input=text, rule=WrongDigestLength)
  }
  { value: text, }
}

///|
/// The text of the fingerprint.
pub fn Fingerprint::as_str(self : Fingerprint) -> String {
  self.value
}

///|
pub impl Show for Fingerprint with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The FNV-1a hash `hash` after the byte `byte`.
fn fnv1a64_step(hash : UInt64, byte : UInt64) -> UInt64 {
  (hash ^ byte) * FNV64_PRIME
}

///|
/// The 64-bit FNV-1a fingerprint of the text of a document, over its UTF-8
/// bytes, such as `fnv1a64:9f3c0a17b2d44e01`.
///
/// A surrogate that is not in a pair counts as the replacement character
/// `U+FFFD`, as a UTF-8 encoder writes it. The text of a file that a server
/// decodes with replacement has no such surrogate.
pub fn fingerprint(text : DocumentText) -> Fingerprint {
  let mut hash = FNV64_OFFSET
  for ch in text.as_str() {
    let cp = ch.to_int().reinterpret_as_uint().to_uint64()
    let cp = if cp >= 0xD800UL && cp <= 0xDFFFUL { 0xFFFDUL } else { cp }
    // Each byte goes into the hash without a list of the bytes, because this
    // loop runs one time for each character of each document.
    hash = if cp <= 0x7FUL {
      fnv1a64_step(hash, cp)
    } else if cp <= 0x7FFUL {
      hash
      |> fnv1a64_step(0xC0UL | (cp >> 6))
      |> fnv1a64_step(0x80UL | (cp & 0x3FUL))
    } else if cp <= 0xFFFFUL {
      hash
      |> fnv1a64_step(0xE0UL | (cp >> 12))
      |> fnv1a64_step(0x80UL | ((cp >> 6) & 0x3FUL))
      |> fnv1a64_step(0x80UL | (cp & 0x3FUL))
    } else {
      hash
      |> fnv1a64_step(0xF0UL | (cp >> 18))
      |> fnv1a64_step(0x80UL | ((cp >> 12) & 0x3FUL))
      |> fnv1a64_step(0x80UL | ((cp >> 6) & 0x3FUL))
      |> fnv1a64_step(0x80UL | (cp & 0x3FUL))
    }
  }
  let digits = "0123456789abcdef"
  let buf = StringBuilder(capacity=24)
  buf.write_string(fnv1a64_algorithm)
  buf.write_char(':')
  for index = 15; index >= 0; index = index - 1 {
    let nibble = ((hash >> (index * 4)) & 0xFUL).to_int()
    buf.write_char(digits.code_unit_at(nibble).to_int().unsafe_to_char())
  }
  { value: buf.to_string(), }
}
