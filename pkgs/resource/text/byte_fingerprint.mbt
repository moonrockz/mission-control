///|
/// A digest of original file bytes, including their length. Unlike a
/// document text fingerprint, this identity changes with line endings.
#derive(Eq, Compare, Hash, Debug)
pub struct ByteFingerprint {
  priv value : String
}

///|
/// A value that does not have the canonical digest and byte count.
#derive(Eq, Debug)
pub suberror ByteFingerprintError {
  InvalidByteFingerprint(input~ : String)
}

///|
/// Parse the byte fingerprint used by the workspace snapshot reader.
pub fn ByteFingerprint::ByteFingerprint(
  value : String,
) -> ByteFingerprint raise ByteFingerprintError {
  lexmatch value[:] {
    re"^fnv1a64:[0-9a-f]{16}:(0|[1-9][0-9]*)$" => { value, }
    _ => raise InvalidByteFingerprint(input=value)
  }
}

///|
/// Return the complete fingerprint for storage or comparison.
pub fn ByteFingerprint::as_str(self : ByteFingerprint) -> String {
  self.value
}
